class_name RoadNetwork
extends Resource
## Drivable/walkable street graph produced by the OSM importer
## (world/districts/<id>_roads.res). Used by traffic, the drive sequence,
## service-taxi routes and sat-nav. Positions are in the GLOBAL frame
## (GeoProjection metres); convert with WorldStreamer.to_local().

@export var node_ids := PackedInt64Array()        ## OSM node id per graph node (for merging districts)
@export var node_pos := PackedVector3Array()
## Edges: parallel arrays. Points include both endpoints.
@export var edge_a := PackedInt32Array()
@export var edge_b := PackedInt32Array()
@export var edge_points: Array[PackedVector3Array] = []
@export var edge_class := PackedStringArray()
@export var edge_name := PackedStringArray()
@export var edge_lanes := PackedInt32Array()
@export var edge_width := PackedFloat32Array()
@export var edge_oneway := PackedByteArray()
@export var edge_flags := PackedInt32Array()     ## bit 0 bridge, bit 1 tunnel, bit 2 roundabout, bit 3 pedestrian-only

const FLAG_BRIDGE := 1
const FLAG_TUNNEL := 2
const FLAG_ROUNDABOUT := 4
const FLAG_PEDESTRIAN := 8

const SPEED_KMH := {
	"motorway": 100.0, "trunk": 90.0, "primary": 60.0, "secondary": 50.0, "tertiary": 45.0,
	"residential": 30.0, "unclassified": 35.0, "service": 15.0, "living_street": 15.0,
	"motorway_link": 50.0, "trunk_link": 45.0, "primary_link": 35.0, "secondary_link": 30.0,
}

var _adj: Dictionary = {}
var _id_to_index: Dictionary = {}


func node_count() -> int:
	return node_pos.size()


func edge_count() -> int:
	return edge_a.size()


func add_node(osm_id: int, pos: Vector3) -> int:
	if _id_to_index.is_empty() and node_ids.size() > 0:
		_rebuild_index()
	if _id_to_index.has(osm_id):
		return _id_to_index[osm_id]
	node_ids.append(osm_id)
	node_pos.append(pos)
	var i := node_pos.size() - 1
	_id_to_index[osm_id] = i
	return i


func add_edge(a: int, b: int, points: PackedVector3Array, road_class: String, road_name: String,
		lanes: int, width: float, oneway: bool, flags: int) -> int:
	edge_a.append(a)
	edge_b.append(b)
	edge_points.append(points)
	edge_class.append(road_class)
	edge_name.append(road_name)
	edge_lanes.append(lanes)
	edge_width.append(width)
	edge_oneway.append(1 if oneway else 0)
	edge_flags.append(flags)
	_adj.clear()
	return edge_a.size() - 1


func _rebuild_index() -> void:
	_id_to_index.clear()
	for i in node_ids.size():
		_id_to_index[node_ids[i]] = i


func index_of_osm(osm_id: int) -> int:
	if _id_to_index.is_empty():
		_rebuild_index()
	return _id_to_index.get(osm_id, -1)


## Adjacency: node -> Array of [edge_index, other_node, forward(bool)].
func adjacency() -> Dictionary:
	if not _adj.is_empty():
		return _adj
	for i in edge_a.size():
		var a := edge_a[i]
		var b := edge_b[i]
		if not _adj.has(a):
			_adj[a] = []
		if not _adj.has(b):
			_adj[b] = []
		_adj[a].append([i, b, true])
		if edge_oneway[i] == 0:
			_adj[b].append([i, a, false])
	return _adj


func edge_length(e: int) -> float:
	var pts: PackedVector3Array = edge_points[e]
	var l := 0.0
	for i in pts.size() - 1:
		l += pts[i].distance_to(pts[i + 1])
	return l


func nearest_node(global_pos: Vector3, drivable_only := true) -> int:
	var best := -1
	var best_d := INF
	var adj := adjacency()
	for i in node_pos.size():
		if drivable_only:
			var ok := false
			for link in adj.get(i, []):
				if edge_flags[link[0]] & FLAG_PEDESTRIAN == 0:
					ok = true
					break
			if not ok:
				continue
		var d := node_pos[i].distance_squared_to(global_pos)
		if d < best_d:
			best_d = d
			best = i
	return best


## A* over travel time. Returns a list of [edge, forward] steps, or [] if none.
func find_route(from_node: int, to_node: int) -> Array:
	if from_node < 0 or to_node < 0:
		return []
	var adj := adjacency()
	var open := {from_node: true}
	var came: Dictionary = {}
	var g := {from_node: 0.0}
	var f := {from_node: node_pos[from_node].distance_to(node_pos[to_node]) / 27.0}
	var guard := 0
	while not open.is_empty() and guard < 200000:
		guard += 1
		var current := -1
		var best := INF
		for n in open:
			if f.get(n, INF) < best:
				best = f[n]
				current = n
		if current == to_node:
			var steps: Array = []
			var n2 := current
			while came.has(n2):
				var c: Array = came[n2]
				steps.push_front([c[1], c[2]])
				n2 = c[0]
			return steps
		open.erase(current)
		for link in adj.get(current, []):
			var e: int = link[0]
			if edge_flags[e] & FLAG_PEDESTRIAN:
				continue
			var nxt: int = link[1]
			var speed: float = SPEED_KMH.get(edge_class[e], 30.0) / 3.6
			var cost: float = g[current] + edge_length(e) / speed
			if cost < g.get(nxt, INF):
				came[nxt] = [current, e, link[2]]
				g[nxt] = cost
				f[nxt] = cost + node_pos[nxt].distance_to(node_pos[to_node]) / 27.0
				open[nxt] = true
	return []


## Concatenated polyline for a route from find_route().
func route_points(steps: Array) -> PackedVector3Array:
	var out := PackedVector3Array()
	for s in steps:
		var pts: PackedVector3Array = edge_points[s[0]]
		if not s[1]:
			pts = pts.duplicate()
			pts.reverse()
		for i in pts.size():
			if out.size() > 0 and i == 0 and out[out.size() - 1].distance_to(pts[0]) < 0.01:
				continue
			out.append(pts[i])
	return out


## Merges another network (shared OSM node ids become shared graph nodes).
func merge(other: RoadNetwork) -> void:
	var remap := {}
	for i in other.node_count():
		remap[i] = add_node(other.node_ids[i], other.node_pos[i])
	for e in other.edge_count():
		add_edge(remap[other.edge_a[e]], remap[other.edge_b[e]], other.edge_points[e], other.edge_class[e],
			other.edge_name[e], other.edge_lanes[e], other.edge_width[e], other.edge_oneway[e] == 1, other.edge_flags[e])
