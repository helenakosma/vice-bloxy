#!/usr/bin/env python3
"""Real Toronto buildings -> in-game block data (docs/TORONTO_BLOCKS.md).

Reads OpenStreetMap buildings and building parts (Overpass JSON, (c) OpenStreetMap
contributors, ODbL 1.0) for one area of downtown and fits them into the game's
blocks. Writes:
  src/server/World/RealBlocks/Data/<Area>.lua   boxes the server builds (World/RealBlocks)
  docs/geo/blocks-<area>.svg                    overhead preview and a skyline elevation

Usage:
  python3 -I tools/geo/toronto_blocks.py --fetch CACHE_DIR   # download once (also needs
                                                              # waterfront_projection's cache)
  python3 -I tools/geo/toronto_blocks.py CACHE_DIR

How a building gets into the game (the in-game blocks are nothing like the real
ones: roads are four to five times wider than real, Bay-Yonge is stretched about
twice and University-Bay squeezed to a third, so true-size footprints can't fit):
  1. Street-grid frame: u metres east along the streets, v metres south along
     Yonge (the same frame as tools/geo/waterfront_projection.py).
  2. Each real block, lot line to lot line, maps linearly onto the in-game block,
     lot line to lot line (lot line = street centre + half the road + sidewalk).
     So every building stays in its block, on its frontage, in its order.
  3. Towers (40 m and up, or with raised parts) keep sane proportions: where the
     block is stretched much more one way than the other, the tower is narrowed
     about its own centre, leaving plaza around it.
  4. Low-rise buildings are sampled onto a 3-stud grid per block and merged into
     boxes of equal height and material, so slivers (a 6 m shopfront becomes 2
     studs) join their neighbours instead of becoming paper-thin parts.
  5. Heights: one curve for the whole map (HEIGHT_CURVE), steep for low buildings
     (a storey is about 10 studs, players fit through doors) and flatter for
     towers, so the tallest office tower stays under the CN Tower's pod as in
     reality (World/Districts/Toronto: the Needle's pod is at 330 studs).
"""
import json, math, os, sys, time, urllib.parse, urllib.request

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
sys.path.insert(0, HERE)
import waterfront_projection as W  # noqa: E402  (frame helpers and constants)

# ---------------------------------------------------------------------------
# The area. Streets: real centre lines are measured from OSM; in-game centres,
# road kinds and widths copy World/TorontoLayout and World/Roads.KINDS (the
# builder checks them again at runtime and refuses the area on a mismatch).
# ---------------------------------------------------------------------------
AREA = {
    'name': 'FinancialDistrict',
    'title': 'Financial District (Front-Queen, University-Yonge)',
    'bbox': '43.6395,-79.3935,43.6560,-79.3720',
    # name in OSM, in-game centre, road kind, real half right-of-way (m)
    'x_streets': [('University Avenue', -520, 'arterial', 30), ('Bay Street', -325, 'avenue', 10), ('Yonge Street', 100, 'yonge', 10)],
    'z_streets': [('Queen Street', -1616, 'arterial', 10), ('Richmond Street', -1508, 'street', 10), ('Adelaide Street', -1400, 'street', 10),
                  ('King Street', -1293, 'arterial', 10), ('Wellington Street', -1165, 'street', 10), ('Front Street', -1040, 'arterial', 13)],
    # Short in-game street names (for shopfront choice and the data file).
    'short': {'University Avenue': 'University Ave', 'Bay Street': 'Bay St', 'Yonge Street': 'Yonge St', 'Queen Street': 'Queen St',
              'Richmond Street': 'Richmond St', 'Adelaide Street': 'Adelaide St', 'King Street': 'King St',
              'Wellington Street': 'Wellington St', 'Front Street': 'Front St'},
}
ROAD_KINDS = {'arterial': (64, 10), 'avenue': (60, 10), 'street': (32, 8), 'yonge': (56, 12)}  # World/Roads.KINDS: width, walk

QUERIES = {
    'fd_buildings': '[out:json][timeout:180];(way["building"]({bb});relation["building"]({bb});way["building:part"]({bb});relation["building:part"]({bb}););out geom;',
    'fd_streets': '[out:json][timeout:120];way["highway"]["name"~"^(Front|Wellington|King|Adelaide|Richmond|Queen) Street (West|East)$|^(Yonge|Bay|York|Simcoe) Street$|^University Avenue$"]({bb});out geom;',
}

# Real metres -> studs, for heights (see the module docstring, step 5).
HEIGHT_CURVE = [(0, 0), (4, 13), (12, 38), (20, 56), (40, 88), (80, 138), (150, 200), (220, 248), (300, 292), (553, 536)]
TOWER_M = 40          # at or above this (or with raised parts) a building is a tower
ASPECT = 2.4          # how much more a tower may be stretched one way than the other
LOW_CELL = 3.0        # studs: the low-rise sampling grid
MIN_BOX = 3.0         # studs: boxes thinner than this are dropped
STOREY_M = 3.6

# Signature buildings: an architectural treatment (World/RealBlocks STYLES) by the
# building's OSM name. Only the look is borrowed; nothing in game shows the name.
SIGNATURE = [
    ('First Canadian Place', 'ribbed'),            # white marble piers, dark glass strips
    ('Toronto Dominion Bank Tower', 'mies'),       # black steel and bronze glass
    ('TD North Tower', 'mies'), ('TD South Tower', 'mies'), ('TD West Tower', 'mies'),
    ('Ernst & Young Tower', 'mies'), ('TD Centre', 'mies'),
    ('Royal Bank Plaza', 'gold'),                  # gold glass, sawtooth plan
    ('TD Canada Trust Tower', 'glass'), ('Bay Wellington Tower', 'glass'), ('Brookfield Place', 'glass'),
    ('Commerce Court West', 'steel'),              # stainless steel and glass
    ('Commerce Court North', 'deco'),              # 1931 limestone tower with setbacks
    ('Commerce Court', 'stone'),
    ('Scotia Plaza', 'granite'),                   # red granite, angled crown
    ('Fairmont Royal York', 'chateau'),            # stone hotel, copper roofs
    ('Royal York', 'chateau'),
]

def height_studs(m):
    c = HEIGHT_CURVE
    if m <= 0:
        return 0.0
    for (a, ya), (b, yb) in zip(c, c[1:]):
        if m <= b:
            return ya + (yb - ya) * (m - a) / (b - a)
    (a, ya), (b, yb) = c[-2], c[-1]
    return ya + (yb - ya) * (m - a) / (b - a)

def num(s):
    if s is None:
        return None
    try:
        return float(str(s).split()[0].replace(',', '.'))
    except (ValueError, IndexError):
        return None

# ---------------------------------------------------------------------------
# Geometry helpers
# ---------------------------------------------------------------------------
def point_in_rings(p, rings):
    x, y = p
    inside = False
    for ring in rings:
        n = len(ring)
        j = n - 1
        for i in range(n):
            xi, yi = ring[i]
            xj, yj = ring[j]
            if (yi > y) != (yj > y) and x < (xj - xi) * (y - yi) / (yj - yi) + xi:
                inside = not inside
            j = i
    return inside

def stitch(ways):
    """Join open member ways into closed rings."""
    rings, open_ = [], [list(w) for w in ways if len(w) > 1]
    while open_:
        ring = open_.pop()
        changed = True
        while ring[0] != ring[-1] and changed:
            changed = False
            for k, w in enumerate(open_):
                if w[0] == ring[-1]:
                    ring += w[1:]
                elif w[-1] == ring[-1]:
                    ring += w[::-1][1:]
                elif w[-1] == ring[0]:
                    ring = w[:-1] + ring
                elif w[0] == ring[0]:
                    ring = w[::-1][:-1] + ring
                else:
                    continue
                open_.pop(k)
                changed = True
                break
        if len(ring) >= 4:
            rings.append(ring)
    return rings

def merge_rects(cells):
    """cells: set of (i, j) -> list of (i0, j0, i1, j1) inclusive rectangles (greedy)."""
    rects = []
    left = set(cells)
    for (i, j) in sorted(cells, key=lambda c: (c[1], c[0])):
        if (i, j) not in left:
            continue
        i1 = i
        while (i1 + 1, j) in left:
            i1 += 1
        j1 = j
        while all((k, j1 + 1) in left for k in range(i, i1 + 1)):
            j1 += 1
        for jj in range(j, j1 + 1):
            for ii in range(i, i1 + 1):
                left.discard((ii, jj))
        rects.append((i, j, i1, j1))
    return rects

# ---------------------------------------------------------------------------
def fetch(cache):
    os.makedirs(cache, exist_ok=True)
    for name, q in QUERIES.items():
        q = q.format(bb=AREA['bbox'])
        for attempt in range(6):
            try:
                req = urllib.request.Request('https://overpass-api.de/api/interpreter', data=urllib.parse.urlencode({'data': q}).encode(),
                                             headers={'User-Agent': 'game-map-research/0.1'})
                body = urllib.request.urlopen(req, timeout=240).read()
                if body[:1] == b'{':
                    open(os.path.join(cache, name + '.json'), 'wb').write(body)
                    break
            except OSError:
                pass
            time.sleep(8 * (attempt + 1))
        else:
            sys.exit('Overpass is busy: try again later')

def main():
    if len(sys.argv) == 3 and sys.argv[1] == '--fetch':
        fetch(sys.argv[2])
        return
    cache = sys.argv[1]
    load = lambda n: json.load(open(os.path.join(cache, n + '.json')))['elements']
    m = lambda la, lo: ((lo - W.LON0) * W.KX, -(la - W.LAT0) * W.KZ)
    shore_streets = {}
    for e in load('streets_shore'):
        n = e['tags']['name'].replace(' West', '').replace(' East', '')
        shore_streets.setdefault(n, []).append([m(p['lat'], p['lon']) for p in e['geometry']])
    E, S = W.grid_axes(shore_streets)
    G = lambda la, lo: (lambda p: (p[0] * E[0] + p[1] * E[1], p[0] * S[0] + p[1] * S[1]))(m(la, lo))

    # Real street centres (medians over the area).
    pts = {}
    for e in load('fd_streets'):
        n = e['tags']['name'].replace(' West', '').replace(' East', '')
        pts.setdefault(n, []).extend(G(p['lat'], p['lon']) for p in e['geometry'])
    def median(vals):
        vals = sorted(vals)
        return vals[len(vals) // 2]
    xs, zs = [], []
    for name, gx, kind, half in AREA['x_streets']:
        u = median([p[0] for p in pts[name] if -900 < p[1] < 200])
        w, walk = ROAD_KINDS[kind]
        xs.append(dict(name=AREA['short'][name], u=u, x=gx, real_half=half, game_half=w / 2 + walk, kind=kind))
    for name, gz, kind, half in AREA['z_streets']:
        v = median([p[1] for p in pts[name] if -300 < p[0] < 450])
        w, walk = ROAD_KINDS[kind]
        zs.append(dict(name=AREA['short'][name], v=v, z=gz, real_half=half, game_half=w / 2 + walk, kind=kind))
    xs.sort(key=lambda s: s['x'])
    zs.sort(key=lambda s: s['z'])
    blocks = []
    for a, b in zip(xs, xs[1:]):
        for c, d in zip(zs, zs[1:]):
            blk = dict(u0=a['u'] + a['real_half'], u1=b['u'] - b['real_half'], v0=c['v'] + c['real_half'], v1=d['v'] - d['real_half'],
                       x0=a['x'] + a['game_half'], x1=b['x'] - b['game_half'], z0=c['z'] + c['game_half'], z1=d['z'] - d['game_half'],
                       w=a['name'], e=b['name'], n=c['name'], s=d['name'])
            blk['sx'] = (blk['x1'] - blk['x0']) / (blk['u1'] - blk['u0'])
            blk['sz'] = (blk['z1'] - blk['z0']) / (blk['v1'] - blk['v0'])
            blocks.append(blk)
    def block_of(u, v):
        for k, b in enumerate(blocks):
            if b['u0'] - 4 <= u <= b['u1'] + 4 and b['v0'] - 4 <= v <= b['v1'] + 4:
                return k
        return None
    mapx = lambda b, u: b['x0'] + (u - b['u0']) * b['sx']
    mapz = lambda b, v: b['z0'] + (v - b['v0']) * b['sz']

    # ---- Buildings and parts ---------------------------------------------------
    items = []
    for e in load('fd_buildings'):
        t = e.get('tags', {})
        if t.get('location') == 'underground' or (num(t.get('layer')) or 0) < 0 or t.get('building') in ('roof', 'no') or t.get('building:part') in ('roof', 'no'):
            continue
        if e['type'] == 'way':
            ring = [G(p['lat'], p['lon']) for p in e.get('geometry', [])]
            if len(ring) < 4 or ring[0] != ring[-1]:
                continue
            rings = [ring]
        else:
            outer = [[G(p['lat'], p['lon']) for p in mem['geometry']] for mem in e.get('members', []) if mem.get('geometry') and mem.get('role') == 'outer']
            inner = [[G(p['lat'], p['lon']) for p in mem['geometry']] for mem in e.get('members', []) if mem.get('geometry') and mem.get('role') == 'inner']
            rings = stitch(outer) + stitch(inner)
            if not rings:
                continue
        h = num(t.get('height'))
        lv = num(t.get('building:levels'))
        if h is None:
            h = lv * STOREY_M + 1 if lv else (12 if t.get('building') in ('retail', 'commercial') else 14)
        mh = num(t.get('min_height'))
        if mh is None:
            ml = num(t.get('building:min_level'))
            mh = ml * STOREY_M if ml else 0
        if h - mh < 1:
            continue
        allp = [p for r in rings for p in r]
        bb = (min(p[0] for p in allp), min(p[1] for p in allp), max(p[0] for p in allp), max(p[1] for p in allp))
        items.append(dict(id=('w' if e['type'] == 'way' else 'r') + str(e['id']), tags=t, rings=rings, h=h, mh=mh, levels=lv, bb=bb,
                          part='building:part' in t and 'building' not in t, c=((bb[0] + bb[2]) / 2, (bb[1] + bb[3]) / 2)))
    outlines = [i for i in items if not i['part']]
    parts = [i for i in items if i['part']]
    # Each part belongs to the outline containing its centre (the tallest such).
    units = {o['id']: dict(outline=o, parts=[]) for o in outlines}
    orphan = []
    for p in parts:
        owner = None
        for o in outlines:
            if o['bb'][0] <= p['c'][0] <= o['bb'][2] and o['bb'][1] <= p['c'][1] <= o['bb'][3] and point_in_rings(p['c'], o['rings']):
                if owner is None or o['h'] > owner['h']:
                    owner = o
        if owner:
            units[owner['id']]['parts'].append(p)
        else:
            orphan.append(p)
    for p in orphan:
        units[p['id']] = dict(outline=p, parts=[])

    def style_of(unit):
        o = unit['outline']
        name = o['tags'].get('name', '')
        for key, st in SIGNATURE:
            if key and name.startswith(key):
                return st
        t = o['tags']
        mat = (t.get('building:material') or t.get('building:facade:material') or '').lower()
        h = max([o['h']] + [p['h'] for p in unit['parts']])
        year = num((t.get('start_date') or '')[:4])
        if 'glass' in mat:
            return 'glass'
        if mat in ('brick',):
            return 'brick'
        if mat in ('stone', 'limestone', 'sandstone', 'granite', 'marble'):
            return 'stone'
        if mat in ('concrete', 'cement_block', 'plaster'):
            return 'concrete'
        if year and year < 1940:
            return 'stone' if h > 25 else 'brick'
        if h >= 60:
            return 'glass'
        if h < 20:
            return 'brick'
        return 'concrete' if int(''.join(c for c in o['id'] if c.isdigit())) % 2 else 'stone'

    buildings, low = [], {}
    stats = dict(towers=0, low=0, skipped=0)
    for uid, unit in units.items():
        o = unit['outline']
        k = block_of(*o['c'])
        if k is None:
            stats['skipped'] += 1
            continue
        b = blocks[k]
        pieces = unit['parts'] or [o]
        top = max(p['h'] for p in pieces)
        raised = any(p['mh'] > 0 for p in pieces)
        style = style_of(unit)
        if top >= TOWER_M or raised:
            # Real-shaped boxes: rasterise each piece at 2 m and merge. Tall pieces
            # are narrowed about the building's centre; low ones (podiums) keep the
            # block's plain linear fit, so they still fill their lot.
            boxes = []
            cx, cz = mapx(b, o['c'][0]), mapz(b, o['c'][1])
            fx = min(1.0, ASPECT * b['sz'] / b['sx'])
            fz = min(1.0, ASPECT * b['sx'] / b['sz'])

            def add_boxes(rings, bb, y0m, y1m, narrow, skip=None):
                r = 2.0
                u0, v0, u1, v1 = bb
                kx, kz = (fx, fz) if narrow else (1.0, 1.0)
                cells = set()
                for i in range(int((u1 - u0) / r) + 1):
                    for j in range(int((v1 - v0) / r) + 1):
                        q = (u0 + (i + 0.5) * r, v0 + (j + 0.5) * r)
                        if point_in_rings(q, rings) and not (skip and any(point_in_rings(q, sr) for sr in skip)):
                            cells.add((i, j))
                for (i0, j0, i1, j1) in merge_rects(cells):
                    x0 = cx + (mapx(b, u0 + i0 * r) - cx) * kx
                    x1 = cx + (mapx(b, u0 + (i1 + 1) * r) - cx) * kx
                    z0 = cz + (mapz(b, v0 + j0 * r) - cz) * kz
                    z1 = cz + (mapz(b, v0 + (j1 + 1) * r) - cz) * kz
                    x0, x1 = max(x0, b['x0']), min(x1, b['x1'])
                    z0, z1 = max(z0, b['z0']), min(z1, b['z1'])
                    if x1 - x0 >= MIN_BOX and z1 - z0 >= MIN_BOX:
                        boxes.append([x0, z0, x1, z1, height_studs(y0m), height_studs(y1m)])

            for p in pieces:
                add_boxes(p['rings'], p['bb'], p['mh'], p['h'], p['h'] >= TOWER_M)
            if unit['parts']:
                # The outline beyond its parts (often the podium, when only the
                # tower was modelled in 3D): as high as the lowest ground part.
                ground = [p['h'] for p in pieces if p['mh'] <= 0.5]
                podium = min(40.0, max(8.0, min(ground) if ground else 18.0))
                add_boxes(o['rings'], o['bb'], 0, podium, False, skip=[p['rings'] for p in pieces])
            boxes = simplify_boxes(boxes)
            if boxes:
                lv = o['levels'] or max((p['levels'] or 0) for p in pieces) or round(top / STOREY_M)
                buildings.append(dict(id=uid, ref=o['tags'].get('name'), style=style, levels=int(lv), block=k, boxes=boxes, top_m=top))
                stats['towers'] += 1
        else:
            low.setdefault(k, []).append(dict(unit=unit, style=style, h=top))

    # Low-rise: sample a 3-stud grid per block; each cell takes the building found
    # there (tallest if several), unless a tower box already covers it.
    for k, lst in low.items():
        b = blocks[k]
        towers = [bx for bd in buildings if bd['block'] == k for bx in bd['boxes'] if bx[4] < 1]
        nx = max(1, round((b['x1'] - b['x0']) / LOW_CELL))
        nz = max(1, round((b['z1'] - b['z0']) / LOW_CELL))
        cw, cd = (b['x1'] - b['x0']) / nx, (b['z1'] - b['z0']) / nz
        groups = {}
        for i in range(nx):
            for j in range(nz):
                x, z = b['x0'] + (i + 0.5) * cw, b['z0'] + (j + 0.5) * cd
                if any(t[0] <= x <= t[2] and t[1] <= z <= t[3] for t in towers):
                    continue
                u, v = b['u0'] + (x - b['x0']) / b['sx'], b['v0'] + (z - b['z0']) / b['sz']
                best = None
                for it in lst:
                    o = it['unit']['outline']
                    if o['bb'][0] <= u <= o['bb'][2] and o['bb'][1] <= v <= o['bb'][3] and point_in_rings((u, v), o['rings']):
                        if best is None or it['h'] > best['h']:
                            best = it
                if best:
                    storeys = max(1, round(best['h'] / STOREY_M))
                    groups.setdefault((storeys, best['style']), set()).add((i, j))
        for (storeys, style), cells in groups.items():
            for (i0, j0, i1, j1) in merge_rects(cells):
                x0, x1 = b['x0'] + i0 * cw, b['x0'] + (i1 + 1) * cw
                z0, z1 = b['z0'] + j0 * cd, b['z0'] + (j1 + 1) * cd
                if x1 - x0 >= MIN_BOX and z1 - z0 >= MIN_BOX:
                    hm = storeys * STOREY_M + 1
                    buildings.append(dict(id='low%d_%d_%d' % (k, i0, j0), ref=None, style=style, levels=storeys, block=k,
                                          boxes=[[x0, z0, x1, z1, 0.0, height_studs(hm)]], top_m=hm))
                    stats['low'] += 1

    # Faces on a street: a box side within 1.5 studs of the block's lot line.
    for bd in buildings:
        b = blocks[bd['block']]
        for bx in bd['boxes']:
            f = ''
            if bx[4] < 1:
                f += 'N' if bx[1] <= b['z0'] + 1.5 else ''
                f += 'S' if bx[3] >= b['z1'] - 1.5 else ''
                f += 'W' if bx[0] <= b['x0'] + 1.5 else ''
                f += 'E' if bx[2] >= b['x1'] - 1.5 else ''
            bx.append(f)

    name = AREA['name']
    out_lua = os.path.join(ROOT, 'src/server/World/RealBlocks/Data/%s.lua' % name)
    write_lua(out_lua, xs, zs, blocks, buildings)
    draw(os.path.join(ROOT, 'docs/geo/blocks-%s.svg' % name.lower()), blocks, buildings, xs, zs)
    nboxes = sum(len(bd['boxes']) for bd in buildings)
    print('%s: %d buildings (%d towers, %d low-rise boxes), %d boxes, %d outside the area' % (name, len(buildings), stats['towers'], stats['low'], nboxes, stats['skipped']))
    for b in blocks:
        print('  block %-14s-%-14s x %5.0f..%5.0f  z %6.0f..%6.0f  scale x %.2f z %.2f' % (b['n'], b['s'], b['x0'], b['x1'], b['z0'], b['z1'], b['sx'], b['sz']))
    for bd in sorted(buildings, key=lambda d: -d['top_m'])[:16]:
        print('  %-34s %-8s %5.0f m -> %4.0f studs, %d boxes' % (bd['ref'] or bd['id'], bd['style'], bd['top_m'], max(x[5] for x in bd['boxes']), len(bd['boxes'])))

def simplify_boxes(boxes):
    """Drop boxes inside another box of the same building, and merge equal-height
    neighbours that share a whole side."""
    out = []
    for i, a in enumerate(boxes):
        if any(j != i and b[0] <= a[0] + 0.01 and b[1] <= a[1] + 0.01 and b[2] >= a[2] - 0.01 and b[3] >= a[3] - 0.01 and b[4] <= a[4] + 0.01 and b[5] >= a[5] - 0.01
               and (b != a or j < i) for j, b in enumerate(boxes)):
            continue
        out.append(list(a))
    merged = True
    while merged:
        merged = False
        for i in range(len(out)):
            for j in range(i + 1, len(out)):
                a, b = out[i], out[j]
                if abs(a[4] - b[4]) > 0.5 or abs(a[5] - b[5]) > 0.5:
                    continue
                if abs(a[0] - b[0]) < 0.5 and abs(a[2] - b[2]) < 0.5 and (abs(a[3] - b[1]) < 0.5 or abs(b[3] - a[1]) < 0.5):
                    out[i] = [a[0], min(a[1], b[1]), a[2], max(a[3], b[3]), a[4], max(a[5], b[5])]
                elif abs(a[1] - b[1]) < 0.5 and abs(a[3] - b[3]) < 0.5 and (abs(a[2] - b[0]) < 0.5 or abs(b[2] - a[0]) < 0.5):
                    out[i] = [min(a[0], b[0]), a[1], max(a[2], b[2]), a[3], a[4], max(a[5], b[5])]
                else:
                    continue
                out.pop(j)
                merged = True
                break
            if merged:
                break
    return out

def write_lua(path, xs, zs, blocks, buildings):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    r1 = lambda v: ('%.1f' % v).rstrip('0').rstrip('.')
    L = []
    L.append('-- GENERATED by tools/geo/toronto_blocks.py: do not edit by hand (docs/TORONTO_BLOCKS.md).')
    L.append('-- %s.' % AREA['title'])
    L.append('-- Derived from OpenStreetMap data (c) OpenStreetMap contributors, ODbL 1.0,')
    L.append('-- https://www.openstreetmap.org/copyright. This file is a derived database under the ODbL.')
    L.append('--')
    L.append('-- streets: the in-game streets this data was fitted to (World/RealBlocks checks them).')
    L.append('-- blocks: in-game lot rectangles. buildings: { id, ref = OSM name (reference only,')
    L.append('-- never shown), style, levels, block, boxes = { { x0, z0, x1, z1, y0, y1, faces }, ... } }')
    L.append('-- with faces = the box sides on a street (N, S, W, E). Studs.')
    L.append('return {')
    L.append('\tname = "%s",' % AREA['name'])
    L.append('\tstreets = {')
    for s in xs:
        L.append('\t\t{ name = "%s", axis = "x", at = %s, kind = "%s", lot = %s },' % (s['name'], r1(s['x']), s['kind'], r1(s['game_half'])))
    for s in zs:
        L.append('\t\t{ name = "%s", axis = "z", at = %s, kind = "%s", lot = %s },' % (s['name'], r1(s['z']), s['kind'], r1(s['game_half'])))
    L.append('\t},')
    L.append('\tblocks = {')
    for b in blocks:
        L.append('\t\t{ minX = %s, maxX = %s, minZ = %s, maxZ = %s, n = "%s", s = "%s", w = "%s", e = "%s" },' % (r1(b['x0']), r1(b['x1']), r1(b['z0']), r1(b['z1']), b['n'], b['s'], b['w'], b['e']))
    L.append('\t},')
    L.append('\tbuildings = {')
    for bd in sorted(buildings, key=lambda d: (d['block'], d['id'])):
        ref = ('"%s"' % bd['ref'].replace('"', "'")) if bd['ref'] else 'nil'
        boxes = ', '.join('{ %s, "%s" }' % (', '.join(r1(v) for v in bx[:6]), bx[6]) for bx in bd['boxes'])
        L.append('\t\t{ id = "%s", ref = %s, style = "%s", levels = %d, block = %d, boxes = { %s } },' % (bd['id'], ref, bd['style'], bd['levels'], bd['block'] + 1, boxes))
    L.append('\t},')
    L.append('}')
    open(path, 'w').write('\n'.join(L) + '\n')

COLOURS = {'glass': '#6f8fa3', 'mies': '#2b2b2e', 'ribbed': '#e6e4dc', 'gold': '#c9a447', 'steel': '#b8bcc2', 'deco': '#cdbf9e',
           'stone': '#bfb3a0', 'granite': '#8a3a33', 'chateau': '#b59f7c', 'concrete': '#a5a49f', 'brick': '#9c5a44'}

def draw(path, blocks, buildings, xs, zs):
    from html import escape
    x0, x1 = min(b['x0'] for b in blocks) - 70, max(b['x1'] for b in blocks) + 70
    z0, z1 = min(b['z0'] for b in blocks) - 70, max(b['z1'] for b in blocks) + 70
    P = 1.2
    PW, PH = (x1 - x0) * P, (z1 - z0) * P
    # Skyline: looking north from the lake, x across, height up.
    SKY_H = 420
    Wd, Hd = PW + 40, PH + 90 + SKY_H + 70
    o = ['<svg xmlns="http://www.w3.org/2000/svg" width="%d" height="%d" viewBox="0 0 %d %d" font-family="Helvetica, Arial, sans-serif">' % (Wd, Hd, Wd, Hd),
         '<rect width="100%" height="100%" fill="#fff"/>']
    sx = lambda x: 20 + (x - x0) * P
    sz = lambda z: 60 + (z - z0) * P
    o.append('<text x="20" y="26" font-size="17" font-weight="bold">%s</text>' % escape('Real buildings fitted to the in-game blocks · ' + AREA['title']))
    o.append('<text x="20" y="45" font-size="12" fill="#555">%s</text>' % escape('Overhead (north up, studs) and a skyline seen from the south. Colours are the building treatments. Generated by tools/geo/toronto_blocks.py.'))
    o.append('<rect x="20" y="60" width="%.1f" height="%.1f" fill="#d9d6cf"/>' % (PW, PH))
    for b in blocks:
        o.append('<rect x="%.1f" y="%.1f" width="%.1f" height="%.1f" fill="#eeebe4" stroke="#bbb"/>' % (sx(b['x0']), sz(b['z0']), (b['x1'] - b['x0']) * P, (b['z1'] - b['z0']) * P))
    order = sorted(((bx, bd) for bd in buildings for bx in bd['boxes']), key=lambda t: t[0][5])
    for bx, bd in order:
        shade = max(0.45, 1 - bx[5] / 600)
        o.append('<rect x="%.1f" y="%.1f" width="%.1f" height="%.1f" fill="%s" fill-opacity="%.2f" stroke="#333" stroke-width="0.4"/>' % (
            sx(bx[0]), sz(bx[1]), (bx[2] - bx[0]) * P, (bx[3] - bx[1]) * P, COLOURS.get(bd['style'], '#999'), shade))
    for s in xs:
        o.append('<text x="%.1f" y="%.1f" font-size="11" text-anchor="middle" fill="#444">%s</text>' % (sx(s['x']), 56 + PH + 14, escape(s['name'])))
    for s in zs:
        o.append('<text x="%.1f" y="%.1f" font-size="11" fill="#444">%s</text>' % (sx(x0) + 3, sz(s['z']) + 4, escape(s['name'])))
    for bd in buildings:
        if bd['ref'] and bd['top_m'] >= 90:
            bx = max(bd['boxes'], key=lambda b: b[5])
            o.append('<text x="%.1f" y="%.1f" font-size="9" text-anchor="middle" paint-order="stroke" stroke="#fff" stroke-width="2.5">%s</text>' % (
                sx((bx[0] + bx[2]) / 2), sz((bx[1] + bx[3]) / 2) + 3, escape(bd['ref'])))
    # Skyline.
    base = 60 + PH + 60 + SKY_H
    k = SKY_H / 560
    o.append('<text x="20" y="%.1f" font-size="12" font-weight="bold">Skyline from the south (heights in studs; the CN Tower stand-in is 536, its pod 330)</text>' % (60 + PH + 45))
    o.append('<line x1="20" y1="%.1f" x2="%.1f" y2="%.1f" stroke="#999"/>' % (base, 20 + PW, base))
    for y in (100, 200, 300, 400, 500):
        o.append('<line x1="20" y1="%.1f" x2="%.1f" y2="%.1f" stroke="#eee"/><text x="22" y="%.1f" font-size="9" fill="#999">%d</text>' % (base - y * k, 20 + PW, base - y * k, base - y * k - 2, y))
    o.append('<line x1="20" y1="%.1f" x2="%.1f" y2="%.1f" stroke="#c0392b" stroke-dasharray="4 3"/>' % (base - 330 * k, 20 + PW, base - 330 * k))
    for bx, bd in sorted(((bx, bd) for bd in buildings for bx in bd['boxes']), key=lambda t: -t[0][3]):
        o.append('<rect x="%.1f" y="%.1f" width="%.1f" height="%.1f" fill="%s" stroke="#333" stroke-width="0.3"/>' % (
            sx(bx[0]), base - bx[5] * k, (bx[2] - bx[0]) * P, (bx[5] - bx[4]) * k, COLOURS.get(bd['style'], '#999')))
    o.append('<text x="20" y="%.1f" font-size="11" fill="#555">%s</text>' % (Hd - 12, escape('Building data © OpenStreetMap contributors, ODbL 1.0 (openstreetmap.org/copyright).')))
    o.append('</svg>')
    open(path, 'w').write('\n'.join(o))

if __name__ == '__main__':
    main()
