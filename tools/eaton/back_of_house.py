"""Map the Eaton Centre's dead space: back-of-house strips and dug-out voids.

The leasing plans draw every floor plate edge to edge, so the space behind the
shops (service passages along the outer walls and the spurs that reach them
between store blocks) comes through as ordinary floor. The plans also draw the
shops' back doors with the same line as a storefront, so the builder dresses
those back walls as shopfronts. This tool finds both, plus the parts of the
dug-out block that have no floor on any level below the street.

    python3 tools/eaton/back_of_house.py            # writes docs/eaton/back-of-house.html

Reads src/server/World/EatonCentre/Data/*.lua and src/shared/Catalog/EatonTenants.lua.
Plan feet throughout: u = north of the Queen St wall, v = west of the Yonge St wall.

Method (1 ft grid, per level):
  public  = floor slab, outside every unit's floor (kiosks count as open mall),
            not on a wall line
  narrow  = public cells no disc of radius R fits around (morphological opening),
            and more than 7 ft from a balustrade (so galleria balconies drop out)
  strips  = connected narrow pieces of at least 250 sq ft
  Each strip is classed by the storefront lines (wall kind 2) that face it:
    service - every unit facing it also fronts the wide public mall elsewhere,
              so what faces the strip is a back door
    review  - a mix: at least one unit's only frontage is this strip
    empty   - no storefront faces it at all
    public  - within 12 ft of a street/transit door (an entrance passage),
              or only real shopfronts face it; not drawn
  void    = cells inside the dug-out box (Data/Shared.lua dig) with no floor on
            the concourse, Level 1 or Level 2
  opening = void cells with no Level 3 floor either: nothing at all from the
            dig's bottom up to street level, so unless something else covers it
            this is an open pit (check in Studio)
Heuristic: confirm each strip against the plan before changing geometry.
"""
import html
import json
import os
import re
from collections import deque

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
DATA = os.path.join(ROOT, "src/server/World/EatonCentre/Data")
TENANTS = os.path.join(ROOT, "src/shared/Catalog/EatonTenants.lua")
OUT = os.path.join(ROOT, "docs/eaton/back-of-house.html")
OUT_JSON = os.path.join(ROOT, "docs/eaton/back_of_house.json")

LEVELS = [("concourse", 0, "Concourse"), ("L1", 1, "Level 1"), ("L2", 2, "Level 2"), ("L3", 3, "Level 3 (street)"), ("L4", 4, "Level 4")]
U0, U1, V0, V1 = -45, 1445, -45, 345
W, H = V1 - V0, U1 - U0
N = W * H
R = 9  # strips are narrower than about 2R ft
MIN_AREA = 250
BAL = 16  # floor this close to a balustrade or floor opening is a balcony walkway, not a passage (ft)
NUM = r"-?\d+(?:\.\d+)?"
NB = (1, -1, W, -W)


def idx(u, v):
    return (int(u) - U0) * W + (int(v) - V0)


def section(t, name):
    m = re.search(r"\n\t" + name + r" = \{(.*?)\n\t\},", t, re.S)
    return m.group(1) if m else ""


def quads(text):
    return [tuple(map(float, m)) for m in re.findall(r"\{ (%s), (%s), (%s), (%s) \}" % ((NUM,) * 4), text)]


def seglen(a, b):
    return ((b[0] - a[0]) ** 2 + (b[1] - a[1]) ** 2) ** 0.5


def parse(level):
    t = open(os.path.join(DATA, level + ".lua")).read()
    walls = []
    for line in section(t, "walls").split("\n"):
        m = re.match(r"\s*\{ (%s), (%s), (%s), (%s), (\d)(?:, \"([^\"]*)\")?" % ((NUM,) * 4), line)
        if m:
            g = m.groups()
            walls.append({"a": (float(g[0]), float(g[1])), "b": (float(g[2]), float(g[3])), "kind": int(g[4]), "unit": g[5]})
    units = []
    for line in section(t, "units").split("\n"):
        m = re.search(r'unit = "([^"]+)"', line)
        if not m:
            continue
        fl = re.search(r"floor = \{(.*?)\}, (?:shelves|$)", line)
        b = re.search(r"umin = (%s), umax = (%s), vmin = (%s), vmax = (%s)" % ((NUM,) * 4), line)
        units.append({"unit": m.group(1), "floor": quads(fl.group(1)) if fl else [], "box": tuple(map(float, b.groups())) if b else None})
    rails = [((r[0], r[1]), (r[2], r[3])) for r in quads(section(t, "rails"))]
    benches = [tuple(map(float, m)) for m in re.findall(r"\{ (%s), (%s) \}" % (NUM, NUM), re.search(r"benches = \{(.*?)\n", t).group(1))]
    return {"slabs": quads(section(t, "slabs")), "walls": walls, "units": units, "rails": rails, "benches": benches}


def rect(mask, r):
    a, b, c, d = r
    for u in range(max(U0, int(min(a, c))), min(U1, int(max(a, c) + 0.999))):
        base = (u - U0) * W - V0
        for v in range(max(V0, int(min(b, d))), min(V1, int(max(b, d) + 0.999))):
            mask[base + v] = 1


def line(mask, a, b):
    n = int(max(abs(b[0] - a[0]), abs(b[1] - a[1])) * 2) + 1
    for k in range(n + 1):
        u, v = a[0] + (b[0] - a[0]) * k / n, a[1] + (b[1] - a[1]) * k / n
        if U0 <= u < U1 and V0 <= v < V1:
            mask[idx(u, v)] = 1


def distance(sources, inside, limit):
    """4-neighbour steps from the source cells through inside cells, capped at limit."""
    d = bytearray([255]) * N
    q = deque()
    for i in range(N):
        if sources[i]:
            d[i] = 0
            q.append(i)
    while q:
        i = q.popleft()
        if d[i] >= limit:
            continue
        for o in NB:
            j = i + o
            if 0 <= j < N and inside[j] and d[j] == 255:
                d[j] = d[i] + 1
                q.append(j)
    return d


def components(mask):
    seen = bytearray(N)
    out = []
    for i in range(N):
        if mask[i] and not seen[i]:
            comp, q = [], deque([i])
            seen[i] = 1
            while q:
                k = q.popleft()
                comp.append(k)
                for o in NB:
                    j = k + o
                    if 0 <= j < N and mask[j] and not seen[j]:
                        seen[j] = 1
                        q.append(j)
            out.append(comp)
    return out


def near(cells, a, b, reach=3):
    """Fraction of segment a->b that lies within reach ft of a cell in the set."""
    n = int(max(abs(b[0] - a[0]), abs(b[1] - a[1]))) + 1
    hits = 0
    for k in range(n + 1):
        u, v = a[0] + (b[0] - a[0]) * k / n, a[1] + (b[1] - a[1]) * k / n
        if any(U0 <= u + du < U1 and V0 <= v + dv < V1 and idx(u + du, v + dv) in cells
               for du in range(-reach, reach + 1) for dv in range(-reach, reach + 1)):
            hits += 1
    return hits / (n + 1)


def bbox(comp):
    us = [i // W + U0 for i in comp]
    vs = [i % W + V0 for i in comp]
    return min(us), max(us), min(vs), max(vs)


def analyse():
    status = {}
    for m in re.finditer(r'unit = "([^"]+)", level = (\d)[^}]*?status = "(\w+)"', open(TENANTS).read()):
        status[(int(m.group(2)), m.group(1))] = m.group(3)
    levels, floors = {}, {}
    for key, li, _ in LEVELS:
        P = parse(key)
        floor = bytearray(N)
        for r in P["slabs"]:
            rect(floor, r)
        floors[key] = floor
        inunit, onwall, onrail = bytearray(N), bytearray(N), bytearray(N)
        for u in P["units"]:
            if u["unit"].startswith("Z"):
                continue  # hallway kiosks are low open counters (Galleria.kiosk): the mall runs round them
            for r in u["floor"]:
                rect(inunit, r)
        kiosks = [u["box"] for u in P["units"] if u["unit"].startswith("Z") and u["box"]]

        def in_kiosk(p):
            return any(b[0] - .6 <= p[0] <= b[1] + .6 and b[2] - .6 <= p[1] <= b[3] + .6 for b in kiosks)

        for w in P["walls"]:
            if (w["unit"] or "").startswith("Z") or (in_kiosk(w["a"]) and in_kiosk(w["b"])):
                continue  # the builder leaves kiosk walls out too (init.lua inKiosk)
            line(onwall, w["a"], w["b"])
        for a, b in P["rails"]:
            line(onrail, a, b)
        public = bytearray(1 if floor[i] and not inunit[i] and not onwall[i] else 0 for i in range(N))
        d = distance(bytearray(1 - p for p in public), public, R + 2)
        core = bytearray(1 if public[i] and d[i] > R else 0 for i in range(N))
        dc = distance(core, public, R + 1)
        dr = distance(onrail, bytearray([1]) * N, BAL + 1)
        # Floor openings (wells, voids under skylights): no floor, but inside the
        # outer walls. Not everything round them has a balustrade in the data.
        shell = bytearray(N)
        for w in P["walls"]:
            if w["kind"] in (3, 4):
                line(shell, w["a"], w["b"])
        outside = bytearray(N)
        q = deque()
        for i in list(range(W)) + list(range(N - W, N)) + list(range(0, N, W)) + list(range(W - 1, N, W)):
            if not floor[i] and not shell[i] and not outside[i]:
                outside[i] = 1
                q.append(i)
        while q:
            i = q.popleft()
            for o in NB:
                j = i + o
                if 0 <= j < N and not outside[j] and not floor[j] and not shell[j]:
                    outside[j] = 1
                    q.append(j)
        hole = bytearray(1 if not floor[i] and not outside[i] and not shell[i] and not onwall[i] else 0 for i in range(N))
        dh = distance(hole, bytearray([1]) * N, BAL + 1)
        narrow = bytearray(1 if public[i] and dc[i] > R and dr[i] > BAL and dh[i] > BAL else 0 for i in range(N))
        wide = {i for i in range(N) if public[i] and not narrow[i]}

        # Where can a player walk? Open shops' storefronts are open, kiosks are
        # low, street doors are open at street level and above.
        solid = bytearray(N)
        for w in P["walls"]:
            if (w["unit"] or "").startswith("Z") or (in_kiosk(w["a"]) and in_kiosk(w["b"])):
                continue
            if w["kind"] == 2 and w["unit"] and status.get((li, w["unit"])) == "open":
                continue
            if w["kind"] == 4 and li >= 3:
                continue
            line(solid, w["a"], w["b"])
        walk = bytearray(1 if floor[i] and not solid[i] else 0 for i in range(N))
        reach = bytearray(N)
        q = deque()
        for p in P["benches"]:
            i = idx(*p)
            if walk[i] and not reach[i]:
                reach[i] = 1
                q.append(i)
        while q:
            i = q.popleft()
            for o in NB:
                j = i + o
                if 0 <= j < N and walk[j] and not reach[j]:
                    reach[j] = 1
                    q.append(j)

        strips = []
        for comp in components(narrow):
            if len(comp) < MIN_AREA:
                continue
            u0, u1, v0, v1 = bbox(comp)
            span = max(u1 - u0, v1 - v0) + 1
            if len(comp) / span < 3 or sum(reach[i] for i in comp) < len(comp) / 2:
                continue  # slivers along a wall line, or not reachable
            cells = set(comp)
            s = {"cells": comp, "u": [u0, u1], "v": [v0, v1], "area": len(comp), "width": round(len(comp) / span, 1),
                 "exterior_ft": round(sum(near(cells, w["a"], w["b"]) * seglen(w["a"], w["b"]) for w in P["walls"] if w["kind"] == 3))}
            if any(near(cells, w["a"], w["b"], 12) > 0 for w in P["walls"] if w["kind"] == 4):
                s["kind"] = "public"
                s["why"] = "entrance passage"
                strips.append(s)
                continue
            faced = {}
            for w in P["walls"]:
                if w["kind"] == 2 and w["unit"] and near(cells, w["a"], w["b"]) >= 0.5:
                    faced.setdefault(w["unit"], []).append(w)
            back, own = [], []
            for unit, segs in faced.items():
                elsewhere = any(near(wide, w["a"], w["b"], 2) > 0.5 for w in P["walls"]
                                if w["kind"] == 2 and w["unit"] == unit and w not in segs)
                (back if elsewhere else own).append(unit)
            s["back_units"] = sorted(back)
            s["own_units"] = sorted(own)
            s["back_doors"] = [[w["unit"], list(w["a"]), list(w["b"])] for unit in back for w in faced[unit]]
            s["own_doors"] = [[w["unit"], list(w["a"]), list(w["b"]), status.get((li, w["unit"]), "none")] for unit in own for w in faced[unit]]
            s["kind"] = "service" if back and not own else "review" if back else "public" if own else "empty"
            if s["kind"] == "public":
                s["why"] = "only real shopfronts face it"
            strips.append(s)
        # Blank walls: plain unit walls on the public mall with a shop right behind
        # them. Usually the plan's storefront line was traced on another edge.
        unit_at = {}
        for u in P["units"]:
            for r in u["floor"]:
                for uu in range(int(min(r[0], r[2])), int(max(r[0], r[2]) + 0.999)):
                    for vv in range(int(min(r[1], r[3])), int(max(r[1], r[3]) + 0.999)):
                        if U0 <= uu < U1 and V0 <= vv < V1:
                            unit_at[idx(uu, vv)] = u["unit"]
        blanks = {}
        for w in P["walls"]:
            L = seglen(w["a"], w["b"])
            if w["kind"] != 1 or L < 4:
                continue
            mu, mv = (w["a"][0] + w["b"][0]) / 2, (w["a"][1] + w["b"][1]) / 2
            nu, nv = -(w["b"][1] - w["a"][1]) / L, (w["b"][0] - w["a"][0]) / L
            sides = []
            for s in (1, -1):
                pu, pv = mu + nu * 3 * s, mv + nv * 3 * s
                sides.append(idx(pu, pv) if U0 <= pu < U1 and V0 <= pv < V1 else None)
            for here, there in (sides, sides[::-1]):
                if here in wide and there in unit_at and not unit_at[there].startswith("Z") and near(wide, w["a"], w["b"], 2) > 0.8:
                    b = blanks.setdefault(unit_at[there], {"unit": unit_at[there], "length": 0.0, "segs": []})
                    b["length"] += L
                    b["segs"].append([list(w["a"]), list(w["b"])])
        blank_list = []
        for b in blanks.values():
            if b["length"] < 12:
                continue
            fronts = [w for w in P["walls"] if w["kind"] == 2 and w["unit"] == b["unit"]]
            b["front_on_wide_ft"] = round(sum(seglen(w["a"], w["b"]) for w in fronts if near(wide, w["a"], w["b"], 2) > 0.5))
            b["front_elsewhere_ft"] = round(sum(seglen(w["a"], w["b"]) for w in fronts) - b["front_on_wide_ft"])
            b["status"] = status.get((li, b["unit"]), "none")
            b["length"] = round(b["length"])
            blank_list.append(b)
        blank_list.sort(key=lambda b: -b["length"])
        strips.sort(key=lambda s: (-s["u"][1], -s["v"][1]))
        n = 0
        for s in strips:
            if s["kind"] != "public":
                n += 1
                s["id"] = "%s-%d" % ("C" if li == 0 else "L%d" % li, n)
        apply_verdicts(key, strips)
        # A passage is closed off wherever it meets public floor that stays open:
        # the wide mall, or a narrow strip that isn't a service passage.
        open_floor = set(wide)
        for st in strips:
            if st["kind"] != "service":
                open_floor.update(st["cells"])
        for st in strips:
            if st["kind"] == "service":
                plan_passage(st, open_floor)
        levels[key] = {"strips": strips, "P": P, "blanks": blank_list}

    dig = quads("{ %s }" % ", ".join(re.search(r"dig = \{ (.*?) \}", open(os.path.join(DATA, "Shared.lua")).read()).group(1).split(", ")).replace("{ ", "{ ", 1))
    box = bytearray(N)
    rect(box, dig[0])
    voids, openings = [], []
    under = bytearray(1 if box[i] and not (floors["concourse"][i] or floors["L1"][i] or floors["L2"][i]) else 0 for i in range(N))
    top = bytearray(1 if under[i] and not floors["L3"][i] else 0 for i in range(N))
    for mask, out in ((under, voids), (top, openings)):
        for comp in components(mask):
            if len(comp) >= 200:
                u0, u1, v0, v1 = bbox(comp)
                out.append({"cells": comp, "u": [u0, u1], "v": [v0, v1], "area": len(comp)})
    return levels, voids, openings, dig[0]


# Verdicts from checking strips against the plan sheets (docs/eaton/overlays/*.png,
# about 0.9 px/ft on L1-L3, 2.5 on the concourse, 1.6 on L4). Keyed by level and
# the strip's bounds (u0, u1, v0, v1) as first checked; a strip takes the verdict
# whose box overlaps its own by at least MATCH (intersection over union), so
# verdicts survive id changes and small boundary shifts. verdict: service (close it off), public (galleria, balcony, entrance or
# kiosk frontage), inside (a gap in a unit's floor rectangles, part of the shop),
# outside (beyond the building line: check in Studio), uncertain (the sheet is too
# coarse to tell: needs the full-resolution plan or a look in Studio).
MATCH = 0.6
VERDICTS = {
    ("concourse", 1103, 1204, 212, 266): ("service", "behind the north food stalls (F008-F010); storage rooms opposite"),
    ("concourse", 1179, 1187, 37, 68): ("service", "between F022 and J003A, leads to the plant area"),
    ("concourse", 700, 871, 1, 30): ("service", "along the Yonge wall; storage rooms (STO) open on to it"),
    ("concourse", 786, 796, 46, 90): ("service", "spur joining C-3 behind Sport Chek"),
    ("concourse", 700, 736, 189, 296): ("service", "between back-of-house rooms RR08 and RR11A"),
    ("L1", 1315, 1344, 197, 205): ("inside", "inside the unit north of the H&M court"),
    ("L1", 1205, 1216, 215, 246): ("inside", "inside N114B"),
    ("L1", 1153, 1214, 265, 280): ("inside", "inside N114B's north block"),
    ("L1", 1120, 1129, 29, 96): ("service", "passage between N122A and N121 to the Yonge wall (low confidence: may be an exit)"),
    ("L1", 1046, 1080, 146, 167): ("public", "galleria round the Z002 kiosk"),
    ("L1", 755, 879, 1, 9): ("service", "sliver behind A045B-N132A along the Yonge wall"),
    ("L1", 634, 761, 271, 317): ("service", "the James St service passage; B2 (1,802 sq ft part) has its back door drawn as a storefront"),
    ("L1", 477, 599, 19, 143): ("public", "side court by A034A-A039; frontages printed on the plan"),
    ("L1", 220, 296, 126, 165): ("inside", "gaps between the small units of the H island"),
    ("L1", 238, 247, 32, 103): ("service", "passage between 1124C and H008A to the Yonge wall (low confidence)"),
    ("L1", 72, 85, 13, 45): ("public", "passage to the Queen & Yonge doors"),
    ("L2", 1205, 1216, 216, 247): ("inside", "inside B212"),
    ("L2", 991, 1101, 119, 213): ("public", "galleria in front of B207-B210; frontages printed"),
    ("L2", 933, 957, 191, 207): ("service", "exit stair core between B205E and B206C"),
    ("L2", 638, 762, 178, 316): ("service", "the James St service passage; B005A, B006 and B007A front the galleria on the plan"),
    ("L2", 642, 696, 126, 139): ("public", "balcony in front of B023B and B024B"),
    ("L2", 609, 678, 0, 14): ("uncertain", "band along the Yonge wall under YG16 and B022S"),
    ("L2", 557, 631, 178, 262): ("public", "galleria in front of B011C-B007A; frontages printed"),
    ("L2", 526, 560, 16, 112): ("service", "passage beside B020A to the Yonge wall (low confidence)"),
    ("L2", 452, 511, 112, 122): ("public", "balcony in front of B015 and B017A"),
    ("L2", 305, 342, -11, -3): ("outside", "beyond the Yonge wall line"),
    ("L3", 1270, 1287, 173, 218): ("uncertain", "passage north of the Dundas court"),
    ("L3", 1220, 1260, 0, 29): ("uncertain", "corner by C302 on the Yonge face"),
    ("L3", 1021, 1072, 110, 121): ("inside", "inside Y002A"),
    ("L3", 826, 842, 208, 250): ("service", "dead corner against the Trinity Square wall"),
    ("L3", 796, 826, 313, 325): ("uncertain", "at a break in the James St wall: maybe an exit to Trinity Square"),
    ("L3", 715, 734, 269, 290): ("inside", "inside the unit north of C006"),
    ("L3", 305, 366, 41, 140): ("public", "balcony in front of 3130B and 3131A"),
    ("L3", 194, 295, 188, 316): ("service", "the James St service passage; 3106A fronts the galleria on the plan"),
    ("L3", 222, 279, -10, 53): ("service", "service passage along the Yonge wall behind 3127 and 3130B (G316/G317 may face the street instead)"),
    ("L3", 140, 179, 273, 316): ("service", "service passage junction near James St"),
    ("L3", 8, 71, 70, 79): ("uncertain", "edge of the Queen St court"),
    ("L3", -7, 19, 147, 168): ("public", "Queen St entrance"),
    ("L2", 599, 659, 10, 71): ("uncertain", "passage beside B020A down to the band along the Yonge wall"),
    ("L4", 827, 843, 211, 252): ("public", "edge of the Level 4 void, not a passage"),
    ("L4", 1191, 1259, 0, 29): ("outside", "beyond C302 at the Yonge wall"),
    ("L4", 978, 1028, 300, 323): ("outside", "beyond the James St line"),
    ("L4", 773, 835, 308, 325): ("outside", "beyond the James St line above C004B"),
}
# Shops whose storefront line the extractor put on the wrong edge: the plan prints
# their frontage on the public mall, the data puts it on a back passage (or the
# Yonge wall). For the blank-wall fix.
MISPLACED_FRONTS = {
    "L1": {"A038B": "galleria (39' printed)", "A042C": "galleria (39')", "A043A": "galleria (38')"},
}


def overlap(a, b):
    """Intersection over union of two (u0, u1, v0, v1) boxes."""
    iu = max(0, min(a[1], b[1]) - max(a[0], b[0]) + 1)
    iv = max(0, min(a[3], b[3]) - max(a[2], b[2]) + 1)
    area = lambda r: (r[1] - r[0] + 1) * (r[3] - r[2] + 1)
    i = iu * iv
    return i / (area(a) + area(b) - i)


def apply_verdicts(key, strips):
    for s in strips:
        box = (s["u"][0], s["u"][1], s["v"][0], s["v"][1])
        for (lv, u0, u1, v0, v1), (verdict, note) in VERDICTS.items():
            if lv == key and overlap(box, (u0, u1, v0, v1)) >= MATCH:
                s["verdict"], s["note"] = verdict, note
                s["auto_kind"] = s["kind"]
                s["kind"] = {"service": "service", "uncertain": "review", "outside": "outside"}.get(verdict, "dropped")
                break


COLOUR = {"service": "#d63a2a", "review": "#e8a21a", "empty": "#8e5bb5", "outside": "#4f6f91"}
LABEL = {"service": "Service passage", "review": "Needs review", "empty": "Empty passage", "outside": "Beyond the building line"}


def zones(cells):
    """Merge a strip's cells into rectangles {u0, v0, u1, v1} (plan feet, u1/v1 exclusive)."""
    out, open_ = [], {}
    rows = {}
    for u, v, n in runs(cells):
        rows.setdefault(u, []).append((v, n))
    for u in sorted(rows):
        now = []
        for v, n in rows[u]:
            # carry on a rectangle from the row before if its ends are within 1 ft
            r = next((r for r in open_ if r[2] == u and abs(r[1] - v) <= 1 and abs(r[3] - (v + n)) <= 1), None)
            if r:
                open_.remove(r)
                r[2], r[1], r[3] = u + 1, min(r[1], v), max(r[3], v + n)
            else:
                r = [u, v, u + 1, v + n]
            now.append(r)
        out += open_
        open_ = now
    out += open_
    return sorted(out)


def mouths(cells, wide):
    """Where a strip meets the wide public mall: one closing segment per opening,
    [u1, v1, u2, v2, cells, nu, nv] with (nu, nv) the unit plan direction to the mall
    (from which side of the edge cells the mall lies: the strip's edge against the
    mall is ragged, so its shape alone doesn't say)."""
    edge = {i for i in cells if any(i + o in wide for o in NB)}
    seen, segs = set(), []
    for i in edge:
        if i in seen:
            continue
        group, q = [], deque([i])
        seen.add(i)
        while q:
            k = q.popleft()
            group.append(k)
            for o in (1, -1, W, -W, W + 1, W - 1, -W + 1, -W - 1):
                j = k + o
                if j in edge and j not in seen:
                    seen.add(j)
                    q.append(j)
        if len(group) < 3:
            continue
        pts = [(k // W + U0 + 0.5, k % W + V0 + 0.5) for k in group]
        mu = sum(p[0] for p in pts) / len(pts)
        mv = sum(p[1] for p in pts) / len(pts)
        suu = sum((p[0] - mu) ** 2 for p in pts)
        svv = sum((p[1] - mv) ** 2 for p in pts)
        suv = sum((p[0] - mu) * (p[1] - mv) for p in pts)
        import math
        ang = 0.5 * math.atan2(2 * suv, suu - svv)
        du, dv = math.cos(ang), math.sin(ang)
        t = [(p[0] - mu) * du + (p[1] - mv) * dv for p in pts]
        a, b = min(t) - 0.5, max(t) + 0.5
        tu = tv = 0
        for k in group:
            for o, (ou, ov) in ((1, (0, 1)), (-1, (0, -1)), (W, (1, 0)), (-W, (-1, 0))):
                if k + o in wide:
                    tu, tv = tu + ou, tv + ov
        # keep only the part across the segment, so the door faces straight out
        n_u, n_v = -dv, du
        side = 1 if tu * n_u + tv * n_v >= 0 else -1
        segs.append([round(mu + du * a, 1), round(mv + dv * a, 1), round(mu + du * b, 1), round(mv + dv * b, 1), len(group),
                     round(n_u * side, 3), round(n_v * side, 3)])
    return sorted(segs)


def plan_passage(s, wide):
    s["zones"] = zones(s["cells"])
    s["mouths"] = mouths(s["cells"], wide)
    # Open shops whose only storefront is on this passage would be shut in: keep
    # the passage open until their front is moved (MISPLACED_FRONTS) or confirmed.
    s["wait_for"] = sorted({d[0] for d in s.get("own_doors", []) if d[3] == "open"})


def runs(cells):
    rows = {}
    for i in cells:
        rows.setdefault(i // W, []).append(i % W)
    out = []
    for r, vs in rows.items():
        vs.sort()
        s = p = vs[0]
        for v in vs[1:] + [None]:
            if v is not None and v == p + 1:
                p = v
                continue
            out.append((r + U0, s + V0, p - s + 1))
            if v is not None:
                s = p = v
    return out


def X(v):
    return 340 - v


def Y(u):
    return 1440 - u


def svg(key, li, data, voids, openings):
    P = data["P"]
    o = ['<svg viewBox="-24 -12 384 1474" role="img" aria-label="%s plan">' % key]
    o += ['<rect x="%g" y="%g" width="%g" height="%g" class="slab"/>' % (X(d), Y(c), d - b, c - a) for a, b, c, d in P["slabs"]]
    if li <= 2:
        for vd in voids:
            o += ['<rect x="%g" y="%g" width="%d" height="1" class="void"/>' % (X(v + n), Y(u + 1), n) for u, v, n in runs(vd["cells"])]
    if li == 3:
        for op in openings:
            o += ['<rect x="%g" y="%g" width="%d" height="1" class="open"/>' % (X(v + n), Y(u + 1), n) for u, v, n in runs(op["cells"])]
    for s in data["strips"]:
        if s["kind"] in COLOUR:
            o += ['<rect x="%g" y="%g" width="%d" height="1" fill="%s"/>' % (X(v + n), Y(u + 1), n, COLOUR[s["kind"]]) for u, v, n in runs(s["cells"])]
    cls = {1: "w1", 2: "w2", 3: "w3", 4: "w4"}
    o += ['<line x1="%g" y1="%g" x2="%g" y2="%g" class="%s"/>' % (X(w["a"][1]), Y(w["a"][0]), X(w["b"][1]), Y(w["b"][0]), cls[w["kind"]]) for w in P["walls"]]
    for b in data["blanks"]:
        o += ['<line x1="%g" y1="%g" x2="%g" y2="%g" class="blank"/>' % (X(a[1]), Y(a[0]), X(c[1]), Y(c[0])) for a, c in b["segs"]]
    for s in data["strips"]:
        for m in s.get("mouths", []):
            o.append('<line x1="%g" y1="%g" x2="%g" y2="%g" class="mouth"/>' % (X(m[1]), Y(m[0]), X(m[3]), Y(m[2])))
    for s in data["strips"]:
        if s["kind"] in COLOUR:
            o.append('<text x="%g" y="%g" class="tag">%s</text>' % (X(s["v"][1]) - 1, Y(s["u"][1]) + 9, s["id"]))
    o += ['<text x="-23" y="%g" class="tick">%d</text>' % (Y(u), u) for u in range(0, 1440, 100)]
    o.append("</svg>")
    return "\n".join(o)


def write(levels, voids, openings, dig):
    total = {k: [0, 0, 0] for k in COLOUR}
    rows = []
    for key, li, name in LEVELS:
        for s in levels[key]["strips"]:
            if s["kind"] not in COLOUR:
                continue
            t = total[s["kind"]]
            t[0] += 1
            t[1] += s["area"]
            t[2] += len(s.get("back_doors", []))
            rows.append("<tr><td>%s</td><td><span class=\"dot\" style=\"background:%s\"></span>%s</td><td class=\"num\">%d–%d</td><td class=\"num\">%d–%d</td>"
                        "<td class=\"num\">%d</td><td class=\"num\">%.0f</td><td class=\"num\">%d</td><td>%s</td><td>%s</td><td>%s</td></tr>" % (
                            s["id"], COLOUR[s["kind"]], LABEL[s["kind"]], s["u"][0], s["u"][1], s["v"][0], s["v"][1], s["area"], s["width"],
                            s["exterior_ft"], html.escape(", ".join(s.get("back_units", [])) or "—"), html.escape(", ".join(s.get("own_units", [])) or "—"),
                            html.escape("%s: %s" % (s["verdict"], s["note"])) if "verdict" in s else "not checked"))
    summary = "".join("<tr><td><span class=\"dot\" style=\"background:%s\"></span>%s</td><td class=\"num\">%d</td><td class=\"num\">%s</td><td class=\"num\">%d</td></tr>" % (
        COLOUR[k], LABEL[k], v[0], format(v[1], ","), v[2]) for k, v in total.items())
    vrows = "".join("<tr><td>%s</td><td class=\"num\">%d–%d</td><td class=\"num\">%d–%d</td><td class=\"num\">%s</td></tr>" % (
        what, x["u"][0], x["u"][1], x["v"][0], x["v"][1], format(x["area"], ",")) for what, xs in (("No floor below the street", voids), ("No floor on any level up to the street", openings)) for x in xs)
    names = {}
    import re as _re
    for m in _re.finditer(r'unit = "([^"]+)", level = (\d)[^}]*?name = "([^"]*)"', open(TENANTS).read()):
        names[(int(m.group(2)), m.group(1))] = m.group(3)
    brows, blank_total = [], [0, 0]
    for key, li, name in LEVELS:
        for b in levels[key]["blanks"]:
            blank_total[0] += 1
            blank_total[1] += b["length"]
            brows.append("<tr><td>%s</td><td>%s</td><td>%s</td><td>%s</td><td class=\"num\">%d</td><td class=\"num\">%d</td><td class=\"num\">%d</td></tr>" % (
                name, b["unit"], html.escape(names.get((li, b["unit"]), "—")), b["status"], b["length"], b["front_on_wide_ft"], b["front_elsewhere_ft"]))
    drows = "".join("<tr><td>%s</td><td>%s</td><td class=\"num\">%d–%d</td><td class=\"num\">%d–%d</td><td>%s</td></tr>" % (
        s["id"], s["auto_kind"], s["u"][0], s["u"][1], s["v"][0], s["v"][1], html.escape("%s: %s" % (s["verdict"], s["note"])))
        for key, _, _ in LEVELS for s in levels[key]["strips"] if s["kind"] == "dropped")
    mrows = "".join("<tr><td>%s</td><td>%s</td><td>%s</td></tr>" % (lv, u, html.escape(w)) for lv, d in MISPLACED_FRONTS.items() for u, w in d.items())
    plans = "".join('<figure><figcaption>%s</figcaption>%s</figure>' % (name, svg(key, li, levels[key], voids, openings)) for key, li, name in LEVELS)
    doc = TEMPLATE.format(drows=drows, mrows=mrows, summary=summary, rows="\n".join(rows), brows="\n".join(brows), nblank=blank_total[0], blank_ft=format(blank_total[1], ","), vrows=vrows, plans=plans, R=R, dig=", ".join("%g" % x for x in dig))
    open(OUT, "w").write(doc)
    json.dump({key: {"strips": [{k: v for k, v in s.items() if k != "cells"} for s in levels[key]["strips"] if s["kind"] in COLOUR],
                     "blank_walls": levels[key]["blanks"], "misplaced_fronts": MISPLACED_FRONTS.get(key, {})} for key, _, _ in LEVELS},
              open(OUT_JSON, "w"), indent=1)
    return total, blank_total


OUT_LUA = os.path.join(DATA, "BackOfHouse.lua")


def num(x):
    return ("%.1f" % x).rstrip("0").rstrip(".") if x != int(x) else "%d" % x


def write_lua(levels):
    """Data/BackOfHouse.lua: the service passages the builder closes off."""
    out = [
        "-- Generated by tools/eaton/back_of_house.py from the level data and the checks",
        "-- recorded in it. Do not edit by hand; re-run the tool after regenerating the levels.",
        "--",
        "-- Service passages behind the shops: floor the leasing plans draw but the public",
        "-- doesn't use. Plan feet (u north of the Queen St wall, v west of the Yonge St",
        "-- wall), like the level data. Per level, a list of passages:",
        "--   id        the strip's id on docs/eaton/back-of-house.html",
        "--   checked   true when the strip was checked by eye against the plan sheet",
        "--   seal      false while an open shop's only storefront is on the passage",
        "--             (waitFor lists them): leave the passage open until it's moved",
        "--   zones     rectangles {u0, v0, u1, v1} covering the passage floor",
        "--   mouths    segments {u1, v1, u2, v2, nu, nv} where it meets the open mall: close",
        "--             these; (nu, nv) is the unit plan direction from the passage to the mall",
        "--   backDoors storefront segments {u1, v1, u2, v2, unit} on the passage that",
        "--             are really a shop's back door (the shop fronts the mall elsewhere);",
        "--             each matches a kind-2 wall in the level data exactly",
        "return {",
    ]
    counts = {}
    for key, li, name in LEVELS:
        ps = [s for s in levels[key]["strips"] if s["kind"] == "service"]
        counts[key] = (len(ps), sum(s["seal"] for s in ps) if ps and "seal" in ps[0] else 0)
        out.append("\t%s = { -- %s" % (key, name))
        for s in ps:
            out.append("\t\t{")
            out.append('\t\t\tid = "%s",' % s["id"])
            out.append("\t\t\tchecked = %s," % ("true" if "verdict" in s else "false"))
            out.append("\t\t\tseal = %s," % ("false" if s["wait_for"] else "true"))
            if s["wait_for"]:
                out.append("\t\t\twaitFor = { %s }," % ", ".join('"%s"' % u for u in s["wait_for"]))
            out.append("\t\t\tzones = { %s }," % ", ".join("{ %s }" % ", ".join(num(x) for x in z) for z in s["zones"]))
            out.append("\t\t\tmouths = { %s }," % ", ".join("{ %s }" % ", ".join(num(x) for x in m[:4] + m[5:7]) for m in s["mouths"]))
            out.append("\t\t\tbackDoors = {")
            seen = set()
            for unit, a, b in s["back_doors"] + [d[:3] for d in s.get("own_doors", []) if d[3] != "open"]:
                k = (unit, tuple(a), tuple(b))
                if k in seen:
                    continue
                seen.add(k)
                out.append('\t\t\t\t{ %s, %s, %s, %s, "%s" },' % (num(a[0]), num(a[1]), num(b[0]), num(b[1]), unit))
            out.append("\t\t\t},")
            out.append("\t\t},")
        out.append("\t},")
    out.append("}")
    open(OUT_LUA, "w").write("\n".join(out) + "\n")


TEMPLATE = """<!DOCTYPE html>
<html lang="en"><head><meta charset="utf-8"><title>Eaton Centre back-of-house map</title>
<style>
body{{font:14px/1.45 -apple-system,system-ui,sans-serif;margin:24px auto;max-width:1200px;padding:0 16px;color:#1d1f23}}
h1{{font-size:22px;margin:0 0 4px}} h2{{font-size:17px;margin:28px 0 8px}}
p{{max-width:80ch}} .note{{color:#555}}
table{{border-collapse:collapse;margin:8px 0;font-size:13px}} td,th{{border-bottom:1px solid #e3e3e3;padding:4px 10px 4px 0;text-align:left;vertical-align:top}}
th{{font-weight:600}} .num{{text-align:right;font-variant-numeric:tabular-nums}}
.dot{{display:inline-block;width:10px;height:10px;border-radius:2px;margin-right:6px;vertical-align:-1px}}
.plans{{display:flex;gap:10px;flex-wrap:wrap}} figure{{margin:0;width:228px}} figcaption{{font-weight:600;margin-bottom:4px}}
svg{{width:228px;height:auto;display:block;background:#fff;border:1px solid #ddd}}
.slab{{fill:#e8edf2}} .void{{fill:#666;opacity:.35}} .open{{fill:#c0392b;opacity:.25}}
.w1{{stroke:#a3a3a3;stroke-width:.6}} .w2{{stroke:#2f7fd1;stroke-width:.6}} .w3{{stroke:#000;stroke-width:1.6}} .w4{{stroke:#1a9a3a;stroke-width:1.6}}
.tag{{font-size:10px;font-weight:700;text-anchor:end;paint-order:stroke;stroke:#fff;stroke-width:2.5px}} .tick{{font-size:9px;fill:#888}}
.mouth{{stroke:#0b7a3b;stroke-width:3.5;stroke-linecap:round}}
.blank{{stroke:#e0157a;stroke-width:3;stroke-linecap:round}}
.legend span{{margin-right:16px;white-space:nowrap}}
</style></head><body>
<h1>Eaton Centre back-of-house map</h1>
<p class="note">Generated by <code>tools/eaton/back_of_house.py</code> from the level data. Do not edit by hand. Plan feet: u runs north from the Queen St wall, v runs west from the Yonge St wall. West is on the left of each plan. The classes come from a heuristic. Every strip the heuristic was unsure of has been checked by eye against the plan sheets in <code>docs/eaton/overlays/</code> (see the "Checked" column). The service passages it was sure of were spot-checked on Levels 1 and 2 only.</p>

<h2>What this shows</h2>
<p>The leasing plans draw each floor plate wall to wall, so the space behind the shops comes through as ordinary walkable floor. That means service passages along the outer walls, and the spurs that reach them between store blocks. The plans also draw the shops' back doors with the storefront line, so the builder dresses those back walls as shopfronts.</p>
<p>A strip is public floor narrower than about {R}×2 ft that a player can reach. Galleria balconies beside the floor openings, and passages within 12 ft of a street or transit door, are left out.</p>
<p class="legend"><span><span class="dot" style="background:#d63a2a"></span>Service passage: only back doors face it</span><span><span class="dot" style="background:#e8a21a"></span>Needs review: still unclear after checking the plan</span><span><span class="dot" style="background:#8e5bb5"></span>Empty passage: no storefront faces it</span><span><span class="dot" style="background:#4f6f91"></span>Beyond the building line: floor past the outer wall</span><span><span class="dot" style="background:#666;opacity:.5"></span>No floor below the street (concourse–Level 2 plans)</span><span><span class="dot" style="background:#c0392b;opacity:.4"></span>No floor on any level up to the street (Level 3 plan)</span></p>
<p class="legend"><span><span class="dot" style="background:#0b7a3b"></span>Mouth: where a service passage meets the open mall (closed off in the fix)</span><span><span class="dot" style="background:#e0157a"></span>Blank wall: a plain wall on the public mall with a shop right behind it</span></p>
<p class="legend"><span>Lines: <b style="color:#000">outer wall</b></span><span><b style="color:#2f7fd1">storefront line</b></span><span><b style="color:#a3a3a3">unit wall</b></span><span><b style="color:#1a9a3a">street/transit doors</b></span></p>

<table><tr><th>Class</th><th class="num">Strips</th><th class="num">Area (sq ft)</th><th class="num">Back-door storefront segments</th></tr>{summary}</table>

<div class="plans">{plans}</div>

<h2>Blank walls on the public mall</h2>
<p>{nblank} shops show a plain wall to the public mall over {blank_ft} ft in total. Usually the extractor traced the shop's storefront line on another edge, often its back. Example: on Level 1 the leasing plan prints the galleria frontages of A038B, A042C and A043A (39', 39', 38'), but the data puts their storefronts against the Yonge wall. "Front on mall" is the storefront length that already faces the wide public mall. "Front elsewhere" is the storefront length on back passages or other edges.</p>
<table><tr><th>Level</th><th>Unit</th><th>Game name</th><th>Status</th><th class="num">Blank wall (ft)</th><th class="num">Front on mall (ft)</th><th class="num">Front elsewhere (ft)</th></tr>
{brows}</table>

<h2>Dug-out block</h2>
<p>The block is dug out from the concourse's depth up to street level across the plan box ({dig}: u0, v0, u1, v1). The ground slab is only 20 studs thick, so wherever no floor or other structure covers it, the dig is a hole. A hole with no Level 3 floor over it would be open at street level. Check these areas in Studio.</p>
<table><tr><th>What</th><th class="num">u</th><th class="num">v</th><th class="num">Area (sq ft)</th></tr>{vrows}</table>

<h2>Strips</h2>
<table><tr><th>Id</th><th>Class</th><th class="num">u</th><th class="num">v</th><th class="num">Area</th><th class="num">≈Width</th><th class="num">Along outer wall (ft)</th><th>Units backing on to it</th><th>Units fronting only here</th><th>Checked against the plan</th></tr>
{rows}</table>

<h2>Checked and dropped</h2>
<p>Strips the heuristic flagged that turned out not to be dead space: public mall, or space inside a shop.</p>
<table><tr><th>Id</th><th>Was</th><th class="num">u</th><th class="num">v</th><th>Verdict</th></tr>
{drows}</table>

<h2>Storefronts on the wrong edge</h2>
<p>Found while checking. The plan prints these shops' frontage on the public mall, but the data puts their storefront line on a back passage or the Yonge wall. Fix these in the extraction, not by hand.</p>
<table><tr><th>Level</th><th>Unit</th><th>Real frontage</th></tr>
{mrows}</table>
</body></html>
"""


if __name__ == "__main__":
    levels, voids, openings, dig = analyse()
    total, blank_total = write(levels, voids, openings, dig)
    write_lua(levels)
    print("blank walls: %d shops, %d ft" % tuple(blank_total))
    for k, v in total.items():
        print("%-8s %3d strips  %6d sq ft  %3d back-door segments" % (k, v[0], v[1], v[2]))
    print("voids:", [(v["u"], v["v"], v["area"]) for v in voids])
    print("street-level openings:", [(v["u"], v["v"], v["area"]) for v in openings])
    print("wrote", ", ".join(os.path.relpath(p, ROOT) for p in (OUT, OUT_JSON, OUT_LUA)))
