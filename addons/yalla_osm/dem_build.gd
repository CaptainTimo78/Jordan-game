class_name DemBuild
extends RefCounted
## Builds data/geo/amman_dem.res (projected DemGrid) from the SRTM tile.

const DEFAULT_HGT := "res://data/geo/raw/N31E035.hgt.gz"
const DEFAULT_OUT := "res://data/geo/amman_dem.res"
## Covers Queen Alia Airport up to Abdoun / Jabal Amman / Sweifieh / Downtown.
const DEFAULT_BBOX := [31.69, 35.83, 31.985, 36.04]


static func build_default(spacing := 30.0) -> DemGrid:
	return build(DEFAULT_HGT, DEFAULT_BBOX, spacing, DEFAULT_OUT)


static func build(hgt_path: String, bbox: Array, spacing: float, out_path: String) -> DemGrid:
	if not FileAccess.file_exists(hgt_path):
		push_error("DemBuild: %s missing — see docs/GET_OSM_DATA.md" % hgt_path)
		return null
	var name := hgt_path.get_file()
	var tile_lat := int(name.substr(1, 2)) * (1 if name[0] == "N" else -1)
	var tile_lon := int(name.substr(4, 3)) * (1 if name[3] == "E" else -1)
	var t0 := Time.get_ticks_msec()
	var g := DemGrid.build_from_hgt(hgt_path, tile_lat, tile_lon, float(bbox[0]), float(bbox[2]), float(bbox[1]), float(bbox[3]), spacing)
	if g == null:
		return null
	var err := ResourceSaver.save(g, out_path, ResourceSaver.FLAG_COMPRESS)
	print("DemBuild: %dx%d samples @ %.0fm in %.1fs -> %s (err %d)" % [g.width, g.height, spacing, (Time.get_ticks_msec() - t0) / 1000.0, out_path, err])
	return g
