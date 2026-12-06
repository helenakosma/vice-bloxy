#!/usr/bin/env python3
"""Toronto waterfront reference data -> Vice Bloxy studs (docs/WORLD_GEOGRAPHY.md).

Reads OpenStreetMap extracts (Overpass API JSON, (c) OpenStreetMap contributors,
ODbL 1.0), projects them into the game's frame and writes:
  docs/geo/reference_points.json   projected reference points (ODbL, attributed)
  docs/geo/layout-option-a.svg     overhead layout, island projection option A
  docs/geo/layout-option-c.svg     the same with option C
and prints the tables used in docs/WORLD_GEOGRAPHY.md.

Usage:
  python3 -I tools/geo/waterfront_projection.py --fetch CACHE_DIR   # download the extracts once
  python3 -I tools/geo/waterfront_projection.py CACHE_DIR            # project and draw
The raw extracts stay outside the repository (CACHE_DIR); only derived points
and drawings are committed.

Projection (no lat/long is ever treated as Cartesian):
  1. Local tangent plane at Union subway station (TTC node 6997477908):
     east_m = (lon - lon0) * 111320 * cos(lat0), south_m = -(lat - lat0) * 110574.
  2. Rotate into Toronto's street grid (Yonge St is about 17 degrees west of true
     north): u = metres along the east-west streets, v = metres south along Yonge.
  3. Game studs. The mainland's x already exists and is piecewise (street anchors
     below); the lake's x and z use one of the options below (approval needed).
"""
import json, math, os, sys, time, urllib.parse, urllib.request

LAT0, LON0 = 43.64453, -79.38038
KX = 111320 * math.cos(math.radians(LAT0))
KZ = 110574

QUERIES = {
    'streets_shore': '''[out:json][timeout:120];(
 way["highway"]["name"~"^(Front Street (West|East)|Queens Quay (West|East)|Yonge Street|Bay Street|York Street|University Avenue|Bathurst Street|Spadina Avenue|Jarvis Street|Parliament Street|Church Street|Sherbourne Street|Bremner Boulevard|Lower Simcoe Street|Simcoe Street|Cherry Street|Dundas Street (West|East)|Queen Street (West|East)|King Street (West|East))$"](43.635,-79.41,43.66,-79.35););out geom;''',
    'lake': '''[out:json][timeout:120];relation["name"="Lake Ontario"]["natural"="water"];way(r)(43.60,-79.43,43.66,-79.33);out geom;''',
    'airport_ferries': '''[out:json][timeout:120];(way["aeroway"="runway"](43.615,-79.41,43.64,-79.38);relation(85471);way(r.85471);way(10427160);way(13538984);way(33910090);way(4078842);relation["place"="island"](43.60,-79.42,43.66,-79.33););out geom;''',
}

# Reference points (OSM node ids in brackets in docs/GEOGRAPHICAL_SOURCES.md).
POINTS = {
    'Union subway station (TTC)': (43.64453, -79.38038),
    'Jack Layton Ferry Terminal': (43.64016, -79.37514),
    'Centre Island ferry dock': (43.62247, -79.37841),
    "Hanlan's Point ferry dock": (43.62789, -79.38907),
    "Ward's Island ferry dock": (43.63142, -79.35782),
    'Billy Bishop airport (aerodrome centre)': (43.62789, -79.39619),
    'Billy Bishop island ferry terminal': (43.63244, -79.39625),
    'Bathurst St airport ferry terminal (mainland)': (43.63387, -79.39772),
    'Yonge St water taxi': (43.64136, -79.37520),
}

# In-game x of the mainland's north-south streets (TorontoLayout) and their real u
# (metres, averaged over Front..Queen): the map's existing, piecewise x scale.
STREET_X = [  # (name, real u, game x)
    ('Bathurst St', -1740, -790), ('University Ave', -230, -520), ('Bay St', 140, -325),
    ('Yonge St', 341, 100), ('Church St', 635, 303), ('Jarvis St', 847, 464),
    ('Sherbourne St', 1155, 650), ('Parliament St', 1587, 900),
]
V_DOCK = 620   # real dockwall, metres south of Union along Yonge, at the ferry terminal
Z_DOCK = -770  # the game's dockwall (Shared/Regions.PROMENADE_Z)
K = 0.7        # studs per metre: the map's downtown distance scale (TorontoLayout)

def piecewise_x(u):
    pts = STREET_X
    if u <= pts[0][1]:
        a, b = pts[0], pts[1]
    elif u >= pts[-1][1]:
        a, b = pts[-2], pts[-1]
    else:
        for a, b in zip(pts, pts[1:]):
            if a[1] <= u <= b[1]:
                break
    return a[2] + (b[2] - a[2]) * (u - a[1]) / (b[1] - a[1])

OPTIONS = {
    # A: one uniform scale for the lake, x anchored on the ferry terminal's
    # in-game spot between Bay and Yonge (x = -67).
    'a': ('Option A: uniform 0.70 studs/m, anchored at the ferry terminal', lambda u, v: (-67 + K * (u - 262), Z_DOCK + K * (v - V_DOCK))),
    # C: x fitted through the in-game Bathurst St and Parliament St (0.51 studs/m),
    # z at 0.70: islands squeezed east-west by about 27 %.
    'c': ('Option C: x through Bathurst & Parliament (0.51 studs/m), z 0.70 studs/m', lambda u, v: (-790 + (900 + 790) / (1587 + 1740) * (u + 1740), Z_DOCK + K * (v - V_DOCK))),
}

def grid_axes(streets):
    def cross(n1, n2):
        segs = lambda n: [(a, b) for line in streets[n] for a, b in zip(line, line[1:])]
        pts = []
        for (a, b) in segs(n1):
            for (c, d) in segs(n2):
                (x1, y1), (x2, y2), (x3, y3), (x4, y4) = a, b, c, d
                den = (x1 - x2) * (y3 - y4) - (y1 - y2) * (x3 - x4)
                if abs(den) < 1e-9:
                    continue
                t = ((x1 - x3) * (y3 - y4) - (y1 - y3) * (x3 - x4)) / den
                w = -((x1 - x2) * (y1 - y3) - (y1 - y2) * (x1 - x3)) / den
                if 0 <= t <= 1 and 0 <= w <= 1:
                    pts.append((x1 + t * (x2 - x1), y1 + t * (y2 - y1)))
        return (sum(p[0] for p in pts) / len(pts), sum(p[1] for p in pts) / len(pts))
    a, b = cross('Yonge Street', 'Front Street'), cross('Yonge Street', 'Dundas Street')
    dx, dz = a[0] - b[0], a[1] - b[1]
    L = math.hypot(dx, dz)
    s = (dx / L, dz / L)
    return (s[1], -s[0]), s

def main():
    if len(sys.argv) == 3 and sys.argv[1] == '--fetch':
        os.makedirs(sys.argv[2], exist_ok=True)
        for name, q in QUERIES.items():
            for attempt in range(6):
                req = urllib.request.Request('https://overpass-api.de/api/interpreter', data=urllib.parse.urlencode({'data': q}).encode(), headers={'User-Agent': 'game-map-research/0.1'})
                body = urllib.request.urlopen(req, timeout=180).read()
                if body[:1] == b'{':
                    open(os.path.join(sys.argv[2], name + '.json'), 'wb').write(body)
                    break
                time.sleep(8 * (attempt + 1))
            else:
                sys.exit('Overpass is busy: try again later')
        return
    cache = sys.argv[1]
    load = lambda n: json.load(open(os.path.join(cache, n + '.json')))['elements']
    m = lambda la, lo: ((lo - LON0) * KX, -(la - LAT0) * KZ)
    streets = {}
    for e in load('streets_shore'):
        n = e['tags']['name'].replace(' West', '').replace(' East', '')
        streets.setdefault(n, []).append([m(p['lat'], p['lon']) for p in e['geometry']])
    E, S = grid_axes(streets)
    g = lambda p: (p[0] * E[0] + p[1] * E[1], p[0] * S[0] + p[1] * S[1])
    G = lambda la, lo: g(m(la, lo))
    print('grid rotation: %.2f degrees west of true north' % math.degrees(math.atan2(S[0], S[1])))

    lake = load('lake')
    mainland_ids = {22952597, 1249107412, 1249107413, 1249107411, 156193365, 156193368, 22979208, 216862026}
    shore = [[G(p['lat'], p['lon']) for p in w['geometry']] for w in lake if w['id'] in mainland_ids]
    islands = [[G(p['lat'], p['lon']) for p in w['geometry']] for w in lake if w['id'] not in mainland_ids]
    other = load('airport_ferries')
    runways = [(e['tags'].get('ref'), [G(p['lat'], p['lon']) for p in e['geometry']]) for e in other if e['type'] == 'way' and e['tags'].get('aeroway') == 'runway']
    ferries = [(e['tags'].get('name'), [G(p['lat'], p['lon']) for p in e['geometry']]) for e in other if e['type'] == 'way' and e['tags'].get('route') == 'ferry']
    airport = []
    for e in other:
        if e['type'] == 'relation' and e['id'] == 85471:
            for mem in e.get('members', []):
                if mem.get('geometry'):
                    airport.append([G(p['lat'], p['lon']) for p in mem['geometry']])
    pts = {k: G(*v) for k, v in POINTS.items()}

    out = {'attribution': 'Derived from OpenStreetMap data (c) OpenStreetMap contributors, ODbL 1.0, https://www.openstreetmap.org/copyright',
           'frame': 'u: metres east along the street grid, v: metres south along Yonge St, from Union subway station',
           'points': {}}
    for k, (u, v) in pts.items():
        row = {'u_m': round(u), 'v_m': round(v)}
        for key, (_, f) in OPTIONS.items():
            x, z = f(u, v)
            row['option_' + key] = [round(x), round(z)]
        out['points'][k] = row
    for rw, line in runways:
        L = sum(math.hypot(b[0] - a[0], b[1] - a[1]) for a, b in zip(line, line[1:]))
        out['points']['Runway ' + str(rw) + ' length'] = {'m': round(L), 'studs_at_0.70': round(L * K)}
    root = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
    json.dump(out, open(os.path.join(root, 'docs/geo/reference_points.json'), 'w'), indent=1)

    print('\n| Place | real u, v (m) | Option A x, z | Option C x, z |\n|---|---|---|---|')
    for k, r in out['points'].items():
        if 'u_m' in r:
            print('| %s | %d, %d | %d, %d | %d, %d |' % (k, r['u_m'], r['v_m'], *r['option_a'], *r['option_c']))
    for k, r in out['points'].items():
        if 'm' in r:
            print('%s: %d m = %d studs at 0.70' % (k, r['m'], r['studs_at_0.70']))
    a = pts['Jack Layton Ferry Terminal']
    for k in ('Centre Island ferry dock', "Ward's Island ferry dock", "Hanlan's Point ferry dock"):
        b = pts[k]
        real = math.hypot(b[0] - a[0], b[1] - a[1])
        for key, (_, f) in OPTIONS.items():
            pa, pb = f(*a), f(*b)
            print('%s -> %s: real %d m, option %s %d studs (from the in-game terminal at x=-67: %d studs)' % (
                'Ferry terminal', k, real, key.upper(), math.hypot(pb[0] - pa[0], pb[1] - pa[1]), math.hypot(pb[0] + 67, pb[1] - Z_DOCK)))
    print('\nMainland street x vs where each option puts that street\'s real position:')
    for name, u, x in STREET_X:
        print('  %-15s game x %5d | A %6d | C %6d' % (name, x, OPTIONS['a'][1](u, 0)[0], OPTIONS['c'][1](u, 0)[0]))
    for key, (title, f) in OPTIONS.items():
        draw(os.path.join(root, 'docs/geo/layout-option-%s.svg' % key), title, f, shore, islands, runways, ferries, airport, pts)

def draw(path, title, f, shore, islands, runways, ferries, airport, pts):
    """One SVG: the waterfront under projection f (left), a whole-map overview
    with the removed legacy content (right), and a legend underneath."""
    from html import escape
    SHORE = -770  # Regions.PROMENADE_Z
    # Main panel: game window and its place on the page.
    X0, X1, Z0, Z1, P = -2700, 3200, -1760, 2000, 0.2
    MX, MY = 20, 56
    MW, MH = (X1 - X0) * P, (Z1 - Z0) * P
    # Overview panel.
    OX0, OX1, OZ0, OZ1, Q = -2000, 2500, -9900, 1700, 0.058
    OX, OY = MX + MW + 30, MY
    OW, OH = (OX1 - OX0) * Q, (OZ1 - OZ0) * Q
    W = OX + OW + 20
    LEGEND_Y = MY + MH + 30
    H = LEGEND_Y + 150

    o = []
    add = o.append
    sx = lambda x: MX + (x - X0) * P
    sz = lambda z: MY + (z - Z0) * P
    ox = lambda x: OX + (x - OX0) * Q
    oz = lambda z: OY + (z - OZ0) * Q
    HALO = 'paint-order="stroke" stroke="#ffffff" stroke-width="3" stroke-linejoin="round"'

    def rect(x0, z0, x1, z1, st, tx=sx, tz=sz):
        add('<rect x="%.1f" y="%.1f" width="%.1f" height="%.1f" %s/>' % (tx(x0), tz(z0), tx(x1) - tx(x0), tz(z1) - tz(z0), st))

    def line(pts_, st, closed=False, tx=sx, tz=sz):
        if len(pts_) < 2:
            return
        add('<%s points="%s" %s/>' % ('polygon' if closed else 'polyline', ' '.join('%.1f,%.1f' % (tx(x), tz(z)) for x, z in pts_), st))

    def label(px, py, text, st='', size=11, anchor='start', rotate=None):
        tr = ' transform="rotate(%d %.1f %.1f)"' % (rotate, px, py) if rotate else ''
        add('<text x="%.1f" y="%.1f" font-size="%s" text-anchor="%s" %s %s%s>%s</text>' % (px, py, size, anchor, HALO, st, tr, escape(text)))

    add('<svg xmlns="http://www.w3.org/2000/svg" width="%d" height="%d" viewBox="0 0 %d %d" font-family="Helvetica, Arial, sans-serif">' % (W, H, W, H))
    add('<rect width="100%" height="100%" fill="#ffffff"/>')
    add('<defs>'
        '<clipPath id="main"><rect x="%.1f" y="%.1f" width="%.1f" height="%.1f"/></clipPath>' % (MX, MY, MW, MH) +
        '<clipPath id="overview"><rect x="%.1f" y="%.1f" width="%.1f" height="%.1f"/></clipPath>' % (OX, OY, OW, OH) +
        '<clipPath id="water"><rect x="%.1f" y="%.1f" width="%.1f" height="%.1f"/></clipPath>' % (MX, sz(SHORE), MW, sz(Z1) - sz(SHORE)) +
        '<pattern id="hatch" width="6" height="6" patternUnits="userSpaceOnUse" patternTransform="rotate(45)"><line x1="0" y1="0" x2="0" y2="6" stroke="#c0392b" stroke-width="1.2" stroke-opacity="0.5"/></pattern>'
        '</defs>')
    add('<text x="%d" y="26" font-size="17" font-weight="bold">%s</text>' % (MX, escape('Vice Bloxy waterfront layout · ' + title)))
    add('<text x="%d" y="45" font-size="12" fill="#555">%s</text>' % (MX, escape('PROVISIONAL: islands, airport and ferry routes are real geography projected with this option; nothing is built there until a projection is approved.')))

    # ---- Main panel -------------------------------------------------------
    add('<g clip-path="url(#main)">')
    rect(X0, Z0, X1, Z1, 'fill="#cfe0e6"')
    rect(X0, Z0, -1150, SHORE, 'fill="#d3d8c8"')
    rect(1150, Z0, X1, SHORE, 'fill="#d3d8c8"')
    rect(-1150, Z0, 1150, -800, 'fill="#dedbd4"')
    rect(-1150, -800, 1150, SHORE, 'fill="#efe9dc"')
    for bx0, bx1 in ((476, 566), (-700, -630)):
        rect(bx0, -800, bx1, SHORE, 'fill="#ecd9a0"')
    line([(X0, SHORE), (X1, SHORE)], 'fill="none" stroke="#5d5a55" stroke-width="2"')
    # Streets (in game).
    for n, z in (('Queen St', -1616), ('King St', -1293), ('Front St', -1040), ('Queens Quay', -836)):
        add('<line x1="%.1f" y1="%.1f" x2="%.1f" y2="%.1f" stroke="#ffffff" stroke-width="%.1f"/>' % (sx(-1110), sz(z), sx(1110), sz(z), 64 * P))
    for n, x in (('Bathurst', -790), ('University', -520), ('Bay', -325), ('Yonge', 100), ('Church', 303), ('Jarvis', 464), ('Sherbourne', 650), ('Parliament', 900)):
        add('<line x1="%.1f" y1="%.1f" x2="%.1f" y2="%.1f" stroke="#ffffff" stroke-width="%.1f"/>' % (sx(x), sz(Z0), sx(x), sz(-836), 40 * P))
    for n, x in (('Bathurst', -790), ('University', -520), ('Bay', -325), ('Yonge', 100), ('Church', 303), ('Jarvis', 464), ('Sherbourne', 650), ('Parliament', 900)):
        label(sx(x) + 3, sz(-1460), n, 'fill="#666"', 10, 'middle', -90)
    for n, z in (('Queen St', -1616), ('King St', -1293), ('Front St', -1040), ('Queens Quay', -836)):
        label(sx(-1140), sz(z) - 8, n, 'fill="#666"', 10)
    rect(69, -1105, 131, -895, 'fill="#e74c3c"')
    label(sx(140), sz(-1000) + 4, 'UNION · Line 1 terminus', 'fill="#b03a2e" font-weight="bold"', 11)
    rect(-473, -965, -369, -901, 'fill="#8e6e53"')
    label(sx(-421), sz(-975), 'Union Station', 'fill="#5d4037"', 10, 'middle')
    label(sx(-1890), sz(-1600), 'outside the map (plain ground)', 'fill="#6b7360" font-style="italic"', 10)
    label(sx(1170), sz(-1600), 'outside the map (plain ground)', 'fill="#6b7360" font-style="italic"', 10)
    # Real geography, water side only.
    add('<g clip-path="url(#water)">')
    for ln in shore:
        line([f(u, v) for u, v in ln], 'fill="none" stroke="#33495a" stroke-width="1" stroke-dasharray="3 2"')
    for ln in islands:
        closed = ln[0] == ln[-1]
        line([f(u, v) for u, v in ln], ('fill="#b9cf9a" stroke="#55703a" stroke-width="0.8"' if closed else 'fill="none" stroke="#55703a" stroke-width="1"'), closed)
    for ln in airport:
        line([f(u, v) for u, v in ln], 'fill="#e8dcef" fill-opacity="0.6" stroke="#7d3c98" stroke-width="1.2" stroke-dasharray="4 2"')
    for ref, ln in runways:
        line([f(u, v) for u, v in ln], 'fill="none" stroke="#7d3c98" stroke-width="3.5" stroke-linecap="round"')
    for name, ln in ferries:
        line([f(u, v) for u, v in ln], 'fill="none" stroke="#d35400" stroke-width="1.6" stroke-dasharray="6 3"')
    add('</g>')
    rect(-1900, SHORE, 2400, 1700, 'fill="none" stroke="#3d7a94" stroke-width="1.2" stroke-dasharray="8 4"')
    label(sx(2390), sz(1690), 'terrain water', 'fill="#3d7a94"', 10, 'end')
    rect(-1500, -800, 1600, 600, 'fill="none" stroke="#1f5f7f" stroke-width="1" stroke-dasharray="2 3"')
    label(sx(1590), sz(590), 'swim bounds', 'fill="#1f5f7f"', 10, 'end')
    # Docks and the airport.
    jx, jz = f(*pts['Jack Layton Ferry Terminal'])
    add('<circle cx="%.1f" cy="%.1f" r="4" fill="none" stroke="#d35400" stroke-width="1.5"/>' % (sx(jx), sz(jz)))
    add('<circle cx="%.1f" cy="%.1f" r="5" fill="#d35400" stroke="#fff"/>' % (sx(-67), sz(-784)))
    label(sx(-67) + 9, sz(-784) + 16, 'Jack Layton Ferry Terminal', 'fill="#a04000" font-weight="bold"', 11)
    for k, dx, dy, anchor in (('Centre Island ferry dock', -9, -7, 'end'), ("Hanlan's Point ferry dock", 9, 4, 'start'), ("Ward's Island ferry dock", 9, -7, 'start')):
        x, z = f(*pts[k])
        add('<circle cx="%.1f" cy="%.1f" r="4" fill="#1a1a1a" stroke="#fff"/>' % (sx(x), sz(z)))
        label(sx(x) + dx, sz(z) + dy, k, 'fill="#1a1a1a"', 11, anchor)
    ax, az = f(*pts['Billy Bishop airport (aerodrome centre)'])
    top = min((f(u, v)[1] for ln in airport for u, v in ln), default=az)
    label(sx(ax), sz(top) - 6, 'Billy Bishop Airport (reserved)', 'fill="#5b2c6f" font-weight="bold"', 11, 'middle')
    # North arrow and scale bar.
    bx, by = MX + 16, MY + MH - 20
    add('<line x1="%.1f" y1="%.1f" x2="%.1f" y2="%.1f" stroke="#222" stroke-width="3"/>' % (bx, by, bx + 1000 * P, by))
    label(bx, by - 7, '1,000 studs', 'fill="#222"', 10)
    add('<path d="M %.1f %.1f l 7 18 l -7 -5 l -7 5 z" fill="#222"/>' % (MX + MW - 24, MY + 12))
    label(MX + MW - 24, MY + 44, 'N (grid)', 'fill="#222"', 10, 'middle')
    add('</g>')
    add('<rect x="%.1f" y="%.1f" width="%.1f" height="%.1f" fill="none" stroke="#888"/>' % (MX, MY, MW, MH))

    # ---- Overview panel -----------------------------------------------------
    add('<text x="%.1f" y="%.1f" font-size="12" font-weight="bold">Whole map</text>' % (OX, OY - 8))
    add('<g clip-path="url(#overview)">')
    rect(OX0, OZ0, OX1, OZ1, 'fill="#d3d8c8"', ox, oz)
    rect(OX0, SHORE, OX1, OZ1, 'fill="#cfe0e6"', ox, oz)
    rect(-1150, -9520, 1150, -800, 'fill="#dedbd4" stroke="#777" stroke-width="0.6"', ox, oz)
    add('<line x1="%.1f" y1="%.1f" x2="%.1f" y2="%.1f" stroke="#e74c3c" stroke-width="2"/>' % (ox(100), oz(-9084), ox(100), oz(-1000)))
    for z, n in ((-9084, 'Finch'), (-4274, 'Bloor'), (-3131, 'Dundas'), (-1000, 'Union')):
        add('<circle cx="%.1f" cy="%.1f" r="2.5" fill="#e74c3c"/>' % (ox(100), oz(z)))
        label(ox(100) + 6, oz(z) + 3, n, 'fill="#333"', 9)
    for (x0, x1, z0, z1, n) in ((-700, 594, -730, 700, 'Downtown'), (-700, 594, 700, 1200, 'Industrial'), (-1800, -700, -730, 1200, 'Suburbs'), (1100, 2300, -300, 1300, 'Vice Beach')):
        rect(x0, z0, x1, z1, 'fill="url(#hatch)" stroke="#c0392b" stroke-width="0.8"', ox, oz)
        label(ox(x0) + 3, oz(z0) + 10, n, 'fill="#922b21"', 8)
    # Removed Line 1 extension south of Union.
    add('<line x1="%.1f" y1="%.1f" x2="%.1f" y2="%.1f" stroke="#c0392b" stroke-width="1.5" stroke-dasharray="3 2"/>' % (ox(100), oz(-1000), ox(100), oz(962)))
    for z, n in ((-560, 'Harbour'), (0, 'Central'), (962, 'Portlands')):
        add('<circle cx="%.1f" cy="%.1f" r="2.5" fill="#fff" stroke="#c0392b" stroke-width="1.2"/>' % (ox(100), oz(z)))
    label(ox(100) + 6, oz(962) + 3, 'Portlands (removed)', 'fill="#922b21"', 8)
    rect(max(X0, OX0), Z0, min(X1, OX1), Z1, 'fill="none" stroke="#222" stroke-width="1" stroke-dasharray="3 2"', ox, oz)
    label(ox(min(X1, OX1)) - 3, oz(Z0) - 3, 'waterfront view', 'fill="#222"', 8, 'end')
    add('</g>')
    add('<rect x="%.1f" y="%.1f" width="%.1f" height="%.1f" fill="none" stroke="#888"/>' % (OX, OY, OW, OH))
    label(OX, OY + OH + 14, 'Red hatched: legacy districts and the', 'fill="#922b21"', 9)
    label(OX, OY + OH + 25, 'Harbour, Central and Portlands stations,', 'fill="#922b21"', 9)
    label(OX, OY + OH + 36, 'no longer generated (source kept).', 'fill="#922b21"', 9)

    # ---- Legend ----------------------------------------------------------------
    items = [
        ('rect', '#dedbd4', 'Mainland as built (streets in white)'),
        ('rect', '#efe9dc', 'Promenade (new), beaches in sand'),
        ('line', '#5d5a55', 'Dockwall: the in-game shoreline, z −770'),
        ('dash', '#33495a', 'Real shoreline (OSM), projected'),
        ('rect', '#b9cf9a', 'Toronto Islands (OSM), projected'),
        ('thick', '#7d3c98', 'Billy Bishop runways and outline'),
        ('dash', '#d35400', 'Real ferry routes (OSM), projected'),
        ('dot', '#d35400', 'Ferry terminal: in game (filled), real (ring)'),
        ('dash', '#3d7a94', 'Terrain water and swim bounds'),
    ]
    cols, colW = 3, (MW) / 3
    for i, (kind, colour, text) in enumerate(items):
        x = MX + (i % cols) * colW
        y = LEGEND_Y + (i // cols) * 22
        if kind == 'rect':
            add('<rect x="%.1f" y="%.1f" width="18" height="12" fill="%s" stroke="#888" stroke-width="0.5"/>' % (x, y - 10, colour))
        elif kind == 'dot':
            add('<circle cx="%.1f" cy="%.1f" r="5" fill="%s"/>' % (x + 9, y - 4, colour))
        else:
            w = {'line': 2, 'dash': 1.6, 'thick': 3.5}[kind]
            dash = ' stroke-dasharray="5 3"' if kind == 'dash' else ''
            add('<line x1="%.1f" y1="%.1f" x2="%.1f" y2="%.1f" stroke="%s" stroke-width="%s"%s/>' % (x, y - 4, x + 18, y - 4, colour, w, dash))
        add('<text x="%.1f" y="%.1f" font-size="12">%s</text>' % (x + 26, y, escape(text)))
    add('<text x="%d" y="%d" font-size="11" fill="#555">%s</text>' % (MX, LEGEND_Y + 3 * 22 + 12, escape('Studs, grid north up (−Z; 17° west of true north). Removed content is shown in the whole-map panel only.')))
    add('<text x="%d" y="%d" font-size="11" fill="#555">%s</text>' % (MX, LEGEND_Y + 3 * 22 + 30, escape('Geography © OpenStreetMap contributors, ODbL 1.0 (openstreetmap.org/copyright). Generated by tools/geo/waterfront_projection.py.')))
    add('</svg>')
    open(path, 'w').write('\n'.join(o))


if __name__ == '__main__':
    main()
