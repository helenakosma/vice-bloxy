#!/usr/bin/env python3
"""The University of Toronto's St George campus at true scale, from OpenStreetMap.

Reads an Overpass JSON extract ((c) OpenStreetMap contributors, ODbL 1.0) of
buildings, highways, leisure and grass between College St, Bloor St, Queen's
Park and Spadina Ave, and writes:
  src/server/World/UofT/Data.lua   streets, buildings, lawns and paths in game studs
  docs/geo/campus-uoft.svg         overhead preview

Usage:
  python3 -I tools/geo/uoft_campus.py OSM_JSON

The extract: the Overpass query in docs/UOFT_CAMPUS.md (bbox
43.6560,-79.4060,43.6705,-79.3880, "out geom tags").

How a place gets into the game (docs/UOFT_CAMPUS.md):
  1. Frame: u metres along Bloor St (east +), v metres north of Bloor's centre
     line. Toronto's street grid is turned about 16 degrees from true north; the
     game's streets are square to the axes, so u runs along game +x, v along -z.
  2. Scale: K studs per metre, the Eaton Centre's (1 stud per foot). x is
     measured from Queen's Park (in game University Ave, x = -520). z runs
     linearly from Bloor's centre line to College's, per u (College slants a
     little against Bloor), so both streets land exactly on the game's.
  3. Buildings are sampled on the game's 4-stud grid and merged into boxes.
     Lawns and sports fields likewise. Footpaths become paved strips.
  4. Heights: the map's height curve (tools/geo/toronto_blocks.py HEIGHT_CURVE).
"""
import json, math, os, sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
sys.path.insert(0, HERE)
from toronto_blocks import height_studs, point_in_rings, stitch, num, STOREY_M  # noqa: E402

K = 3.2808  # studs per metre: 1 stud per foot, as the Eaton Centre
LAT0, LON0 = 43.6680, -79.3990
KX = 111320 * math.cos(math.radians(LAT0))
KZ = 110574
CELL = 4.0

# The game frame (World/TorontoLayout, after its shifts). Must match: the Lua
# side checks COLLEGE_Z, BLOOR_Z and UNIVERSITY_X at startup.
UNIVERSITY_X = -520.0
U_QUEENS_PARK = 300.0      # u of Queen's Park / Avenue Rd at Bloor (fitted below, rounded)
COLLEGE_Z = -8260.0
COLLEGE_TO_BLOOR = 3327.0  # studs: 1014 m (College to Bloor at St George) x K
BLOOR_Z = COLLEGE_Z - COLLEGE_TO_BLOOR
WATERFRONT_Z = -836.0
HALF = {'arterial': 42, 'street': 24, 'residential': 22}  # Roads.KINDS width / 2 + walk

# Buildings with their own treatment in World/UofT (by OSM name).
SIGNATURE = {
    'Convocation Hall': 'conhall',
    'Royal Ontario Museum': 'rom',
    'Robarts Library': 'robarts',
    'University College': 'uc',
    "Soldiers' Tower": 'tower',
}
# Signs on the building's street side (curated: UofT's best-known buildings).
SIGNS = {
    'University College': 'UNIVERSITY COLLEGE', 'Convocation Hall': 'CONVOCATION HALL',
    'Robarts Library': 'ROBARTS LIBRARY', 'Sidney Smith Hall': 'SIDNEY SMITH HALL',
    'Bahen Centre for Information Technology': 'BAHEN CENTRE', 'Woodsworth College Residence': 'WOODSWORTH COLLEGE',
    'Varsity Pavilion': 'VARSITY CENTRE', 'Medical Sciences Building': 'MEDICAL SCIENCES',
    'Innis College': 'INNIS COLLEGE', 'Lash Miller Chemical Laboratories': 'LASH MILLER',
    'Jackman Humanities Building': 'JACKMAN HUMANITIES', 'Koffler Student Services Centre': 'KOFFLER CENTRE',
    'Trinity College': 'TRINITY COLLEGE', 'Hart House': 'HART HOUSE', 'Knox College': 'KNOX COLLEGE',
    'Myhal Centre for Engineering Innovation and Entrepreneurship': 'MYHAL CENTRE',
    'Rotman School of Management': 'ROTMAN', 'Edward Johnson Building': 'FACULTY OF MUSIC',
}
STONE_NAMES = ('College', 'Hart House', 'Hall', 'House', 'Tower', 'Simcoe', 'Knox', 'Trinity', 'Wycliffe', 'Massey',
               'Library', 'Flavelle', 'Falconer', 'Royal Ontario Museum', 'Lillian Massey')
GLASS_NAMES = ('Bahen', 'Myhal', 'Rotman', 'Goldring', 'Donnelly', 'Leslie Dan', 'Jackman Law', 'Daniels', 'Lawson', 'Varsity Pavilion')
CONCRETE_NAMES = ('Robarts', 'Sidney Smith', 'Lash Miller', 'McLennan', 'Medical Sciences', 'Ramsay Wright', 'Clara Benson',
                  'Warren Stevens', 'Fisher', 'Bissell', 'Earth Sciences', 'Galbraith', 'Wallberg', 'Sanford Fleming',
                  'Koffler', 'Central Steam', 'OISE', 'Ontario Institute', 'Edward Johnson')
# Left out: the Legislature stands where the game's straight University Ave runs
# (the real avenue splits round Queen's Park).
EXCLUDE = ('Ontario Legislative Building',)
LAWN = {'park', 'garden', 'common', 'recreation_ground', 'grass', 'village_green'}
TURF = {'pitch', 'stadium', 'track', 'sports_centre'}


def main():
    if len(sys.argv) < 2:
        sys.exit(__doc__)
    els = json.load(open(sys.argv[1]))['elements']
    m = lambda la, lo: ((lo - LON0) * KX, (la - LAT0) * KZ)

    named = {}
    for e in els:
        t = e.get('tags', {})
        if 'highway' in t and t.get('name') and 'geometry' in e and t['highway'] not in ('footway', 'service', 'cycleway', 'steps', 'path', 'pedestrian'):
            named.setdefault(t['name'], []).extend(m(p['lat'], p['lon']) for p in e['geometry'])

    P = named['Bloor Street West']
    cx = sum(p[0] for p in P) / len(P)
    cy = sum(p[1] for p in P) / len(P)
    sxx = sum((p[0] - cx) ** 2 for p in P)
    syy = sum((p[1] - cy) ** 2 for p in P)
    sxy = sum((p[0] - cx) * (p[1] - cy) for p in P)
    th = 0.5 * math.atan2(2 * sxy, sxx - syy)
    ex, ey = math.cos(th), math.sin(th)
    if ex < 0:
        ex, ey = -ex, -ey
    nx, ny = -ey, ex

    def frame(p):
        return ((p[0] - cx) * ex + (p[1] - cy) * ey, (p[0] - cx) * nx + (p[1] - cy) * ny)

    def fit_u(name, lo=-1100, hi=200):  # u = c + d v for a north-south street
        ps = [frame(p) for p in named[name]]
        ps = [p for p in ps if lo <= p[1] <= hi]
        n = len(ps)
        mu = sum(p[0] for p in ps) / n
        mv = sum(p[1] for p in ps) / n
        d = sum((p[1] - mv) * (p[0] - mu) for p in ps) / sum((p[1] - mv) ** 2 for p in ps)
        return mu - d * mv, d

    def fit_v(name, lo=-600, hi=320):  # v = a + b u for an east-west street
        ps = [frame(p) for p in named[name]]
        ps = [p for p in ps if lo <= p[0] <= hi]
        n = len(ps)
        mu = sum(p[0] for p in ps) / n
        mv = sum(p[1] for p in ps) / n
        b = sum((p[0] - mu) * (p[1] - mv) for p in ps) / sum((p[0] - mu) ** 2 for p in ps)
        return mv - b * mu, b

    bloor = fit_v('Bloor Street West')
    college = fit_v('College Street')
    qp = fit_u("Queen's Park")
    print(f'Bloor v = {bloor[0]:.1f} {bloor[1]:+.4f}u; College v = {college[0]:.1f} {college[1]:+.4f}u; Queen\'s Park u at Bloor {qp[0]:.1f}')

    vB = lambda u: bloor[0] + bloor[1] * u
    vC = lambda u: college[0] + college[1] * u

    def X(u):
        return UNIVERSITY_X + (u - U_QUEENS_PARK) * K

    def Z(u, v):
        f = (v - vB(u)) / (vC(u) - vB(u))
        return BLOOR_Z + f * COLLEGE_TO_BLOOR

    def to_game(p):
        return X(p[0]), Z(p[0], p[1])

    def to_real(x, z):
        u = U_QUEENS_PARK + (x - UNIVERSITY_X) / K
        f = (z - BLOOR_Z) / COLLEGE_TO_BLOOR
        return u, vB(u) + f * (vC(u) - vB(u))

    # Campus streets, straight in game: north-south ones at their mean u over
    # the campus, east-west ones at their mean v.
    def ns_x(name, lo=-1100, hi=0):
        c, d = fit_u(name, lo, hi)
        return round(X(c + d * (lo + hi) / 2))

    def ew_z(name, u0, u1):
        a, b = fit_v(name, u0, u1)
        um = (u0 + u1) / 2
        return round(Z(um, a + b * um))

    spadina = ns_x('Spadina Avenue', -1000, -50)
    st_george = ns_x('St. George Street')
    huron = ns_x('Huron Street')
    devonshire = ns_x('Devonshire Place', -400, 0)
    hoskin = ew_z('Hoskin Avenue', -180, 250)
    harbord = ew_z('Harbord Street', -600, -180)
    sussex = ew_z('Sussex Avenue', -600, -180)
    willcocks = ew_z('Willcocks Street', -600, -180)
    college_lot = COLLEGE_Z - HALF['arterial']
    bloor_lot = BLOOR_Z + HALF['arterial']
    ns = [  # name, kind, x, z south, z north
        ('Spadina Ave', 'arterial', spadina, WATERFRONT_Z, BLOOR_Z),
        ('Huron St', 'residential', huron, COLLEGE_Z, BLOOR_Z),
        ('St George St', 'street', st_george, COLLEGE_Z, BLOOR_Z),
        ('Devonshire Pl', 'residential', devonshire, hoskin, BLOOR_Z),
    ]
    ew = [  # name, kind, z, x west, x east
        ('Hoskin Ave', 'street', hoskin, st_george, UNIVERSITY_X),
        ('Harbord St', 'street', harbord, None, st_george),  # None: from Bathurst (TorontoLayout)
        ('Sussex Ave', 'residential', sussex, spadina, st_george),
        ('Willcocks St', 'residential', willcocks, spadina, st_george),
    ]
    print(f'Spadina x {spadina}, Huron {huron}, St George {st_george}, Devonshire {devonshire}')
    print(f'Hoskin z {hoskin}, Harbord {harbord}, Sussex {sussex}, Willcocks {willcocks}; Bloor {BLOOR_Z}, College {COLLEGE_Z}')

    campus = dict(x0=spadina + HALF['arterial'], x1=UNIVERSITY_X - HALF['arterial'], z0=bloor_lot, z1=college_lot)

    # Road bands in game (centre line +- half width incl. sidewalk): no building there.
    bands = []
    for name, kind, x, za, zb in ns:
        bands.append((x - HALF[kind], min(za, zb), x + HALF[kind], max(za, zb)))
    for name, kind, z, xa, xb in ew:
        xa = campus['x0'] - 50 if xa is None else xa
        bands.append((min(xa, xb), z - HALF[kind], max(xa, xb), z + HALF[kind]))

    def on_road(x, z):
        for b in bands:
            if b[0] < x < b[2] and b[1] < z < b[3]:
                return True
        return False

    # Features as rings in the real frame.
    items = []
    paths = []
    for e in els:
        t = e.get('tags', {})
        hw = t.get('highway')
        if hw in ('pedestrian', 'footway', 'path') and e['type'] == 'way' and 'geometry' in e:
            if t.get('footway') in ('sidewalk', 'crossing') or t.get('indoor') == 'yes' or t.get('tunnel') or (num(t.get('layer')) or 0) < 0 or t.get('level'):
                continue
            paths.append(([to_game(frame(m(p['lat'], p['lon']))) for p in e['geometry']], 20 if hw == 'pedestrian' else 8))
            continue
        if 'building:part' in t and 'building' not in t:
            continue
        isb = 'building' in t and t['building'] not in ('roof', 'construction')
        lawn = t.get('leisure') in LAWN or t.get('landuse') in LAWN
        turf = t.get('leisure') in TURF
        if not (isb or lawn or turf):
            continue
        rings = []
        if e['type'] == 'way' and 'geometry' in e:
            rings = [[frame(m(p['lat'], p['lon'])) for p in e['geometry']]]
        elif e['type'] == 'relation':
            outer = [[m(p['lat'], p['lon']) for p in mm.get('geometry', [])] for mm in e.get('members', []) if mm.get('role') == 'outer']
            rings = [[frame(p) for p in r] for r in stitch(outer)]
        if not rings or not rings[0]:
            continue
        name = t.get('name', '')
        if name in EXCLUDE:
            continue
        us = [p[0] for r in rings for p in r]
        vs = [p[1] for r in rings for p in r]
        if isb:
            h = num(t.get('height'))
            if h is not None and h < 2:
                h = None  # e.g. the ROM's "0.1"
            lv = num(t.get('building:levels'))
            metres = h or (lv * STOREY_M if lv else 10.0)
            kind = SIGNATURE.get(name, 'building')
            style = style_of(name, t, lv)
        else:
            metres, lv, style = 0, None, None
            kind = 'turf' if turf else 'lawn'
        items.append(dict(id=e['type'][0] + str(e['id']), name=name, kind=kind, style=style, rings=rings, m=metres,
                          levels=lv, box=(min(us), min(vs), max(us), max(vs))))

    # Spatial buckets (50 m) for the sampling.
    B = 50.0
    buckets = {}
    for k, it in enumerate(items):
        b = it['box']
        for i in range(int(b[0] // B), int(b[2] // B) + 1):
            for j in range(int(b[1] // B), int(b[3] // B) + 1):
                buckets.setdefault((i, j), []).append(k)

    cells = {}
    i0, i1 = int(math.ceil(campus['x0'] / CELL)), int(math.floor(campus['x1'] / CELL))
    j0, j1 = int(math.ceil(campus['z0'] / CELL)), int(math.floor(campus['z1'] / CELL))
    for j in range(j0, j1):
        gz = (j + 0.5) * CELL
        for i in range(i0, i1):
            gx = (i + 0.5) * CELL
            if on_road(gx, gz):
                continue
            u, v = to_real(gx, gz)
            best, rank = None, None
            for k in buckets.get((int(u // B), int(v // B)), ()):
                it = items[k]
                b = it['box']
                if not (b[0] <= u <= b[2] and b[1] <= v <= b[3]):
                    continue
                if not point_in_rings((u, v), it['rings']):
                    continue
                r = ({'building': 0, 'turf': 1, 'lawn': 2}.get(it['kind'], 0), (b[2] - b[0]) * (b[3] - b[1]))
                if best is None or r < rank:
                    best, rank = k, r
            if best is not None:
                cells.setdefault(best, set()).add((i, j))

    buildings, lawns, turf = [], [], []
    for k, cs in cells.items():
        it = items[k]
        flat = it['kind'] in ('lawn', 'turf')
        rects = [(a * CELL, b * CELL, (c + 1) * CELL, (d + 1) * CELL) for (a, b, c, d) in largest_rects(cs, 4 if flat else 3)]
        rects = [r for r in rects if min(r[2] - r[0], r[3] - r[1]) >= (8 if flat else 6)]
        if not rects:
            continue
        if it['kind'] == 'lawn':
            lawns.extend(rects)
        elif it['kind'] == 'turf':
            turf.extend(rects)
        else:
            h = height_studs(it['m'])
            buildings.append(dict(it, rects=rects, h=round(h, 1), cells=len(cs)))
    buildings.sort(key=lambda o: -o['cells'])

    # Footpaths: simplified, clipped to the campus, off roads, and not across buildings.
    built = set()
    for o in buildings:
        for r in o['rects']:
            for a in range(int(r[0] // CELL), int(r[2] // CELL)):
                for b in range(int(r[1] // CELL), int(r[3] // CELL)):
                    built.add((a, b))
    segs = []
    for pts, w in paths:
        pts = simplify(pts, 2.0)
        for (ax, az), (bx, bz) in zip(pts, pts[1:]):
            mx, mz = (ax + bx) / 2, (az + bz) / 2
            if not (campus['x0'] < mx < campus['x1'] and campus['z0'] < mz < campus['z1']):
                continue
            length = math.hypot(bx - ax, bz - az)
            if length < 6 or on_road(mx, mz) or (int(mx // CELL), int(mz // CELL)) in built:
                continue
            segs.append((round(ax, 1), round(az, 1), round(bx, 1), round(bz, 1), w))

    # Signs: on the side of the building's largest box nearest a campus street.
    for o in buildings:
        o['sign'] = SIGNS.get(o['name'])

    sig = {o['kind']: o for o in buildings if o['kind'] != 'building'}
    write_lua(os.path.join(ROOT, 'src/server/World/UofT/Data.lua'), campus, ns, ew, buildings, lawns, turf, segs)
    draw(os.path.join(ROOT, 'docs/geo/campus-uoft.svg'), campus, bands, buildings, lawns, turf, segs)
    boxes = sum(len(o['rects']) for o in buildings)
    print(f'{len(buildings)} buildings ({boxes} boxes), {len(lawns)} lawn rects, {len(turf)} turf rects, {len(segs)} path segments')
    print('signature:', ', '.join(f'{k}={v["name"]}' for k, v in sig.items()))


def style_of(name, t, lv):
    mat = (t.get('building:material') or t.get('building:facade:material') or '').lower()
    if mat in ('stone', 'sandstone', 'limestone'):
        return 'stone'
    if mat == 'brick':
        return 'brick'
    if mat == 'glass':
        return 'glass'
    if mat == 'concrete':
        return 'concrete'
    b = t.get('building', '')
    if b == 'church' or t.get('amenity') == 'place_of_worship':
        return 'gothic'
    for n in GLASS_NAMES:
        if n in name:
            return 'glass'
    for n in CONCRETE_NAMES:
        if n in name:
            return 'concrete'
    for n in STONE_NAMES:
        if n in name:
            return 'stone'
    if b in ('house', 'semidetached_house', 'terrace', 'detached'):
        return 'brick'
    if b in ('apartments', 'hotel', 'office', 'commercial') and (lv or 0) >= 12:
        return 'glass'
    if b == 'university':
        return 'concrete' if (lv or 0) >= 6 else 'brick'
    return 'brick'


def simplify(pts, eps):
    if len(pts) < 3:
        return pts
    a, b = pts[0], pts[-1]
    dx, dz = b[0] - a[0], b[1] - a[1]
    L = math.hypot(dx, dz) or 1e-9
    best, k = -1, 0
    for i in range(1, len(pts) - 1):
        d = abs((pts[i][0] - a[0]) * dz - (pts[i][1] - a[1]) * dx) / L
        if d > best:
            best, k = d, i
    if best <= eps:
        return [a, b]
    return simplify(pts[:k + 1], eps)[:-1] + simplify(pts[k:], eps)


def largest_rects(cells, min_cells):
    """Cover cells with rectangles, largest first; leftovers smaller than
    min_cells are dropped. Returns (i0, j0, i1, j1) inclusive. Works per
    connected bounding window to stay fast on big footprints."""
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
            stack = []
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


def lua_str(s):
    return '"' + s.replace('\\', '\\\\').replace('"', '\\"') + '"'


def write_lua(path, campus, ns, ew, buildings, lawns, turf, segs):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    L = ['-- GENERATED by tools/geo/uoft_campus.py from OpenStreetMap data',
         '-- ((c) OpenStreetMap contributors, ODbL 1.0). Do not edit by hand: rerun the tool.',
         '-- The University of Toronto, College St to Bloor St, Queen\'s Park to Spadina Ave,',
         '-- at true scale (docs/UOFT_CAMPUS.md). Game studs, after TorontoLayout\'s shifts.',
         '--   frame: the TorontoLayout values this was fitted to (World/UofT checks them)',
         '--   ns / ew: campus streets { name, kind, x, zSouth, zNorth } / { name, kind, z, xWest, xEast }',
         '--   buildings[i] = { id, name, kind, style, h = top in studs, levels, sign, rects = { {x0, z0, x1, z1}, ... } }',
         '--   kind: "building", or a signature built by hand: "conhall", "rom", "robarts", "uc", "tower"',
         '--   lawns, turf: { x0, z0, x1, z1 }; paths: { x0, z0, x1, z1, width }',
         'return {',
         f'\tframe = {{ universityX = {UNIVERSITY_X:g}, collegeZ = {COLLEGE_Z:g}, bloorZ = {BLOOR_Z:g} }},',
         f'\tcampus = {{ minX = {campus["x0"]:g}, maxX = {campus["x1"]:g}, minZ = {campus["z0"]:g}, maxZ = {campus["z1"]:g} }},',
         '\tns = {']
    for name, kind, x, za, zb in ns:
        L.append(f'\t\t{{ "{name}", "{kind}", {x:g}, {za:g}, {zb:g} }},')
    L.append('\t},')
    L.append('\tew = {')
    for name, kind, z, xa, xb in ew:
        L.append(f'\t\t{{ "{name}", "{kind}", {z:g}, {"nil" if xa is None else "%g" % xa}, {xb:g} }},')
    L.append('\t},')
    L.append('\tbuildings = {')
    for o in buildings:
        rects = ', '.join('{ %g, %g, %g, %g }' % r for r in o['rects'])
        lv = 'nil' if o['levels'] is None else ('%g' % o['levels'])
        sign = 'nil' if not o['sign'] else lua_str(o['sign'])
        L.append(f'\t\t{{ id = "{o["id"]}", name = {lua_str(o["name"])}, kind = "{o["kind"]}", style = "{o["style"]}", h = {o["h"]:g}, levels = {lv}, sign = {sign}, rects = {{ {rects} }} }},')
    L.append('\t},')
    for key, rs in (('lawns', lawns), ('turf', turf)):
        L.append(f'\t{key} = {{')
        for i in range(0, len(rs), 6):
            L.append('\t\t' + ' '.join('{ %g, %g, %g, %g },' % r for r in rs[i:i + 6]))
        L.append('\t},')
    L.append('\tpaths = {')
    for i in range(0, len(segs), 4):
        L.append('\t\t' + ' '.join('{ %g, %g, %g, %g, %g },' % s for s in segs[i:i + 4]))
    L.append('\t},')
    L.append('}')
    open(path, 'w').write('\n'.join(L) + '\n')


COLOURS = {'stone': '#c8b48a', 'brick': '#b07050', 'concrete': '#a8a49c', 'glass': '#7f9fb4', 'gothic': '#d8c890'}


def draw(path, campus, bands, buildings, lawns, turf, segs):
    x0, x1 = campus['x0'] - 60, campus['x1'] + 60
    z0, z1 = campus['z0'] - 60, campus['z1'] + 60
    s = 0.3
    W, H = (x1 - x0) * s + 40, (z1 - z0) * s + 70
    X = lambda x: 20 + (x - x0) * s
    Z = lambda z: 50 + (z - z0) * s
    o = [f'<svg xmlns="http://www.w3.org/2000/svg" width="{W:.0f}" height="{H:.0f}" font-family="Helvetica,Arial" font-size="9">',
         f'<rect width="{W:.0f}" height="{H:.0f}" fill="#e8e4dc"/>',
         '<text x="20" y="22" font-size="15" font-weight="bold">University of Toronto at true scale: Bloor (top) to College (bottom), Spadina (left) to University Ave (right)</text>',
         '<text x="20" y="38" fill="#555">Game studs (1 stud per foot). Data (c) OpenStreetMap contributors, ODbL.</text>']
    for b in bands:
        o.append(f'<rect x="{X(max(b[0], x0)):.1f}" y="{Z(max(b[1], z0)):.1f}" width="{(min(b[2], x1) - max(b[0], x0)) * s:.1f}" height="{(min(b[3], z1) - max(b[1], z0)) * s:.1f}" fill="#9a968e"/>')
    for rs, c in ((lawns, '#9cc47a'), (turf, '#5f9f4a')):
        for r in rs:
            o.append(f'<rect x="{X(r[0]):.1f}" y="{Z(r[1]):.1f}" width="{(r[2] - r[0]) * s:.1f}" height="{(r[3] - r[1]) * s:.1f}" fill="{c}"/>')
    for sg in segs:
        o.append(f'<line x1="{X(sg[0]):.1f}" y1="{Z(sg[1]):.1f}" x2="{X(sg[2]):.1f}" y2="{Z(sg[3]):.1f}" stroke="#f4f0e6" stroke-width="{sg[4] * s:.1f}"/>')
    for ob in buildings:
        for r in ob['rects']:
            o.append(f'<rect x="{X(r[0]):.1f}" y="{Z(r[1]):.1f}" width="{(r[2] - r[0]) * s:.1f}" height="{(r[3] - r[1]) * s:.1f}" fill="{COLOURS.get(ob["style"], "#999")}" stroke="#555" stroke-width="0.3"/>')
    for ob in buildings:
        if ob['name'] and ob['cells'] > 600:
            r = max(ob['rects'], key=lambda q: (q[2] - q[0]) * (q[3] - q[1]))
            o.append(f'<text x="{X((r[0] + r[2]) / 2):.1f}" y="{Z((r[1] + r[3]) / 2):.1f}" text-anchor="middle">{ob["name"][:28].replace("&", "&amp;")}</text>')
    o.append('</svg>')
    open(path, 'w').write('\n'.join(o))


if __name__ == '__main__':
    main()
