# Milestones

Status key: ✅ done · 🟡 partial / placeholder · ⬜ not started

## M0 — Project scaffold ✅
- ✅ **Godot 4.7.1 project** (Forward+), autoloads in load order, global
  shader uniforms, input bindings registered in code (keyboard + gamepad).
- ✅ **EventBus architecture.** All content is JSON under `data/`.
- ✅ **Core singletons:**
  - GameState (flags, world vars, versioned saves)
  - WorldClock (Amman prayer times, sun position, Friday, Ramadan flag)
  - Relationships (affinity, mood, schedule- and prayer-aware availability)
  - DialogueManager, QuestManager, Phone, Meals, AudioDirector (synth
    placeholders), Locations, WorldStreamer
- ✅ **Tooling:**
  - `tools/check_scripts.gd`
  - `tests/run_tests.gd`: 33 unit tests
  - `tests/e2e_opening.gd`: plays chapter 1 end to end
  - `tools/capture.gd`, `tools/shot.gd`, `tools/shot_redlight.gd` and
    `tools/shot_drive.gd`: screenshots under Xvfb
- ✅ **Docs:** ARCHITECTURE, DATA_FORMATS, OSM_IMPORTER, design docs,
  ATTRIBUTION.

## M1 — Dual render mode ✅
- ✅ **RenderProfile resources** (`modern.tres`, `nostalgic.tres`), switched
  with F2 behind the CRT tube-off/on transition.
- ✅ **One uber surface shader for all world materials,** driven by
  globals:
  - vertex snapping
  - affine texture/pattern warping
  - texel snapping
  - faceted normals
  - procedural limestone, asphalt, pavers, tiles, plaster, ground and planks
  - night-lit windows
- ✅ **ModeViewport:** ~240p internal resolution with nearest upscale,
  5-bit colour + 4×4 Bayer dither at low resolution, crisp UI.
- ✅ **ModeEnvironment:**
  - Modern: SDFGI, SSAO, glow, volumetric haze, AgX.
  - Nostalgic: depth-fog wall at `memory_reach`, flat ambient, linear tonemap.
  - Hard orthogonal or soft 4-split shadows.
- ✅ **EraLayer** (THEN/NOW content and physics): the kiosk vs café demo,
  and the old vs domed airport ceiling.
- ✅ **SkyController:** real sun for Amman with a golden-hour palette, and
  night (lit windows).
- ✅ **Test scene** `scenes/test/render_mode_test.tscn` with screenshots in
  `docs/screenshots/`.

## M2 — OSM importer + Abdoun block 🟡
- ✅ **Pure-GDScript importer** (editor menu + CLI):
  - OSM XML, SRTM → projected DEM
  - road graph with smoothed elevations and graded bridges
  - carriageway, painted kerbs, sidewalks, retaining skirts, markings
  - junction plates with kerbed corners
  - road-conformed terrain
  - footprints → kit buildings, with frontage and shop detection
  - lamps, street trees, parked cars, billboards
  - tiles that need no GPU
- ✅ **Modular kit** (31 pieces) and per-district styles (abdoun,
  jabal_amman, airport_road, generic).
- ✅ **RoadNetwork** with A* and cross-district merging. WorldStreamer:
  threaded rings, floating origin, stubs.
- ✅ **Projection** checked against the WGS84 geodesic (< 3 m over 27 km).
  DEM heights sanity-tested.
- 🟡 **Real Abdoun data not imported yet.** The build container couldn't
  reach any OSM server (TLS resets). The slice runs on a **synthetic test
  block** near Abdoun, on real terrain.
  **→ Next:** download the extracts (`docs/GET_OSM_DATA.md`), import
  `abdoun.json` + `airport_road.json`, and point the spawns/door at the
  real building.
- ⬜ **Importer gaps:** multipolygon relations, `layer` for stacked
  interchanges, roof shapes, real stairs for *darraj*, mid/far LOD rings.

## M3 — Opening sequence ✅ (greybox)
- ✅ **Airport greybox:**
  - gate lounge with a view of the plane, corridor of tourism ads
  - passport hall (queue, booths, officer, gate)
  - baggage hall (two moving carousels; your bag on belt 2 after a delay)
  - customs, arrivals (greeters, kiosks, taxi touts), curb (canopy, yellow
    taxis)
  - THEN/NOW era layers
- ✅ **Phone call → reunion → car.** The call is the user's line, "Yalla ya
  habibi, ana barra!". Lines are gendered, and Mohammed remembers if you
  already haggled with a tout.
- ✅ **The drive:**
  - passenger free-look; golden hour driven by the real sun
  - two film jump cuts fired by dialogue events, advancing the clock
  - Mohammed talks the whole way, with timed choices
  - honking traffic; a procedural Airport Road (wedding halls, car
    showrooms, billboards, median palms) on real terrain
  - 🟡 The route is a **placeholder curve** until `airport_road.json` is
    imported; RouteBuilder then switches to the real road graph
    automatically.
- ✅ **Arrival:**
  - keys and the maqluba setup; Mohammed drives off
  - the building door in the streamed block
  - the flat: fridge (meal), wardrobe (outfits), bed (save/sleep), gas
    canister (side-quest hook), balcony over a wadi-and-jebel backdrop
    (memory beat, Arabizi text)
- ✅ **UI:**
  - HUD (objective, clock + next prayer, prompts, toasts, THEN/NOW badge)
  - trilingual subtitles with choice gating
  - phone (contacts with availability, call, texts, invites, settings)
  - title and pause menus
- ✅ **Placeholder voice:** syllable blips per speaker, OS TTS option,
  silent option.

## M3.5 — Polish pass ✅
- ✅ **Surfaces:** stone relief and bump from the procedural patterns,
  weathering and ground-floor grime, sky-tinted glass reflections, cloth
  patterns (shmagh check, embroidery, denim).
- ✅ **People** (`HumanRig`): procedural rigged bodies with a walk cycle and
  poses (sit, drive, wave, phone, carry, offer). Seventeen outfits.
  - Traditional: white dishdasha with a red shmagh and agal, the elder's
    jacket over a dishdasha, the embroidered thobe, hijab, abaya.
  - Casual: jeans and T-shirts, suits, staff, porters, police, kids,
    vendors.
  - Sami wears the dishdasha and shmagh by default; the wardrobe has five
    outfits.
- ✅ **Streets that look like Amman:**
  - Building details: limestone in cream, honey and pink Ma'an tones, floor
    bands, cornices and pilasters.
  - Roofs and balconies: roof rooms and antennas, laundry, shutters, and
    shopfront awnings with plastic chairs and tea.
  - Plot walls and gates, with yard trees.
  - Street props: dumpsters, bilingual street signs, traffic lights at
    signalised and major junctions, zebra crossings.
  - Street furniture and parked cars now have colliders.
- ✅ **Cars:**
  - About a quarter of parked cars are classic 1980s Mercedes-style
    saloons (boxy, chrome, no badge), alongside yellow taxis with roof signs.
  - Mohammed drives his late father's white classic, with a wood dash, red
    seats and a masbaha.
- ✅ **Driving no longer clips:**
  - Cars raycast the road surface: they sit on it and pitch with the slope.
  - Per-road lane offsets keep moving cars clear of parked cars and walls;
    a unit test checks every road class.
  - The corridor has a collision deck.
  - Vehicles and obstacles have their own physics layer.
- ✅ **The red light:**
  - A signalised junction near the city: cross road, stop lines, zebras,
    working lights with mast arms (green, flashing green, amber, red).
  - Mohammed brakes to the line; traffic stops beside you and crosses in
    front.
  - A man selling water walks from his stack of packs to your window and
    asks for a lira. You can buy, give the lira (he insists you take the
    water), give five, decline, or look straight ahead.
  - Mohammed reacts to each choice, and every choice is remembered:
    `sq16_water_seller` ("One Lira") picks it up later.
- ✅ **Airport:**
  - Branching "tree" columns under the domes, Jordan flags, an arrivals
    board, duty free, prayer-room, toilet and ATM signs, potted palms.
  - A crowd of 60+: passengers from your flight, travellers pushing
    trolleys out of customs, greeters waving with balloons, a cleaner, a
    porter, police, people seated at the gate and at the coffee kiosk.
- ✅ **Street crowd:**
  - Pedestrians on the sidewalks of the imported road network: they cross
    at junctions and stop at shop windows.
  - Groups talking on corners, and men on plastic chairs with tea.
  - Walkers are pooled around the player, and density follows the clock.
- ✅ **Quest UI:**
  - Objective card with the quest title, chapter and quest banners.
  - Waypoint diamond with distance, pinned to the screen edge when
    off-screen.
  - A "Tasks · مهام" phone app, and cash in the HUD and the phone wallet.
- ✅ **Title screen:** the live Abdoun block at golden hour behind the menu,
  with a slow orbit and people walking.
- ✅ **Fixed during the pass:**
  - Sitting, driving, carrying and offering poses bent limbs backward; walking
    knees folded forward. `scenes/test/pose_test.tscn` shows every pose from
    the side.
  - The junction now follows the road's slope; on the first try the water
    seller spawned under the deck and fell out of the world.
  - Traffic behind you queues at the red light instead of running it, and a
    car can no longer roll through the stop line on a long frame.
- ✅ **Golden hour holds through the drive:** the clock slows during the
  ride, so you arrive at sunset instead of after dark.

## M3.6 — Clean-up pass ✅
- ✅ **Queen Alia airport, closer to the real terminal:**
  - Shallow sail-vault domes over every hall, the gate lounge included,
    with a diamond lattice under each, daylight slits where they meet, and
    a light at each crown.
  - Eight-armed branching columns.
  - Glass curtain walls with mullions, and limestone-clad partitions.
  - Warm stone floors with guide bands, rows of black airport seats, and
    charcoal wayfinding signs.
  - Through the glass: an apron with parked twin-jets and a jet bridge,
    the control tower, a landside car park with palms, open desert.
- ✅ **Traffic:**
  - Car-following (`Car.lead_s`): no car can drive through the one ahead
    (Mohammed included), however long the frame. A unit test covers it.
  - At the red light both carriageways stop, queues form in order, and
    repositioned cars never land in the queue.
- ✅ **The road never disappears:**
  - Airport Road continues into the city, narrowing from the divided
    highway to a two-lane street with kerbs and pavements.
  - Corridor terrain is skipped where city tiles have ground.
  - The city tiles are pinned and loaded before the car arrives.
- ✅ **Sheep:** Awassi flocks (cream wool, brown heads, fat tails) graze
  along Airport Road, each with a shepherd and his dog. The ground's
  pebble pattern is softer.
- ✅ **The flat is in a real building:**
  - `HomeBuilding` stands in the streamed city at the apartment's address.
    It is built from the same kit as the neighbours, with its third level
    left open for the flat.
  - The flat has real windows and a sliding balcony door. The balcony
    overlooks the actual street, parked cars and passers-by.
  - Walking in or out stays in the same world (`Locations.world_of`).
  - The importer skips hand-built footprints and anything overlapping them.
  - Cleaner interior: majlis sofas with embroidered cushions, a rug, a tea
    tray and dallah, a kitchen with cabinets, a bed, a wardrobe, a prayer
    mat, curtains, and glass panes. A white ceiling and warm tiles.
- ✅ **UI:** tighter line spacing (the Arabic fallback font was inflating
  every line). Phone mode shows NEXT instead of E.

## M3.7 — Jordan, not desert ✅
- ✅ **Airport Road zones** (`RouteCorridor._zone`), so the drive changes
  as you go:
  - **Towns:** a service road with parked taxis, classics and pickups;
    pavements; rows of shops and restaurants (bilingual signs, awnings,
    shawarma grills, tables, people eating); houses on the slope; mosques
    with domes and minarets; Jordan flags on the lamp posts.
  - **Farms:** olive groves in rows, greenhouse tunnels, dry-stone walls,
    farmhouses, flocks.
  - **Open ground:** flocks right up to the verge, Bedouin tents with the
    family pickup, lone houses, pylons.
  - Buildings are assembled a few per frame on a time budget, and the
    scenery has no colliders, so the drive stays smooth.
- ✅ **Vehicles:** a Hilux-style pickup (with a livestock rack and three
  sheep), a Coaster-style minibus. Traffic and parked cars use the full
  mix. Queue gaps depend on vehicle length.
- ✅ **City traffic** (`CityTraffic`): cars drive the imported road network
  junction to junction, keep their distance, stop for the player and honk.
- ✅ **Eateries** (`Eatery`, data in `locations.json`):
  - Abu Ahmad's shawarma, Friends Falafel and Um Salim's knafeh, each with
    a kiosk, awning, lit sign, owner, customers and an Order prompt.
  - Dialogues have priced choices: `pay()` and the new `eat()` script
    command.
  - Abu Ahmad insists your first sandwich is on him.
- ✅ **A flock in the city** (`CityFlock`): sheep wander, graze, bleat (a
  synthesised "baa") and scatter from you. Abu Salem the shepherd will chat
  and quote you a price for one.
- ✅ **Tests:** 33 unit tests; e2e passes in laptop and touch modes.

## M4 — Systems pass ⬜ (next)
- ⬜ **Mansaf scene** (`sq08`): eat standing, right hand only, rice-ball
  rolling, the host refilling your plate, shake the coffee cup when done.
  The data hooks already exist.
- ⬜ **Player driving model** ("deliberately chaotic": late braking,
  roundabout aggression, horn etiquette).
- ✅ **Ambient traffic on RoadNetwork lanes** in the open world
  (`CityTraffic`).
- ⬜ **Service-taxi (servees) lines** (`sq11`).
- ⬜ **NPC schedules in the world:** shops closing for Jumu'ah, quiet
  Fridays, Ramadan day/night inversion.
- ⬜ **Phone invites** that turn into actual meet-ups (spawn friend, go
  eat).
- 🟡 **Wardrobe visuals** ✅ (HumanRig outfits); outfit-gated dialogue ⬜.

## M5 — City expansion ⬜
- ⬜ **Import real data:** Abdoun, Airport Road, then Jabal Amman, Rainbow
  Street, Downtown/Al-Balad (the Roman Theatre as a hand-built landmark),
  Sweifieh. Stubs exist for each.
- ⬜ **Mid/far LOD rings and city skyline silhouettes.**
- ⬜ **THEN-era landmark variants** (~10–15): Abdoun Bridge (absent),
  Abdali bus station, the old cinema, Teta's street.

## M6 — Story ⬜
- ⬜ **Chapter 2 (Friday):** mansaf at Mohammed's parents' and the first
  conversation about the house.
- ⬜ **Layla, Khalto Hala's lunch** (`sq06`), the house-sale throughline,
  and memory-reach progression.
- ⬜ **The memory replay that turns out to be wrong;** the toggle as the
  ending choice.

## Web build ✅
- ✅ **Browser export.** It uses the WebGL/Compatibility renderer with no
  threads, so it needs no cross-origin isolation headers.
  `tools/build_web.sh` exports the game, splits the 39.5 MB engine into
  parts under the host's 15 MB cap, and assembles the publish folder.
- ✅ **Launcher page** (`web/launcher.html`): downloads the parts with a
  progress bar, stitches them back together, and shows the controls.
- ✅ **Web fixes:**
  - Glyphs outside the bundled fonts (emoji, symbols) are replaced with
    plain text.
  - The mouse is captured only after a click, which browsers require.
  - Drag-to-look works when pointer lock is refused.
  - `.remap` resource names are handled in exports.

- ✅ **Phone play:**
  - The launcher asks "Laptop" or "Phone". Phone goes fullscreen, locks
    landscape where the browser allows it, and shows "turn sideways" when
    the phone is upright.
  - `TouchControls`: a floating stick (push to the rim to run), drag-to-look,
    and USE/NEXT, JUMP, PHONE, THEN/NOW, VIEW and pause buttons. Buttons
    send the normal input actions.
  - UI scales to the screen height, and the world renders at that size.
  - Phones get lighter crowds. Hints name the on-screen buttons instead of
    keys.
  - Tested in Chrome emulating a Pixel 7. The e2e bot passes with `--touch`.

## Fixed during the slice (worth remembering)
- **Mirrored facade pieces.** Kit pieces on half of all wall orientations
  were mirrored: left-handed bases culled the window glass and flipped sign
  text. Facade space is now always right-handed, and a unit test covers it.
- **Negative OSM ids.** The parser dropped tags on nodes with negative ids,
  which is how unsaved and synthetic OSM data is numbered.
- **Headless MultiMesh data.** Instance data saved headless came out as
  zeros, so tiles now store it themselves in `KitMultiMesh`.
- **Passenger view.** From the passenger seat the opaque tinted windscreen
  blocked the view. The car now swaps to an open interior shell.

## Known issues / notes
- **Lavapipe.** Screenshots and the e2e bot run on lavapipe (software
  Vulkan). Expect higher frame rates on a real GPU, and tune SDFGI cascades
  for performance there.
- **TTS** depends on OS voices. Arabic voices are rarely installed, so TTS
  reads the English line.
- **Prayer twilight angles** (18°/18°) are a starting point. Verify them
  against the Awqaf timetable.
