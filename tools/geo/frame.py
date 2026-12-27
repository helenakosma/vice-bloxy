"""The one map projection for Toronto (docs/TRUE_SCALE.md).

Every generator (streets, real buildings, campuses) puts OpenStreetMap
coordinates into the game with this, so everything lines up with everything
else and with the real map. No per-area stretching.

  * 1 stud per foot: K = 3.2808 studs per metre (the Eaton Centre's scale).
  * Yonge-aligned: game north (-z) runs along Yonge St, Front to Bloor (17.1
    degrees west of true north), game east (+x) at right angles to it.
  * Yonge's real centre line, Front to Bloor, is x 100 (within 2 m).

Equirectangular around LAT0/LON0 (less than 0.1 % error over downtown).
"""
import math

K = 3.2808
LAT0, LON0 = 43.6400, -79.3770
KX = 111320 * math.cos(math.radians(LAT0))  # metres per degree of longitude
KZ = 110574                                 # metres per degree of latitude
# Fitted to Yonge St (re-fit 2026-12-26, approved by the user): game north runs
# along the least-squares line through Yonge's OpenStreetMap centre line from
# Front St to Bloor St, and that line is x 100 (residuals within 7 studs, 2 m,
# Front to Bloor). The origin is where that line meets z -836 (Queens Quay's
# straight legacy edge); the real Yonge & Queens Quay corner is about 45 studs
# east of it, where Yonge bends at its south end. The first frame (2026-12-25)
# anchored on that corner and put the rest of real Yonge up to 48 studs west of
# x 100.
ORIGIN_LAT, ORIGIN_LON = 43.6419096, -79.3748351
NX, NY = -0.294121, 0.955768   # game north: 17.1 degrees west of true north
EX, EY = NY, -NX               # game east
ORIGIN_X, ORIGIN_Z = 100.0, -836.0
FRAME_ID = 'yonge-1to1-2026-12-26'


def metres(lat, lon):
    """Local metres (east, north) from LAT0/LON0."""
    return ((lon - LON0) * KX, (lat - LAT0) * KZ)


_OX, _OY = metres(ORIGIN_LAT, ORIGIN_LON)


def game(lat, lon):
    """OpenStreetMap lat/lon -> game (x, z) in studs."""
    e, n = metres(lat, lon)
    de, dn = e - _OX, n - _OY
    return (ORIGIN_X + (de * EX + dn * EY) * K, ORIGIN_Z - (de * NX + dn * NY) * K)


def latlon(x, z):
    """Game (x, z) -> lat/lon (for checking against a real map)."""
    u = (x - ORIGIN_X) / K        # metres east along the grid
    v = -(z - ORIGIN_Z) / K       # metres north along Yonge
    de, dn = u * EX + v * NX, u * EY + v * NY
    return (LAT0 + (dn + _OY) / KZ, LON0 + (de + _OX) / KX)


def game_m(e, n):
    """Local metres (east, north from LAT0/LON0, as metres()) -> game (x, z)."""
    de, dn = e - _OX, n - _OY
    return (ORIGIN_X + (de * EX + dn * EY) * K, ORIGIN_Z - (de * NX + dn * NY) * K)


def local_m(x, z):
    """Game (x, z) -> local metres (east, north), the inverse of game_m."""
    u = (x - ORIGIN_X) / K
    v = -(z - ORIGIN_Z) / K
    return (u * EX + v * NX + _OX, u * EY + v * NY + _OY)


class Roads:
    """The generated streets (tools/geo/data/streets_game.json, written by
    toronto_streets.py) as road bands: centre line +- half the road and sidewalk."""

    def __init__(self, path=None):
        import json, os
        path = path or os.path.join(os.path.dirname(os.path.abspath(__file__)), 'data', 'streets_game.json')
        d = json.load(open(path))
        if d['frame'] != FRAME_ID:
            raise SystemExit('streets_game.json is in frame %s, not %s: rerun toronto_streets.py' % (d['frame'], FRAME_ID))
        self.streets = d['streets']
        self.kinds = d['kinds']
        self.segs = []
        self.grid = {}
        for st in self.streets:
            w, walk = self.kinds[st['kind']]
            half = w / 2 + walk
            for a, b in zip(st['pts'], st['pts'][1:]):
                k = len(self.segs)
                self.segs.append((a[0], a[1], b[0], b[1], half, st['name']))
                for i in range(int(min(a[0], b[0]) - half) // 64, int(max(a[0], b[0]) + half) // 64 + 1):
                    for j in range(int(min(a[1], b[1]) - half) // 64, int(max(a[1], b[1]) + half) // 64 + 1):
                        self.grid.setdefault((i, j), []).append(k)

    def near(self, x, z):
        """(distance to the band edge, street name) of the nearest road; < 0 inside it."""
        best = (1e9, None)
        for k in self.grid.get((int(x) // 64, int(z) // 64), ()):
            ax, az, bx, bz, half, name = self.segs[k]
            dx, dz = bx - ax, bz - az
            L2 = dx * dx + dz * dz
            t = 0.0 if L2 == 0 else max(0.0, min(1.0, ((x - ax) * dx + (z - az) * dz) / L2))
            d = math.hypot(x - ax - t * dx, z - az - t * dz) - half
            if d < best[0]:
                best = (d, name)
        return best

    def on_road(self, x, z, pad=0.0):
        return self.near(x, z)[0] < pad

    def x_at(self, name, z):
        """x of a street's centre line where it crosses z (None if it doesn't)."""
        for st in self.streets:
            if st['name'] == name:
                for a, b in zip(st['pts'], st['pts'][1:]):
                    if a[1] != b[1] and min(a[1], b[1]) <= z <= max(a[1], b[1]):
                        return a[0] + (z - a[1]) / (b[1] - a[1]) * (b[0] - a[0])
        return None

    def z_at(self, name, x):
        for st in self.streets:
            if st['name'] == name:
                for a, b in zip(st['pts'], st['pts'][1:]):
                    if a[0] != b[0] and min(a[0], b[0]) <= x <= max(a[0], b[0]):
                        return a[1] + (x - a[0]) / (b[0] - a[0]) * (b[1] - a[1])
        return None

    def half(self, name):
        for st in self.streets:
            if st['name'] == name:
                w, walk = self.kinds[st['kind']]
                return w / 2 + walk
        return 0


if __name__ == '__main__':
    for name, la, lo in [('Frame origin (Yonge line at z -836)', ORIGIN_LAT, ORIGIN_LON), ('CN Tower', 43.642566, -79.387057)]:
        print(name, [round(v) for v in game(la, lo)])
