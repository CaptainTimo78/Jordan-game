class_name OsmData
extends RefCounted
## Minimal OpenStreetMap XML (.osm) reader: nodes, ways and their tags.
## Relations are ignored for now (multipolygon buildings are rare in Amman;
## add them here when needed).

var nodes: Dictionary = {}        # id(int) -> Vector2(lat, lon)
var node_tags: Dictionary = {}    # id -> {k: v} (only tagged nodes)
var ways: Array = []              # [{id:int, nodes:PackedInt64Array, tags:{}}]
var _way_ids: Dictionary = {}
var sources: Array = []


## Parses a file and merges it into this dataset (duplicate ids are skipped,
## so overlapping extracts can be combined).
func load_file(path: String) -> Error:
	var parser := XMLParser.new()
	var err := parser.open(path)
	if err != OK:
		push_error("OsmData: cannot open %s" % path)
		return err
	sources.append(path)
	var current_way: Dictionary = {}
	var current_node_id := 0
	var in_node := false          # ids can be negative (unsaved OSM data), so track this separately
	var current_tags: Dictionary = {}
	while parser.read() == OK:
		var t := parser.get_node_type()
		if t == XMLParser.NODE_ELEMENT:
			var name := parser.get_node_name()
			match name:
				"node":
					var id := int(parser.get_named_attribute_value_safe("id"))
					var lat := float(parser.get_named_attribute_value_safe("lat"))
					var lon := float(parser.get_named_attribute_value_safe("lon"))
					if not nodes.has(id):
						nodes[id] = Vector2(lat, lon)
					current_node_id = id
					current_tags = {}
					in_node = not parser.is_empty()
				"way":
					current_way = {"id": int(parser.get_named_attribute_value_safe("id")),
						"nodes": PackedInt64Array(), "tags": {}}
					if parser.is_empty():
						_finish_way(current_way)
						current_way = {}
				"nd":
					if not current_way.is_empty():
						current_way.nodes.append(int(parser.get_named_attribute_value_safe("ref")))
				"tag":
					var k := parser.get_named_attribute_value_safe("k")
					var v := parser.get_named_attribute_value_safe("v")
					if not current_way.is_empty():
						current_way.tags[k] = v
					elif in_node:
						current_tags[k] = v
				"relation":
					current_way = {}
		elif t == XMLParser.NODE_ELEMENT_END:
			match parser.get_node_name():
				"way":
					if not current_way.is_empty():
						_finish_way(current_way)
					current_way = {}
				"node":
					if in_node and not current_tags.is_empty():
						node_tags[current_node_id] = current_tags
					in_node = false
					current_tags = {}
	return OK


func _finish_way(w: Dictionary) -> void:
	if _way_ids.has(w.id):
		return
	_way_ids[w.id] = true
	ways.append(w)


func has_all_nodes(w: Dictionary) -> bool:
	for n in w.nodes:
		if not nodes.has(n):
			return false
	return true


static func is_closed(w: Dictionary) -> bool:
	return w.nodes.size() >= 4 and w.nodes[0] == w.nodes[w.nodes.size() - 1]


## Ways with any of the given tag keys (e.g. ["highway"]).
func ways_with(key: String) -> Array:
	var out: Array = []
	for w in ways:
		if w.tags.has(key):
			out.append(w)
	return out


## Tagged nodes having a key (shops, amenities, traffic signals...).
func nodes_with(key: String) -> Array:
	var out: Array = []
	for id in node_tags:
		if node_tags[id].has(key):
			out.append(id)
	return out
