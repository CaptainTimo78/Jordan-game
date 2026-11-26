# Attribution & licences

## Map data
Street, building and land-use geometry is derived from **OpenStreetMap**.

> © OpenStreetMap contributors. Data available under the Open Database
> Licence (ODbL) — https://www.openstreetmap.org/copyright

The game shows this attribution on the title screen and must keep doing so
in credits. The generated tiles under `world/tiles/` are a *produced work*
from OSM data. If we ever ship the derived *database* itself (e.g. the raw
`.osm` extracts or `*_roads.res`), ODbL share-alike applies to it.

**No Google Maps / Google Earth data is used anywhere.** It isn't licensed for this.

`tests/fixtures/synthetic_block.osm` is **synthetic test data**, not OSM. The
`placeholder_block` district built from it is labelled as such in-game and in
data, and it goes away once the real extracts are imported.

## Elevation
SRTM 1 arc-second global elevation (NASA / USGS). Public domain. It's fetched
from the AWS Terrain Tiles mirror and cropped to `data/geo/amman_dem.res`.

## Fonts
Noto Sans, Noto Sans Arabic and Noto Kufi Arabic, © Google LLC. SIL Open Font
License 1.1. See `assets/fonts/OFL.txt`.

## Engine
Godot Engine 4.7 (MIT). https://godotengine.org/license

## Real places
Queen Alia International Airport, Airport Road, Abdoun, Jabal Amman, Rainbow
Street, Al-Balad and Sweifieh appear as real places. Interiors and greybox
architecture are stylised, not surveys of the real buildings. Shop signs and
airline codes ("YA 117") are generic and invented. No real businesses or
brands are depicted.
