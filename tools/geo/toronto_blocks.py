#!/usr/bin/env python3
"""Real Toronto buildings -> in-game block data (docs/TORONTO_BLOCKS.md).

Reads OpenStreetMap buildings and building parts (Overpass JSON, (c) OpenStreetMap
contributors, ODbL 1.0) for one area of downtown and fits them into the game's
blocks. Writes:
  src/server/World/RealBlocks/Data/<Area>.lua   boxes the server builds (World/RealBlocks)
  docs/geo/blocks-<area>.svg                    overhead preview and a skyline elevation

Usage (AREA: a key of AREAS; none means all):
  python3 -I tools/geo/toronto_blocks.py --fetch CACHE_DIR [AREA ...]   # download once
  python3 -I tools/geo/toronto_blocks.py CACHE_DIR [AREA ...]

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
AREAS = {
    'FinancialDistrict': {
        'key': 'fd',
        'title': 'Financial District (Front-Queen, University-Yonge)',
        'bbox': '43.6395,-79.3935,43.6560,-79.3720',
        'streets_re': '^(Front|Wellington|King|Adelaide|Richmond|Queen) Street (West|East)$|^(Yonge|Bay|York|Simcoe) Street$|^University Avenue$',
        # Where along the other axis a street's centre line is measured (u, v metres).
        'u_span': (-300, 450), 'v_span': (-900, 200),
        # name in OSM, in-game centre, road kind, real half right-of-way (m)
        'x_streets': [('University Avenue', -520, 'arterial', 30), ('Bay Street', -325, 'avenue', 10), ('Yonge Street', 100, 'yonge', 10)],
        'z_streets': [('Queen Street', -4819, 'arterial', 10), ('Richmond Street', -4543, 'street', 10), ('Adelaide Street', -4063, 'street', 10),
                      ('King Street', -3585, 'arterial', 10), ('Wellington Street', -3085, 'street', 10), ('Front Street', -2702, 'arterial', 13)],
    },
    'StLawrence': {
        'key': 'stl',
        'title': 'St Lawrence (Front-Queen, Yonge-Jarvis)',
        'bbox': '43.6440,-79.3800,43.6565,-79.3690',
        'streets_re': '^(Front|Wellington|King|Adelaide|Richmond|Queen) Street (West|East)$|^(Yonge|Church|Jarvis) Street$',
        'u_span': (-50, 800), 'v_span': (-900, 200),
        # Real lot lines per block column: Front St East runs diagonally (it meets
        # Wellington at Church), and Wellington ends at Church, so east of Church the
        # in-game Wellington is a virtual line through the real King-Front block.
        'columns': True,
        'parks': True,  # leisure=park/garden inside blocks become lawns (St James Park, Berczy Park)
        'retail': ['Yonge St', 'King St', 'Queen St', 'Front St', 'Church St'],
        'x_streets': [('Yonge Street', 100, 'yonge', 10), ('Church Street', 1084, 'street', 10), ('Jarvis Street', 1803, 'street', 13)],
        'z_streets': [('Queen Street', -4819, 'arterial', 10), ('Richmond Street', -4543, 'street', 10), ('Adelaide Street', -4063, 'street', 10),
                      ('King Street', -3585, 'arterial', 10), ('Wellington Street', -3085, 'street', 10), ('Front Street', -2702, 'arterial', 13)],
    },
}
SHORT = {'University Avenue': 'University Ave', 'Bay Street': 'Bay St', 'Yonge Street': 'Yonge St', 'Queen Street': 'Queen St',
         'Richmond Street': 'Richmond St', 'Adelaide Street': 'Adelaide St', 'King Street': 'King St',
         'Wellington Street': 'Wellington St', 'Front Street': 'Front St', 'Church Street': 'Church St', 'Jarvis Street': 'Jarvis St'}
AREA = None  # the area being generated (main sets it)
ROAD_KINDS = {'arterial': (64, 10), 'avenue': (60, 10), 'street': (32, 8), 'yonge': (56, 12)}  # World/Roads.KINDS: width, walk

QUERIES = {
    'buildings': '[out:json][timeout:180];(way["building"]({bb});relation["building"]({bb});way["building:part"]({bb});relation["building:part"]({bb}););out geom;',
    'streets': '[out:json][timeout:120];way["highway"]["name"~"{re}"]({bb});out geom;',
    'parks': '[out:json][timeout:120];(way["leisure"~"^(park|garden)$"]({bb});relation["leisure"~"^(park|garden)$"]({bb}););out geom;',
}

# Real metres -> studs, for heights (see the module docstring, step 5).
HEIGHT_CURVE = [(0, 0), (4, 13), (12, 38), (20, 56), (40, 88), (80, 138), (150, 200), (220, 248), (300, 292), (553, 536)]
TOWER_M = 40          # at or above this (or with raised parts) a building is a tower
ASPECT = 2.4          # how much more a tower may be stretched one way than the other
LOW_CELL = 3.0        # studs: the low-rise sampling grid
MIN_BOX = 3.0         # studs: boxes thinner than this are dropped
STOREY_M = 3.6
MIN_DEPTH = 12.0      # m: the shallowest a real block may get (a wedge's point, columns mode)
SPIRES = ('pyramidal', 'spire', 'cone')  # roof shapes drawn as a tapering spire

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
    # St Lawrence
    ('Gooderham Building', 'victorian'),           # 1892 red-brick flatiron, copper roof
    ('Confederation Life Building', 'victorian'),  # 1892 Romanesque, turrets
    ('St. Lawrence Hall', 'chateau'),              # 1851 stone hall, copper cupola
    ('Cathedral Church of St. James', 'gothic'),   # buff brick, green spire
    ('Metropolitan United Church', 'gothic'),
]
WORSHIP = ('church', 'cathedral', 'chapel')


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

def ring_area(ring):
    return abs(sum(a[0] * b[1] - b[0] * a[1] for a, b in zip(ring, ring[1:]))) / 2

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
def overpass(q, path):
    for attempt in range(6):
        try:
            req = urllib.request.Request('https://overpass-api.de/api/interpreter', data=urllib.parse.urlencode({'data': q}).encode(),
                                         headers={'User-Agent': 'game-map-research/0.1'})
            body = urllib.request.urlopen(req, timeout=240).read()
            if body[:1] == b'{':
                open(path, 'wb').write(body)
                return
        except OSError:
            pass
        time.sleep(8 * (attempt + 1))
    sys.exit('Overpass is busy: try again later')

def fetch(cache, areas):
    os.makedirs(cache, exist_ok=True)
    shore = os.path.join(cache, 'streets_shore.json')
    if not os.path.exists(shore):
        overpass(W.QUERIES['streets_shore'], shore)
    for a in areas:
        for name, q in QUERIES.items():
            overpass(q.replace('{bb}', a['bbox']).replace('{re}', a['streets_re']), os.path.join(cache, '%s_%s.json' % (a['key'], name)))

def main():
    args = sys.argv[1:]
    doFetch = bool(args) and args[0] == '--fetch'
    if doFetch:
        args = args[1:]
    if not args or any(a not in AREAS for a in args[1:]):
        sys.exit('usage: toronto_blocks.py [--fetch] CACHE_DIR [%s ...]' % ' | '.join(AREAS))
    names = args[1:] or list(AREAS)
    if doFetch:
        fetch(args[0], [AREAS[n] for n in names])
        return
    global AREA
    for n in names:
        AREA = dict(AREAS[n], name=n)
        generate(args[0])

# A block's real lot lines at u (its north and south edges).
def V0(b, u):
    p, q, half = b['nl']
    return p + q * u + half

def V1(b, u):
    p, q, half = b['sl']
    return max(p + q * u - half, V0(b, u) + MIN_DEPTH)

def SZ(b, u):
    return (b['z1'] - b['z0']) / (V1(b, u) - V0(b, u))

def generate(cache):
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
    for e in load(AREA['key'] + '_streets'):
        n = e['tags']['name'].replace(' West', '').replace(' East', '')
        pts.setdefault(n, []).extend(G(p['lat'], p['lon']) for p in e['geometry'])
    def median(vals):
        vals = sorted(vals)
        return vals[len(vals) // 2]
    xs, zs = [], []
    for name, gx, kind, half in AREA['x_streets']:
        u = median([p[0] for p in pts[name] if AREA['v_span'][0] < p[1] < AREA['v_span'][1]])
        w, walk = ROAD_KINDS[kind]
        xs.append(dict(name=SHORT[name], u=u, x=gx, real_half=half, game_half=w / 2 + walk, kind=kind))
    for name, gz, kind, half in AREA['z_streets']:
        v = median([p[1] for p in pts[name] if AREA['u_span'][0] < p[0] < AREA['u_span'][1]])
        w, walk = ROAD_KINDS[kind]
        zs.append(dict(name=SHORT[name], osm=name, v=v, z=gz, real_half=half, game_half=w / 2 + walk, kind=kind))
    xs.sort(key=lambda s: s['x'])
    zs.sort(key=lambda s: s['z'])
    # Real centre line of each east-west street in each block column: v = p + q u.
    # Plain areas use the street's median (q = 0). In columns mode the line is
    # fitted to the street inside the column; a street the column lacks (an
    # in-game street with no real one there) is a virtual line placed between its
    # neighbours as in game, with no road width.
    cols = list(zip(xs, xs[1:]))
    lines = {}
    for ci, (a, b) in enumerate(cols):
        for si, st in enumerate(zs):
            if not AREA.get('columns'):
                lines[si, ci] = (st['v'], 0.0, st['real_half'])
                continue
            lo, hi = a['u'] + 5, b['u'] - 5
            ps = [p for p in pts[st['osm']] if lo < p[0] < hi]
            if ps and max(p[0] for p in ps) - min(p[0] for p in ps) >= 0.4 * (hi - lo):
                mu, mv = sum(p[0] for p in ps) / len(ps), sum(p[1] for p in ps) / len(ps)
                suu = sum((p[0] - mu) ** 2 for p in ps)
                q = sum((p[0] - mu) * (p[1] - mv) for p in ps) / suu if suu > 0 else 0.0
                lines[si, ci] = (mv - q * mu, q, st['real_half'])
            else:
                lines[si, ci] = None
        for si in range(len(zs)):
            if lines[si, ci] is None:
                i0 = max(i for i in range(si) if lines[i, ci] is not None)
                i1 = min(i for i in range(si + 1, len(zs)) if lines[i, ci] is not None)
                t = (zs[si]['z'] - zs[i0]['z']) / (zs[i1]['z'] - zs[i0]['z'])
                (p0, q0, _), (p1, q1, _) = lines[i0, ci], lines[i1, ci]
                lines[si, ci] = (p0 + t * (p1 - p0), q0 + t * (q1 - q0), 0.0)
                print('  virtual line: %s between %s and %s' % (zs[si]['name'], a['name'], b['name']))
    blocks = []
    for ci, (a, b) in enumerate(cols):
        for si in range(len(zs) - 1):
            c, d = zs[si], zs[si + 1]
            blk = dict(u0=a['u'] + a['real_half'], u1=b['u'] - b['real_half'], nl=lines[si, ci], sl=lines[si + 1, ci],
                       x0=a['x'] + a['game_half'], x1=b['x'] - b['game_half'], z0=c['z'] + c['game_half'], z1=d['z'] - d['game_half'],
                       w=a['name'], e=b['name'], n=c['name'], s=d['name'])
            blk['sx'] = (blk['x1'] - blk['x0']) / (blk['u1'] - blk['u0'])
            blk['sz'] = SZ(blk, (blk['u0'] + blk['u1']) / 2)
            blocks.append(blk)
    def block_of(u, v):
        for k, b in enumerate(blocks):
            if b['u0'] - 4 <= u <= b['u1'] + 4 and V0(b, u) - 4 <= v <= V1(b, u) + 4:
                return k
        return None
    mapx = lambda b, u: b['x0'] + (u - b['u0']) * b['sx']
    mapz = lambda b, u, v: b['z0'] + (v - V0(b, u)) * SZ(b, u)
    # In-game point -> real point, inside block b.
    def unmap(b, x, z):
        u = b['u0'] + (x - b['x0']) / b['sx']
        return u, V0(b, u) + (z - b['z0']) / SZ(b, u)

    # ---- Buildings and parts ---------------------------------------------------
    items = []
    for e in load(AREA['key'] + '_buildings'):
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
        rh = num(t.get('roof:height'))
        spire = min(rh, h - mh) if t.get('roof:shape') in SPIRES and rh and rh >= 3 else 0
        items.append(dict(id=('w' if e['type'] == 'way' else 'r') + str(e['id']), tags=t, rings=rings, h=h, mh=mh, levels=lv, bb=bb, spire=spire,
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
        if t.get('building') in WORSHIP:
            return 'gothic'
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
            boxes, spires = [], []
            cx, cz = mapx(b, o['c'][0]), mapz(b, o['c'][0], o['c'][1])
            bsz = SZ(b, o['c'][0])
            fx = min(1.0, ASPECT * bsz / b['sx'])
            fz = min(1.0, ASPECT * b['sx'] / bsz)

            def add_boxes(rings, bb, y0m, y1m, narrow, skip=None, out=boxes):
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
                    um = u0 + (i0 + i1 + 1) * r / 2
                    x0 = cx + (mapx(b, u0 + i0 * r) - cx) * kx
                    x1 = cx + (mapx(b, u0 + (i1 + 1) * r) - cx) * kx
                    z0 = cz + (mapz(b, um, v0 + j0 * r) - cz) * kz
                    z1 = cz + (mapz(b, um, v0 + (j1 + 1) * r) - cz) * kz
                    x0, x1 = max(x0, b['x0']), min(x1, b['x1'])
                    z0, z1 = max(z0, b['z0']), min(z1, b['z1'])
                    if x1 - x0 >= MIN_BOX and z1 - z0 >= MIN_BOX:
                        out.append([x0, z0, x1, z1, height_studs(y0m), height_studs(y1m)])

            def add_min_box(p, y0m, y1m, out):
                # A piece too small for the raster (a church tower on a shallow
                # block): its mapped bounding box, grown to the smallest box kept.
                kx, kz = (fx, fz) if p['h'] >= TOWER_M else (1.0, 1.0)
                pc = ((p['bb'][0] + p['bb'][2]) / 2, (p['bb'][1] + p['bb'][3]) / 2)
                px = cx + (mapx(b, pc[0]) - cx) * kx
                pz = cz + (mapz(b, pc[0], pc[1]) - cz) * kz
                hw = max((p['bb'][2] - p['bb'][0]) * b['sx'] * kx, MIN_BOX + 0.5) / 2
                hd = max((p['bb'][3] - p['bb'][1]) * SZ(b, pc[0]) * kz, MIN_BOX + 0.5) / 2
                px = min(max(px, b['x0'] + hw), b['x1'] - hw)
                pz = min(max(pz, b['z0'] + hd), b['z1'] - hd)
                out.append([px - hw, pz - hd, px + hw, pz + hd, height_studs(y0m), height_studs(y1m)])

            def piece(p, y0m, y1m, out, small):
                if small:
                    add_min_box(p, y0m, y1m, out)
                else:
                    add_boxes(p['rings'], p['bb'], y0m, y1m, p['h'] >= TOWER_M, out=out)

            def mapped_min(p):
                kx, kz = (fx, fz) if p['h'] >= TOWER_M else (1.0, 1.0)
                return min((p['bb'][2] - p['bb'][0]) * b['sx'] * kx, (p['bb'][3] - p['bb'][1]) * bsz * kz)

            # Fragmented: a building of many small parts (a church) would lose most
            # of them. Its whole outline becomes the body, at the parts' mean
            # height, and only the pieces standing above that (towers, spires,
            # pinnacles) are added on top.
            small_area = sum(ring_area(p['rings'][0]) for p in unit['parts'] if mapped_min(p) < 2 * MIN_BOX)
            if unit['parts'] and small_area > 0.3 * ring_area(o['rings'][0]):
                ground = [p for p in unit['parts'] if p['mh'] <= 0.5]
                wsum = sum(ring_area(p['rings'][0]) for p in ground) or 1
                body_h = min(40.0, max(6.0, sum(ring_area(p['rings'][0]) * (p['h'] - p['spire']) for p in ground) / wsum))
                add_boxes(o['rings'], o['bb'], 0, body_h, False)
                for p in unit['parts']:
                    if p['h'] <= body_h * 1.25:
                        continue
                    small = mapped_min(p) < 2 * MIN_BOX
                    eaves = p['h'] - p['spire']
                    if eaves - p['mh'] >= 1:
                        piece(p, p['mh'], eaves, boxes, small)
                    if p['spire']:
                        piece(p, eaves, p['h'], spires, small)
                pieces = []
            for p in pieces:
                if p['spire']:
                    # A pointed roof: the body up to the eaves, then a spire box
                    # the builder tapers ("^").
                    eaves = p['h'] - p['spire']
                    if eaves - p['mh'] >= 1:
                        add_boxes(p['rings'], p['bb'], p['mh'], eaves, p['h'] >= TOWER_M)
                    add_boxes(p['rings'], p['bb'], eaves, p['h'], p['h'] >= TOWER_M, out=spires)
                else:
                    add_boxes(p['rings'], p['bb'], p['mh'], p['h'], p['h'] >= TOWER_M)
            if unit['parts'] and pieces:
                # The outline beyond its parts (often the podium, when only the
                # tower was modelled in 3D): as high as the lowest ground part.
                ground = [p['h'] for p in pieces if p['mh'] <= 0.5]
                podium = min(40.0, max(8.0, min(ground) if ground else 18.0))
                add_boxes(o['rings'], o['bb'], 0, podium, False, skip=[p['rings'] for p in pieces])
            boxes = settle(simplify_boxes(boxes)) + [bx + ['^'] for bx in spires]
            if boxes:
                lv = o['levels'] or max((p['levels'] or 0) for p in unit['parts'] or [o]) or round(top / STOREY_M)
                buildings.append(dict(id=uid, ref=o['tags'].get('name'), style=style, levels=int(lv), block=k, boxes=boxes, top_m=top))
                stats['towers'] += 1
        else:
            entry = dict(unit=unit, style=style, h=top)
            if AREA.get('columns'):
                # Virtual lines cut real buildings: offer it to every block it reaches.
                ob = o['bb']
                for kk, bk in enumerate(blocks):
                    if ob[0] <= bk['u1'] and ob[2] >= bk['u0'] and ob[1] <= max(V1(bk, bk['u0']), V1(bk, bk['u1'])) and ob[3] >= min(V0(bk, bk['u0']), V0(bk, bk['u1'])):
                        low.setdefault(kk, []).append(entry)
            else:
                low.setdefault(k, []).append(entry)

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
                u, v = unmap(b, x, z)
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
            if len(bx) > 6:
                continue
            f = ''
            if bx[4] < 1:
                f += 'N' if bx[1] <= b['z0'] + 1.5 else ''
                f += 'S' if bx[3] >= b['z1'] - 1.5 else ''
                f += 'W' if bx[0] <= b['x0'] + 1.5 else ''
                f += 'E' if bx[2] >= b['x1'] - 1.5 else ''
            bx.append(f)

    # Lawns: real parks and gardens inside the blocks, on the 3-stud grid, where
    # no building stands.
    parks = []
    if AREA.get('parks'):
        polys = []
        for e in load(AREA['key'] + '_parks'):
            if e['type'] == 'way':
                ring = [G(p['lat'], p['lon']) for p in e.get('geometry', [])]
                rings = [ring] if len(ring) >= 4 and ring[0] == ring[-1] else []
            else:
                rings = stitch([[G(p['lat'], p['lon']) for p in mem['geometry']] for mem in e.get('members', []) if mem.get('geometry') and mem.get('role') == 'outer'])
            for ring in rings:
                polys.append((ring, (min(p[0] for p in ring), min(p[1] for p in ring), max(p[0] for p in ring), max(p[1] for p in ring))))
        for k, b in enumerate(blocks):
            ground = [bx for bd in buildings if bd['block'] == k for bx in bd['boxes'] if bx[4] < 1]
            nx = max(1, round((b['x1'] - b['x0']) / LOW_CELL))
            nz = max(1, round((b['z1'] - b['z0']) / LOW_CELL))
            cw, cd = (b['x1'] - b['x0']) / nx, (b['z1'] - b['z0']) / nz
            cells = set()
            for i in range(nx):
                for j in range(nz):
                    x, z = b['x0'] + (i + 0.5) * cw, b['z0'] + (j + 0.5) * cd
                    if any(t[0] <= x <= t[2] and t[1] <= z <= t[3] for t in ground):
                        continue
                    u, v = unmap(b, x, z)
                    if any(pb[0] <= u <= pb[2] and pb[1] <= v <= pb[3] and point_in_rings((u, v), [ring]) for ring, pb in polys):
                        cells.add((i, j))
            for (i0, j0, i1, j1) in merge_rects(cells):
                x0, x1 = b['x0'] + i0 * cw, b['x0'] + (i1 + 1) * cw
                z0, z1 = b['z0'] + j0 * cd, b['z0'] + (j1 + 1) * cd
                if x1 - x0 >= MIN_BOX and z1 - z0 >= MIN_BOX:
                    parks.append([x0, z0, x1, z1])

    name = AREA['name']
    out_lua = os.path.join(ROOT, 'src/server/World/RealBlocks/Data/%s.lua' % name)
    write_lua(out_lua, xs, zs, blocks, buildings, parks)
    draw(os.path.join(ROOT, 'docs/geo/blocks-%s.svg' % name.lower()), blocks, buildings, xs, zs, parks)
    nboxes = sum(len(bd['boxes']) for bd in buildings)
    print('%s: %d buildings (%d towers, %d low-rise boxes), %d boxes, %d park rects, %d outside the area' % (name, len(buildings), stats['towers'], stats['low'], nboxes, len(parks), stats['skipped']))
    for b in blocks:
        print('  block %-14s-%-14s x %5.0f..%5.0f  z %6.0f..%6.0f  scale x %.2f z %.2f' % (b['n'], b['s'], b['x0'], b['x1'], b['z0'], b['z1'], b['sx'], b['sz']))
    for bd in sorted(buildings, key=lambda d: -d['top_m'])[:16]:
        print('  %-34s %-8s %5.0f m -> %4.0f studs, %d boxes' % (bd['ref'] or bd['id'], bd['style'], bd['top_m'], max(x[5] for x in bd['boxes']), len(bd['boxes'])))

def settle(boxes):
    """A raised box with nothing under it (the pieces between were too small to
    keep) is extended down to the highest box below it, or to the ground."""
    for a in sorted(boxes, key=lambda b: b[4]):
        if a[4] < 1:
            continue
        below, held = 0.0, False
        for b in boxes:
            if b is a:
                continue
            if min(a[2], b[2]) - max(a[0], b[0]) <= 0.5 or min(a[3], b[3]) - max(a[1], b[1]) <= 0.5:
                continue
            if b[4] <= a[4] + 0.5 and b[5] >= a[4] - 1:
                held = True
                break
            if b[5] <= a[4]:
                below = max(below, b[5])
        if not held:
            a[4] = below
    return boxes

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

def write_lua(path, xs, zs, blocks, buildings, parks):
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
    L.append('-- with faces = the box sides on a street (N, S, W, E), or "^" for a spire. Studs.')
    if parks:
        L.append('-- parks: lawn rectangles { x0, z0, x1, z1 } inside the blocks.')
    if AREA.get('retail'):
        L.append('-- retail: streets where low masonry buildings get shopfronts.')
    L.append('return {')
    L.append('\tname = "%s",' % AREA['name'])
    if AREA.get('retail'):
        L.append('\tretail = { %s },' % ', '.join('["%s"] = true' % r for r in AREA['retail']))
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
    if parks:
        L.append('\tparks = {')
        for pk in parks:
            L.append('\t\t{ %s },' % ', '.join(r1(v) for v in pk))
        L.append('\t},')
    L.append('}')
    open(path, 'w').write('\n'.join(L) + '\n')

COLOURS = {'victorian': '#a4503a', 'gothic': '#d2bf8e', 'glass': '#6f8fa3', 'mies': '#2b2b2e', 'ribbed': '#e6e4dc', 'gold': '#c9a447', 'steel': '#b8bcc2', 'deco': '#cdbf9e',
           'stone': '#bfb3a0', 'granite': '#8a3a33', 'chateau': '#b59f7c', 'concrete': '#a5a49f', 'brick': '#9c5a44'}

def draw(path, blocks, buildings, xs, zs, parks=()):
    from html import escape
    x0, x1 = min(b['x0'] for b in blocks) - 70, max(b['x1'] for b in blocks) + 70
    z0, z1 = min(b['z0'] for b in blocks) - 70, max(b['z1'] for b in blocks) + 70
    P = 1.2
    PW, PH = (x1 - x0) * P, (z1 - z0) * P
    # Skyline: looking north from the lake, x across, height up.
    SKY_H = 420
    Wd, Hd = max(PW + 40, 860), PH + 90 + SKY_H + 70
    o = ['<svg xmlns="http://www.w3.org/2000/svg" width="%d" height="%d" viewBox="0 0 %d %d" font-family="Helvetica, Arial, sans-serif">' % (Wd, Hd, Wd, Hd),
         '<rect width="100%" height="100%" fill="#fff"/>']
    sx = lambda x: 20 + (x - x0) * P
    sz = lambda z: 60 + (z - z0) * P
    o.append('<text x="20" y="26" font-size="17" font-weight="bold">%s</text>' % escape('Real buildings fitted to the in-game blocks · ' + AREA['title']))
    o.append('<text x="20" y="45" font-size="12" fill="#555">%s</text>' % escape('Overhead (north up, studs) and a skyline seen from the south. Colours are the building treatments. Generated by tools/geo/toronto_blocks.py.'))
    o.append('<rect x="20" y="60" width="%.1f" height="%.1f" fill="#d9d6cf"/>' % (PW, PH))
    for b in blocks:
        o.append('<rect x="%.1f" y="%.1f" width="%.1f" height="%.1f" fill="#eeebe4" stroke="#bbb"/>' % (sx(b['x0']), sz(b['z0']), (b['x1'] - b['x0']) * P, (b['z1'] - b['z0']) * P))
    for pk in parks:
        o.append('<rect x="%.1f" y="%.1f" width="%.1f" height="%.1f" fill="#9cc58a"/>' % (sx(pk[0]), sz(pk[1]), (pk[2] - pk[0]) * P, (pk[3] - pk[1]) * P))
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
        if bx[6] == '^':
            o.append('<polygon points="%.1f,%.1f %.1f,%.1f %.1f,%.1f" fill="#5c8c76" stroke="#333" stroke-width="0.3"/>' % (
                sx(bx[0]), base - bx[4] * k, sx(bx[2]), base - bx[4] * k, sx((bx[0] + bx[2]) / 2), base - bx[5] * k))
            continue
        o.append('<rect x="%.1f" y="%.1f" width="%.1f" height="%.1f" fill="%s" stroke="#333" stroke-width="0.3"/>' % (
            sx(bx[0]), base - bx[4] * k - (bx[5] - bx[4]) * k, (bx[2] - bx[0]) * P, (bx[5] - bx[4]) * k, COLOURS.get(bd['style'], '#999')))
    o.append('<text x="20" y="%.1f" font-size="11" fill="#555">%s</text>' % (Hd - 12, escape('Building data © OpenStreetMap contributors, ODbL 1.0 (openstreetmap.org/copyright).')))
    o.append('</svg>')
    open(path, 'w').write('\n'.join(o))

if __name__ == '__main__':
    main()
