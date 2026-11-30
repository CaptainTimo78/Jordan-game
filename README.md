# Yalla (يلّا) — working title

An open-world game set in real Jordan. Sami comes home to Amman after 25
years. One key (**F2**) switches the same world between **Modern** (PBR,
SDFGI, dusty volumetric light) and **Nostalgic** (PS1/Dreamcast: ~240p,
vertex jitter, affine warping, 16-bit dithering, a fog wall). In the story,
Nostalgic is how he *remembers* the city and Modern is how it *is*.

| Modern | Nostalgic |
|---|---|
| ![modern](docs/screenshots/render_test_modern.jpg) | ![nostalgic](docs/screenshots/render_test_nostalgic.jpg) |
| ![](docs/screenshots/drive_modern.jpg) Airport Road with Mohammed, golden hour | ![](docs/screenshots/drive_nostalgic.jpg) the same moment, remembered |
| ![](docs/screenshots/balcony_modern.jpg) the balcony in Abdoun | ![](docs/screenshots/balcony_nostalgic.jpg) memory reach as the fog wall |
| ![](docs/screenshots/baggage_modern.jpg) today's domed terminal (NOW) | ![](docs/screenshots/baggage_nostalgic.jpg) the old terminal's low ceiling (THEN) |

![night](docs/screenshots/street_night_closeup.jpg)

| | |
|---|---|
| ![](docs/screenshots/airport_arrivals.jpg) Queen Alia arrivals: lattice domes, branching columns, glass walls | ![](docs/screenshots/airport_gate.jpg) the gate: airport seats, your plane at the jet bridge |
| ![](docs/screenshots/redlight.jpg) the red light: "Basha, cold water? Just one lira." | ![](docs/screenshots/redlight_outside.jpg) the junction: mast-arm signals, queued traffic, the seller's umbrella |
| ![](docs/screenshots/sheep.jpg) a shepherd and his flock beside Airport Road | ![](docs/screenshots/city_entry.jpg) Airport Road narrowing into the first street of Abdoun |
| ![](docs/screenshots/home_building.jpg) Building 12: the door with the jasmine | ![](docs/screenshots/balcony_street.jpg) the balcony over the real street below |
| ![](docs/screenshots/flat.jpg) the flat: majlis sofas, tea, real windows | ![](docs/screenshots/title.jpg) the title screen, live at golden hour |

## Play in the browser
**[Play chapter 1 → captaintimo78.github.io/Jordan-game](https://captaintimo78.github.io/Jordan-game/)** (public, no sign-in, about 47 MB). The launcher asks **Laptop** (keyboard and mouse) or **Phone** (touch controls, played sideways; best in Chrome on Android).

The web build uses Godot's WebGL (Compatibility) renderer, so Modern mode has
no global illumination or volumetric haze there.

**Updating the public site:**
1. Rebuild with `tools/build_web.sh && tools/publish_pages.sh`; this writes
   `docs/play/`.
2. Commit and push.

GitHub Pages serves the `/docs` folder of the branch selected under
Settings → Pages.

## Run
- **Requires** Godot **4.7.1** (Forward+).
- **Open the project** in Godot, or run it directly:
  ```
  godot --path .
  ```
- **Debug shortcuts:**
  ```
  godot --path . -- --new-game          # skip the title
  godot --path . -- --stage=drive       # jump into a stage of chapter 1
  godot --path . -- --location=amman    # free-roam the streamed block
  ```
- **Controls:**
  - Movement: WASD, mouse, Shift (run)
  - **E**: interact / advance dialogue; **1–4**: choices
  - **Tab**: phone
  - **F2**: Modern ⇄ Nostalgic
  - **V**: first/third person
  - **Esc**: pause
  - **F5/F9**: quick save/load
  - **F8**: skip the current story stage (debug)
- **Phone / touch** (`-- --touch`, or "Phone" in the web launcher):
  - Movement: drag on the left half of the screen; push to the edge to run.
  - Looking: drag on the right half.
  - Buttons: USE/NEXT, JUMP, PHONE, THEN/NOW, VIEW, pause.
  - Replies and menus are tapped.
- **Render-mode test scene:** `scenes/test/render_mode_test.tscn`.
  - **T** cycles time of day.
  - **[ ]** change the memory reach.

## What's in the slice
- **Chapter 1 "Homecoming".** It runs from Queen Alia Airport through
  passport control, belt 2, the taxi touts, Mohammed's call ("Yalla ya
  habibi, ana barra!"), the reunion and the golden-hour drive up Airport Road
  (with film jump cuts), and ends at the flat in Abdoun. Dialogue is in
  Jordanian Arabic + transliteration + English, with code-switching and
  gendered lines.
- **The red light.** On the way into the city Mohammed stops at a light
  and a man selling water walks up to your window and asks for a lira.
  Buy, give, give more, decline or ignore him: Mohammed reacts, and the
  game remembers (side story "One Lira").
- **People and streets.** Procedural people in traditional dress
  (dishdasha and red shmagh, embroidered thobe, abaya, hijab) and casual
  clothes walk the pavements and fill the airport. Streets have limestone
  buildings with roof rooms and laundry, classic Mercedes-style saloons and
  yellow taxis, plot walls, plastic chairs with tea, and working traffic
  lights.
- **Systems:**
  - **Quest UI:** objective card, quest banners, waypoint marker, and a
    Tasks app on the phone.
  - **Phone:** contacts, availability, texts in Arabizi, invites, wallet.
  - **Relationships:** affinity and mood.
  - **Food.**
  - **Data-driven quests:** 1 main + 16 side-quest concepts.
  - **Clock:** Amman prayer times and sun position.
  - **Save/load.**
- **OSM + SRTM importer** that produces streamable tiles of Amman-style
  blocks from a modular kit.

## Status of map data
The build container couldn't reach any OpenStreetMap server, so the
streamed district in the slice is a **clearly-labelled synthetic test
block** near Abdoun, sitting on the real SRTM terrain. To switch to real
data:
1. Download the three extracts with the links in
   [`docs/GET_OSM_DATA.md`](docs/GET_OSM_DATA.md).
2. Run the importer on `data/geo/import/abdoun.json` and `airport_road.json`.

The drive automatically uses the real Airport Road route once both networks
exist.

## Tests
```
godot --headless --path . --script res://tests/run_tests.gd                  # unit tests
godot --headless --path . --script res://tests/e2e_opening.gd -- --new-game  # plays chapter 1 end to end
godot --headless --path . --script res://tools/check_scripts.gd              # parse-check everything
xvfb-run -a godot --path . --script res://tools/shot.gd -- --location=airport --pos=0,0.2,150 --yaw=180 --out=tests/output/shot.png
```

## Docs
- **[MILESTONES.md](MILESTONES.md):** roadmap and status.
- **[docs/ARCHITECTURE.md](docs/ARCHITECTURE.md):** structure, render-mode
  pipeline, streaming plan.
- **[docs/DATA_FORMATS.md](docs/DATA_FORMATS.md):** dialogue, quest,
  character, food and save formats.
- **[docs/OSM_IMPORTER.md](docs/OSM_IMPORTER.md):** importer pipeline.
- **[docs/design/MAIN_QUEST.md](docs/design/MAIN_QUEST.md):** the 3 pitches
  and the chosen arc.
- **[docs/design/SIDE_QUESTS.md](docs/design/SIDE_QUESTS.md):** 16 side
  quests.
- **[ATTRIBUTION.md](ATTRIBUTION.md):** OSM (ODbL), SRTM, fonts.
