class_name DemGrid
extends Resource
## Elevation grid in game-world metres (already projected), built once from
## SRTM by DemGrid.build_from_hgt() and saved as data/geo/amman_dem.res.
##
## Heights are stored as little-endian int16 decimetres; row 0 is the
## northern edge (min z).

@export var origin_x := 0.0      ## world x of column 0
@export var origin_z := 0.0      ## world z of row 0
@export var spacing := 25.0      ## metres between samples
@export var width := 0
@export var height := 0
@export var data := PackedByteArray()
@export var source := ""


func is_valid() -> bool:
	return width > 1 and height > 1 and data.size() == width * height * 2


func _raw(col: int, row: int) -> float:
	col = clampi(col, 0, width - 1)
	row = clampi(row, 0, height - 1)
	return data.decode_s16((row * width + col) * 2) * 0.1


## Bilinear height at a world (x, z) position in the global frame.
func sample(x: float, z: float) -> float:
	var fx := (x - origin_x) / spacing
	var fz := (z - origin_z) / spacing
	var c := floori(fx)
	var r := floori(fz)
	var tx := fx - c
	var tz := fz - r
	var h00 := _raw(c, r)
	var h10 := _raw(c + 1, r)
	var h01 := _raw(c, r + 1)
	var h11 := _raw(c + 1, r + 1)
	return lerpf(lerpf(h00, h10, tx), lerpf(h01, h11, tx), tz)


func contains(x: float, z: float) -> bool:
	return x >= origin_x and z >= origin_z and x <= origin_x + (width - 1) * spacing \
		and z <= origin_z + (height - 1) * spacing


## Reads an SRTM .hgt or .hgt.gz tile and resamples the lat/lon bounding box
## onto a metric grid. tile_lat/tile_lon = SW corner of the tile (e.g. 31, 35).
static func build_from_hgt(path: String, tile_lat: int, tile_lon: int,
		lat_min: float, lat_max: float, lon_min: float, lon_max: float, grid_spacing := 25.0) -> DemGrid:
	var bytes := FileAccess.get_file_as_bytes(path)
	if bytes.is_empty():
		push_error("DemGrid: cannot read %s" % path)
		return null
	if path.ends_with(".gz"):
		bytes = bytes.decompress_dynamic(-1, FileAccess.COMPRESSION_GZIP)
	var n := int(round(sqrt(bytes.size() / 2.0)))
	if n * n * 2 != bytes.size():
		push_error("DemGrid: %s is not a square .hgt tile" % path)
		return null

	var hgt := func(lat: float, lon: float) -> float:
		var fr := (tile_lat + 1 - lat) * (n - 1)
		var fc := (lon - tile_lon) * (n - 1)
		var r0 := clampi(floori(fr), 0, n - 2)
		var c0 := clampi(floori(fc), 0, n - 2)
		var tr := fr - r0
		var tc := fc - c0
		var v := [0.0, 0.0, 0.0, 0.0]
		var k := 0
		for dr in 2:
			for dc in 2:
				var off := ((r0 + dr) * n + (c0 + dc)) * 2
				var s := (bytes[off] << 8) | bytes[off + 1]
				if s >= 32768:
					s -= 65536
				if s == -32768:
					s = 0
				v[k] = float(s)
				k += 1
		return lerpf(lerpf(v[0], v[1], tc), lerpf(v[2], v[3], tc), tr)

	var corners := [
		GeoProjection.to_world(lat_max, lon_min), GeoProjection.to_world(lat_max, lon_max),
		GeoProjection.to_world(lat_min, lon_min), GeoProjection.to_world(lat_min, lon_max)]
	var min_x := INF
	var max_x := -INF
	var min_z := INF
	var max_z := -INF
	for c in corners:
		min_x = minf(min_x, c.x)
		max_x = maxf(max_x, c.x)
		min_z = minf(min_z, c.z)
		max_z = maxf(max_z, c.z)

	var g := DemGrid.new()
	g.spacing = grid_spacing
	g.origin_x = floorf(min_x / grid_spacing) * grid_spacing
	g.origin_z = floorf(min_z / grid_spacing) * grid_spacing
	g.width = int(ceil((max_x - g.origin_x) / grid_spacing)) + 1
	g.height = int(ceil((max_z - g.origin_z) / grid_spacing)) + 1
	g.source = "SRTM 1-arc-second %s (NASA/USGS, public domain)" % path.get_file()
	var out := PackedByteArray()
	out.resize(g.width * g.height * 2)
	for row in g.height:
		var z := g.origin_z + row * grid_spacing
		for col in g.width:
			var x := g.origin_x + col * grid_spacing
			var ll := GeoProjection.unproject(x, -z)
			var h: float = hgt.call(ll.x, ll.y)
			out.encode_s16((row * g.width + col) * 2, clampi(int(round(h * 10.0)), -32768, 32767))
	g.data = out
	return g
