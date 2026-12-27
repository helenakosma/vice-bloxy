#!/usr/bin/env python3
"""Every named street from the lake to Bloor, at its real position (docs/TRUE_SCALE.md).

Reads OpenStreetMap streets (Overpass JSON with `out tags geom`, (c) OpenStreetMap
contributors, ODbL 1.0) and writes, in the one map projection (tools/geo/frame.py):
  src/server/World/Streets.lua      centre lines the server builds (TorontoLayout.STREETS)
  tools/geo/data/streets_game.json  the same for the other generators (road bands)
  docs/geo/streets.svg              overhead preview

Usage:
  python3 -I tools/geo/toronto_streets.py --fetch EXTRACT.json   # download once
  python3 -I tools/geo/toronto_streets.py EXTRACT.json

How a street gets into the game:
  1. Ways with the same name (East/West dropped) are one street. Its centre line
     is sampled every STEP studs across its main direction; carriageways closer
     than MERGE studs (University Ave, Lake Shore Blvd) become one road down the
     middle. Each run of samples becomes a polyline, simplified to EPS studs.
  2. Road widths are real ones (KINDS: 20 m for main streets, ~13 m for side
     streets, wider for University Ave and Spadina Ave), not stretched.
  3. Exceptions, all on purpose:
     * Yonge St is a straight line at x 100 (Line 1 and the Eaton Centre are
       built on it). The frame is fitted to it (tools/geo/frame.py): the real
       centre line is within 2 m of x 100 from Front to Bloor; at its south end
       it bends about 14 m east to meet Queens Quay. Streets that end on Yonge
       are joined to that line.
     * Queens Quay stays the straight waterfront edge at z -836 (World/Waterfront
       is not real yet); streets stop at it.
     * (Queen St and Dundas St used to be moved 2 m south and 7 m north to give
       the Eaton Centre 12-stud margins; unpinned 2026-12-26: the mall's plan is
       about 1 m longer than the real gap between their sidewalk edges, so its
       Queen and Dundas corners stand 1-2 studs onto the sidewalks.)
     * Expressways (the Gardiner, the DVP) and their ramps are left out.
"""
import json, math, os, re, sys, urllib.parse, urllib.request

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
sys.path.insert(0, HERE)
import frame as F  # noqa: E402

BBOX = '43.630,-79.425,43.680,-79.350'
QUERY = ('[out:json][timeout:180];way["highway"~"^(trunk|primary|secondary|tertiary|residential|unclassified|living_street|construction)$"]'
         '["name"](%s);out tags geom;' % BBOX)
BOUNDS = dict(minX=-7050, maxX=4550, minZ=-12000, maxZ=-800)
YONGE_X, WATERFRONT_Z = 100.0, -836.0
STEP, MERGE, LINK, EPS, MIN_LEN = 8.0, 140.0, 45.0, 2.5, 60.0
# World/Roads.KINDS: width, walk (half band = width / 2 + walk).
KINDS = {'major': (42, 12), 'street': (32, 8), 'residential': (30, 7), 'yonge': (56, 12), 'arterial': (64, 10),
         'wide': (96, 14), 'grand': (130, 14)}
KIND_OF_CLASS = {'trunk': 'major', 'primary': 'major', 'secondary': 'major', 'tertiary': 'street',
                 'unclassified': 'residential', 'residential': 'residential', 'living_street': 'residential'}
KIND_OF_NAME = {'University Ave': 'grand', 'Spadina Ave': 'wide'}
SKIP = {'Yonge St', 'Queens Quay', 'James St'}  # James St: the Eaton Centre's west lane, closed to cars
# Game z where a street must cross Yonge, moving the whole street: none (see 3. above).
PIN_AT_YONGE = {}
SUFFIX = {'Street': 'St', 'Avenue': 'Ave', 'Road': 'Rd', 'Boulevard': 'Blvd', 'Crescent': 'Cres', 'Place': 'Pl',
          'Square': 'Sq', 'Lane': 'Ln', 'Drive': 'Dr', 'Court': 'Ct', 'Terrace': 'Terr', 'Gardens': 'Gdns',
          'Circle': 'Circ', 'Park': 'Park', 'Walk': 'Walk', 'Way': 'Way', 'Mews': 'Mews', 'Gate': 'Gate'}
# Real places the layout needs (lat, lon), from OpenStreetMap.
PLACES = {
    'NEEDLE': (43.642566, -79.387057),        # CN Tower
    'DOME': (43.641438, -79.389353),          # Rogers Centre
    'UNION': (43.645235, -79.380585),         # Union Station, the building's centre
    'CITY_HALL': (43.653524, -79.384123),     # Toronto City Hall
    'MARKET_SQUARE': (43.649250, -79.371850), # Market Square, 80 Front St E
    'HTO_PARK': (43.638300, -79.389300),
    'SUGAR_BEACH': (43.643000, -79.366600),
}


def short(name):
    name = re.sub(r' (East|West|North|South)$', '', name).replace('St. ', 'St ')
    w = name.split(' ')
    if len(w) > 1 and w[-1] in SUFFIX:
        w[-1] = SUFFIX[w[-1]]
    return ' '.join(w)


def simplify(pts, eps):
    if len(pts) < 3:
        return pts
    (ax, az), (bx, bz) = pts[0], pts[-1]
    dx, dz = bx - ax, bz - az
    L = math.hypot(dx, dz) or 1e-9
    k, dmax = 0, -1
    for i in range(1, len(pts) - 1):
        d = abs((pts[i][0] - ax) * dz - (pts[i][1] - az) * dx) / L
        if d > dmax:
            k, dmax = i, d
    if dmax <= eps:
        return [pts[0], pts[-1]]
    return simplify(pts[:k + 1], eps)[:-1] + simplify(pts[k:], eps)


def tracks_of(segs, ns):
    """Centre-line runs of one street. ns: sample along z (north-south street)."""
    if ns:
        segs = [((a[1], a[0]), (b[1], b[0]), c) for a, b, c in segs]  # work as (main, cross)
    lo = min(min(a[0], b[0]) for a, b, _ in segs)
    hi = max(max(a[0], b[0]) for a, b, _ in segs)
    open_, done = [], []
    s = math.floor(lo / STEP) * STEP
    while s <= hi:
        hits = []
        for a, b, cls in segs:
            m0, m1 = (a, b) if a[0] <= b[0] else (b, a)
            if m0[0] <= s < m1[0] and m1[0] > m0[0]:
                t = (s - m0[0]) / (m1[0] - m0[0])
                hits.append((m0[1] + t * (m1[1] - m0[1]), cls))
        hits.sort()
        clusters = []
        for c, cls in hits:
            if clusters and c - clusters[-1][-1][0] < MERGE:
                clusters[-1].append((c, cls))
            else:
                clusters.append([(c, cls)])
        nxt = []
        for cl in clusters:
            c = sum(h[0] for h in cl) / len(cl)
            best = None
            for tr in open_:
                if abs(tr['pts'][-1][1] - c) < LINK and (best is None or abs(tr['pts'][-1][1] - c) < abs(best['pts'][-1][1] - c)):
                    best = tr
            if best is not None:
                open_.remove(best)
            else:
                best = dict(pts=[], cls={})
            best['pts'].append((s, c))
            for _, cls in cl:
                best['cls'][cls] = best['cls'].get(cls, 0) + 1
            nxt.append(best)
        done.extend(open_)
        open_ = nxt
        s += STEP
    done.extend(open_)
    out = []
    for tr in done:
        pts = tr['pts'] if not ns else [(p[1], p[0]) for p in tr['pts']]
        out.append((pts, max(tr['cls'], key=tr['cls'].get)))
    return out


def clip(pts):
    """Runs of a polyline inside the map (and north of Queens Quay)."""
    def inside(p):
        return BOUNDS['minX'] <= p[0] <= BOUNDS['maxX'] and BOUNDS['minZ'] <= p[1] <= WATERFRONT_Z
    runs, cur = [], []
    for p in pts:
        if inside(p):
            cur.append(p)
        elif cur:
            runs.append(cur)
            cur = []
    if cur:
        runs.append(cur)
    return runs


def length(pts):
    return sum(math.hypot(b[0] - a[0], b[1] - a[1]) for a, b in zip(pts, pts[1:]))


def z_at(pts, x):
    for a, b in zip(pts, pts[1:]):
        if min(a[0], b[0]) <= x <= max(a[0], b[0]) and a[0] != b[0]:
            return a[1] + (x - a[0]) / (b[0] - a[0]) * (b[1] - a[1])
    return None


def x_at(pts, z):
    for a, b in zip(pts, pts[1:]):
        if min(a[1], b[1]) <= z <= max(a[1], b[1]) and a[1] != b[1]:
            return a[0] + (z - a[1]) / (b[1] - a[1]) * (b[0] - a[0])
    return None


def main():
    args = sys.argv[1:]
    if args and args[0] == '--fetch':
        req = urllib.request.Request('https://overpass.kumi.systems/api/interpreter', data=urllib.parse.urlencode({'data': QUERY}).encode(),
                                     headers={'User-Agent': 'game-map-research/0.1'})
        open(args[1], 'wb').write(urllib.request.urlopen(req, timeout=240).read())
        return
    if not args:
        sys.exit(__doc__)
    els = json.load(open(args[0]))['elements']

    groups = {}
    for e in els:
        t = e.get('tags', {})
        cls = t.get('highway')
        if cls == 'construction':  # closed for works (Queen St at Yonge: the Ontario Line), still a street
            cls = t.get('construction')
        if cls not in KIND_OF_CLASS or 'geometry' not in e or t.get('tunnel') == 'yes' or t.get('area') == 'yes':
            continue
        name = short(t['name'])
        if name in SKIP:
            continue
        pts = [F.game(p['lat'], p['lon']) for p in e['geometry']]
        groups.setdefault(name, []).extend((a, b, cls) for a, b in zip(pts, pts[1:]))

    streets = []
    rank = {'trunk': 0, 'primary': 1, 'secondary': 2, 'tertiary': 3, 'unclassified': 4, 'residential': 5, 'living_street': 6}
    for name, segs in groups.items():
        dx = sum(abs(b[0] - a[0]) for a, b, _ in segs)
        dz = sum(abs(b[1] - a[1]) for a, b, _ in segs)
        ns = dz > dx
        for pts, cls in tracks_of(segs, ns):
            for run in clip(pts):  # on the dense samples, before simplifying
                run = simplify(run, EPS)
                if len(run) >= 2 and length(run) >= MIN_LEN:
                    streets.append(dict(name=name, cls=cls, kind=KIND_OF_NAME.get(name, KIND_OF_CLASS[cls]), pts=run, ns=ns))

    # Pins: shift the whole street so it crosses Yonge where the Eaton Centre needs it.
    for name, z in PIN_AT_YONGE.items():
        cross = [z_at(s['pts'], YONGE_X - 1) for s in streets if s['name'] == name]
        cross = [c for c in cross if c is not None]
        if cross:
            dz = z - cross[0]
            for s in streets:
                if s['name'] == name:
                    s['pts'] = [(p[0], p[1] + dz) for p in s['pts']]
            print('pin %s: moved %+.1f studs (%.1f m) to z %.0f at Yonge' % (name, dz, dz / F.K, z))
    # Ends near Yonge's line join it (the real street bows west of x 100).
    for s in streets:
        for i in (0, -1):
            p = s['pts'][i]
            if not s['ns'] and abs(p[0] - YONGE_X) < 90:
                s['pts'][i] = (YONGE_X, p[1])
    # Ends near Queens Quay's line join it.
    for s in streets:
        for i in (0, -1):
            p = s['pts'][i]
            if s['ns'] and WATERFRONT_Z - p[1] < 60:
                s['pts'][i] = (p[0], WATERFRONT_Z)
    streets = [s for s in streets if length(s['pts']) >= MIN_LEN]
    streets.append(dict(name='Yonge St', cls='primary', kind='yonge', pts=[(YONGE_X, WATERFRONT_Z), (YONGE_X, BOUNDS['minZ'])], ns=True))
    streets.append(dict(name='Queens Quay', cls='primary', kind='arterial', pts=[(BOUNDS['minX'] + 10, WATERFRONT_Z), (BOUNDS['maxX'] - 10, WATERFRONT_Z)], ns=False))
    # Big streets first (they are built first and keep their name in the layout).
    streets.sort(key=lambda s: (rank[s['cls']], -length(s['pts'])))

    def street(name):
        best = None
        for s in streets:
            if s['name'] == name and (best is None or length(s['pts']) > length(best['pts'])):
                best = s
        return best

    def z_on(name, x):
        for s in streets:
            if s['name'] == name and z_at(s['pts'], x) is not None:
                return z_at(s['pts'], x)

    def x_on(name, z):
        for s in streets:
            if s['name'] == name and x_at(s['pts'], z) is not None:
                return x_at(s['pts'], z)

    def half(name):
        w, walk = KINDS[street(name)['kind']]
        return w / 2 + walk

    places = {k: [round(v) for v in F.game(*ll)] for k, ll in PLACES.items()}
    # King & Bay.
    kb = (x_on('Bay St', z_on('King St', -640)), z_on('King St', -640))
    places['FINANCIAL'] = [round(kb[0]), round(kb[1])]
    # Market Square: on Front St East's north sidewalk.
    mx = places['MARKET_SQUARE'][0]
    fz = z_on('Front St', mx)
    rects = {'MARKET_SQUARE': [mx - 150, round(fz - half('Front St') - 100), mx + 150, round(fz - half('Front St'))]}
    # Sankofa Square: Yonge's east sidewalk to Victoria St's west one, Dundas St's
    # south sidewalk to Dundas Square.
    vx = x_on('Victoria St', -6200)
    dz = z_on('Dundas St', 250)
    sq = street('Dundas Sq')
    qz = z_on('Dundas Sq', 250) if sq else dz + 230
    rects['SANKOFA'] = [YONGE_X + 40, round(dz + half('Dundas St')), round(vx - half('Victoria St')), round(qz - (half('Dundas Sq') if sq else 0))]

    os.makedirs(os.path.join(HERE, 'data'), exist_ok=True)
    r1 = lambda v: ('%.1f' % v).rstrip('0').rstrip('.')
    L = ['-- GENERATED by tools/geo/toronto_streets.py: do not edit by hand (docs/TRUE_SCALE.md).',
         '-- Every named street from the lake to Bloor, Bathurst to Parliament, at its real position:',
         '-- the one projection in tools/geo/frame.py (Yonge-aligned, 1 stud per foot, Yonge &',
         '-- Queens Quay at (100, -836)). Derived from OpenStreetMap data (c) OpenStreetMap',
         '-- contributors, ODbL 1.0, https://www.openstreetmap.org/copyright.',
         '--',
         '-- streets: { name, kind (World/Roads.KINDS), { x1, z1, x2, z2, ... } }, big streets first.',
         '-- places: real points { x, z }. rects: { minX, minZ, maxX, maxZ }. Studs.',
         'return {',
         '\tframe = "%s",' % F.FRAME_ID,
         '\tbounds = { minX = %d, maxX = %d, minZ = %d, maxZ = %d },' % (BOUNDS['minX'], BOUNDS['maxX'], BOUNDS['minZ'], BOUNDS['maxZ']),
         '\tstreets = {']
    for s in streets:
        L.append('\t\t{ "%s", "%s", { %s } },' % (s['name'], s['kind'], ', '.join('%s, %s' % (r1(p[0]), r1(p[1])) for p in s['pts'])))
    L.append('\t},')
    L.append('\tplaces = {')
    for k in sorted(places):
        L.append('\t\t%s = { %d, %d },' % (k, places[k][0], places[k][1]))
    L.append('\t},')
    L.append('\trects = {')
    for k in sorted(rects):
        L.append('\t\t%s = { %s },' % (k, ', '.join(str(int(v)) for v in rects[k])))
    L.append('\t},')
    L.append('}')
    open(os.path.join(ROOT, 'src/server/World/Streets.lua'), 'w').write('\n'.join(L) + '\n')
    json.dump(dict(frame=F.FRAME_ID, bounds=BOUNDS, kinds=KINDS,
                   streets=[dict(name=s['name'], kind=s['kind'], pts=[[round(p[0], 1), round(p[1], 1)] for p in s['pts']]) for s in streets],
                   places=places, rects=rects),
              open(os.path.join(HERE, 'data/streets_game.json'), 'w'))
    draw(os.path.join(ROOT, 'docs/geo/streets.svg'), streets)
    names = sorted({s['name'] for s in streets})
    print('%d street runs, %d names, %d points' % (len(streets), len(names), sum(len(s['pts']) for s in streets)))
    for k in sorted(places):
        print('  %-14s %s' % (k, places[k]))
    for k in sorted(rects):
        print('  %-14s %s' % (k, rects[k]))


def draw(path, streets):
    b = BOUNDS
    s = 0.1
    W, H = (b['maxX'] - b['minX']) * s, (b['maxZ'] - b['minZ']) * s
    out = ['<svg xmlns="http://www.w3.org/2000/svg" width="%d" height="%d" viewBox="0 0 %d %d" style="background:#f4f1ea">' % (W, H, W, H)]
    colour = {'grand': '#c05030', 'wide': '#c05030', 'major': '#d08040', 'yonge': '#b02020', 'arterial': '#4070a0', 'street': '#808080', 'residential': '#a8a8a8'}
    for st in streets:
        w, walk = KINDS[st['kind']]
        d = ' '.join('%.1f,%.1f' % ((p[0] - b['minX']) * s, (p[1] - b['minZ']) * s) for p in st['pts'])
        out.append('<polyline points="%s" fill="none" stroke="%s" stroke-width="%.1f" stroke-linecap="round"/>' % (d, colour[st['kind']], (w + 2 * walk) * s))
    seen = set()
    for st in streets:
        if st['kind'] in ('major', 'grand', 'wide', 'yonge') and st['name'] not in seen:
            seen.add(st['name'])
            p = st['pts'][len(st['pts']) // 2]
            out.append('<text x="%.0f" y="%.0f" font-size="22" font-family="sans-serif" fill="#202020">%s</text>' % ((p[0] - b['minX']) * s + 4, (p[1] - b['minZ']) * s - 4, st['name']))
    out.append('</svg>')
    open(path, 'w').write('\n'.join(out))


if __name__ == '__main__':
    main()
