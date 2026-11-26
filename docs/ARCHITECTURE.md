# Architecture

Godot 4.7, Forward+, GDScript. The design rules:

- **Systems talk through `EventBus`.** No system holds a direct reference to
  another.
- **Content is data.** Quests, dialogue, characters, food and locations live
  in `data/` as JSON.
- **Every world material is one shader,** so the Modern/Nostalgic switch is a
  handful of global uniforms rather than a material swap.
- **The world is GPS-true.** OSM geometry and SRTM terrain are projected into
  metres and streamed in 256 m tiles, under a floating origin.

```
project.godot            autoloads, Forward+, shader globals (yalla_retro, yalla_snap_res, ...)
autoload/                singletons, in load order
  event_bus.gd           signals only
  input_router.gd        default bindings, mouse capture, look delta (works through SubViewports)
  game_state.gd          flags, world vars (ramadan, memory_reach), inventory, settings, save/load
  world_clock.gd         time scale, calendar, prayer times + sun direction for Amman (UTC+3)
  relationships.gd       affinity / mood / availability from schedules, prayer, Ramadan
  render_mode.gd         Modern ⇄ Nostalgic: globals, viewports, environments, shadows, era layers, CRT
  world_streamer.gd      tile rings, threaded loading, floating origin, district stubs, DEM queries
  audio_director.gd      synthesized placeholder SFX, voice blips / OS TTS, ambience beds
  dialogue_manager.gd    conversation / phone / ambient runner (ar + tr + en, gendered, gated choices)
  quest_manager.gd       stages, expression conditions, branching outcomes, timers, directors
  phone.gd               calls, incoming calls, Arabizi texts, quick replies, invites
  meals.gd               food mechanic: serving times, affinity, flags
  locations.gd           interiors vs open world, spawns, fades, title cards
core/                    ScriptContext (expressions), DataUtil, MeshBuilder, geo/ (projection, DEM)
render/                  RenderProfile, uber shader, post + CRT shaders, ModeViewport, ModeEnvironment,
                         EraLayer, materials/*.tres, profiles/*.tres, environments/*.tres
world/
  kit/                   building kit: Kit, KitMeshFactory, BuildingAssembler, BuildingStyle, KitMultiMesh
  districts/             DistrictDef .tres + *_roads.res (RoadNetwork)
  tiles/<district>/      generated tile scenes
  interiors/             airport_terminal, apartment (greybox, built in code)
  open_world.tscn        sun/sky/environment for streamed areas
addons/yalla_osm/        importer (OsmData, OsmImporter, DemBuild) + editor menu
systems/                 player, npc, vehicles (Car, RouteBuilder, RouteCorridor), interaction, ui (HUD,
                         DialogueUI, PhoneUI)
scenes/                  main.tscn, sequences/opening (director + drive), test/ (render test, district viewer)
data/                    JSON content (see DATA_FORMATS.md)
tests/                   unit tests, e2e playthrough bot, fixtures
tools/                   bootstrap_resources, build_dem, import_osm, capture, check_scripts
```

## Frame layout
```
Main (Node)
├─ ModeViewport (SubViewportContainer, post shader)   ← resolution and dither change per mode
│  └─ SubViewport
│     └─ World (Node3D)                               ← floating-origin root
│        ├─ Player (persistent)
│        ├─ <location scene> (airport / apartment / open_world)
│        ├─ StreamedTiles / DistrictStubs              ← WorldStreamer
│        └─ cars, corridor chunks, doors ...
├─ HUD, DialogueUI, PhoneUI, pause, title             ← crisp UI outside the low-res viewport
└─ (autoload overlays: fade, CRT transition)
```

## Dual render mode
Each mode is a `RenderProfile` resource (`render/profiles/`). A switch runs in
this order:
1. **CRT collapse.** About 0.35 s.
2. **Global shader uniforms:**
   - `yalla_retro`: vertex snapping to the internal resolution grid;
   - `yalla_affine`: screen-linear UVs and pattern coordinates;
   - `yalla_texel_density`: texel snapping of procedural patterns;
   - `yalla_flat_shading`: faceted normals.
3. **ModeViewport:** internal height (native, or ~240p via `stretch_shrink`),
   nearest-neighbour upscale, MSAA/FXAA, mesh LOD bias, and the post shader
   (5-bit colour + 4×4 Bayer dither at the internal resolution, or the modern
   grade).
4. **ModeEnvironment:** an Environment per mode. The profile overrides:
   - SDFGI, SSAO, glow, volumetric haze and AgX for Modern;
   - a depth-fog wall at `memory_reach`, flat ambient and linear tonemap for
     Nostalgic.

   The sun gets either 4 soft cascades or 1 hard orthogonal shadow.
5. **Shadow atlas size and filter quality** are set globally.
6. **EraLayer nodes:** visibility and physics swap. THEN is shown in
   Nostalgic, NOW in Modern.
7. **CRT re-open.** The two frames spent dark also hide SDFGI re-converging.

Because no material is swapped, the switch is instant and shaders are never
recompiled. The same meshes produce both looks.

## Streaming plan (city scale)
- **Tiles:**
  - 256 m tiles in a global metric frame (transverse Mercator at 31.95 N,
    35.90 E).
  - One compressed `.scn` per tile: terrain + collision, roads, the merged
    building shell + collision, `KitMultiMesh` per piece type, and labels.
  - About 300 KB per tile in the dense synthetic block.
- **Rings:**
  - Near ring (5×5): full detail and physics.
  - Unload at 7×7, with hysteresis.
  - Stub volumes for districts not yet built.
- **Next steps:**
  - A mid ring with a merged low-poly shell per tile (no kit, no physics)
    out to about 1.5 km.
  - A far ring with one silhouette mesh per district (the jebels'
    skylines).
  - Both slot into `WorldStreamer._update_rings`.
- **Floating origin.** It rebases at 2 km, in tile-size steps.
  `yalla_origin` keeps procedural patterns stable across rebases. Anything
  that moves across the city (cars) keeps its route in global coordinates
  and converts each frame.
- **Corridors.** Airport Road uses corridor-mode import, which tiles only
  near the major roads. Until that data exists, the drive uses a procedural
  `RouteCorridor` over the real DEM.
- **Interiors** are separate scenes, entered through `Locations`.
