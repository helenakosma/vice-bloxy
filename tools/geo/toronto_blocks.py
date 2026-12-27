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
  4. Low-rise buildings are sampled onto a 3-stud grid per block; each real
     building becomes its own boxes (its colour, storeys and roof), so a main
     street keeps its rhythm of narrow fronts.
  6. Looks (docs/TORONTO_BLOCKS.md "Looks"): style from a signature name, else
     building:material, else use, age and height; colour and roof from OSM.
     Faces: N S W E on a street, n s w e open to the air (windows only).
  5. Heights: true scale, 1 stud per foot like the footprints (height_studs;
     a 3.6 m storey is 11.8 studs). The CN Tower stand-in is 1,815 studs.
"""
import json, math, os, sys, time, urllib.parse, urllib.request

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
sys.path.insert(0, HERE)
import frame as F  # noqa: E402  (the one map projection)

# ---------------------------------------------------------------------------
# The area. Streets: real centre lines are measured from OSM; in-game centres,
# road kinds and widths copy World/TorontoLayout and World/Roads.KINDS (the
# builder checks them again at runtime and refuses the area on a mismatch).
# ---------------------------------------------------------------------------
AREAS = {
    'FinancialDistrict': {
        'key': 'fd',
        'edges': ('University Ave', 'Yonge St', 'Queen St', 'Front St'),  # west, east, north, south
        'title': 'Financial District (Front-Queen, University-Yonge)',
        'bbox': '43.6395,-79.3935,43.6560,-79.3720',
        'streets_re': '^(Front|Wellington|King|Adelaide|Richmond|Queen) Street (West|East)$|^(Yonge|Bay|York|Simcoe) Street$|^University Avenue$',
        # Where along the other axis a street's centre line is measured (u, v metres).
        'u_span': (-300, 450), 'v_span': (-900, 200),
        # name in OSM, in-game centre, road kind, real half right-of-way (m)
        'x_streets': [('University Avenue', -520, 'arterial', 30), ('Bay Street', -325, 'avenue', 10), ('Yonge Street', 100, 'yonge', 10)],
        'z_streets': [('Queen Street', -4825, 'arterial', 10), ('Richmond Street', -4543, 'street', 10), ('Adelaide Street', -4063, 'street', 10),
                      ('King Street', -3585, 'arterial', 10), ('Wellington Street', -3085, 'street', 10), ('Front Street', -2702, 'arterial', 13)],
    },
    'StLawrence': {
        'key': 'stl',
        'edges': ('Yonge St', 'Jarvis St', 'Queen St', 'Front St'),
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
        'z_streets': [('Queen Street', -4825, 'arterial', 10), ('Richmond Street', -4543, 'street', 10), ('Adelaide Street', -4063, 'street', 10),
                      ('King Street', -3585, 'arterial', 10), ('Wellington Street', -3085, 'street', 10), ('Front Street', -2702, 'arterial', 13)],
    },
    # Yonge St, the lake to Bloor (docs/TRUE_SCALE.md): every block that fronts
    # Yonge, whole, except those built by other modules (the other two areas,
    # the Eaton Centre, the TMU campus).
    'Yonge': {
        'key': 'yg',
        'title': 'Yonge St (Queens Quay to Bloor, the blocks fronting it)',
        'bbox': '43.6395,-79.3930,43.6735,-79.3715',
        'streets_re': '^Yonge Street$',
        'along': 'Yonge St',
        'parks': True,
        'retail': ['Yonge St', 'Queen St', 'Dundas St', 'College St', 'Carlton St', 'Wellesley St', 'Bloor St', 'King St', 'Front St', 'Gerrard St', 'Charles St'],
    },
}
SHORT = {'University Avenue': 'University Ave', 'Bay Street': 'Bay St', 'Yonge Street': 'Yonge St', 'Queen Street': 'Queen St',
         'Richmond Street': 'Richmond St', 'Adelaide Street': 'Adelaide St', 'King Street': 'King St',
         'Wellington Street': 'Wellington St', 'Front Street': 'Front St', 'Church Street': 'Church St', 'Jarvis Street': 'Jarvis St'}
AREA = None  # the area being generated (main sets it)


def _campus_area():
    import re
    try:
        t = open(os.path.join(ROOT, 'src/server/World/Campus/Data.lua')).read()
        return [float(v) for v in re.search(r'area = \{ ([-\d., ]+) \}', t).group(1).split(',')]
    except (OSError, AttributeError):
        return [0, 0, 0, 0]


CAMPUS_AREA = _campus_area()  # TMU's campus lots (World/Campus/Data), built by World/Campus
ROAD_KINDS = {'arterial': (64, 10), 'avenue': (60, 10), 'street': (32, 8), 'yonge': (56, 12)}  # World/Roads.KINDS: width, walk

QUERIES = {
    'buildings': '[out:json][timeout:180];(way["building"]({bb});relation["building"]({bb});way["building:part"]({bb});relation["building:part"]({bb}););out geom;',
    'streets': '[out:json][timeout:120];way["highway"]["name"~"{re}"]({bb});out geom;',
    'parks': '[out:json][timeout:120];(way["leisure"~"^(park|garden)$"]({bb});relation["leisure"~"^(park|garden)$"]({bb}););out geom;',
}

# Real metres -> studs, for heights (see the module docstring, step 5).
K_STUDS = 3.2808  # studs per metre, heights as footprints (tools/geo/frame.py K)
HEIGHT_CURVE = [(0, 0), (553, 553 * K_STUDS)]  # kept for reference: now linear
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
    # Yonge St
    ('Old City Hall', 'chateau'),                  # 1899 Romanesque sandstone, copper roofs
    ('Church of the Holy Trinity', 'gothic'),
]
WORSHIP = ('church', 'cathedral', 'chapel')
HOMES = ('apartments', 'residential', 'dormitory', 'hotel')
HOUSES = ('house', 'terrace', 'semidetached_house', 'detached')  # pitched roofs unless tagged
PITCHED = ('gabled', 'hipped', 'half-hipped', 'gambrel', 'mansard', 'saltbox', 'side_hipped')
# Buildings another module dresses (World/DowntownLandmarks): their boxes go to the
# data's `landmarks` instead of `buildings`. OSM id -> (key, storeys from Street
# View where OSM's levels disagree, or None).
LANDMARKS = {
    'w366547307': ('tenor', None),     # Yonge & Dundas north-east: the screens building, 10 storeys
    'w62003967': ('dundasNW', 4),      # Yonge & Dundas north-west: stone corner, 4 storeys (OSM: 2)
}
COLOUR_NAMES = {
    'white': (236, 234, 228), 'black': (44, 44, 46), 'grey': (140, 140, 138), 'gray': (140, 140, 138),
    'darkgrey': (90, 90, 92), 'darkgray': (90, 90, 92), 'lightgrey': (196, 196, 192), 'lightgray': (196, 196, 192),
    'silver': (190, 192, 196), 'red': (150, 64, 50), 'maroon': (118, 44, 40), 'brown': (120, 82, 60),
    'beige': (214, 198, 166), 'tan': (200, 172, 132), 'cream': (232, 222, 196), 'yellow': (222, 196, 112),
    'orange': (204, 122, 64), 'pink': (220, 160, 160), 'blue': (88, 120, 162), 'navy': (40, 52, 90),
    'green': (86, 120, 92), 'olive': (120, 120, 70), 'teal': (60, 120, 120), 'gold': (198, 160, 70),
}


def colour(v):
    """OSM colour (a name or #hex) -> (r, g, b), or None."""
    if not v:
        return None
    v = v.strip().lower().replace(' ', '').replace('_', '')
    if v in COLOUR_NAMES:
        return COLOUR_NAMES[v]
    if v.startswith('#') and len(v) in (4, 7):
        try:
            if len(v) == 4:
                return tuple(int(c * 2, 16) for c in v[1:])
            return tuple(int(v[i:i + 2], 16) for i in (1, 3, 5))
        except ValueError:
            return None
    return None


def hsh(s):
    """A stable number from an id (the game's RealBlocks hash: the same on every run)."""
    h = 0
    for ch in s:
        h = (h * 31 + ord(ch)) % 1000003
    return h


def height_studs(m):
    """Real metres -> studs: true scale, 1 stud per foot (docs/TRUE_SCALE.md,
    approved 2026-12-25; the old HEIGHT_CURVE squashed towers to about a third)."""
    return max(0.0, m) * K_STUDS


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

def generate(cache):
    """True scale (docs/TRUE_SCALE.md): every building at its real footprint, in
    the one map projection (tools/geo/frame.py). Blocks are the land between the
    generated streets' road bands (tools/geo/toronto_streets.py)."""
    load = lambda n: json.load(open(os.path.join(cache, n + '.json')))['elements']
    roads = F.Roads()
    G = F.game  # lat, lon -> game (x, z)
    # ---- Blocks: connected land between the road bands -------------------------
    C = 4.0  # the game grid (World/Util.CELL); cells centred at (i + 0.5) * C
    if AREA.get('along'):
        # The buildings' bbox (the extract covers the blocks either side).
        b0, b1 = AREA['bbox'].split(',')[0:2], AREA['bbox'].split(',')[2:4]
        corners = [G(float(la), float(lo)) for la in (b0[0], b1[0]) for lo in (b0[1], b1[1])]
        # Bay St to Church St at most: a block reaching the edge is dropped (the rail
        # lands south of Front have no street and would run to the CN Tower).
        xa, xb = max(min(c[0] for c in corners), -900), min(max(c[0] for c in corners), 1120)
        za, zb = max(min(c[1] for c in corners), -12000), min(max(c[1] for c in corners), -800)
    else:
        west, east, north, south = AREA['edges']
        zmid = (roads.z_at(north, 100) + roads.z_at(south, 100)) / 2 if roads.z_at(north, 100) else -3600
        xa = min(roads.x_at(west, z) or 1e9 for z in (zmid - 600, zmid, zmid + 600)) - 120
        xb = max(roads.x_at(east, z) or -1e9 for z in (zmid - 600, zmid, zmid + 600)) + 120
        za = min(roads.z_at(north, x) or 1e9 for x in (xa, (xa + xb) / 2, xb)) - 120
        zb = max(roads.z_at(south, x) or -1e9 for x in (xa, (xa + xb) / 2, xb)) + 120
    i0, i1, j0, j1 = int(xa // C), int(xb // C), int(za // C), int(zb // C)
    land = set()
    for i in range(i0, i1 + 1):
        for j in range(j0, j1 + 1):
            if not roads.on_road((i + 0.5) * C, (j + 0.5) * C, 1.0):
                land.add((i, j))
    comp = {}
    comps = []
    for c in land:
        if c in comp:
            continue
        k = len(comps)
        stack, cells = [c], []
        comp[c] = k
        while stack:
            p = stack.pop()
            cells.append(p)
            for q in ((p[0] + 1, p[1]), (p[0] - 1, p[1]), (p[0], p[1] + 1), (p[0], p[1] - 1)):
                if q in land and q not in comp:
                    comp[q] = k
                    stack.append(q)
        comps.append(cells)

    def inside_edges(x, z, edges):
        w, e, n, s = edges
        xw, xe, zn, zs = roads.x_at(w, z), roads.x_at(e, z), roads.z_at(n, x), roads.z_at(s, x)
        return None not in (xw, xe, zn, zs) and xw < x < xe and zn < z < zs

    def built_elsewhere(x, z):
        # Blocks other modules build: the other real-building areas, the Eaton
        # Centre (TorontoLayout.EATON) and the TMU campus (World/Campus/Data area).
        for name, a in AREAS.items():
            if name != AREA['name'] and a.get('edges') and inside_edges(x, z, a['edges']):
                return True
        if -270 <= x <= 57 and -6278 <= z <= -4864:  # TorontoLayout.EATON
            return True
        tmu = CAMPUS_AREA
        return tmu[0] <= x <= tmu[2] and tmu[1] <= z <= tmu[3]

    def inside_area(x, z, cells=None):
        if AREA.get('along'):
            # Blocks of the other real-building areas are theirs; blocks that only
            # hold part of the Eaton Centre or the campus stay (find_block skips
            # those buildings one by one).
            return not any(name != AREA['name'] and a.get('edges') and inside_edges(x, z, a['edges']) for name, a in AREAS.items())
        return inside_edges(x, z, AREA['edges'])

    def street_from(x, z, dx, dz):
        for _ in range(200):
            x, z = x + dx * 4, z + dz * 4
            d, name = roads.near(x, z)
            if d < 0:
                return name
        return ''

    blocks, keep = [], {}
    for k, cells in enumerate(comps):
        if len(cells) < 25 or any(c[0] in (i0, i1) or c[1] in (j0, j1) for c in cells):
            continue
        if AREA.get('along'):
            # Only blocks on the street: a cell next to its road band.
            half = roads.half(AREA['along'])
            if not any(roads.near((c[0] + 0.5) * C, (c[1] + 0.5) * C)[1] == AREA['along'] and roads.near((c[0] + 0.5) * C, (c[1] + 0.5) * C)[0] < C * 2 for c in cells
                       if abs((c[0] + 0.5) * C - 100) < half + 12):
                continue
        cx = sum((c[0] + 0.5) * C for c in cells) / len(cells)
        cz = sum((c[1] + 0.5) * C for c in cells) / len(cells)
        if not inside_area(cx, cz):
            continue
        names = dict(n=street_from(cx, cz, 0, -1), s=street_from(cx, cz, 0, 1), w=street_from(cx, cz, -1, 0), e=street_from(cx, cz, 1, 0))
        first = len(blocks)
        for (a, b, c, d) in merge_rects(set(cells)):
            blocks.append(dict(x0=a * C, z0=b * C, x1=(c + 1) * C, z1=(d + 1) * C, comp=k, **names))
        keep[k] = first
    print('  %d blocks (%d rects)' % (len(keep), len(blocks)))

    def comp_at(x, z):
        return comp.get((int(x // C), int(z // C)))

    def block_at(x, z):
        k = comp_at(x, z)
        if k not in keep:
            return None
        for n in range(keep[k], len(blocks)):
            b = blocks[n]
            if b['comp'] != k:
                break
            if b['x0'] <= x <= b['x1'] and b['z0'] <= z <= b['z1']:
                return n
        return keep[k]

    # ---- Buildings and parts (rings in game studs) -------------------------------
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
        """The facade archetype (World/RealBlocks STYLES): a signature treatment by
        name, else OSM's building:material, else a guess from use, age and height."""
        o = unit['outline']
        t = o['tags']
        name = t.get('name', '')
        for key, st in SIGNATURE:
            if key and name.startswith(key):
                return st
        mat = (t.get('building:material') or t.get('building:facade:material') or '').lower()
        h = max([o['h']] + [p['h'] for p in unit['parts']])
        year = num((t.get('start_date') or '')[:4])
        use = t.get('building', '')
        homes = use in HOMES
        if 'glass' in mat:
            return 'condo' if homes else 'glass'
        if mat in ('metal', 'steel', 'aluminium'):
            return 'steel'
        if mat == 'brick':
            return 'brick'
        if mat in ('stone', 'limestone', 'sandstone', 'granite', 'marble'):
            return 'stone'
        if mat in ('concrete', 'cement_block'):
            return 'concrete'
        if mat in ('plaster', 'stucco', 'wood'):
            return 'painted'
        if use in WORSHIP:
            return 'gothic'
        if year and year < 1940:
            return 'stone' if h > 25 else 'brick'
        if h >= 60:
            return 'condo' if homes else 'glass'
        if h >= 25:
            # Mid-rise of unknown make: post-war slabs (precast) or newer glass.
            return 'condo' if homes and hsh(o['id']) % 3 else ('concrete' if hsh(o['id']) % 2 else 'stone')
        # Low-rise: Victorian and Edwardian main-street brick, some painted.
        return 'painted' if hsh(o['id']) % 4 == 0 else 'brick'

    def look_of(unit):
        """Colour and roof from OSM (building:colour, roof:shape, roof:colour)."""
        t = unit['outline']['tags']
        look = {}
        c = colour(t.get('building:colour') or t.get('building:facade:colour'))
        if c:
            look['colour'] = c
        shape = t.get('roof:shape')
        if shape in PITCHED or (shape is None and t.get('building') in HOUSES):
            look['roof'] = 'gabled' if shape in (None, 'gabled', 'half-hipped', 'gambrel', 'saltbox') else 'hipped'
        elif shape in ('dome', 'round', 'onion'):
            look['roof'] = 'dome'
        rc = colour(t.get('roof:colour'))
        if rc:
            look['roofColour'] = rc
        return look

    def find_block(o):
        if AREA.get('along') and built_elsewhere(*o['c']) and o['id'] not in LANDMARKS:
            return None  # the Eaton Centre or the TMU campus builds it
        n = block_at(*o['c'])
        if n is not None:
            return n
        # The centre is on a road or a lane: the block most of the footprint is on.
        votes = {}
        x0, z0, x1, z1 = o['bb']
        for a in range(5):
            for b in range(5):
                q = (x0 + (a + 0.5) * (x1 - x0) / 5, z0 + (b + 0.5) * (z1 - z0) / 5)
                if point_in_rings(q, o['rings']):
                    m = block_at(*q)
                    if m is not None:
                        votes[m] = votes.get(m, 0) + 1
        return max(votes, key=votes.get) if votes else None

    R2 = 2.0  # studs: the tower raster

    def add_boxes(rings, bb, k, y0m, y1m, out, skip=None):
        u0, v0, u1, v1 = bb
        cells = set()
        for i in range(int((u1 - u0) / R2) + 1):
            for j in range(int((v1 - v0) / R2) + 1):
                q = (u0 + (i + 0.5) * R2, v0 + (j + 0.5) * R2)
                if comp_at(*q) == k and point_in_rings(q, rings) and not (skip and any(point_in_rings(q, sr) for sr in skip)):
                    cells.add((i, j))
        for (a, b, c, d) in merge_rects(cells):
            x0, x1 = u0 + a * R2, u0 + (c + 1) * R2
            z0, z1 = v0 + b * R2, v0 + (d + 1) * R2
            if x1 - x0 >= MIN_BOX and z1 - z0 >= MIN_BOX:
                out.append([x0, z0, x1, z1, height_studs(y0m), height_studs(y1m)])

    def add_min_box(p, y0m, y1m, out):
        # A piece too small for the raster (a church pinnacle): its bounding box,
        # grown to the smallest box kept.
        cx, cz = (p['bb'][0] + p['bb'][2]) / 2, (p['bb'][1] + p['bb'][3]) / 2
        hw = max(p['bb'][2] - p['bb'][0], MIN_BOX + 0.5) / 2
        hd = max(p['bb'][3] - p['bb'][1], MIN_BOX + 0.5) / 2
        out.append([cx - hw, cz - hd, cx + hw, cz + hd, height_studs(y0m), height_studs(y1m)])

    buildings, low, landmarks = [], {}, {}
    stats = dict(towers=0, low=0, skipped=0)
    for uid, unit in units.items():
        o = unit['outline']
        n = find_block(o)
        if n is None:
            stats['skipped'] += 1
            continue
        k = blocks[n]['comp']
        pieces = unit['parts'] or [o]
        top = max(p['h'] for p in pieces)
        raised = any(p['mh'] > 0 for p in pieces)
        style = style_of(unit)
        look = look_of(unit)
        landmark = LANDMARKS.get(uid)
        if top >= TOWER_M or raised or landmark:
            boxes, spires = [], []
            small_of = lambda p: min(p['bb'][2] - p['bb'][0], p['bb'][3] - p['bb'][1]) < 2 * MIN_BOX

            def piece(p, y0m, y1m, out):
                if small_of(p):
                    add_min_box(p, y0m, y1m, out)
                else:
                    add_boxes(p['rings'], p['bb'], k, y0m, y1m, out)

            small_area = sum(ring_area(p['rings'][0]) for p in unit['parts'] if small_of(p))
            if unit['parts'] and small_area > 0.3 * ring_area(o['rings'][0]):
                ground = [p for p in unit['parts'] if p['mh'] <= 0.5]
                wsum = sum(ring_area(p['rings'][0]) for p in ground) or 1
                body_h = min(40.0, max(6.0, sum(ring_area(p['rings'][0]) * (p['h'] - p['spire']) for p in ground) / wsum))
                add_boxes(o['rings'], o['bb'], k, 0, body_h, boxes)
                for p in unit['parts']:
                    if p['h'] <= body_h * 1.25:
                        continue
                    eaves = p['h'] - p['spire']
                    if eaves - p['mh'] >= 1:
                        piece(p, p['mh'], eaves, boxes)
                    if p['spire']:
                        piece(p, eaves, p['h'], spires)
                pieces = []
            for p in pieces:
                eaves = p['h'] - p['spire']
                if p['spire']:
                    if eaves - p['mh'] >= 1:
                        add_boxes(p['rings'], p['bb'], k, p['mh'], eaves, boxes)
                    add_boxes(p['rings'], p['bb'], k, eaves, p['h'], spires)
                else:
                    add_boxes(p['rings'], p['bb'], k, p['mh'], p['h'], boxes)
            if unit['parts'] and pieces:
                ground = [p['h'] for p in pieces if p['mh'] <= 0.5]
                podium = min(40.0, max(8.0, min(ground) if ground else 18.0))
                add_boxes(o['rings'], o['bb'], k, 0, podium, boxes, skip=[p['rings'] for p in pieces])
            boxes = settle(simplify_boxes(boxes)) + [bx + ['^'] for bx in spires]
            if boxes and landmark:
                key, storeys = landmark
                if storeys:
                    for bx in boxes:
                        bx[5] = height_studs(storeys * STOREY_M + 1)
                landmarks.setdefault(key, []).extend(boxes)
            elif boxes:
                lv = o['levels'] or max((p['levels'] or 0) for p in unit['parts'] or [o]) or round(top / STOREY_M)
                buildings.append(dict(id=uid, ref=o['tags'].get('name'), style=style, levels=int(lv), block=n, boxes=boxes, top_m=top, **look))
                stats['towers'] += 1
        else:
            low.setdefault(k, []).append(dict(id=uid, unit=unit, style=style, h=top, look=look))

    # Low-rise: a 3-stud grid over each block; each cell takes the building found
    # there (tallest if several), unless a tower box already covers it.
    for k, lst in low.items():
        first = keep[k]
        cells_of = [n for n in range(first, len(blocks)) if blocks[n]['comp'] == k]
        towers = [bx for bd in buildings if blocks[bd['block']]['comp'] == k for bx in bd['boxes'] if bx[4] < 1]
        towers += [bx for v in landmarks.values() for bx in v if bx[4] < 1]
        x0 = min(blocks[n]['x0'] for n in cells_of)
        z0 = min(blocks[n]['z0'] for n in cells_of)
        x1 = max(blocks[n]['x1'] for n in cells_of)
        z1 = max(blocks[n]['z1'] for n in cells_of)
        nx, nz = int((x1 - x0) / LOW_CELL) + 1, int((z1 - z0) / LOW_CELL) + 1
        groups = {}
        for i in range(nx):
            for j in range(nz):
                x, z = x0 + (i + 0.5) * LOW_CELL, z0 + (j + 0.5) * LOW_CELL
                if comp_at(x, z) != k or any(t[0] <= x <= t[2] and t[1] <= z <= t[3] for t in towers):
                    continue
                best = None
                for it in lst:
                    o = it['unit']['outline']
                    if o['bb'][0] <= x <= o['bb'][2] and o['bb'][1] <= z <= o['bb'][3] and point_in_rings((x, z), o['rings']):
                        if best is None or it['h'] > best['h']:
                            best = it
                if best:
                    groups.setdefault(best['id'], (best, set()))[1].add((i, j))
        # One building per real building (its own colour, storeys and roof), so a
        # main street keeps its rhythm of narrow fronts instead of long slabs.
        for uid, (it, cells) in groups.items():
            storeys = max(1, round(it['h'] / STOREY_M))
            hm = storeys * STOREY_M + 1
            boxes = []
            for (a, b, c, d) in merge_rects(cells):
                bx0, bx1 = x0 + a * LOW_CELL, x0 + (c + 1) * LOW_CELL
                bz0, bz1 = z0 + b * LOW_CELL, z0 + (d + 1) * LOW_CELL
                if bx1 - bx0 >= MIN_BOX and bz1 - bz0 >= MIN_BOX:
                    boxes.append([bx0, bz0, bx1, bz1, 0.0, height_studs(hm)])
            if boxes:
                big = max(boxes, key=lambda bx: (bx[2] - bx[0]) * (bx[3] - bx[1]))
                n = block_at((big[0] + big[2]) / 2, (big[1] + big[3]) / 2)
                buildings.append(dict(id=uid, ref=it['unit']['outline']['tags'].get('name'), style=it['style'], levels=storeys,
                                      block=first if n is None else n, boxes=boxes, top_m=hm, **it['look']))
                stats['low'] += 1

    # Faces: N S W E for a ground box side on a street (a road band 4 studs out),
    # n s w e for any other side open to the air (windows, but no shopfront).
    # A side is shut where another box stands against it at its mid-height
    # (the party walls of a row of shops), or it is under a third of a storey
    # from its neighbour. Raised boxes get lower case only.
    allb = [bx for bd in buildings for bx in bd['boxes'] if len(bx) == 6] + [bx for v in landmarks.values() for bx in v if len(bx) == 6]
    GRID = 40.0
    index = {}
    for bx in allb:
        for gi in range(int(bx[0] // GRID), int(bx[2] // GRID) + 1):
            for gj in range(int(bx[1] // GRID), int(bx[3] // GRID) + 1):
                index.setdefault((gi, gj), []).append(bx)

    def shut(bx, x, z):
        y = (bx[4] + bx[5]) / 2
        for o in index.get((int(x // GRID), int(z // GRID)), ()):
            if o is not bx and o[0] < x < o[2] and o[1] < z < o[3] and o[4] <= y <= o[5] + 4:
                return True
        return False

    for bx in allb:
        mx, mz = (bx[0] + bx[2]) / 2, (bx[1] + bx[3]) / 2
        f = ''
        for letter, (x, z, rx, rz) in (('N', (mx, bx[1] - 2, mx, bx[1] - 4)), ('S', (mx, bx[3] + 2, mx, bx[3] + 4)),
                                       ('W', (bx[0] - 2, mz, bx[0] - 4, mz)), ('E', (bx[2] + 2, mz, bx[2] + 4, mz))):
            if bx[4] < 1 and roads.on_road(rx, rz):
                f += letter
            elif not shut(bx, x, z):
                f += letter.lower()
        bx.append(f)

    # Lawns: real parks and gardens on the 3-stud grid, where no building stands.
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
        ground = [bx for bd in buildings for bx in bd['boxes'] if bx[4] < 1]
        for ring, pb in polys:
            nx, nz = int((pb[2] - pb[0]) / LOW_CELL) + 1, int((pb[3] - pb[1]) / LOW_CELL) + 1
            cells = set()
            for i in range(nx):
                for j in range(nz):
                    x, z = pb[0] + (i + 0.5) * LOW_CELL, pb[1] + (j + 0.5) * LOW_CELL
                    if comp_at(x, z) in keep and point_in_rings((x, z), [ring]) and not any(t[0] <= x <= t[2] and t[1] <= z <= t[3] for t in ground):
                        cells.add((i, j))
            for (a, b, c, d) in merge_rects(cells):
                x0, x1 = pb[0] + a * LOW_CELL, pb[0] + (c + 1) * LOW_CELL
                z0, z1 = pb[1] + b * LOW_CELL, pb[1] + (d + 1) * LOW_CELL
                if x1 - x0 >= MIN_BOX and z1 - z0 >= MIN_BOX:
                    parks.append([x0, z0, x1, z1])

    name = AREA['name']
    write_lua(os.path.join(ROOT, 'src/server/World/RealBlocks/Data/%s.lua' % name), blocks, buildings, parks, landmarks)
    draw(os.path.join(ROOT, 'docs/geo/blocks-%s.svg' % name.lower()), blocks, buildings, [], [], parks)
    nboxes = sum(len(bd['boxes']) for bd in buildings)
    print('%s: %d buildings (%d towers, %d low-rise boxes), %d boxes, %d park rects, %d outside the blocks' % (name, len(buildings), stats['towers'], stats['low'], nboxes, len(parks), stats['skipped']))
    for bd in sorted(buildings, key=lambda d: -d['top_m'])[:12]:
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

def write_lua(path, blocks, buildings, parks, landmarks=None):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    r1 = lambda v: ('%.1f' % v).rstrip('0').rstrip('.')
    L = []
    L.append('-- GENERATED by tools/geo/toronto_blocks.py: do not edit by hand (docs/TORONTO_BLOCKS.md).')
    L.append('-- %s.' % AREA['title'])
    L.append('-- Derived from OpenStreetMap data (c) OpenStreetMap contributors, ODbL 1.0,')
    L.append('-- https://www.openstreetmap.org/copyright. This file is a derived database under the ODbL.')
    L.append('--')
    L.append('-- frame: the map projection (tools/geo/frame.py; World/RealBlocks checks it). True scale:')
    L.append('-- every building at its real footprint (docs/TRUE_SCALE.md).')
    L.append('-- blocks: the land between the real streets, as rectangles. buildings: { id, ref = OSM name (reference only,')
    L.append('-- never shown), style, levels, block, boxes = { { x0, z0, x1, z1, y0, y1, faces }, ... }, and from OSM where')
    L.append('-- tagged: colour (building:colour), roof ("gabled", "hipped", "dome"), roofColour }. faces: the box sides')
    L.append('-- on a street (N, S, W, E) and the other sides open to the air (n, s, w, e), or "^" for a spire. Studs.')
    if landmarks:
        L.append('-- landmarks: boxes of buildings World/DowntownLandmarks dresses (Yonge & Dundas), by key.')
    if parks:
        L.append('-- parks: lawn rectangles { x0, z0, x1, z1 } inside the blocks.')
    if AREA.get('retail'):
        L.append('-- retail: streets where low masonry buildings get shopfronts.')
    L.append('return {')
    L.append('\tname = "%s",' % AREA['name'])
    if AREA.get('retail'):
        L.append('\tretail = { %s },' % ', '.join('["%s"] = true' % r for r in AREA['retail']))
    L.append('\tframe = "%s",' % F.FRAME_ID)
    L.append('\texposure = true, -- faces mark open sides in lower case')
    L.append('\tblocks = {')
    for b in blocks:
        L.append('\t\t{ minX = %s, maxX = %s, minZ = %s, maxZ = %s, n = "%s", s = "%s", w = "%s", e = "%s" },' % (r1(b['x0']), r1(b['x1']), r1(b['z0']), r1(b['z1']), b['n'], b['s'], b['w'], b['e']))
    L.append('\t},')
    L.append('\tbuildings = {')
    for bd in sorted(buildings, key=lambda d: (d['block'], d['id'])):
        ref = ('"%s"' % bd['ref'].replace('"', "'")) if bd['ref'] else 'nil'
        boxes = ', '.join('{ %s, "%s" }' % (', '.join(r1(v) for v in bx[:6]), bx[6]) for bx in bd['boxes'])
        extra = ''
        if bd.get('colour'):
            extra += ', colour = { %d, %d, %d }' % bd['colour']
        if bd.get('roof'):
            extra += ', roof = "%s"' % bd['roof']
        if bd.get('roofColour'):
            extra += ', roofColour = { %d, %d, %d }' % bd['roofColour']
        L.append('\t\t{ id = "%s", ref = %s, style = "%s", levels = %d, block = %d%s, boxes = { %s } },' % (bd['id'], ref, bd['style'], bd['levels'], bd['block'] + 1, extra, boxes))
    L.append('\t},')
    if landmarks:
        L.append('\tlandmarks = {')
        for key in sorted(landmarks):
            boxes = ', '.join('{ %s, "%s" }' % (', '.join(r1(v) for v in bx[:6]), bx[6]) for bx in landmarks[key])
            L.append('\t\t%s = { %s },' % (key, boxes))
        L.append('\t},')
    if parks:
        L.append('\tparks = {')
        for pk in parks:
            L.append('\t\t{ %s },' % ', '.join(r1(v) for v in pk))
        L.append('\t},')
    L.append('}')
    open(path, 'w').write('\n'.join(L) + '\n')

COLOURS = {'condo': '#8fb4bf', 'painted': '#d8d0c0', 'buff': '#cdb68a', 'brutalist': '#a8a49a', 'victorian': '#a4503a', 'gothic': '#d2bf8e', 'glass': '#6f8fa3', 'mies': '#2b2b2e', 'ribbed': '#e6e4dc', 'gold': '#c9a447', 'steel': '#b8bcc2', 'deco': '#cdbf9e',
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
