# Getting the OpenStreetMap extracts

The importer (`addons/yalla_osm/`) reads plain `.osm` XML files from
`data/geo/raw/`. They are pulled from the public Overpass API.

The cloud build container could not reach any OSM server (TLS resets from
its network egress), so these three files need downloading once from a
normal browser and committing to the repo.

| Save as | What it is | Link |
|---|---|---|
| `data/geo/raw/abdoun.osm` | All roads, buildings, land use, shops/amenities around Abdoun, Abdoun Circle and Abdoun Bridge (bbox 31.938,35.872 – 31.958,35.902) | [download](https://overpass-api.de/api/interpreter?data=%5Bout%3Axml%5D%5Btimeout%3A180%5D%3B%28way%5B%22highway%22%5D%2831.938%2C35.872%2C31.958%2C35.902%29%3Bway%5B%22building%22%5D%2831.938%2C35.872%2C31.958%2C35.902%29%3Bway%5B%22landuse%22%5D%2831.938%2C35.872%2C31.958%2C35.902%29%3Bway%5B%22leisure%22%5D%2831.938%2C35.872%2C31.958%2C35.902%29%3Bway%5B%22natural%22%5D%2831.938%2C35.872%2C31.958%2C35.902%29%3Bnode%5B%22shop%22%5D%2831.938%2C35.872%2C31.958%2C35.902%29%3Bnode%5B%22amenity%22%5D%2831.938%2C35.872%2C31.958%2C35.902%29%3B%29%3Bout%20body%3B%3E%3Bout%20skel%20qt%3B) |
| `data/geo/raw/corridor.osm` | Major roads from Queen Alia Airport up Airport Road into West Amman (bbox 31.70,35.84 – 31.962,36.01) | [download](https://overpass-api.de/api/interpreter?data=%5Bout%3Axml%5D%5Btimeout%3A180%5D%3B%28way%5B%22highway%22~%22%5E%28motorway%7Cmotorway_link%7Ctrunk%7Ctrunk_link%7Cprimary%7Cprimary_link%7Csecondary%7Csecondary_link%7Ctertiary%29%24%22%5D%2831.70%2C35.84%2C31.962%2C36.01%29%3B%29%3Bout%20body%3B%3E%3Bout%20skel%20qt%3B) |
| `data/geo/raw/airport.osm` | Queen Alia airport aeroways, terminal buildings and access roads | [download](https://overpass-api.de/api/interpreter?data=%5Bout%3Axml%5D%5Btimeout%3A180%5D%3B%28way%5B%22aeroway%22%5D%2831.70%2C35.96%2C31.75%2C36.03%29%3Bway%5B%22building%22%5D%2831.715%2C35.975%2C31.735%2C36.005%29%3Bway%5B%22highway%22%5D%2831.715%2C35.975%2C31.735%2C36.005%29%3B%29%3Bout%20body%3B%3E%3Bout%20skel%20qt%3B) |

Each link downloads a file called `interpreter`. Rename it as in the
first column. The files are a few MB each. Then either:

- upload them on GitHub (branch `claude/yalla-jordan-game-ftxx46` →
  `data/geo/raw/` → *Add file → Upload files*), or
- copy them into a local clone and commit.

Then run the importer (see `docs/OSM_IMPORTER.md`).

## Elevation

`data/geo/raw/N31E035.hgt.gz` is the SRTM 1-arc-second tile that covers Amman
and the airport (public domain, NASA/USGS). Fetch it with:

```
curl -o data/geo/raw/N31E035.hgt.gz https://s3.amazonaws.com/elevation-tiles-prod/skadi/N31/N31E035.hgt.gz
```

The raw tile is gitignored. The importer crops it into
`data/geo/amman_dem.res`, which is committed.

## License

OSM data is © OpenStreetMap contributors, available under the Open Database
License (ODbL). The game must show that attribution (see `ATTRIBUTION.md`).
