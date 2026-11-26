class_name BuildingStyle
extends Resource
## Rules for assembling one district's buildings from the kit
## (world/kit/styles/*.tres). The assembler rolls against these per building,
## per facade column and per storey, seeded by the OSM way id so a block
## always regenerates identically.

@export var id := "generic"
@export var floor_height := 3.2
@export var ground_floor_height := 3.6
@export var min_levels := 3
@export var max_levels := 5
@export var bay_width := 3.2
@export var parapet_height := 0.9

@export_group("Stone")
## Tints multiplied into the limestone wall material (per building).
@export var stone_tints: Array[Color] = [Color(1, 1, 1), Color(0.98, 0.95, 0.88), Color(0.96, 0.92, 0.82), Color(1.0, 0.98, 0.94)]
@export var wall_material := "limestone"

@export_group("Facade odds")
@export_range(0.0, 1.0) var arch_window_chance := 0.15
@export_range(0.0, 1.0) var balcony_chance := 0.3
@export_range(0.0, 1.0) var stone_balcony_chance := 0.4
@export_range(0.0, 1.0) var pair_window_chance := 0.2
@export_range(0.0, 1.0) var ground_grille_chance := 0.7
@export_range(0.0, 1.0) var ac_unit_chance := 0.35
@export_range(0.0, 1.0) var blank_bay_chance := 0.08
@export_range(0.0, 1.0) var lit_window_chance := 0.4

@export_group("Roof")
@export_range(0.0, 1.0) var unfinished_top_chance := 0.2
## Water tanks per 100 m² of roof (each flat has its own tank).
@export var tanks_per_100m2 := 1.6
@export_range(0.0, 1.0) var dish_chance := 0.8
@export_range(0.0, 1.0) var solar_chance := 0.45

@export_group("Shops")
## Ground floors facing roads of these classes become shopfronts.
@export var shop_road_classes: PackedStringArray = ["primary", "secondary", "tertiary"]
@export_range(0.0, 1.0) var shopfront_chance := 0.75
