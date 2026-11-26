# OSM + SRTM importer

`addons/yalla_osm/` turns OpenStreetMap extracts and SRTM elevation into
streamable 256 m tile scenes. It's pure GDScript with no Python dependency.

## Run it
1. **Get the data.** Put the extracts in `data/geo/raw/` (see
   `GET_OSM_DATA.md`) along with `N31E035.hgt.gz`.
2. **Build the DEM** once, either from *Project → Tools → Yalla: Build DEM* or:
   ```
   godot --headless --path . --script res://tools/build_dem.gd
   ```
   This writes `data/geo/amman_dem.res`, the SRTM data re-projected onto a 30 m
   metric grid (~1 MB).
3. **Import a district,** either from *Project → Tools → Yalla: Import OSM
   district…* or:
   ```
   godot --headless --path . --script res://tools/import_osm.gd -- --config=res://data/geo/import/abdoun.json
   ```
4. **It produces:**
   - `world/tiles/<district>/tile_X_Z.scn`
   - `world/districts/<district>.tres` (a `DistrictDef`, marked BUILT)
   - `world/districts/<district>_roads.res` (a `RoadNetwork`)

Synthetic test block: 1.2 s. Expect Abdoun to take tens of seconds.

## Config
```json
{
  "district": "abdoun", "name_en": "Abdoun", "name_ar": "عبدون",
  "inputs": ["res://data/geo/raw/abdoun.osm"],
  "bbox": [31.938, 35.872, 31.958, 35.902],
  "mode": "bbox | corridor",
  "corridor_classes": ["motorway", "trunk", "primary"], "corridor_padding_tiles": 1,
  "style": "res://world/kit/styles/abdoun.tres",
  "terrain_step": 4.0, "buildings": true, "props": true, "terrain": true,
  "ambience": "city", "notes": "..."
}
```
- **`bbox` mode** tiles the whole box.
- **`corridor` mode** tiles only around roads of the listed classes, which
  suits the 25 km of Airport Road.

## Pipeline
1. **Parse.** Read the `.osm` XML into nodes, tags and ways. Several files are
   merged, and duplicate ids are skipped.
2. **Project.** Use transverse Mercator on WGS84, centred at 31.95 N, 35.90 E.
   +X is east, −Z is north, Y is metres above sea level. It matches the WGS84
   geodesic to under 3 m over 27 km (unit-tested).
3. **Road graph:**
   - Split ways at shared nodes.
   - Take heights from the DEM, then apply 5 passes of graph smoothing. This
     removes the 30 m SRTM noise but keeps the jebels' real gradients.
   - Bridges and tunnels get a straight grade between their abutments, so
     Abdoun Bridge spans the wadi instead of following it.
   - Densify polylines to 8 m.
4. **Road meshes.** Widths come from `lanes` and `width` tags or per-class
   defaults. Each edge gets:
   - an asphalt carriageway;
   - kerbs, painted black/white or yellow/black like Amman's;
   - paver sidewalks;
   - stone retaining skirts, for the cut-and-fill look on hillsides;
   - lane markings.

   Edges are trimmed at junctions. Junctions get an asphalt plate (the arm
   corners sorted by angle and triangulated) plus kerbed sidewalk corners
   between neighbouring arms.
5. **Terrain.** The DEM is sampled on a 4 m grid per tile (8 m in corridor
   mode) and pulled down to sit just under nearby road surfaces, blending out
   to 14 m.
6. **Buildings.** Each closed `building=*` way is assembled by
   `BuildingAssembler`:
   - **Levels** come from `building:levels` or `height`, otherwise from a style
     roll.
   - **Ground height:** the ground floor sits at the uphill terrain height. The
     plinth steps down the slope.
   - **Frontage:** facade edges that face and run parallel to a road within
     22 m.
   - **Shopfronts** go on frontages to `shop_road_classes`, or wherever a
     shop/amenity node is nearby. Their Arabic/English sign comes from the
     node's type, with generic names only (no real business names).
7. **Props:**
   - lamps (spacing per class; they alternate sides on wide roads);
   - street trees (olive and palm);
   - parked cars along residential streets (dense, as in Amman);
   - billboards along trunk roads.
8. **Save.** Each tile is packed as a compressed `.scn`. Kit pieces are
   `KitMultiMesh` nodes that store their own instance data, so tiles can be
   built headless with no GPU. They reference the meshes in
   `world/kit/meshes/*.res` by path, so swapping in real art updates every
   tile.

## Streaming
`WorldStreamer` keeps the scene near (0, 0, 0):
- **Rings.** Tiles load on background threads in a ring around the target
  (radius 2 = 5×5 tiles) and unload beyond radius 3.
- **Floating origin.** When the target is more than 2 km out, every
  top-level node is shifted back. Tiles are re-positioned from absolute
  coordinates, so float error never accumulates.
- **Stubs.** Unbuilt districts show as labelled placeholder volumes.

## Limits and next steps
- **Not handled yet:**
  - multipolygon relations (courtyard buildings)
  - `layer` for stacked interchanges
  - turn lanes
  - roundabout islands
  - building:part and roof shapes
- **Planned:**
  - Steps (`highway=steps`) render as ramps. Real stair geometry for Amman's
    *darraj* is next.
  - Far-ring LOD: merge each tile's shells into one simplified mesh, and show
    whole-city silhouettes beyond 1 km.
