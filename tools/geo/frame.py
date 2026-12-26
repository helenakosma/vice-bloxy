"""The one map projection for Toronto (docs/TRUE_SCALE.md).

Every generator (streets, real buildings, campuses) puts OpenStreetMap
coordinates into the game with this, so everything lines up with everything
else and with the real map. No per-area stretching.

  * 1 stud per foot: K = 3.2808 studs per metre (the Eaton Centre's scale).
  * Yonge-aligned: game north (-z) runs along Yonge St from Queens Quay to Bloor
    St (17.3 degrees west of true north), game east (+x) at right angles to it.
  * Origin: the centre lines of Yonge St and Queens Quay cross at game (100, -836).

Equirectangular around LAT0/LON0 (less than 0.1 % error over downtown).
"""
import math

K = 3.2808
LAT0, LON0 = 43.6400, -79.3770
KX = 111320 * math.cos(math.radians(LAT0))  # metres per degree of longitude
KZ = 110574                                 # metres per degree of latitude
# Yonge & Queens Quay, and the unit vector (east, north metres) along Yonge to
# Bloor, both measured from OpenStreetMap (2026-12-25).
ORIGIN_LAT, ORIGIN_LON = 43.6419471, -79.3746696
NX, NY = -0.297337, 0.954773   # game north
EX, EY = NY, -NX               # game east
ORIGIN_X, ORIGIN_Z = 100.0, -836.0
FRAME_ID = 'yonge-1to1-2026-12-25'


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


if __name__ == '__main__':
    for name, la, lo in [('Yonge & Queens Quay', ORIGIN_LAT, ORIGIN_LON), ('CN Tower', 43.642566, -79.387057)]:
        print(name, [round(v) for v in game(la, lo)])
