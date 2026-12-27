#!/usr/bin/env python3
"""Toronto Metropolitan University at true scale (1 stud per foot) from OpenStreetMap.

Reads an Overpass JSON extract ((c) OpenStreetMap contributors, ODbL 1.0) of
buildings, highways and leisure areas round Yonge & Gould, and writes:
  src/server/World/Campus/Data.lua   what the server builds (World/Campus)
  docs/geo/campus-tmu.svg            overhead preview

Usage:
  python3 -I tools/geo/tmu_campus.py OSM_JSON

The extract: the Overpass queries in docs/TMU_CAMPUS.md (bbox
43.6535,-79.3845,43.6635,-79.3700; relations re-fetched with "out geom").

The frame (docs/TMU_CAMPUS.md):
  * u: metres east of Yonge's centre line, v: metres north of Dundas St at
    Yonge, along Yonge (fitted as a straight line).
  * x = YONGE_X + u * K. Church St (u 300) and Jarvis St (u 519) land on the
    game's Church and Jarvis (TorontoLayout.TRUE_X).
  * z: Dundas St, Gerrard St and Carlton St are measured along their length
    (Dundas bends south east of Church); between them z runs linearly for each
    u, so each lands on the game's straight street. North of Carlton z = Carlton
    - (v - Carlton(u)) * K; south of Dundas the Queen-Dundas block keeps the
    Eaton Centre's length (1515 studs for 453 m).
  * Buildings are sampled on the game's 4-stud grid and merged into boxes.
"""
import json, math, os, sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
sys.path.insert(0, HERE)
from toronto_blocks import height_studs, point_in_rings, stitch, num, STOREY_M  # noqa: E402
from uoft_campus import largest_rects, simplify, lua_str  # noqa: E402
import frame as F  # noqa: E402  (the one map projection)

LAT0, LON0 = 43.6585, -79.3800
KX = 111320 * math.cos(math.radians(LAT0))
KZ = 110574
CELL = 4.0
K = 3.2808  # studs per metre

# The game frame (World/TorontoLayout, true scale). World/Campus checks these.
YONGE_X = 100.0
QUEEN_Z = -4819.0
DUNDAS_Z = -6334.0
GERRARD_Z = -7384.0
CARLTON_Z = -8260.0
QUEEN_TO_DUNDAS = 453.0  # m along Yonge
HALF = {'arterial': 42, 'street': 24, 'residential': 22, 'yonge': 40}  # Roads.KINDS width / 2 + walk
JARVIS_X = YONGE_X + 519.2 * K
CHURCH_X = YONGE_X + 300.0 * K

# Buildings the game builds by hand (World/Campus), by OSM name.
SIGNATURE = {
    'Sheldon & Tracy Levy Student Learning Centre': 'slc',
    'Kerr Hall South': 'kerr', 'Kerr Hall East': 'kerr', 'Kerr Hall West': 'kerr', 'Kerr Hall North': 'kerr',
    'Daphne Cockwell Health Sciences Complex': 'dcc',
    'The Tenor': 'tenor',  # 10 Dundas East, the screens building (World/DowntownLandmarks)
    'Maple Leaf Gardens': 'mac',  # the Mattamy Athletic Centre
    'School of Image Arts': 'ima', 'The Image Centre': 'ima',
}
# Treatments by name (World/RealBlocks styles). TMU's precast-concrete core is
# "brutalist"; Kerr Hall's buff brick is "buff".
STYLES = {
    'Library Building': 'brutalist', 'Podium': 'brutalist', 'Jorgenson Hall': 'brutalist',
    'Eric Palin Hall': 'brutalist', 'Sally Horsfall Eaton Centre': 'brutalist',
    'George Vari Engineering': 'steel', 'Rogers Communications Centre': 'glass',
    'Centre for Urban Innovation': 'victorian', 'Civil Engineering Building': 'victorian',
    'Oakham House': 'gothic', 'Victoria Building': 'deco', 'The Merchandise Building': 'brick',
    'Pitman Hall': 'brick', 'International Living': 'buff', 'Heidelberg Centre': 'brick',
    'Ted Rogers': 'glass',
}
# Building signs (TMU blue, World/Campus), by OSM name prefix.
SIGNS = {
    'Library Building': 'TMU LIBRARY', 'Podium': 'PODIUM', 'Jorgenson Hall': 'JORGENSON HALL',
    'George Vari Engineering': 'GEORGE VARI ENGINEERING', 'Rogers Communications Centre': 'ROGERS COMMUNICATIONS CENTRE',
    'Pitman Hall': 'PITMAN HALL', 'International Living': 'INTERNATIONAL LIVING LEARNING CENTRE',
    'Eric Palin Hall': 'ERIC PALIN HALL', 'Centre for Urban Innovation': 'CENTRE FOR URBAN INNOVATION',
    'Victoria Building': 'VICTORIA BUILDING', 'Oakham House': 'OAKHAM HOUSE', 'Heidelberg Centre': 'HEIDELBERG CENTRE',
    'Civil Engineering Building': 'MONETARY TIMES BUILDING', 'Sally Horsfall Eaton Centre': 'SALLY HORSFALL EATON CENTRE',
}
LAWN = {'park', 'garden', 'common', 'recreation_ground', 'grass', 'village_green'}
TURF = {'pitch', 'stadium', 'track'}


def by_prefix(table, name):
    for k, v in table.items():
        if name.startswith(k):
            return v
    return None


def main():
    if len(sys.argv) < 2:
        sys.exit(__doc__)
    els = json.load(open(sys.argv[1]))['elements']
    m = F.metres  # local metres, the projection's own origin

    # The one map projection (tools/geo/frame.py): local metres -> game studs, and
    # the generated streets' road bands (tools/geo/toronto_streets.py). The
    # campus streets (Gould, McGill, Granby, Wood, Sheard...) are in World/Streets.
    roads = F.Roads()

    def frame(p):
        return p

    def to_game(p):
        return F.game_m(p[0], p[1])

    def to_real(x, z):
        return F.local_m(x, z)

    H = roads.half
    yonge_e = YONGE_X + H('Yonge St')
    jarvis_w = min(roads.x_at('Jarvis St', z) for z in (-6400, -7400, -8400)) - H('Jarvis St')
    # Dundas St bends north going east: the campus rect stops at its north edge
    # at Yonge (so it holds and paves nothing south of Dundas); the buildings are
    # sampled to its edge at Jarvis (on_road keeps them north of Dundas).
    dundas_n = min(roads.z_at('Dundas St', x) for x in (yonge_e, jarvis_w)) - H('Dundas St')
    dundas_far = max(roads.z_at('Dundas St', x) for x in (yonge_e, jarvis_w)) - H('Dundas St')
    wood = roads.z_at('Wood St', 700)
    gerrard_s = roads.z_at('Gerrard St', 400) + H('Gerrard St')
    victoria = roads.x_at('Victoria St', -6400)
    bond = roads.x_at('Bond St', -6600)
    gould = roads.z_at('Gould St', 760)
    gould_road_end = max(p[0] for st in roads.streets if st['name'] == 'Gould St' for p in st['pts'] if p[0] < 600)
    print(f'Victoria x {victoria:.0f}, Bond {bond:.0f}; Gould z {gould:.0f}, Wood {wood:.0f}; Dundas north edge {dundas_n:.0f}')
    ns, ew = [], []
    # Pedestrian ways: Gould St from the end of its road (Victoria St) to Bond St
    # (OSM tags it pedestrian there), and Victoria St north of Dundas
    # (pedestrian to Gould, then Nelson Mandela Walk to Gerrard).
    GOULD_W, VIC_W = 52, 40
    gould_rect = (gould_road_end, gould - GOULD_W / 2, bond - H('Bond St'), gould + GOULD_W / 2)
    vic_rect = (victoria - VIC_W / 2, gerrard_s, victoria + VIC_W / 2, roads.z_at('Dundas St', victoria) - H('Dundas St'))
    area = (yonge_e, wood + H('Wood St'), jarvis_w, dundas_n)
    walks = [gould_rect, vic_rect]
    bands = []

    def on_road(x, z):
        if roads.on_road(x, z):
            return True
        dz = roads.z_at('Dundas St', x)  # the campus is north of Dundas (it bends)
        if dz is not None and z > dz - H('Dundas St'):
            return True
        for b in walks:
            if b[0] < x < b[2] and b[1] < z < b[3]:
                return True
        return False

    # Features as rings in the real frame.
    items, paths = [], []
    for e in els:
        t = e.get('tags', {})
        hw = t.get('highway')
        if hw in ('pedestrian', 'footway', 'path') and e['type'] == 'way' and 'geometry' in e:
            if t.get('footway') in ('sidewalk', 'crossing') or t.get('indoor') == 'yes' or t.get('tunnel') or (num(t.get('layer')) or 0) < 0 or t.get('level'):
                continue
            paths.append(([to_game(frame(m(p['lat'], p['lon']))) for p in e['geometry']], 10 if hw == 'pedestrian' else 6))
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
        us = [p[0] for r in rings for p in r]
        vs = [p[1] for r in rings for p in r]
        if isb:
            h = num(t.get('height'))
            lv = num(t.get('building:levels'))
            metres = h if h and h >= 2 else (lv * STOREY_M if lv else 10.0)
            kind = SIGNATURE.get(name, 'building')
            style = by_prefix(STYLES, name) or style_of(t, lv)
        else:
            metres, lv, style = 0, None, None
            kind = 'turf' if turf else 'lawn'
        items.append(dict(id=e['type'][0] + str(e['id']), name=name, kind=kind, style=style, rings=rings, m=metres,
                          levels=lv, box=(min(us), min(vs), max(us), max(vs))))

    B = 50.0
    buckets = {}
    for k, it in enumerate(items):
        b = it['box']
        for i in range(int(b[0] // B), int(b[2] // B) + 1):
            for j in range(int(b[1] // B), int(b[3] // B) + 1):
                buckets.setdefault((i, j), []).append(k)

    cells = {}
    i0, i1 = int(math.ceil(area[0] / CELL)), int(math.floor(area[2] / CELL))
    j0, j1 = int(math.ceil(area[1] / CELL)), int(math.floor(dundas_far / CELL))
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
                r = ({'lawn': 2, 'turf': 1}.get(it['kind'], 0), (b[2] - b[0]) * (b[3] - b[1]))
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
            buildings.append(dict(it, rects=rects, h=round(height_studs(it['m']), 1), cells=len(cs),
                                  sign=by_prefix(SIGNS, it['name'])))
    buildings.sort(key=lambda o: -o['cells'])

    # The hand-built ones: one bounding rect per kind.
    signature = {}
    for o in buildings:
        if o['kind'] == 'building':
            continue
        b = signature.get(o['kind'], [math.inf, math.inf, -math.inf, -math.inf])
        for r in o['rects']:
            b = [min(b[0], r[0]), min(b[1], r[1]), max(b[2], r[2]), max(b[3], r[3])]
        signature[o['kind']] = b

    # Footpaths: clipped to the area, off roads, not across buildings.
    built = set()
    for o in buildings:
        for r in o['rects']:
            for a in range(int(r[0] // CELL), int(r[2] // CELL)):
                for b in range(int(r[1] // CELL), int(r[3] // CELL)):
                    built.add((a, b))
    segs = []
    for pl, w in paths:
        pl = simplify(pl, 2.0)
        for (ax, az), (bx, bz) in zip(pl, pl[1:]):
            mx, mz = (ax + bx) / 2, (az + bz) / 2
            if not (area[0] < mx < area[2] and area[1] < mz < dundas_far):
                continue
            if math.hypot(bx - ax, bz - az) < 6 or on_road(mx, mz) or (int(mx // CELL), int(mz // CELL)) in built:
                continue
            segs.append((round(ax, 1), round(az, 1), round(bx, 1), round(bz, 1), w))

    frame_check = F.FRAME_ID
    write_lua(os.path.join(ROOT, 'src/server/World/Campus/Data.lua'), frame_check, area, gould_rect, vic_rect, ns, ew, signature, buildings, lawns, turf, segs)
    draw(os.path.join(ROOT, 'docs/geo/campus-tmu.svg'), area, bands, walks, buildings, lawns, turf, segs)
    boxes = sum(len(o['rects']) for o in buildings)
    print(f'{len(buildings)} buildings ({boxes} boxes), {len(lawns)} lawn rects, {len(turf)} turf rects, {len(segs)} path segments')
    print('signature:', ', '.join(f'{k}={[round(x) for x in v]}' for k, v in signature.items()))
    for o in buildings[:30]:
        print('  %-48s %-10s %-10s %5.1f m -> %5.1f studs' % (o['name'][:48] or o['id'], o['kind'], o['style'], o['m'], o['h']))


def style_of(t, lv):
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
    if b in ('house', 'semidetached_house', 'terrace', 'detached'):
        return 'victorian'
    if b in ('apartments', 'hotel', 'office', 'commercial', 'residential') and (lv or 0) >= 12:
        return 'glass'
    if b == 'university':
        return 'brutalist' if (lv or 0) >= 6 else 'buff'
    return 'brick' if (lv or 0) < 6 else 'concrete'


def write_lua(path, frame_check, area, gould, vic, ns, ew, signature, buildings, lawns, turf, segs):
    r1 = lambda v: ('%d' % v) if abs(v - round(v)) < 1e-6 else ('%.1f' % v)
    rect = lambda r: '{ ' + ', '.join(r1(v) for v in r) + ' }'
    L = ['-- GENERATED by tools/geo/tmu_campus.py from OpenStreetMap data',
         '-- ((c) OpenStreetMap contributors, ODbL 1.0). Do not edit by hand: rerun the tool.',
         '-- Toronto Metropolitan University at true scale, Yonge to Jarvis, Dundas to',
         '-- Wood St (docs/TMU_CAMPUS.md). Rects are { x0, z0, x1, z1 } in game studs.',
         '--   frame: the map projection (tools/geo/frame.py; World/Campus checks it)',
         '--   area: the campus lots; gould, victoria: the pedestrian ways',
         '--   ns, ew: empty (the campus streets are in World/Streets now)',
         '--   signature: bounding rects of the hand-built buildings (World/Campus)',
         '--   buildings[i] = { id, name, kind, style, h = top in studs, levels, sign, rects }',
         '--   paths[i] = { x0, z0, x1, z1, width }',
         'return {',
         '\tframe = "%s",' % frame_check,
         '\tarea = ' + rect(area) + ',',
         '\tgould = ' + rect(gould) + ',',
         '\tvictoria = ' + rect(vic) + ',',
         '\tns = {']
    for s in ns:
        L.append('\t\t{ %s, "%s", %s, %s, %s },' % (lua_str(s[0]), s[1], r1(s[2]), r1(s[3]), r1(s[4])))
    L.append('\t},')
    L.append('\tew = {')
    for s in ew:
        L.append('\t\t{ %s, "%s", %s, %s, %s },' % (lua_str(s[0]), s[1], r1(s[2]), r1(s[3]), r1(s[4])))
    L.append('\t},')
    L.append('\tsignature = {')
    for k in sorted(signature):
        L.append('\t\t%s = %s,' % (k, rect(signature[k])))
    L.append('\t},')
    L.append('\tbuildings = {')
    for o in buildings:
        L.append('\t\t{ id = "%s", name = %s, kind = "%s", style = "%s", h = %s, levels = %s, sign = %s, rects = { %s } },' % (
            o['id'], lua_str(o['name']), o['kind'], o['style'], r1(o['h']), r1(o['levels']) if o['levels'] else 'nil',
            lua_str(o['sign']) if o['sign'] else 'nil', ', '.join(rect(r) for r in o['rects'])))
    L.append('\t},')
    for key, rs in (('lawns', lawns), ('turf', turf)):
        L.append('\t%s = {' % key)
        for i in range(0, len(rs), 6):
            L.append('\t\t' + ' '.join(rect(r) + ',' for r in rs[i:i + 6]))
        L.append('\t},')
    L.append('\tpaths = {')
    for i in range(0, len(segs), 6):
        L.append('\t\t' + ' '.join(rect(s) + ',' for s in segs[i:i + 6]))
    L.append('\t},')
    L.append('}')
    open(path, 'w').write('\n'.join(L) + '\n')


COLOURS = {'brutalist': '#a9a59b', 'buff': '#cdb68a', 'brick': '#a5583f', 'victorian': '#94422f', 'glass': '#6f8fa3',
           'steel': '#b9bec4', 'concrete': '#a6a49d', 'gothic': '#cdbd92', 'deco': '#c6ba9f', 'stone': '#c4b8a0'}


def draw(path, area, bands, walks, buildings, lawns, turf, segs):
    x0, z0, x1, z1 = area[0] - 60, area[1] - 60, area[2] + 60, area[3] + 1600
    S = 900.0 / (x1 - x0)
    sx = lambda x: (x - x0) * S + 10
    sz = lambda z: (z - z0) * S + 40
    o = ['<svg xmlns="http://www.w3.org/2000/svg" width="%d" height="%d" font-family="sans-serif">' % (920, sz(z1) + 20),
         '<rect width="100%" height="100%" fill="#f4f2ee"/>',
         '<text x="10" y="24" font-size="13">TMU at true scale (studs; north up). Generated by tools/geo/tmu_campus.py from OpenStreetMap.</text>']
    for b in bands:
        o.append('<rect x="%.1f" y="%.1f" width="%.1f" height="%.1f" fill="#d9d6d0"/>' % (sx(max(b[0], x0)), sz(max(b[1], z0)), (min(b[2], x1) - max(b[0], x0)) * S, (min(b[3], z1) - max(b[1], z0)) * S))
    for b in walks:
        o.append('<rect x="%.1f" y="%.1f" width="%.1f" height="%.1f" fill="#e8dcc0"/>' % (sx(b[0]), sz(b[1]), (b[2] - b[0]) * S, (b[3] - b[1]) * S))
    for rs, col in ((lawns, '#9cc283'), (turf, '#5fa152')):
        for r in rs:
            o.append('<rect x="%.1f" y="%.1f" width="%.1f" height="%.1f" fill="%s"/>' % (sx(r[0]), sz(r[1]), (r[2] - r[0]) * S, (r[3] - r[1]) * S, col))
    for b in buildings:
        col = '#1f4e9c' if b['kind'] != 'building' else COLOURS.get(b['style'], '#999')
        for r in b['rects']:
            o.append('<rect x="%.1f" y="%.1f" width="%.1f" height="%.1f" fill="%s" stroke="#333" stroke-width="0.3"/>' % (sx(r[0]), sz(r[1]), (r[2] - r[0]) * S, (r[3] - r[1]) * S, col))
    for s in segs:
        o.append('<line x1="%.1f" y1="%.1f" x2="%.1f" y2="%.1f" stroke="#c8b98f" stroke-width="%.1f"/>' % (sx(s[0]), sz(s[1]), sx(s[2]), sz(s[3]), max(0.6, s[4] * S)))
    for b in buildings:
        if b['kind'] != 'building' or b['sign']:
            r = max(b['rects'], key=lambda r: (r[2] - r[0]) * (r[3] - r[1]))
            o.append('<text x="%.1f" y="%.1f" font-size="8" text-anchor="middle">%s</text>' % (sx((r[0] + r[2]) / 2), sz((r[1] + r[3]) / 2), (b['sign'] or b['kind']).replace('&', '&amp;')))
    o.append('</svg>')
    open(path, 'w').write('\n'.join(o))


if __name__ == '__main__':
    main()
