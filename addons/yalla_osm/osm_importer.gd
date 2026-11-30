class_name OsmImporter
extends RefCounted
## OpenStreetMap + SRTM -> streamable 256 m tile scenes.
##
## Pipeline (run() — see docs/OSM_IMPORTER.md):
##   1. parse .osm extracts (OsmData), load the projected DEM (DemGrid)
##   2. road graph: split ways at shared nodes, DEM heights, graph smoothing,
##      bridges/tunnels interpolated between their abutments, densified polylines
##   3. road meshes per tile: carriageway, kerbs (painted stripes), sidewalks,
##      stone retaining skirts, lane markings, junction plates + corner kerbs
##   4. terrain per tile: DEM grid conformed to the road surfaces
##   5. buildings: footprints -> BuildingAssembler (kit), frontage + shops
##      detected from nearby roads and shop/amenity nodes
##   6. street props: lamps, street trees, parked cars, Airport Road billboards
##   7. save tile .scn files, RoadNetwork and a DistrictDef
##
## Configs live in data/geo/import/*.json. Run from the editor
## (Project > Tools > Yalla: Import OSM district) or headless:
##   godot --headless --path . --script res://tools/import_osm.gd -- --config=res://data/geo/import/abdoun.json

const TILE := 256.0
const HASH_CELL := 32.0
const KERB_H := 0.17
const SIDEWALK_DEFAULT := 2.4

const ROAD_CLASSES := {
	# class: [default total width (m), default lanes, sidewalk (m), lamp spacing (0 = none)]
	"motorway": [11.0, 3, 0.0, 0.0], "motorway_link": [5.5, 1, 0.0, 0.0],
	"trunk": [10.5, 3, 0.0, 45.0], "trunk_link": [5.5, 1, 0.0, 0.0],
	"primary": [13.0, 4, 3.0, 32.0], "primary_link": [5.5, 1, 1.5, 0.0],
	"secondary": [10.0, 2, 2.6, 34.0], "secondary_link": [5.0, 1, 1.5, 0.0],
	"tertiary": [8.0, 2, 2.4, 38.0], "tertiary_link": [5.0, 1, 1.5, 0.0],
	"residential": [6.5, 2, 1.8, 42.0], "unclassified": [6.0, 2, 1.5, 50.0],
	"living_street": [5.0, 1, 1.2, 0.0], "service": [4.0, 1, 0.0, 0.0],
	"pedestrian": [5.0, 0, 0.0, 30.0], "footway": [1.8, 0, 0.0, 0.0], "steps": [2.0, 0, 0.0, 0.0],
	"path": [1.5, 0, 0.0, 0.0],
	"runway": [45.0, 0, 0.0, 0.0], "taxiway": [23.0, 0, 0.0, 0.0],
}
const PEDESTRIAN_CLASSES := ["pedestrian", "footway", "steps", "path"]
const TAXI_YELLOW := Color(0.96, 0.78, 0.12)
const CLASSIC_COLORS := [Color(0.94, 0.93, 0.9), Color(0.94, 0.93, 0.9), Color(0.72, 0.7, 0.66), Color(0.2, 0.22, 0.26), Color(0.55, 0.12, 0.1), Color(0.78, 0.7, 0.52), Color(0.16, 0.28, 0.22)]
const CROSSING_CLASSES := ["primary", "secondary", "tertiary"]
const AEROWAY_CLASSES := ["runway", "taxiway"]
const PARKING_CLASSES := ["residential", "tertiary", "unclassified", "living_street", "secondary"]
const TREE_CLASSES := ["residential", "tertiary", "secondary", "living_street"]
const BILLBOARD_TEXTS := [
	"أهلاً وسهلاً في عمّان\nWELCOME TO AMMAN", "شقق للبيع — عبدون\nAPARTMENTS FOR SALE", "عروض الصيف\nSUMMER OFFERS",
	"انترنت أسرع\nFASTER INTERNET", "مول\nTHE MALL — OPEN LATE", "بنك\nHOME LOANS 3.9%", "حلويات العيد\nEID SWEETS",
	"مدرسة دولية\nINTERNATIONAL SCHOOL — ENROL NOW", "البحر الميت ٤٥ دقيقة\nDEAD SEA 45 MIN",
]

var config: Dictionary = {}
var osm := OsmData.new()
var dem: DemGrid
var style: BuildingStyle
var district_id := ""
var log_lines: PackedStringArray = []

# Road graph (global coordinates)
var node_h: Dictionary = {}           # osm id -> height
var node_xz: Dictionary = {}          # osm id -> Vector2 (x, z)
var node_degree: Dictionary = {}      # osm id -> number of edge ends
var edges: Array = []                 # see _make_edge()
var _seg_hash: Dictionary = {}        # Vector2i -> Array[[edge, seg]]
var _terrain_cache: Dictionary = {}
var terrain_step := 4.0

# Output
var tile_set: Dictionary = {}         # Vector2i -> true
var tile_roads: Dictionary = {}       # Vector2i -> MeshBuilder
var tile_kit: Dictionary = {}         # Vector2i -> KitOutput
var tile_props: Dictionary = {}       # Vector2i -> KitOutput
var stats: Dictionary = {}


func _log(s: String) -> void:
	log_lines.append(s)
	print("[osm] ", s)


func run(config_path: String) -> Dictionary:
	var t0 := Time.get_ticks_msec()
	var cfg: Variant = DataUtil.load_json(config_path)
	if not cfg is Dictionary:
		return {"ok": false, "error": "bad config %s" % config_path}
	config = cfg
	district_id = config.get("district", "district")
	terrain_step = float(config.get("terrain_step", 4.0))
	style = load(config.get("style", "res://world/kit/styles/generic.tres"))

	var dem_path: String = config.get("dem", "res://data/geo/amman_dem.res")
	if not ResourceLoader.exists(dem_path):
		return {"ok": false, "error": "DEM %s missing — run tools/build_dem.gd first" % dem_path}
	dem = load(dem_path)

	var loaded := 0
	for p in config.get("inputs", []):
		if FileAccess.file_exists(p):
			osm.load_file(p)
			loaded += 1
		else:
			_log("input missing (skipped): %s" % p)
	if loaded == 0:
		return {"ok": false, "error": "no OSM inputs found — see docs/GET_OSM_DATA.md"}
	_log("parsed %d nodes, %d ways from %d file(s)" % [osm.nodes.size(), osm.ways.size(), loaded])

	_build_road_graph()
	_build_seg_hash()
	_choose_tiles()
	_log("%d edges, %d tiles" % [edges.size(), tile_set.size()])
	_build_road_meshes()
	_build_junctions()
	if config.get("buildings", true):
		_build_buildings()
	if config.get("props", true):
		_build_props()
	var saved := _save_tiles()
	_save_network_and_district(saved)
	stats["seconds"] = (Time.get_ticks_msec() - t0) / 1000.0
	stats["tiles"] = saved.size()
	stats["edges"] = edges.size()
	_log("done in %.1fs: %s" % [stats.seconds, str(stats)])
	return {"ok": true, "stats": stats, "log": log_lines}


# =====================================================================================
# Road graph
# =====================================================================================

static func road_class_of(tags: Dictionary) -> String:
	if tags.has("aeroway") and AEROWAY_CLASSES.has(tags.aeroway):
		return tags.aeroway
	var h: String = tags.get("highway", "")
	if ROAD_CLASSES.has(h):
		return h
	return ""


func _xz(id: int) -> Vector2:
	if not node_xz.has(id):
		var ll: Vector2 = osm.nodes[id]
		var p := GeoProjection.project(ll.x, ll.y)
		node_xz[id] = Vector2(p.x, -p.y)
	return node_xz[id]


func _build_road_graph() -> void:
	var road_ways: Array = []
	var usage: Dictionary = {}
	for w in osm.ways:
		var cls := road_class_of(w.tags)
		if cls == "" or w.tags.get("area", "") == "yes" or not osm.has_all_nodes(w):
			continue
		if w.tags.has("construction") or w.tags.get("highway", "") == "construction":
			continue
		road_ways.append(w)
		for i in w.nodes.size():
			var id: int = w.nodes[i]
			usage[id] = int(usage.get(id, 0)) + (2 if i == 0 or i == w.nodes.size() - 1 else 1)

	# Split ways into edges at junctions (nodes used more than once) and endpoints.
	for w in road_ways:
		var cls := road_class_of(w.tags)
		var start := 0
		for i in range(1, w.nodes.size()):
			if i == w.nodes.size() - 1 or int(usage[w.nodes[i]]) > 1:
				var ids: PackedInt64Array = w.nodes.slice(start, i + 1)
				if ids.size() >= 2:
					_make_edge(w, cls, ids)
				start = i

	# Heights: DEM, then graph smoothing (removes 30 m DEM noise, keeps real gradients).
	var nbr: Dictionary = {}
	var pinned: Dictionary = {}
	for e in edges:
		var ids: PackedInt64Array = e.ids
		for i in ids.size():
			var id := ids[i]
			if not node_h.has(id):
				var p := _xz(id)
				node_h[id] = dem.sample(p.x, p.y)
			if not nbr.has(id):
				nbr[id] = []
			if i > 0:
				nbr[id].append(ids[i - 1])
			if i < ids.size() - 1:
				nbr[id].append(ids[i + 1])
			if e.flags & (RoadNetwork.FLAG_BRIDGE | RoadNetwork.FLAG_TUNNEL) and i > 0 and i < ids.size() - 1:
				pinned[id] = true
		node_degree[ids[0]] = int(node_degree.get(ids[0], 0)) + 1
		node_degree[ids[ids.size() - 1]] = int(node_degree.get(ids[ids.size() - 1], 0)) + 1
	for _it in 5:
		var next := {}
		for id in nbr:
			if pinned.has(id) or nbr[id].is_empty():
				continue
			var s := 0.0
			var n := 0
			for o in nbr[id]:
				if not pinned.has(o):
					s += node_h[o]
					n += 1
			if n > 0:
				next[id] = node_h[id] * 0.5 + (s / n) * 0.5
		for id in next:
			node_h[id] = next[id]

	# Bridges/tunnels: straight grade between abutments; densify everything else.
	for e in edges:
		e.pts = _edge_polyline(e)


func _make_edge(w: Dictionary, cls: String, ids: PackedInt64Array) -> void:
	var spec: Array = ROAD_CLASSES[cls]
	var tags: Dictionary = w.tags
	var oneway: bool = tags.get("oneway", "") in ["yes", "1", "true"] or tags.get("junction", "") == "roundabout" \
		or cls in ["motorway", "motorway_link", "trunk_link", "primary_link"] and tags.get("oneway", "") != "no"
	var lanes := int(tags.get("lanes", spec[1]))
	var width: float = spec[0]
	if tags.has("width") and tags.width.is_valid_float():
		width = float(tags.width)
	elif tags.has("lanes") and lanes > 0:
		width = lanes * 3.3 + 0.6
	elif oneway and not cls.ends_with("_link") and cls in ["primary", "secondary", "tertiary"]:
		width *= 0.6
	var sidewalk: float = spec[2]
	var sw_tag: String = tags.get("sidewalk", "")
	if sw_tag == "no" or sw_tag == "none":
		sidewalk = 0.0
	elif sidewalk == 0.0 and sw_tag in ["both", "left", "right", "yes"]:
		sidewalk = SIDEWALK_DEFAULT
	var flags := 0
	if tags.get("bridge", "no") != "no":
		flags |= RoadNetwork.FLAG_BRIDGE
	if tags.get("tunnel", "no") != "no":
		flags |= RoadNetwork.FLAG_TUNNEL
	if tags.get("junction", "") == "roundabout":
		flags |= RoadNetwork.FLAG_ROUNDABOUT
	if PEDESTRIAN_CLASSES.has(cls):
		flags |= RoadNetwork.FLAG_PEDESTRIAN
	edges.append({
		"way": int(w.id), "ids": ids, "cls": cls, "name": str(tags.get("name:en", tags.get("name", ""))),
		"name_ar": str(tags.get("name:ar", tags.get("name", ""))),
		"oneway": oneway, "lanes": lanes, "hw": width * 0.5, "sw": sidewalk, "flags": flags,
		"pts": PackedVector3Array(),
	})


func _edge_polyline(e: Dictionary) -> PackedVector3Array:
	var ids: PackedInt64Array = e.ids
	var raw := PackedVector3Array()
	for id in ids:
		var p := _xz(id)
		raw.append(Vector3(p.x, node_h[id], p.y))
	if e.flags & (RoadNetwork.FLAG_BRIDGE | RoadNetwork.FLAG_TUNNEL):
		var total := 0.0
		for i in raw.size() - 1:
			total += Vector2(raw[i].x, raw[i].z).distance_to(Vector2(raw[i + 1].x, raw[i + 1].z))
		var h0 := raw[0].y
		var h1 := raw[raw.size() - 1].y
		var acc := 0.0
		for i in range(1, raw.size() - 1):
			acc += Vector2(raw[i - 1].x, raw[i - 1].z).distance_to(Vector2(raw[i].x, raw[i].z))
			raw[i].y = lerpf(h0, h1, acc / maxf(total, 0.001))
	var out := PackedVector3Array()
	var max_seg := 8.0
	var follow := 0.0 if e.flags & (RoadNetwork.FLAG_BRIDGE | RoadNetwork.FLAG_TUNNEL) else 0.5
	for i in raw.size() - 1:
		var a := raw[i]
		var b := raw[i + 1]
		out.append(a)
		var d := Vector2(a.x, a.z).distance_to(Vector2(b.x, b.z))
		var n := int(floor(d / max_seg))
		for k in range(1, n + 1):
			var t := float(k) / (n + 1)
			var p := a.lerp(b, t)
			if follow > 0.0:
				p.y = lerpf(p.y, dem.sample(p.x, p.z), follow * sin(t * PI))
			out.append(p)
	out.append(raw[raw.size() - 1])
	return out


func _build_seg_hash() -> void:
	_seg_hash.clear()
	for ei in edges.size():
		var pts: PackedVector3Array = edges[ei].pts
		for si in pts.size() - 1:
			var a := pts[si]
			var b := pts[si + 1]
			var mn := Vector2i(floori(minf(a.x, b.x) / HASH_CELL), floori(minf(a.z, b.z) / HASH_CELL))
			var mx := Vector2i(floori(maxf(a.x, b.x) / HASH_CELL), floori(maxf(a.z, b.z) / HASH_CELL))
			for cx in range(mn.x, mx.x + 1):
				for cz in range(mn.y, mx.y + 1):
					var c := Vector2i(cx, cz)
					if not _seg_hash.has(c):
						_seg_hash[c] = []
					_seg_hash[c].append([ei, si])


## Nearest road surface around (x, z): {edge, seg, dist, h, t, dir} or {}.
func nearest_road(x: float, z: float, radius: float, include_pedestrian := true, skip_elevated := true) -> Dictionary:
	var best := {}
	var best_d := radius
	var c0 := Vector2i(floori((x - radius) / HASH_CELL), floori((z - radius) / HASH_CELL))
	var c1 := Vector2i(floori((x + radius) / HASH_CELL), floori((z + radius) / HASH_CELL))
	var seen := {}
	var p := Vector2(x, z)
	for cx in range(c0.x, c1.x + 1):
		for cz in range(c0.y, c1.y + 1):
			for item in _seg_hash.get(Vector2i(cx, cz), []):
				var key: int = item[0] * 100000 + item[1]
				if seen.has(key):
					continue
				seen[key] = true
				var e: Dictionary = edges[item[0]]
				if skip_elevated and e.flags & (RoadNetwork.FLAG_BRIDGE | RoadNetwork.FLAG_TUNNEL):
					continue
				if not include_pedestrian and e.flags & RoadNetwork.FLAG_PEDESTRIAN:
					continue
				var a: Vector3 = e.pts[item[1]]
				var b: Vector3 = e.pts[item[1] + 1]
				var a2 := Vector2(a.x, a.z)
				var b2 := Vector2(b.x, b.z)
				var ab := b2 - a2
				var l2 := ab.length_squared()
				var t := 0.0 if l2 < 1e-6 else clampf((p - a2).dot(ab) / l2, 0.0, 1.0)
				var q := a2 + ab * t
				var d := p.distance_to(q) - float(e.hw) - float(e.sw)
				if d < best_d:
					best_d = d
					best = {"edge": item[0], "seg": item[1], "dist": d, "h": lerpf(a.y, b.y, t), "t": t,
						"dir": ab.normalized() if l2 > 1e-6 else Vector2.RIGHT, "point": q}
	return best


## Terrain height: DEM, pulled to sit just under nearby road surfaces.
func terrain_height(x: float, z: float) -> float:
	var key := Vector2i(roundi(x * 4.0), roundi(z * 4.0))
	if _terrain_cache.has(key):
		return _terrain_cache[key]
	var h := dem.sample(x, z)
	var r := nearest_road(x, z, 14.0)
	if not r.is_empty():
		var d: float = r.dist
		var road_h: float = r.h - 0.35
		var f := 1.0 - smoothstep(0.5, 14.0, d)
		h = lerpf(h, road_h, f)
	_terrain_cache[key] = h
	return h


# =====================================================================================
# Tiles
# =====================================================================================

static func tile_of(x: float, z: float) -> Vector2i:
	return Vector2i(floori(x / TILE), floori(z / TILE))


func _choose_tiles() -> void:
	tile_set.clear()
	if config.get("mode", "bbox") == "corridor":
		var classes: Array = config.get("corridor_classes", ["motorway", "trunk", "primary"])
		var pad := int(config.get("corridor_padding_tiles", 1))
		for e in edges:
			if not classes.has(e.cls) and not AEROWAY_CLASSES.has(e.cls):
				continue
			for p in e.pts:
				var c := tile_of(p.x, p.z)
				for dx in range(-pad, pad + 1):
					for dz in range(-pad, pad + 1):
						tile_set[c + Vector2i(dx, dz)] = true
	else:
		var bb: Array = config.get("bbox", [])
		var a := GeoProjection.to_world(float(bb[0]), float(bb[1]))
		var b := GeoProjection.to_world(float(bb[2]), float(bb[3]))
		var t0 := tile_of(minf(a.x, b.x), minf(a.z, b.z))
		var t1 := tile_of(maxf(a.x, b.x), maxf(a.z, b.z))
		for tx in range(t0.x, t1.x + 1):
			for tz in range(t0.y, t1.y + 1):
				tile_set[Vector2i(tx, tz)] = true
	for c in tile_set:
		tile_roads[c] = MeshBuilder.new()
		tile_roads[c].collide = true
		tile_kit[c] = KitOutput.new()
		tile_props[c] = KitOutput.new()


func _origin(c: Vector2i) -> Vector3:
	return Vector3(c.x * TILE, 0.0, c.y * TILE)


func _mb_at(p: Vector3) -> MeshBuilder:
	return tile_roads.get(tile_of(p.x, p.z))


## Adds a quad given in GLOBAL coords to the tile containing its centre.
func _gquad(mat: String, a: Vector3, b: Vector3, c: Vector3, d: Vector3, n: Vector3) -> void:
	var center := (a + b + c + d) * 0.25
	var t := tile_of(center.x, center.z)
	var mb: MeshBuilder = tile_roads.get(t)
	if mb == null:
		return
	var o := _origin(t)
	mb.quad(mat, a - o, b - o, c - o, d - o, n)


func _gtri(mat: String, a: Vector3, b: Vector3, c: Vector3, n: Vector3) -> void:
	var center := (a + b + c) / 3.0
	var t := tile_of(center.x, center.z)
	var mb: MeshBuilder = tile_roads.get(t)
	if mb == null:
		return
	var o := _origin(t)
	mb.tri(mat, a - o, b - o, c - o, n)


# =====================================================================================
# Road meshes
# =====================================================================================

func _junction_radius(id: int) -> float:
	if int(node_degree.get(id, 0)) < 2:
		return 0.0
	var r := 0.0
	for e in edges:
		if e.ids[0] == id or e.ids[e.ids.size() - 1] == id:
			r = maxf(r, float(e.hw) + float(e.sw) + 0.2)
	return r + 0.8


func _build_road_meshes() -> void:
	var radii := {}
	for e in edges:
		for id in [e.ids[0], e.ids[e.ids.size() - 1]]:
			if not radii.has(id):
				radii[id] = _junction_radius(id)
	for e in edges:
		if e.flags & RoadNetwork.FLAG_TUNNEL:
			continue
		var r0: float = radii[e.ids[0]]
		var r1: float = radii[e.ids[e.ids.size() - 1]]
		var pts := trim_polyline(e.pts, r0, r1)
		e["trimmed"] = pts
		if pts.size() < 2:
			continue
		_ribbon(e, pts)


static func polyline_length(pts: PackedVector3Array) -> float:
	var l := 0.0
	for i in pts.size() - 1:
		l += Vector2(pts[i].x, pts[i].z).distance_to(Vector2(pts[i + 1].x, pts[i + 1].z))
	return l


## Cuts `start_len` metres off the start and `end_len` off the end (horizontal distance).
static func trim_polyline(pts: PackedVector3Array, start_len: float, end_len: float) -> PackedVector3Array:
	var total := polyline_length(pts)
	if total - start_len - end_len < 0.5:
		return PackedVector3Array()
	return sub_polyline(pts, start_len, total - end_len)


static func sub_polyline(pts: PackedVector3Array, from_d: float, to_d: float) -> PackedVector3Array:
	var out := PackedVector3Array()
	var acc := 0.0
	for i in pts.size() - 1:
		var a := pts[i]
		var b := pts[i + 1]
		var l := Vector2(a.x, a.z).distance_to(Vector2(b.x, b.z))
		var s0 := acc
		var s1 := acc + l
		if s1 >= from_d and s0 <= to_d and l > 1e-6:
			var ta := clampf((from_d - s0) / l, 0.0, 1.0)
			var tb := clampf((to_d - s0) / l, 0.0, 1.0)
			var pa := a.lerp(b, ta)
			if out.is_empty() or out[out.size() - 1].distance_to(pa) > 0.01:
				out.append(pa)
			out.append(a.lerp(b, tb))
		acc = s1
	return out


static func _left(pts: PackedVector3Array, i: int) -> Vector3:
	var a := pts[maxi(i - 1, 0)]
	var b := pts[mini(i + 1, pts.size() - 1)]
	var d := Vector2(b.x - a.x, b.z - a.z).normalized()
	return Vector3(-d.y, 0.0, d.x)


func _ribbon(e: Dictionary, pts: PackedVector3Array) -> void:
	var hw: float = e.hw
	var sw: float = e.sw
	var cls: String = e.cls
	var pedestrian: bool = e.flags & RoadNetwork.FLAG_PEDESTRIAN
	var aeroway := AEROWAY_CLASSES.has(cls)
	var elevated: bool = e.flags & RoadNetwork.FLAG_BRIDGE
	var surface := "sidewalk" if pedestrian else ("asphalt_highway" if cls in ["motorway", "trunk", "motorway_link", "trunk_link"] or aeroway else "asphalt")
	var kerb := "kerb_yellow" if cls in ["primary", "trunk", "secondary"] else "kerb_stripes"
	var lefts: Array[Vector3] = []
	for i in pts.size():
		lefts.append(_left(pts, i))
	var acc := 0.0
	for i in pts.size() - 1:
		var p0 := pts[i]
		var p1 := pts[i + 1]
		var l0 := lefts[i]
		var l1 := lefts[i + 1]
		var y0 := Vector3(0, 0.03, 0)
		# Carriageway.
		_gquad(surface, p0 - l0 * hw + y0, p1 - l1 * hw + y0, p1 + l1 * hw + y0, p0 + l0 * hw + y0, Vector3.UP)
		if elevated:
			# Deck underside and parapets.
			_gquad("concrete_raw", p0 - l0 * hw - Vector3(0, 1.2, 0), p0 + l0 * hw - Vector3(0, 1.2, 0),
				p1 + l1 * hw - Vector3(0, 1.2, 0), p1 - l1 * hw - Vector3(0, 1.2, 0), Vector3.DOWN)
			for s: float in [-1.0, 1.0]:
				var e0 := p0 + l0 * hw * s
				var e1 := p1 + l1 * hw * s
				_gquad("concrete_raw", e0 - Vector3(0, 1.2, 0), e1 - Vector3(0, 1.2, 0), e1 + Vector3(0, 1.1, 0), e0 + Vector3(0, 1.1, 0), l0 * s)
				_gquad("concrete_raw", e0 + Vector3(0, 1.1, 0), e1 + Vector3(0, 1.1, 0), e1 + Vector3(0, 1.1, 0) - l1 * s * 0.3, e0 + Vector3(0, 1.1, 0) - l0 * s * 0.3, Vector3.UP)
		elif sw > 0.0:
			for s: float in [-1.0, 1.0]:
				var k0 := p0 + l0 * hw * s
				var k1 := p1 + l1 * hw * s
				var o0 := p0 + l0 * (hw + 0.2) * s
				var o1 := p1 + l1 * (hw + 0.2) * s
				var w0 := p0 + l0 * (hw + 0.2 + sw) * s
				var w1 := p1 + l1 * (hw + 0.2 + sw) * s
				var up := Vector3(0, KERB_H, 0)
				_gquad(kerb, k0, k1, k1 + up, k0 + up, -l0 * s)
				_gquad(kerb, k0 + up, k1 + up, o1 + up, o0 + up, Vector3.UP)
				_gquad("sidewalk", o0 + up, o1 + up, w1 + up, w0 + up, Vector3.UP)
				# Retaining skirt down to the terrain (cut-and-fill on the jebel).
				_gquad("plinth_stone", w0 + up, w1 + up, w1 - Vector3(0, 2.5, 0), w0 - Vector3(0, 2.5, 0), l0 * s)
		else:
			for s: float in [-1.0, 1.0]:
				var k0 := p0 + l0 * hw * s + y0
				var k1 := p1 + l1 * hw * s + y0
				_gquad("concrete_raw", k0, k1, k1 - Vector3(0, 2.0, 0), k0 - Vector3(0, 2.0, 0), l0 * s)
		# Markings.
		if not pedestrian:
			var seg_len := Vector2(p0.x, p0.z).distance_to(Vector2(p1.x, p1.z))
			var ym := Vector3(0, 0.045, 0)
			var w := 0.07
			if aeroway:
				_gquad("road_marking", p0 - l0 * w * 3 + ym, p1 - l1 * w * 3 + ym, p1 + l1 * w * 3 + ym, p0 + l0 * w * 3 + ym, Vector3.UP)
			elif not e.oneway and e.lanes >= 2 and fmod(acc, 9.0) < 4.5:
				_gquad("road_marking", p0 - l0 * w + ym, p1 - l1 * w + ym, p1 + l1 * w + ym, p0 + l0 * w + ym, Vector3.UP)
			if cls in ["motorway", "trunk"]:
				for s: float in [-1.0, 1.0]:
					var m0 := p0 + l0 * (hw - 0.4) * s
					var m1 := p1 + l1 * (hw - 0.4) * s
					_gquad("road_marking", m0 - l0 * w + ym, m1 - l1 * w + ym, m1 + l1 * w + ym, m0 + l0 * w + ym, Vector3.UP)
			acc += seg_len


## Fills the gap at junctions with an asphalt plate and kerbed sidewalk corners.
func _build_junctions() -> void:
	var arms: Dictionary = {}
	for e in edges:
		var pts: PackedVector3Array = e.get("trimmed", PackedVector3Array())
		if pts.size() < 2 or e.flags & (RoadNetwork.FLAG_TUNNEL | RoadNetwork.FLAG_BRIDGE):
			continue
		var a: int = e.ids[0]
		var b: int = e.ids[e.ids.size() - 1]
		if int(node_degree.get(a, 0)) >= 2:
			if not arms.has(a):
				arms[a] = []
			arms[a].append({"end": pts[0], "dir": pts[0] - pts[1], "hw": e.hw, "sw": e.sw, "ped": e.flags & RoadNetwork.FLAG_PEDESTRIAN, "name": e.name, "name_ar": e.name_ar, "cls": e.cls})
		if int(node_degree.get(b, 0)) >= 2:
			if not arms.has(b):
				arms[b] = []
			arms[b].append({"end": pts[pts.size() - 1], "dir": pts[pts.size() - 1] - pts[pts.size() - 2], "hw": e.hw, "sw": e.sw, "ped": e.flags & RoadNetwork.FLAG_PEDESTRIAN, "name": e.name, "name_ar": e.name_ar, "cls": e.cls})
	var plates := 0
	for id in arms:
		var list: Array = arms[id].filter(func(a): return not a.ped)
		if list.size() < 2:
			continue
		var center := Vector3(_xz(id).x, node_h[id], _xz(id).y)
		# Arm direction pointing AWAY from the node.
		for a in list:
			var d: Vector3 = a.end - center
			d.y = 0.0
			if d.length() < 0.01:
				d = -a.dir
				d.y = 0.0
			a["out"] = d.normalized()
			a["angle"] = atan2(a.out.z, a.out.x)
		list.sort_custom(func(x, y): return x.angle < y.angle)
		var poly := PackedVector2Array()
		var heights: Array[float] = []
		for a in list:
			var left := Vector3(-a.out.z, 0, a.out.x)
			var r: Vector3 = a.end - left * a.hw
			var l: Vector3 = a.end + left * a.hw
			a["right_pt"] = r
			a["left_pt"] = l
			a["left_dir"] = left
			poly.append(Vector2(r.x, r.z))
			heights.append(r.y)
			poly.append(Vector2(l.x, l.z))
			heights.append(l.y)
		var idx := Geometry2D.triangulate_polygon(poly)
		if idx.is_empty():
			var hull := Geometry2D.convex_hull(poly)
			idx = Geometry2D.triangulate_polygon(hull)
			poly = hull
			heights = []
			for p in poly:
				heights.append(center.y)
		for i in range(0, idx.size(), 3):
			var va := Vector3(poly[idx[i]].x, heights[idx[i]] + 0.03, poly[idx[i]].y)
			var vb := Vector3(poly[idx[i + 1]].x, heights[idx[i + 1]] + 0.03, poly[idx[i + 1]].y)
			var vc := Vector3(poly[idx[i + 2]].x, heights[idx[i + 2]] + 0.03, poly[idx[i + 2]].y)
			_gtri("asphalt", va, vb, vc, Vector3.UP)
		# Sidewalk corners between consecutive arms.
		for i in list.size():
			var a: Dictionary = list[i]
			var b: Dictionary = list[(i + 1) % list.size()]
			if float(a.sw) <= 0.0 or float(b.sw) <= 0.0:
				continue
			var up := Vector3(0, KERB_H, 0)
			var k0: Vector3 = a.left_pt
			var k1: Vector3 = b.right_pt
			var o0: Vector3 = a.end + a.left_dir * (a.hw + 0.2 + a.sw)
			var o1: Vector3 = b.end - b.left_dir * (b.hw + 0.2 + b.sw)
			var face_n := (center - (k0 + k1) * 0.5)
			face_n.y = 0
			_gquad("kerb_stripes", k0, k1, k1 + up, k0 + up, face_n.normalized())
			_gquad("sidewalk", k0 + up, k1 + up, o1 + up, o0 + up, Vector3.UP)
			_gquad("plinth_stone", o0 + up, o1 + up, o1 - Vector3(0, 2.5, 0), o0 - Vector3(0, 2.5, 0), -face_n.normalized())
		_junction_furniture(id, center, list)
		plates += 1
	stats["junctions"] = plates


## Street-name signs, traffic lights (tagged signals or big crossroads) and
## zebra crossings at a junction.
func _junction_furniture(id: int, center: Vector3, list: Array) -> void:
	var signalled: bool = osm.node_tags.get(id, {}).get("highway", "") == "traffic_signals" \
		or (list.size() >= 4 and list.any(func(a): return a.cls in ["primary", "secondary"]))
	var signed := false
	for a in list:
		var left: Vector3 = a.left_dir
		var out_dir: Vector3 = a.out
		var corner: Vector3 = a.end + left * (float(a.hw) + 0.2 + maxf(float(a.sw) * 0.5, 0.6)) + Vector3(0, KERB_H if float(a.sw) > 0.0 else 0.0, 0)
		if not signed and str(a.name) != "" and float(a.sw) > 0.0:
			signed = true
			var yaw := atan2(out_dir.x, out_dir.z) + PI * 0.5
			var xf := Transform3D(Basis(Vector3.UP, yaw), corner)
			_prop("street_sign", xf)
			var text := "%s\n%s" % [a.name_ar, a.name] if str(a.name_ar) != "" and a.name_ar != a.name else str(a.name)
			_label(text, xf.translated_local(Vector3(0, 2.45, -0.02)).rotated_local(Vector3.UP, PI), 22, Color(0.97, 0.97, 0.95))
			_label(text, xf.translated_local(Vector3(0, 2.45, 0.02)), 22, Color(0.97, 0.97, 0.95))
		if signalled and not a.ped:
			# Light on the right-hand corner, facing traffic arriving along this arm.
			var right_corner: Vector3 = a.end - left * (float(a.hw) + 0.6) + Vector3(0, KERB_H, 0) + out_dir * 1.0
			_prop("traffic_light", Transform3D(Basis(Vector3.UP, atan2(out_dir.x, out_dir.z)), right_corner))
		if CROSSING_CLASSES.has(str(a.cls)) and float(a.sw) > 0.0:
			var c0: Vector3 = a.end + out_dir * 2.2
			var hw: float = a.hw
			var x := -hw + 0.4
			while x < hw - 0.3:
				var p0: Vector3 = c0 + left * x + Vector3(0, 0.05, 0)
				var p1: Vector3 = p0 + left * 0.5
				_gquad("road_marking", p0, p1, p1 + out_dir * 2.6, p0 + out_dir * 2.6, Vector3.UP)
				x += 1.0


# =====================================================================================
# Buildings
# =====================================================================================

func _build_buildings() -> void:
	var shops: Array = []
	for id in osm.node_tags:
		var t: Dictionary = osm.node_tags[id]
		if t.has("shop") or t.has("amenity"):
			shops.append([_xz(id), str(t.get("shop", t.get("amenity", "generic")))])
	var count := 0
	var skipped := 0
	# Footprints the game builds itself; anything overlapping them is dropped
	# too, so nothing pokes into the hand-built interior.
	var hand_built: Array[PackedVector2Array] = []
	for w in osm.ways:
		if w.tags.has("building") and w.tags.has("yalla:hand_built") and OsmData.is_closed(w) and osm.has_all_nodes(w):
			var hp := PackedVector2Array()
			for i in w.nodes.size() - 1:
				hp.append(_xz(w.nodes[i]))
			hand_built.append(hp)
	for w in osm.ways:
		if not w.tags.has("building") or not OsmData.is_closed(w) or not osm.has_all_nodes(w):
			continue
		var kind: String = w.tags.building
		if kind in ["roof", "carport", "no"]:
			continue
		if w.tags.has("yalla:hand_built"):
			# Built by the game itself (e.g. the home building with the flat
			# inside); leave the plot empty.
			skipped += 1
			continue
		var pts := PackedVector2Array()
		for i in w.nodes.size() - 1:
			pts.append(_xz(w.nodes[i]))
		pts = BuildingAssembler.clean_polygon(pts)
		if pts.size() < 3:
			skipped += 1
			continue
		var clashes := false
		for hp in hand_built:
			for part in Geometry2D.intersect_polygons(pts, hp):
				if absf(BuildingAssembler.signed_area(part)) > 0.5:
					clashes = true
		if clashes:
			skipped += 1
			continue
		var centroid := Vector2.ZERO
		for p in pts:
			centroid += p
		centroid /= pts.size()
		var tile := tile_of(centroid.x, centroid.y)
		if not tile_set.has(tile):
			continue
		var gmin := INF
		var gmax := -INF
		for p in pts:
			var h := terrain_height(p.x, p.y)
			gmin = minf(gmin, h)
			gmax = maxf(gmax, h)
		var levels := 0
		if w.tags.has("building:levels") and str(w.tags["building:levels"]).is_valid_int():
			levels = int(w.tags["building:levels"])
		elif w.tags.has("height") and str(w.tags.height).replace(" m", "").is_valid_float():
			levels = maxi(1, roundi(float(str(w.tags.height).replace(" m", "")) / style.floor_height))
		if kind == "construction":
			levels = maxi(levels, 2)
		var area := absf(BuildingAssembler.signed_area(pts))
		var cap := 3 if area > 3000.0 else 30
		var frontage := _frontage(pts)
		var shop_kind := ""
		for s in shops:
			if s[0].distance_to(centroid) < 18.0 or Geometry2D.is_point_in_polygon(s[0], pts):
				shop_kind = s[1]
				break
		var shop_edges: Array = []
		for f in frontage:
			if style.shop_road_classes.has(f[1]) or shop_kind != "":
				shop_edges.append(f[0])
		var origin2 := Vector2(tile.x * TILE, tile.y * TILE)
		var local := PackedVector2Array()
		for p in pts:
			local.append(p - origin2)
		var res := BuildingAssembler.assemble(tile_kit[tile], local, gmin, gmax, style, int(w.id), {
			"levels": levels, "frontage_edges": frontage.map(func(f): return f[0]),
			"shop_edges": shop_edges, "shop_kind": shop_kind if shop_kind != "" else "generic", "max_levels_cap": cap})
		if res.is_empty():
			skipped += 1
		else:
			count += 1
			if config.get("plot_walls", true) and area < 2500.0:
				_plot_wall(tile, pts, frontage, gmin, int(w.id))
	stats["buildings"] = count
	stats["buildings_skipped"] = skipped


## Low limestone boundary wall around the plot with a gate on the street side
## and a couple of trees in the yard — only where it stays clear of the street.
func _plot_wall(tile: Vector2i, pts: PackedVector2Array, frontage: Array, ground: float, seed_id: int) -> void:
	var ccw := BuildingAssembler.signed_area(pts) > 0.0
	var rings := Geometry2D.offset_polygon(pts, 2.4 if ccw else -2.4, Geometry2D.JOIN_MITER)
	if rings.is_empty():
		return
	var ring: PackedVector2Array = rings[0]
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_id
	var gate_edge := -1
	if not frontage.is_empty():
		# The plot edge nearest the building's front gets the gate.
		var fi: int = frontage[0][0]
		var fm := (pts[fi] + pts[(fi + 1) % pts.size()]) * 0.5
		var best := INF
		for i in ring.size():
			var m := (ring[i] + ring[(i + 1) % ring.size()]) * 0.5
			if m.distance_to(fm) < best:
				best = m.distance_to(fm)
				gate_edge = i
	var origin2 := Vector2(tile.x * TILE, tile.y * TILE)
	var mb: MeshBuilder = tile_roads[tile]
	var wall_col := Color(0.96, 0.93, 0.86).lerp(Color(0.9, 0.86, 0.78), rng.randf())
	for i in ring.size():
		var a := ring[i]
		var b := ring[(i + 1) % ring.size()]
		var segs: Array = [[a, b]]
		if i == gate_edge and a.distance_to(b) > 5.0:
			var mid := (a + b) * 0.5
			var dirv := (b - a).normalized()
			segs = [[a, mid - dirv * 1.6], [mid + dirv * 1.6, b]]
		for sg in segs:
			var p0: Vector2 = sg[0]
			var p1: Vector2 = sg[1]
			var ok := true
			for t in [0.0, 0.5, 1.0]:
				var q := p0.lerp(p1, t)
				var r := nearest_road(q.x, q.y, 3.0, true, false)
				if not r.is_empty() and float(r.dist) < 0.6:
					ok = false
					break
			if not ok or p0.distance_to(p1) < 0.8:
				continue
			var h0 := terrain_height(p0.x, p0.y)
			var h1 := terrain_height(p1.x, p1.y)
			var l0 := Vector3(p0.x - origin2.x, h0 - 0.3, p0.y - origin2.y)
			var l1 := Vector3(p1.x - origin2.x, h1 - 0.3, p1.y - origin2.y)
			var dir := (l1 - l0)
			dir.y = 0
			var side := Vector3(-dir.z, 0, dir.x).normalized() * 0.13
			var up := Vector3(0, 1.55, 0)
			mb.color = wall_col
			mb.quad("limestone_old", l0 + side, l1 + side, l1 + side + up, l0 + side + up, side)
			mb.quad("limestone_old", l1 - side, l0 - side, l0 - side + up, l1 - side + up, -side)
			mb.quad("limestone", l0 + side + up, l1 + side + up, l1 - side + up, l0 - side + up, Vector3.UP)
			mb.color = Color.WHITE
	# Yard trees: cypress-like palms and olives inside the wall.
	for k in rng.randi_range(1, 3):
		var e := rng.randi() % ring.size()
		var a2 := ring[e]
		var b2 := ring[(e + 1) % ring.size()]
		var p := a2.lerp(b2, rng.randf_range(0.2, 0.8))
		var inward := (pts[0] + pts[2 % pts.size()]) * 0.5 - p
		p += inward.normalized() * 1.2
		if Geometry2D.is_point_in_polygon(p, pts):
			continue
		var h := terrain_height(p.x, p.y)
		_prop("tree_olive" if rng.randf() < 0.65 else "tree_palm", Transform3D(Basis(Vector3.UP, rng.randf() * TAU), Vector3(p.x, h, p.y)))


## Footprint edges that face a road: [[edge_index, road_class], ...], nearest first.
func _frontage(pts: PackedVector2Array) -> Array:
	var out: Array = []
	var ccw := BuildingAssembler.signed_area(pts) > 0.0
	for i in pts.size():
		var a := pts[i]
		var b := pts[(i + 1) % pts.size()]
		var d := b - a
		if d.length() < 3.0:
			continue
		var dir := d.normalized()
		var n := Vector2(dir.y, -dir.x) if ccw else Vector2(-dir.y, dir.x)
		var mid := (a + b) * 0.5
		var r := nearest_road(mid.x + n.x * 6.0, mid.y + n.y * 6.0, 22.0, false)
		if r.is_empty():
			continue
		var to_road: Vector2 = r.point - mid
		if to_road.dot(n) <= 0.0 or absf(dir.dot(r.dir)) < 0.75:
			continue
		out.append([i, edges[r.edge].cls, to_road.length()])
	out.sort_custom(func(x, y): return x[2] < y[2])
	return out


# =====================================================================================
# Street props
# =====================================================================================

func _build_props() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(district_id)
	var lamps := 0
	var cars := 0
	var trees := 0
	var car_colors := [Color(0.95, 0.95, 0.93), Color(0.95, 0.95, 0.93), Color(0.94, 0.94, 0.92), Color(0.15, 0.15, 0.16),
		Color(0.6, 0.62, 0.64), Color(0.5, 0.08, 0.08), Color(0.12, 0.2, 0.4), Color(0.8, 0.78, 0.72), Color(0.95, 0.85, 0.2)]
	for e in edges:
		var pts: PackedVector3Array = e.get("trimmed", PackedVector3Array())
		if pts.size() < 2 or e.flags & (RoadNetwork.FLAG_TUNNEL | RoadNetwork.FLAG_PEDESTRIAN):
			continue
		var cls: String = e.cls
		var spec: Array = ROAD_CLASSES[cls]
		var length := polyline_length(pts)
		var hw: float = e.hw
		var sw: float = e.sw
		var lamp_spacing: float = spec[3]
		if lamp_spacing > 0.0:
			var d := lamp_spacing * 0.5
			var side := 1.0
			while d < length:
				var s := _sample(pts, d)
				var off := hw + 0.5 if sw <= 0.0 else hw + 0.2 + minf(sw * 0.3, 0.6)
				var p: Vector3 = s.pos + s.left * off * side
				p.y += KERB_H if sw > 0.0 else 0.0
				var yaw := atan2(-s.left.x * side, -s.left.z * side)
				_prop("street_lamp", Transform3D(Basis(Vector3.UP, yaw + PI), p))
				lamps += 1
				if cls in ["primary", "secondary", "trunk"]:
					side = -side
				d += lamp_spacing
		if TREE_CLASSES.has(cls) and sw >= 1.5:
			var d := 7.0
			while d < length:
				if rng.randf() < 0.35:
					var s := _sample(pts, d)
					var side := 1.0 if rng.randf() < 0.5 else -1.0
					var p: Vector3 = s.pos + s.left * (hw + 0.2 + sw - 0.6) * side + Vector3(0, KERB_H, 0)
					_prop("tree_olive" if rng.randf() < 0.75 else "tree_palm", Transform3D(Basis(Vector3.UP, rng.randf() * TAU), p))
					trees += 1
				d += 13.0
		if PARKING_CLASSES.has(cls) and hw >= 3.0:
			var d := 4.0
			while d < length - 4.0:
				for side: float in [-1.0, 1.0]:
					var roll := rng.randf()
					if roll < 0.45:
						var s := _sample(pts, d)
						var p: Vector3 = s.pos + s.left * (hw - 1.05) * side + Vector3(0, 0.03, 0)
						var fwd: Vector3 = s.dir * side
						var yaw := atan2(-fwd.x, -fwd.z) + rng.randf_range(-0.04, 0.04)
						var xf := Transform3D(Basis(Vector3.UP, yaw), p)
						var kind := rng.randf()
						if kind < 0.22:
							# Classic saloons: still everywhere in Amman.
							_prop("car_classic", xf, CLASSIC_COLORS[rng.randi() % CLASSIC_COLORS.size()])
						elif kind < 0.33:
							_prop("car_parked", xf, TAXI_YELLOW)
							_prop("taxi_sign", xf)
						elif kind < 0.41:
							# Pickups; now and then one with sheep in the back.
							# (A parked prop's tint colours the whole mesh, sheep included,
							# so pickups with sheep are always the classic white one.)
							if rng.randf() < 0.35:
								_prop("pickup_sheep", Transform3D(xf.basis, xf.origin + s.dir * side * 0.4), Color(0.96, 0.96, 0.94))
							else:
								_prop("pickup", Transform3D(xf.basis, xf.origin + s.dir * side * 0.4), car_colors[rng.randi() % car_colors.size()])
						elif kind < 0.44:
							_prop("minibus", Transform3D(xf.basis, xf.origin + s.dir * side * 1.1), Color(0.95, 0.95, 0.93))
						else:
							_prop("car_parked", xf, car_colors[rng.randi() % car_colors.size()])
						cars += 1
					elif roll < 0.5 and cls != "secondary":
						var s2 := _sample(pts, d)
						var p2: Vector3 = s2.pos + s2.left * (hw - 0.9) * side
						var yaw2 := atan2(-s2.left.x * side, -s2.left.z * side)
						_prop("dumpster", Transform3D(Basis(Vector3.UP, yaw2), p2))
				d += 6.2
		if cls in ["trunk", "motorway"]:
			var d := 120.0
			while d < length:
				var s := _sample(pts, d)
				var side := 1.0 if int(d / 300.0) % 2 == 0 else -1.0
				var p: Vector3 = s.pos + s.left * (hw + 14.0) * side
				p.y = terrain_height(p.x, p.z)
				var face: Vector3 = -s.left * side
				var xf := Transform3D(Basis(Vector3.UP, atan2(face.x, face.z)), p)
				_prop("billboard", xf, Color(0.75, 0.2, 0.1).lerp(Color(0.1, 0.3, 0.6), rng.randf()))
				var text: String = BILLBOARD_TEXTS[rng.randi() % BILLBOARD_TEXTS.size()]
				_label(text, xf.translated_local(Vector3(0, 8.6, 0.21)), 150)
				d += 420.0
	stats["lamps"] = lamps
	stats["parked_cars"] = cars
	stats["street_trees"] = trees


## Position, direction and left vector at distance d along a polyline.
static func _sample(pts: PackedVector3Array, d: float) -> Dictionary:
	var acc := 0.0
	for i in pts.size() - 1:
		var a := pts[i]
		var b := pts[i + 1]
		var l := Vector2(a.x, a.z).distance_to(Vector2(b.x, b.z))
		if acc + l >= d or i == pts.size() - 2:
			var t := clampf((d - acc) / maxf(l, 1e-5), 0.0, 1.0)
			var dir := Vector3(b.x - a.x, 0, b.z - a.z).normalized()
			return {"pos": a.lerp(b, t), "dir": dir, "left": Vector3(-dir.z, 0, dir.x)}
		acc += l
	return {"pos": pts[0], "dir": Vector3.FORWARD, "left": Vector3.LEFT}


func _prop(piece: String, global_xf: Transform3D, color := Color.WHITE) -> void:
	var t := tile_of(global_xf.origin.x, global_xf.origin.z)
	if not tile_props.has(t):
		return
	var xf := global_xf
	xf.origin -= _origin(t)
	tile_props[t].add_instance(piece, xf, color)


func _label(text: String, global_xf: Transform3D, size: int, color := Color(1, 0.98, 0.92)) -> void:
	var t := tile_of(global_xf.origin.x, global_xf.origin.z)
	if not tile_props.has(t):
		return
	var xf := global_xf
	xf.origin -= _origin(t)
	tile_props[t].add_label(text, xf, color, size)


# =====================================================================================
# Terrain + saving
# =====================================================================================

func _terrain_mesh(c: Vector2i) -> MeshBuilder:
	var mb := MeshBuilder.new()
	mb.collide = true
	var o := _origin(c)
	var n := int(TILE / terrain_step)
	var h: Array = []
	for j in n + 1:
		var row: Array[float] = []
		for i in n + 1:
			row.append(terrain_height(o.x + i * terrain_step, o.z + j * terrain_step))
		h.append(row)
	for j in n:
		for i in n:
			var x0 := i * terrain_step
			var z0 := j * terrain_step
			var p0 := Vector3(x0, h[j][i], z0)
			var p1 := Vector3(x0 + terrain_step, h[j][i + 1], z0)
			var p2 := Vector3(x0 + terrain_step, h[j + 1][i + 1], z0 + terrain_step)
			var p3 := Vector3(x0, h[j + 1][i], z0 + terrain_step)
			mb.quad("terrain", p0, p1, p2, p3, Vector3.UP)
	return mb


func _save_tiles() -> Array[Vector2i]:
	var dir: String = config.get("tile_dir", "res://world/tiles/" + district_id)
	DirAccess.make_dir_recursive_absolute(dir)
	# Remove stale tiles from a previous import.
	var d := DirAccess.open(dir)
	if d:
		for f in d.get_files():
			if f.begins_with("tile_") and (f.ends_with(".scn") or f.ends_with(".tscn")):
				d.remove(f)
	var saved: Array[Vector2i] = []
	var keys := tile_set.keys()
	keys.sort()
	var i := 0
	for c in keys:
		i += 1
		var root := Node3D.new()
		root.name = "Tile_%d_%d" % [c.x, c.y]
		root.set_meta("tile", c)
		root.set_meta("district", district_id)
		if config.get("terrain", true):
			var terr := _terrain_mesh(c)
			_add_mesh(root, terr, "Terrain")
		var roads: MeshBuilder = tile_roads[c]
		if not roads.is_empty():
			_add_mesh(root, roads, "Roads")
		var kit: KitOutput = tile_kit[c]
		var props: KitOutput = tile_props[c]
		kit.build(root, root, "")
		props.build(root, root, "Props_")
		if root.get_child_count() == 0:
			root.free()
			continue
		var ps := PackedScene.new()
		var err := ps.pack(root)
		if err == OK:
			err = ResourceSaver.save(ps, dir.path_join("tile_%d_%d.scn" % [c.x, c.y]), ResourceSaver.FLAG_COMPRESS)
		if err != OK:
			_log("failed to save tile %s (%d)" % [c, err])
		else:
			saved.append(c)
		root.free()
		if i % 20 == 0:
			_log("saved %d / %d tiles" % [i, keys.size()])
	return saved


func _add_mesh(root: Node3D, mb: MeshBuilder, node_name: String) -> void:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = mb.commit()
	root.add_child(mi)
	mi.owner = root
	var shape := mb.collision_shape()
	if shape:
		var body := StaticBody3D.new()
		body.name = node_name + "Collision"
		root.add_child(body)
		body.owner = root
		var cs := CollisionShape3D.new()
		cs.shape = shape
		body.add_child(cs)
		cs.owner = root


func _save_network_and_district(saved: Array[Vector2i]) -> void:
	var net := RoadNetwork.new()
	for e in edges:
		if AEROWAY_CLASSES.has(e.cls):
			continue
		var pts: PackedVector3Array = e.pts
		var a := net.add_node(e.ids[0], pts[0])
		var b := net.add_node(e.ids[e.ids.size() - 1], pts[pts.size() - 1])
		net.add_edge(a, b, pts, e.cls, e.name, e.lanes, e.hw * 2.0, e.oneway, e.flags)
	var net_path := "res://world/districts/%s_roads.res" % district_id
	ResourceSaver.save(net, net_path, ResourceSaver.FLAG_COMPRESS)

	var def := DistrictDef.new()
	var def_path := "res://world/districts/%s.tres" % district_id
	if ResourceLoader.exists(def_path):
		var old: DistrictDef = load(def_path)
		if old:
			def = old
	def.id = district_id
	def.name_en = config.get("name_en", district_id)
	def.name_ar = config.get("name_ar", "")
	def.status = DistrictDef.Status.BUILT
	def.tile_dir = config.get("tile_dir", "res://world/tiles/" + district_id)
	def.tiles = saved
	def.road_network_path = net_path
	def.ambience = config.get("ambience", "city")
	def.notes = str(config.get("notes", "")) + "\nImported %s from %s" % [Time.get_date_string_from_system(), ", ".join(osm.sources)]
	var bb: Array = config.get("bbox", [])
	if bb.size() == 4:
		def.center_lat = (float(bb[0]) + float(bb[2])) * 0.5
		def.center_lon = (float(bb[1]) + float(bb[3])) * 0.5
	ResourceSaver.save(def, def_path)
	_log("wrote %s (%d tiles) and %s (%d nodes, %d edges)" % [def_path, saved.size(), net_path, net.node_count(), net.edge_count()])
