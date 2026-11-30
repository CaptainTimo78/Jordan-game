#!/usr/bin/env python3
"""Generates tests/fixtures/synthetic_block.osm.

SYNTHETIC TEST DATA - NOT REAL OPENSTREETMAP DATA.
A made-up street block (main street with an Amman-style circle, a climbing
side street, a bridge, ~90 buildings, a few shops) placed near Abdoun so the
real SRTM elevation applies. It exists to test the importer and to keep the
vertical slice playable until the real extracts in docs/GET_OSM_DATA.md are
dropped into data/geo/raw/. Every name in it says "Test".

    python3 tests/fixtures/make_synthetic_block.py
"""
import math
import pathlib

LAT0, LON0 = 31.9450, 35.8845
M_PER_DEG_LAT = 111320.0
M_PER_DEG_LON = 111320.0 * math.cos(math.radians(LAT0))

nodes = []   # (id, lat, lon, tags)
ways = []    # (id, [node ids], tags)
_next = [1]


def nid():
    _next[0] += 1
    return -_next[0]  # negative ids, as for unsaved OSM data


def node(x, z, tags=None):
    """x east, z south (game axes) in metres from the block centre."""
    i = nid()
    nodes.append((i, LAT0 - z / M_PER_DEG_LAT, LON0 + x / M_PER_DEG_LON, tags or {}))
    return i


def way(ids, tags):
    i = nid()
    ways.append((i, ids, tags))
    return i


def street(points, tags, start=None, end=None):
    ids = [node(x, z) for x, z in points]
    if start is not None:
        ids[0] = start
    if end is not None:
        ids[-1] = end
    way(ids, tags)
    return ids


def main_z(x):
    return 14.0 * math.sin(x / 140.0)


# --- Circle (roundabout) at the origin -------------------------------------------------
R = 20.0
circle = [node(R * math.cos(a), R * math.sin(a)) for a in [2 * math.pi * k / 16 for k in range(16)]]
way(circle + [circle[0]], {"highway": "secondary", "junction": "roundabout", "name": "Test Circle"})
EAST, SOUTH, WEST, NORTH = circle[0], circle[4], circle[8], circle[12]

main = {"highway": "secondary", "name": "Test Main Street", "name:ar": "شارع التجربة الرئيسي", "lanes": "2"}
west_pts = [(x, main_z(x)) for x in range(-320, -19, 20)] + [(-R, 0)]
west_ids = street(west_pts, main, end=WEST)
east_pts = [(R, 0)] + [(x, main_z(x)) for x in range(40, 321, 20)]
east_ids = street(east_pts, main, start=EAST)

hill = {"highway": "residential", "name": "Test Hill Road", "name:ar": "شارع التلة"}
north_ids = street([(0, -R)] + [(6 * math.sin(z / 40.0), z) for z in range(-40, -301, -20)], hill, start=NORTH)
south_ids = street([(0, R)] + [(-4 * math.sin(z / 50.0), z) for z in range(40, 381, 20)],
                   {"highway": "residential", "name": "Test Garden Street", "name:ar": "شارع الحديقة"}, start=SOUTH)

# Cross street at x = -160 sharing a node with the main street.
cross_join = west_ids[8]  # x = -160
nodes[[n[0] for n in nodes].index(cross_join)] = (cross_join, nodes[[n[0] for n in nodes].index(cross_join)][1], nodes[[n[0] for n in nodes].index(cross_join)][2], {"highway": "traffic_signals"})
cx, cz = -160.0, main_z(-160.0)
street([(cx, z) for z in range(-240, int(cz) - 9, 20)] + [(cx, cz)], {"highway": "residential", "name": "Test Cross Street"}, end=cross_join)
street([(cx, cz)] + [(cx, z) for z in range(int(cz) + 20, 201, 20)], {"highway": "residential", "name": "Test Cross Street"}, start=cross_join)

# Upper street with a bridge, joined to the hill road and the cross street.
upper_z = -180.0
hill_join = north_ids[8]  # z = -180 on the hill road
cross_up = node(cx, upper_z)
upper_w = street([(cx, upper_z)] + [(x, upper_z) for x in range(-140, -1, 20)], {"highway": "residential", "name": "Test Upper Street"}, start=cross_up, end=hill_join)
a = node(40, upper_z)
b = node(60, upper_z)
c = node(110, upper_z)
d = node(130, upper_z)
way([hill_join, node(20, upper_z), a], {"highway": "residential", "name": "Test Upper Street"})
way([a, b, c], {"highway": "residential", "name": "Test Bridge", "bridge": "yes", "layer": "1"})
way([c, d, node(160, upper_z)], {"highway": "residential", "name": "Test Upper Street"})
# Stairs (darraj) connecting the upper street down to the main street.
way([node(-80, upper_z + 6), node(-80, -120), node(-80, -60), node(-80, main_z(-80) - 9)], {"highway": "steps", "name": "Test Stairs"})

# --- Buildings ----------------------------------------------------------------------------
_bid = [0]


def building(cx, cz, w, d, yaw, tags=None):
    t = {"building": "residential"}
    t.update(tags or {})
    c, s = math.cos(yaw), math.sin(yaw)
    pts = []
    for px, pz in [(-w / 2, -d / 2), (w / 2, -d / 2), (w / 2, d / 2), (-w / 2, d / 2)]:
        pts.append(node(cx + px * c - pz * s, cz + px * s + pz * c))
    way(pts + [pts[0]], t)


shops = ["pharmacy", "bakery", "supermarket", "confectionery", "fast_food", "hairdresser", "mobile_phone", "cafe"]
k = 0
for x in range(-300, 301, 21):
    if abs(x) < 45 or abs(x + 160) < 18:
        continue
    yaw = math.atan(14.0 / 140.0 * math.cos(x / 140.0))
    for side in (-1, 1):
        k += 1
        z = main_z(x) + side * 17.5
        building(x, z, 15.0, 12.0, yaw, {"building:levels": str(3 + (k % 3))} if k % 4 else None)
        if k % 5 == 0:
            tag = shops[(k // 5) % len(shops)]
            key = "amenity" if tag in ("pharmacy", "fast_food", "cafe") else "shop"
            node(x, main_z(x) + side * 10.0, {key: tag, "name": "Test " + tag.replace("_", " ").title()})

for z in list(range(-280, -40, 24)) + list(range(50, 230, 24)):
    for side in (-1, 1):
        if abs(z - upper_z) < 16:
            continue
        if side < 0 and abs(z - 110.0) < 16:
            continue  # the home building's plot (hand-built by the game)
        building(side * 16.0, z, 12.0, 14.0, 0.0)
        building(cx + side * 16.0, z, 12.0, 13.0, 0.0)

# The flat Sami moves into (opening sequence), on Test Garden Street.
building(-17.0, 110.0, 16.0, 14.0, 0.0, {"building": "apartments", "building:levels": "4", "name": "Test Apartment Building", "yalla:hand_built": "home"})

# Lots the game builds on itself (yalla:hand_built): the importer leaves them,
# and anything overlapping them, empty. Two street eateries on Test Garden
# Street and a knafeh kiosk on the main street.
building(12.0, 98.0, 12.0, 14.0, 0.0, {"building": "retail", "name": "Test Shawarma Lot", "yalla:hand_built": "eatery"})
building(12.0, 146.0, 12.0, 14.0, 0.0, {"building": "retail", "name": "Test Falafel Lot", "yalla:hand_built": "eatery"})
_kx = 81.0
building(_kx, main_z(_kx) + 17.5, 15.0, 12.0, math.atan(14.0 / 140.0 * math.cos(_kx / 140.0)), {"building": "retail", "name": "Test Knafeh Lot", "yalla:hand_built": "eatery"})

# A small park.
pk = [node(-130, 60), node(-60, 60), node(-60, 120), node(-130, 120)]
way(pk + [pk[0]], {"leisure": "park", "name": "Test Park"})

# --- Write -------------------------------------------------------------------------------
out = pathlib.Path(__file__).with_name("synthetic_block.osm")
with out.open("w", encoding="utf-8") as f:
    f.write("<?xml version='1.0' encoding='UTF-8'?>\n")
    f.write("<!-- SYNTHETIC TEST DATA - NOT REAL OPENSTREETMAP DATA. Generated by make_synthetic_block.py -->\n")
    f.write("<osm version='0.6' generator='yalla-synthetic'>\n")
    for i, lat, lon, tags in nodes:
        if tags:
            f.write(f"  <node id='{i}' lat='{lat:.7f}' lon='{lon:.7f}'>\n")
            for kk, vv in tags.items():
                f.write(f"    <tag k='{kk}' v='{vv}'/>\n")
            f.write("  </node>\n")
        else:
            f.write(f"  <node id='{i}' lat='{lat:.7f}' lon='{lon:.7f}'/>\n")
    for i, ids, tags in ways:
        f.write(f"  <way id='{i}'>\n")
        for n in ids:
            f.write(f"    <nd ref='{n}'/>\n")
        for kk, vv in tags.items():
            f.write(f"    <tag k='{kk}' v='{vv}'/>\n")
        f.write("  </way>\n")
    f.write("</osm>\n")

apt_lat = LAT0 - 110.0 / M_PER_DEG_LAT
apt_lon = LON0 + (-4.0) / M_PER_DEG_LON
print(f"wrote {out} ({len(nodes)} nodes, {len(ways)} ways)")
print(f"apartment street spawn ~ lat {apt_lat:.6f} lon {apt_lon:.6f}")
