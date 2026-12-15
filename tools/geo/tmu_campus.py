#!/usr/bin/env python3
"""The TMU campus block (Dundas to Gerrard, Yonge to Church) from OpenStreetMap.

Reads an Overpass JSON extract ((c) OpenStreetMap contributors, ODbL 1.0) of
buildings, highways and leisure areas around Yonge & Gould, and fits the real
buildings into the game's two campus blocks either side of Gould St. Writes:
  src/server/World/Campus/Data.lua   rects the server builds (World/Campus)
  docs/geo/campus-tmu.svg            overhead preview

Usage:
  python3 -I tools/geo/tmu_campus.py OSM_JSON

The extract: the Overpass query in docs/TMU_CAMPUS.md (bbox
43.6555,-79.3860,43.6625,-79.3750, "out geom tags").

How a building gets into the game:
  1. Frame: X metres east of Yonge's centre line, Y metres north along Yonge from
     Dundas, both measured from OSM (Yonge is fitted as a straight line).
  2. Real lot lines: Yonge's east lot line, Church's west lot line, and the lot
     lines of Dundas, Gould and Gerrard. Gould and Gerrard slant against Dundas
     (Dundas to Gould is 145 m at Yonge and 195 m at Church), so each is a line
     Y = a + b X.
  3. The south block (Dundas to Gould) and the north block (Gould to Gerrard) map
     linearly, lot line to lot line, onto the game's blocks (CAMPUS below, which
     must match World/TorontoLayout). Everything keeps its block, frontage and
     order. In game Gould is straight.
  4. Each building is sampled on a 2-stud grid and merged into rectangles; parks
     (leisure) fill cells with no building.
  5. Heights: the same curve as tools/geo/toronto_blocks.py (HEIGHT_CURVE).
"""
import json, math, os, sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
sys.path.insert(0, HERE)
from toronto_blocks import height_studs, point_in_rings, merge_rects, stitch, num, STOREY_M  # noqa: E402

LAT0, LON0 = 43.64453, -79.38038
KX = 111320 * math.cos(math.radians(LAT0))
KZ = 110574

# The game's campus blocks (post-stretch coordinates; World/TorontoLayout):
# Yonge lot line x 140, Church lot line x 279; Dundas lot line z -3173, Gould
# St (a 24-stud pedestrian street, TorontoLayout.GOULD) z -3263..-3287, Gerrard
# lot line z -3396.
CAMPUS = dict(x0=140.0, x1=279.0, south=(-3173.0, -3263.0), north=(-3287.0, -3396.0))
CELL = 2.0
MIN_SIDE = 6.0   # studs: thinner building boxes are dropped
SLENDER = 5.0    # a generic building is at most this many times its narrow side tall

# Real half rights-of-way (m), from the street centre to the lot line.
HALF = {'Yonge': 10.0, 'Church': 10.0, 'Dundas': 13.0, 'Gould': 7.0, 'Gerrard': 10.0}

# Buildings the game builds by hand (World/Campus), by OSM name.
SIGNATURE = {
    'Sheldon & Tracy Levy Student Learning Centre': 'slc',
    'Kerr Hall South': 'kerr', 'Kerr Hall East': 'kerr', 'Kerr Hall West': 'kerr', 'Kerr Hall North': 'kerr',
    'Daphne Cockwell Health Sciences Complex': 'dcc',
    'The Tenor': 'tenor',  # 10 Dundas East: the screens building (World/DowntownLandmarks)
}
WIDEN = {'slc': ('east', 8.0), 'dcc': ('west', 12.0)}
CHURCH = ('First Evangelical Lutheran Church', "St. George's Greek Orthodox Church")
BRICK = ('Oakham House', "O'Keefe House", 'Heaslip House', 'Heidelberg Centre', 'Projects office')


def main():
    if len(sys.argv) < 2:
        sys.exit(__doc__)
    els = json.load(open(sys.argv[1]))['elements']
    m = lambda la, lo: ((lo - LON0) * KX, -(la - LAT0) * KZ)

    streets = {}
    for e in els:
        t = e.get('tags', {})
        if 'highway' in t and t.get('name') and 'geometry' in e and t['highway'] not in ('footway', 'service', 'cycleway', 'steps'):
            n = t['name'].replace(' Street East', '').replace(' Street West', '').replace(' Street', '')
            streets.setdefault(n, []).extend(m(p['lat'], p['lon']) for p in e['geometry'])

    # Frame: Yonge's direction (north) and the perpendicular (east).
    P = streets['Yonge']
    cx = sum(p[0] for p in P) / len(P)
    cy = sum(p[1] for p in P) / len(P)
    sxx = sum((p[0] - cx) ** 2 for p in P)
    syy = sum((p[1] - cy) ** 2 for p in P)
    sxy = sum((p[0] - cx) * (p[1] - cy) for p in P)
    th = 0.5 * math.atan2(2 * sxy, sxx - syy)
    nx, ny = math.cos(th), math.sin(th)
    if ny > 0:
        nx, ny = -nx, -ny
    ex, ey = -ny, nx
    if ex < 0:
        ex, ey = -ex, -ey

    def raw(p):
        return ((p[0] - cx) * ex + (p[1] - cy) * ey, (p[0] - cx) * nx + (p[1] - cy) * ny)

    def fit_y(name, lo=-20, hi=320):  # Y = a + b X for an east-west street
        ps = [raw(p) for p in streets[name]]
        ps = [p for p in ps if lo <= p[0] <= hi]
        n = len(ps)
        mx = sum(p[0] for p in ps) / n
        my = sum(p[1] for p in ps) / n
        b = sum((p[0] - mx) * (p[1] - my) for p in ps) / sum((p[0] - mx) ** 2 for p in ps)
        return my - b * mx, b

    def fit_x(name, lo=-60, hi=420):  # X = c + d Y for a north-south street
        ps = [raw(p) for p in streets[name]]
        ps = [p for p in ps if lo <= p[1] <= hi]
        n = len(ps)
        mx = sum(p[0] for p in ps) / n
        my = sum(p[1] for p in ps) / n
        d = sum((p[1] - my) * (p[0] - mx) for p in ps) / sum((p[1] - my) ** 2 for p in ps)
        return mx - d * my, d

    yx = fit_x('Yonge')
    dun = fit_y('Dundas')
    # Move the origin to Yonge & Dundas.
    oy = dun[0] + dun[1] * yx[0]
    ox = yx[0]

    def frame(p):
        x, y = raw(p)
        return x - ox, y - oy
    lines = {}
    for n in ('Dundas', 'Gould', 'Gerrard'):
        a, b = fit_y(n)
        lines[n] = (a + b * ox - oy, b)
    c, d = fit_x('Church')
    church = (c - ox + d * oy, d)
    Y = lambda n, X: lines[n][0] + lines[n][1] * X
    churchX = lambda yy: church[0] + church[1] * yy

    yonge_lot = HALF['Yonge']
    church_lot = lambda yy: churchX(yy) - HALF['Church']
    edges = {
        'south': (lambda X: Y('Dundas', X) + HALF['Dundas'], lambda X: Y('Gould', X) - HALF['Gould']),
        'north': (lambda X: Y('Gould', X) + HALF['Gould'], lambda X: Y('Gerrard', X) - HALF['Gerrard']),
    }

    def to_game(X, Yv):
        blk = 'south' if Yv < Y('Gould', X) else 'north'
        lo, hi = edges[blk]
        fy = (Yv - lo(X)) / (hi(X) - lo(X))
        fx = (X - yonge_lot) / (church_lot(Yv) - yonge_lot)
        z0, z1 = CAMPUS[blk]
        return CAMPUS['x0'] + fx * (CAMPUS['x1'] - CAMPUS['x0']), z0 + fy * (z1 - z0), blk, fx, fy

    def to_real(gx, gz):  # inverse of to_game, by fixed-point iteration
        blk = 'south' if gz > (CAMPUS['south'][1] + CAMPUS['north'][0]) / 2 else 'north'
        z0, z1 = CAMPUS[blk]
        fy = (gz - z0) / (z1 - z0)
        fx = (gx - CAMPUS['x0']) / (CAMPUS['x1'] - CAMPUS['x0'])
        X, Yv = 100.0, 100.0
        lo, hi = edges[blk]
        for _ in range(6):
            Yv = lo(X) + fy * (hi(X) - lo(X))
            X = yonge_lot + fx * (church_lot(Yv) - yonge_lot)
        return X, Yv

    print('street lines (Y = a + bX, metres from Yonge & Dundas):')
    for n, (a, b) in lines.items():
        print(f'  {n:8s} a={a:7.1f} b={b:+.3f}  at Yonge {a:6.1f}  at Church {a + b * 300:6.1f}')
    print(f'  Church  X = {church[0]:.1f} + {church[1]:+.3f} Y')

    # Buildings and parks as rings in the frame.
    items = []
    for e in els:
        t = e.get('tags', {})
        if 'building:part' in t and 'building' not in t:
            continue
        isb = 'building' in t
        isp = t.get('leisure') in ('park', 'garden') or t.get('landuse') == 'grass'
        if not (isb or isp):
            continue
        rings = []
        if e['type'] == 'way' and 'geometry' in e:
            rings = [[frame(m(p['lat'], p['lon'])) for p in e['geometry']]]
        elif e['type'] == 'relation':
            outer = [[m(p['lat'], p['lon']) for p in mm.get('geometry', [])] for mm in e.get('members', []) if mm.get('role') == 'outer']
            rings = [[frame(p) for p in r] for r in stitch(outer)]
        if not rings:
            continue
        name = t.get('name', '')
        h = num(t.get('height'))
        lv = num(t.get('building:levels'))
        metres = h or (lv * STOREY_M if lv else 10.0)
        kind = 'park' if not isb else SIGNATURE.get(name, 'church' if name in CHURCH else ('brick' if name in BRICK else 'generic'))
        xs = [p[0] for r in rings for p in r]
        ys = [p[1] for r in rings for p in r]
        items.append(dict(id=e['type'][0] + str(e['id']), name=name, kind=kind, rings=rings, m=metres,
                          levels=lv, box=(min(xs), min(ys), max(xs), max(ys))))

    # Sample the game's blocks on the grid.
    cells = {}  # item index -> set of (i, j)
    for blk in ('south', 'north'):
        z0, z1 = CAMPUS[blk]
        j0 = int(math.floor(min(z0, z1) / CELL))
        j1 = int(math.ceil(max(z0, z1) / CELL))
        for j in range(j0, j1):
            gz = (j + 0.5) * CELL
            if not (min(z0, z1) < gz < max(z0, z1)):
                continue
            for i in range(int(CAMPUS['x0'] // CELL), int(math.ceil(CAMPUS['x1'] / CELL))):
                gx = (i + 0.5) * CELL
                if not (CAMPUS['x0'] < gx < CAMPUS['x1']):
                    continue
                X, Yv = to_real(gx, gz)
                best, bestArea = None, None
                for k, it in enumerate(items):
                    b = it['box']
                    if not (b[0] <= X <= b[2] and b[1] <= Yv <= b[3]):
                        continue
                    if not point_in_rings((X, Yv), it['rings']):
                        continue
                    area = (b[2] - b[0]) * (b[3] - b[1])
                    rank = (it['kind'] == 'park', area)
                    if best is None or rank < bestArea:
                        best, bestArea = k, rank
                if best is not None:
                    cells.setdefault(best, set()).add((i, j))

    out = []
    for k, cs in cells.items():
        it = items[k]
        rects = []
        for (i0, j0, i1, j1) in largest_rects(cs, 2 if it['kind'] == 'park' else 4):
            r = (i0 * CELL, j0 * CELL, (i1 + 1) * CELL, (j1 + 1) * CELL)
            # Strips thinner than MIN_SIDE (a slanted edge's steps) go.
            if it['kind'] == 'park' or min(r[2] - r[0], r[3] - r[1]) >= MIN_SIDE:
                rects.append(r)
        if not rects:
            continue
        h = height_studs(it['m'])
        if it['kind'] in ('generic', 'brick', 'church'):
            # A tall building squeezed thin would be a needle: at most SLENDER
            # times its widest box's narrow side.
            side = max(min(r[2] - r[0], r[3] - r[1]) for r in rects)
            h = min(h, SLENDER * side)
        out.append(dict(it, rects=rects, h=round(h, 1), cells=len(cs)))
    out.sort(key=lambda o: (o['kind'] == 'park', -o['cells']))

    # Signature footprints (game bounding boxes) for World/TorontoLayout.
    sig = {}
    for o in out:
        if o['kind'] in ('slc', 'kerr', 'dcc', 'tenor'):
            b = sig.setdefault(o['kind'], [1e9, 1e9, -1e9, -1e9])
            for r in o['rects']:
                b[0], b[1], b[2], b[3] = min(b[0], r[0]), min(b[1], r[1]), max(b[2], r[2]), max(b[3], r[3])
    # East-west is squeezed to half scale here (Yonge to Church is 139 studs for
    # 276 m), so the two hand-built signature buildings take some width from
    # their neighbours (WIDEN, studs), and the 10 Dundas East block runs to the
    # Dundas and Yonge lot lines. Generic cells under a widened footprint go.
    for k, (side, extra) in WIDEN.items():
        if k in sig:
            b = sig[k]
            if side == 'east':
                b[2] += extra
            else:
                b[0] -= extra
    if 'tenor' in sig:
        sig['tenor'][3] = CAMPUS['south'][0]
    # Edges within 4 studs of a lot line go onto it (the street fronts).
    for b in sig.values():
        for k, line in ((0, CAMPUS['x0']), (2, CAMPUS['x1']), (1, CAMPUS['north'][1]), (3, CAMPUS['south'][0]),
                        (3, CAMPUS['north'][0]), (1, CAMPUS['south'][1])):
            if abs(b[k] - line) <= 4:
                b[k] = line
    for o in out:
        if o['kind'] in ('generic', 'brick', 'church'):
            keep = []
            for r in o['rects']:
                for k in ('slc', 'dcc', 'tenor', 'kerr'):
                    b = sig.get(k)
                    if b and r[0] < b[2] and r[2] > b[0] and r[1] < b[3] and r[3] > b[1]:
                        r = cut(r, b)
                        if r is None:
                            break
                if r is not None:
                    keep.append(r)
            o['rects'] = keep
    out = [o for o in out if o['rects']]
    print('signature footprints (minX, minZ, maxX, maxZ):')
    for k, b in sig.items():
        print(f'  {k:6s} {b}')

    write_lua(os.path.join(ROOT, 'src/server/World/Campus/Data.lua'), out, sig)
    draw(os.path.join(ROOT, 'docs/geo/campus-tmu.svg'), out)
    print(f'{len([o for o in out if o["kind"] != "park"])} buildings, {len([o for o in out if o["kind"] == "park"])} parks')
    for o in out:
        print(f'  {o["kind"]:8s} {o["h"]:6.1f} {len(o["rects"]):3d} rects  {o["name"] or o["id"]}')


def largest_rects(cells, min_cells):
    """Cover cells with rectangles, largest first (so a slanted edge becomes a
    few steps instead of hundreds of one-cell strips); leftovers smaller than
    min_cells are dropped. Returns (i0, j0, i1, j1) inclusive."""
    left = set(cells)
    out = []
    while left:
        i_lo = min(c[0] for c in left)
        i_hi = max(c[0] for c in left)
        j_lo = min(c[1] for c in left)
        j_hi = max(c[1] for c in left)
        heights = [0] * (i_hi - i_lo + 1)
        best = (0, None)
        for j in range(j_lo, j_hi + 1):
            for k in range(len(heights)):
                heights[k] = heights[k] + 1 if (i_lo + k, j) in left else 0
            stack = []  # largest rectangle in a histogram
            for k in range(len(heights) + 1):
                h = heights[k] if k < len(heights) else 0
                start = k
                while stack and stack[-1][1] >= h:
                    s0, sh = stack.pop()
                    area = sh * (k - s0)
                    if area > best[0]:
                        best = (area, (i_lo + s0, j - sh + 1, i_lo + k - 1, j))
                    start = s0
                stack.append((start, h))
        area, r = best
        if r is None or area < min_cells:
            break
        out.append(r)
        for jj in range(r[1], r[3] + 1):
            for ii in range(r[0], r[2] + 1):
                left.discard((ii, jj))
    return out


def cut(r, b):
    """r minus box b: the larger remaining side of r, or None."""
    opts = []
    if b[0] > r[0]:
        opts.append((r[0], r[1], min(r[2], b[0]), r[3]))
    if b[2] < r[2]:
        opts.append((max(r[0], b[2]), r[1], r[2], r[3]))
    if b[1] > r[1]:
        opts.append((r[0], r[1], r[2], min(r[3], b[1])))
    if b[3] < r[3]:
        opts.append((r[0], max(r[1], b[3]), r[2], r[3]))
    opts = [o for o in opts if o[2] - o[0] >= 2 * CELL and o[3] - o[1] >= 2 * CELL]
    if not opts:
        return None
    return max(opts, key=lambda o: (o[2] - o[0]) * (o[3] - o[1]))


def lua_str(s):
    return '"' + s.replace('\\', '\\\\').replace('"', '\\"') + '"'


def write_lua(path, out, sig):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    L = ['-- GENERATED by tools/geo/tmu_campus.py from OpenStreetMap data',
         '-- ((c) OpenStreetMap contributors, ODbL 1.0). Do not edit by hand: rerun the tool.',
         '-- The TMU campus blocks either side of Gould St (docs/TMU_CAMPUS.md).',
         '--   buildings[i] = { id, name, kind, h = top in studs, levels, rects = { {x0, z0, x1, z1}, ... } }',
         '--   kind: "slc", "kerr", "dcc", "tenor" are built by hand (World/Campus,',
         '--   World/DowntownLandmarks); "generic", "brick", "church" from these rects;',
         '--   "park" is lawn.',
         'return {',
         f'\tcampus = {{ x0 = {CAMPUS["x0"]}, x1 = {CAMPUS["x1"]}, south = {{ {CAMPUS["south"][0]}, {CAMPUS["south"][1]} }}, north = {{ {CAMPUS["north"][0]}, {CAMPUS["north"][1]} }} }},',
         '\tsignature = {']
    for k, b in sorted(sig.items()):
        L.append(f'\t\t{k} = {{ {b[0]:g}, {b[1]:g}, {b[2]:g}, {b[3]:g} }},')
    L.append('\t},')
    L.append('\tbuildings = {')
    for o in out:
        rects = ', '.join('{ %g, %g, %g, %g }' % r for r in o['rects'])
        lv = 'nil' if o['levels'] is None else ('%g' % o['levels'])
        L.append(f'\t\t{{ id = "{o["id"]}", name = {lua_str(o["name"])}, kind = "{o["kind"]}", h = {o["h"]:g}, levels = {lv}, rects = {{ {rects} }} }},')
    L.append('\t},')
    L.append('}')
    open(path, 'w').write('\n'.join(L) + '\n')


COLOURS = {'slc': '#4a8fd8', 'kerr': '#a8694a', 'dcc': '#8fa8bf', 'tenor': '#7a5aa8', 'generic': '#b8b4ac',
           'brick': '#b07050', 'church': '#c8b48a', 'park': '#8fbf6a'}


def draw(path, out):
    x0, x1 = 130, 290
    z0, z1 = -3405, -3165
    s = 3.0
    W, H = (x1 - x0) * s + 40, (z1 - z0) * s + 70
    X = lambda x: 20 + (x - x0) * s
    Z = lambda z: 50 + (z - z0) * s
    o = [f'<svg xmlns="http://www.w3.org/2000/svg" width="{W:.0f}" height="{H:.0f}" font-family="Helvetica,Arial" font-size="11">',
         f'<rect width="{W:.0f}" height="{H:.0f}" fill="#f4f2ee"/>',
         '<text x="20" y="22" font-size="15" font-weight="bold">TMU campus: Dundas (bottom) to Gerrard (top), Yonge (left) to Church (right)</text>',
         '<text x="20" y="38" fill="#555">Game studs. OSM buildings fitted per block; Gould St is the band across the middle. Data (c) OpenStreetMap contributors, ODbL.</text>']
    o.append(f'<rect x="{X(140):.1f}" y="{Z(-3287):.1f}" width="{139 * s:.1f}" height="{24 * s:.1f}" fill="#d8d0c0"/>')
    for ob in sorted(out, key=lambda q: q['kind'] != 'park'):
        for r in ob['rects']:
            o.append(f'<rect x="{X(r[0]):.1f}" y="{Z(r[1]):.1f}" width="{(r[2] - r[0]) * s:.1f}" height="{(r[3] - r[1]) * s:.1f}" fill="{COLOURS.get(ob["kind"], "#999")}" stroke="#555" stroke-width="0.3"/>')
    for ob in out:
        if ob['name'] and ob['kind'] != 'park' and ob['cells'] > 40:
            r = max(ob['rects'], key=lambda q: (q[2] - q[0]) * (q[3] - q[1]))
            o.append(f'<text x="{X((r[0] + r[2]) / 2):.1f}" y="{Z((r[1] + r[3]) / 2):.1f}" text-anchor="middle" font-size="9">{ob["name"][:26].replace("&", "&amp;")}</text>')
    o.append('</svg>')
    open(path, 'w').write('\n'.join(o))


if __name__ == '__main__':
    main()
