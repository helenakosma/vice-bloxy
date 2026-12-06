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
    X0, X1, Z0, Z1, P = -2700, 3200, -1750, 2300, 0.2
    W, H = (X1 - X0) * P, (Z1 - Z0) * P
    sx = lambda x: (x - X0) * P
    sz = lambda z: (z - Z0) * P
    o = ['<svg xmlns="http://www.w3.org/2000/svg" width="%d" height="%d" viewBox="0 0 %d %d" font-family="Helvetica, Arial, sans-serif" font-size="11">' % (W, H + 120, W, H + 120)]
    rect = lambda x0, z0, x1, z1, st: o.append('<rect x="%.1f" y="%.1f" width="%.1f" height="%.1f" %s/>' % (sx(x0), sz(z0), (x1 - x0) * P, (z1 - z0) * P, st))
    poly = lambda pts_, st, closed=False: o.append('<%s points="%s" %s/>' % ('polygon' if closed else 'polyline', ' '.join('%.1f,%.1f' % (sx(x), sz(z)) for x, z in pts_), st))
    text = lambda x, z, t, st='': o.append('<text x="%.1f" y="%.1f" %s>%s</text>' % (sx(x), sz(z), st, t))
    rect(X0, Z0, X1, Z1, 'fill="#cfe0e6"')
    rect(-1900, -770, 2400, 1700, 'fill="none" stroke="#5f8fa3" stroke-dasharray="6 4"')
    text(-1890, 1690, 'terrain water (Regions.LAKE_TERRAIN)', 'fill="#5f8fa3"')
    rect(-1500, -800, 1600, 600, 'fill="none" stroke="#2f6f8f" stroke-dasharray="2 3"')
    text(1100, 590, 'swim bounds', 'fill="#2f6f8f"')
    # Land: skirt, mainland, promenade.
    rect(X0, Z0, -1150, -770, 'fill="#c9cfbf"')
    rect(1150, Z0, X1, -770, 'fill="#c9cfbf"')
    rect(-1150, Z0, 1150, -800, 'fill="#d8d6d0"')
    rect(-1150, -800, 1150, -770, 'fill="#ebe5d6"')
    for bx0, bx1 in ((476, 566), (-700, -630)):
        rect(bx0, -800, bx1, -770, 'fill="#ecd9a0"')
    # Legacy (removed) south.
    for (x0, x1, z0, z1, n) in ((-700, 594, -730, 700, 'legacy Downtown'), (-700, 594, 700, 1200, 'legacy Industrial'), (-1800, -700, -730, 1200, 'legacy Suburbs'), (1100, 2300, -300, 1300, 'legacy Vice Beach')):
        rect(x0, z0, x1, z1, 'fill="none" stroke="#c0392b" stroke-width="1.2" stroke-dasharray="7 5"')
        text(x0 + 15, z0 + 60, n + ' (not generated)', 'fill="#c0392b"')
    for n, z in (('HARBOUR', -560), ('CENTRAL', 0), ('PORTLANDS', 962)):
        o.append('<g stroke="#c0392b" stroke-width="2"><line x1="%.1f" y1="%.1f" x2="%.1f" y2="%.1f"/><line x1="%.1f" y1="%.1f" x2="%.1f" y2="%.1f"/></g>' % (sx(80), sz(z - 20), sx(120), sz(z + 20), sx(80), sz(z + 20), sx(120), sz(z - 20)))
        text(130, z + 5, n + ' stn (removed)', 'fill="#c0392b"')
    # Real geography under this option.
    for line in shore:
        poly([f(u, v) for u, v in line], 'fill="none" stroke="#33495a" stroke-width="1"')
    for line in islands:
        closed = line[0] == line[-1]
        poly([f(u, v) for u, v in line], ('fill="#b9cf9a" fill-opacity="0.85" stroke="#55703a" stroke-width="0.8"' if closed else 'fill="none" stroke="#55703a" stroke-width="0.9"'), closed)
    for line in airport:
        poly([f(u, v) for u, v in line], 'fill="none" stroke="#7d3c98" stroke-width="1.2" stroke-dasharray="4 2"')
    for ref, line in runways:
        poly([f(u, v) for u, v in line], 'fill="none" stroke="#7d3c98" stroke-width="3"')
    for name, line in ferries:
        poly([f(u, v) for u, v in line], 'fill="none" stroke="#d35400" stroke-width="1.5" stroke-dasharray="5 3"')
    # In-game streets.
    for n, z in (('Queen St', -1616), ('King St', -1293), ('Front St', -1040), ('Queens Quay', -836)):
        o.append('<line x1="%.1f" y1="%.1f" x2="%.1f" y2="%.1f" stroke="#ffffff" stroke-width="%.1f"/>' % (sx(-1110), sz(z), sx(1110), sz(z), 64 * P))
        text(-1140, z - 10, n, 'fill="#555"')
    for n, x in (('Bathurst', -790), ('University', -520), ('Bay', -325), ('Yonge', 100), ('Church', 303), ('Jarvis', 464), ('Sherbourne', 650), ('Parliament', 900)):
        o.append('<line x1="%.1f" y1="%.1f" x2="%.1f" y2="%.1f" stroke="#ffffff" stroke-width="%.1f"/>' % (sx(x), sz(Z0), sx(x), sz(-836), 40 * P))
        text(x + 6, Z0 + 40, n, 'fill="#555" transform="rotate(0)"')
    rect(69, -1105, 131, -895, 'fill="#e74c3c"')
    text(140, -1000, 'UNION (Line 1 terminus)', 'fill="#b03a2e" font-weight="bold"')
    rect(-473, -965, -369, -901, 'fill="#8e6e53"')
    text(-470, -975, 'Union Station', 'fill="#5d4037"')
    o.append('<circle cx="%.1f" cy="%.1f" r="5" fill="#d35400"/>' % (sx(-67), sz(-784)))
    text(-60, -745, 'ferry.jack_layton (in game)', 'fill="#d35400"')
    for k in ('Jack Layton Ferry Terminal', 'Centre Island ferry dock', "Ward's Island ferry dock", "Hanlan's Point ferry dock", 'Billy Bishop airport (aerodrome centre)'):
        x, z = f(*pts[k])
        o.append('<circle cx="%.1f" cy="%.1f" r="3.5" fill="#1a1a1a"/>' % (sx(x), sz(z)))
        text(x + 8, z + 4, k + (' (real)' if k.startswith('Jack') else ''), 'fill="#1a1a1a"')
    o.append('<text x="10" y="%d" font-size="15" font-weight="bold">Vice Bloxy waterfront layout. %s</text>' % (H + 22, title))
    o.append('<text x="10" y="%d">Grey: mainland as built (the promenade is lighter, the beaches sand-coloured). Green-grey: plain ground past the map edge. Red dashed: legacy content, no longer generated.</text>' % (H + 42))
    o.append('<text x="10" y="%d">Green: islands, dark line: real shoreline, purple: Billy Bishop runways and outline, orange dashed: real ferry routes, all projected with this option (PROVISIONAL, needs approval).</text>' % (H + 60))
    o.append('<text x="10" y="%d">Black dots: real docks and the airport under this option. Studs, north up (-Z). 1 px = 5 studs.</text>' % (H + 78))
    o.append('<text x="10" y="%d" fill="#444">Geography (c) OpenStreetMap contributors, ODbL 1.0 (openstreetmap.org/copyright). Generated by tools/geo/waterfront_projection.py.</text>' % (H + 100))
    o.append('</svg>')
    open(path, 'w').write('\n'.join(o))

if __name__ == '__main__':
    main()
