#!/usr/bin/env python3
"""Writes WillScarlet_BassPro/Data.lua: for every fish (and what else is worth fishing for) the waters and schools it comes from, with the chance per catch.
Reads only: the world database in a local MySQL and the server's data folder (dbc, maps).
    MASTER_DATA_DIR=<server data folder with dbc/ and maps/> python3 tools/make-data.py
    MASTER_MYSQL_USER, MASTER_MYSQL_PASSWORD, MASTER_MYSQL_HOST, MASTER_MYSQL_DB   the world database      default: acore / acore / 127.0.0.1 / acore_world
How the server decides a catch (GameObject::GetFishLoot): the loot of the area, else of its zone. The chance to get a fish instead of junk is (skill / (zone skill + 95)) squared; a school always gives.
"""
import collections, os, re, struct, subprocess, sys
ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
DATA = os.environ.get("MASTER_DATA_DIR") or sys.exit("set MASTER_DATA_DIR to the server data folder (with dbc/ and maps/)")
env = os.environ.get
OUT = os.path.join(ROOT, "WillScarlet_BassPro/Data.lua")
JUNK_MODE, SIZE = 32768, 533.3333
ELSEWHERE = {"Eversong Woods": 0, "Ghostlands": 0, "Silvermoon City": 0, "Isle of Quel'Danas": 0, "Azuremyst Isle": 1, "Bloodmyst Isle": 1, "The Exodar": 1}   # on Outland's map, but not there
NOTES = {13759: "Not from about noon to 6 pm", 13760: "Not from about midnight to 6 am", 13755: "Late September to late March only", 13756: "Late March to late September only"}
EVENT_NOTES = {15: "Only during the Stranglethorn Fishing Extravaganza", 64: "Only during the Kalu'ak Fishing Derby"}

def sql(q):
    r = subprocess.run(["mysql", "-u" + env("MASTER_MYSQL_USER", "acore"), "-p" + env("MASTER_MYSQL_PASSWORD", "acore"), "-h" + env("MASTER_MYSQL_HOST", "127.0.0.1"), env("MASTER_MYSQL_DB", "acore_world"), "-N", "-B", "-e", q], capture_output=True, text=True)
    if r.returncode:
        sys.exit("mysql failed: " + r.stderr)
    return [l.split("\t") for l in r.stdout.split("\n") if l]
def dbc(name):
    d = open(os.path.join(DATA, "dbc", name + ".dbc"), "rb").read()
    n, f, r, _ = struct.unpack("<4I", d[4:20])
    s = d[20 + n * r:]
    return [struct.unpack_from("<%di" % f, d, 20 + i * r) for i in range(n)], lambda o: s[o:s.index(b"\0", o)].decode("utf8")
def lua(s):
    return '"' + s.replace("\\", "\\\\").replace('"', '\\"') + '"'

rows, st = dbc("AreaTable")
parent, area_map, area_name = {r[0]: r[2] for r in rows}, {r[0]: r[1] for r in rows}, {r[0]: st(r[11]) for r in rows}
rows, st = dbc("Map")
inside = {r[0] for r in rows if r[2] in (1, 2, 3, 4)}
def zone_of(a):
    while parent.get(a):
        a = parent[a]
    return a
grids = {}
def area_at(m, x, y):
    gx, gy = 32 - x / SIZE, 32 - y / SIZE
    key = (m, int(gx), int(gy))
    if key not in grids:
        grids[key] = None
        fn = os.path.join(DATA, "maps", "%03d%02d%02d.map" % key)
        if os.path.exists(fn):
            d = open(fn, "rb").read()
            off = struct.unpack_from("<I", d, 12)[0]
            flags, whole = struct.unpack_from("<HH", d, off + 4)
            grids[key] = [whole] * 256 if flags & 1 else struct.unpack_from("<256H", d, off + 8)
    g = grids[key]
    return g[(int(16 * gx) & 15) * 16 + (int(16 * gy) & 15)] if g else 0

item = {int(r[0]): (r[1], int(r[2]), int(r[3])) for r in sql("SELECT entry,name,class,subclass FROM item_template")}
FISH = {6359, 6358, 13757, 13422, 40199}       # fish that are filed as something else
def wanted(i):                      # nobody fishes for potions, rum, herbs and empty bottles
    return i in item and (item[i][1], item[i][2]) not in ((0, 1), (7, 9)) and not re.search(r"\bRum\b|Moonshine|Vial$|Wine Bottle|Shank|^Coal$", item[i][0])
def is_fish(i):                     # the rest: trophies, crates, clams, coins, quest fish
    return (item[i][1], item[i][2]) in ((7, 8), (0, 5)) or i in FISH
def table(name):
    t = collections.defaultdict(list)
    for e, i, ref, chance, mode, group in sql("SELECT Entry,Item,Reference,Chance,LootMode,GroupId FROM %s_loot_template" % name):
        t[int(e)].append((int(i), abs(int(ref)), float(chance), int(mode), int(group)))
    return t
loot = {k: table(k) for k in ("fishing", "gameobject", "reference")}
SOURCE = {3: "fishing", 4: "gameobject", 10: "reference"}
cond = {}
for t, g, i, kind, v, neg in sql("SELECT SourceTypeOrReferenceId,SourceGroup,SourceEntry,ConditionTypeOrReference,ConditionValue1,NegativeCondition FROM conditions WHERE SourceTypeOrReferenceId IN (3,4,10)"):
    cond[(SOURCE[int(t)], int(g), int(i))] = (int(kind), int(v), int(neg))
notes = dict(NOTES)

def chances(kind, entry, out, factor=1.0):
    """item -> chance in percent that one catch has it"""
    groups = collections.defaultdict(list)
    for i, ref, chance, mode, group in loot[kind].get(entry, []):
        if mode & 1:
            groups[group].append((i, ref, chance))
    for group, entries in groups.items():
        # the special ones: a fish of the season or the time of day (they come in pairs, one of the two is always there) counts half against the rest of its group
        # quest and tournament fish do not count at all
        def share(i):
            c = cond.get((kind, entry, i))
            return 1.0 if not c else 0.5 if c[0] == 12 and c[1] in (78, 79, 80) else 0.0
        rest = max(0.0, 100.0 - sum(c * share(i) for i, _, c in entries)) if group else 0
        equal = sum(1 for i, _, c in entries if c == 0) if group else 0
        for i, ref, c in entries:
            c = c or (rest / equal if equal else 100.0)
            if ref:
                chances("reference", ref, out, factor * c / 100)
                continue
            special = cond.get((kind, entry, i))
            if special and special[0] == 12 and special[1] in EVENT_NOTES:
                notes[i] = EVENT_NOTES[special[1]]
            elif special and special[0] == 9:
                notes[i] = "Only while you are on its quest"
            out[i] = out.get(i, 0) + factor * c
    return out

skill = {int(e): int(s) for e, s in sql("SELECT entry,skill FROM skill_fishing_base_level")}
def continent(z):
    m = area_map.get(z, -1)
    return ELSEWHERE.get(area_name[z], m) if m not in inside else -1
def pct(c):
    return ("%.0f" if c >= 10 else "%.1f" if c >= 1 else "%.2f").replace("%.0f", "%.0f") % c

water, schools = collections.defaultdict(list), collections.defaultdict(list)
unknown = []
whole = {}                          # zone -> what its water gives
for a in loot["fishing"]:
    if a in area_name and zone_of(a) == a:
        whole[a] = chances("fishing", a, {})
for a in sorted(loot["fishing"]):
    if a not in area_name or area_map[a] not in (0, 1, 530, 571) and area_map[a] not in inside:
        unknown.append(a)
        continue
    z = zone_of(a)
    base = skill.get(a) or skill.get(z)
    if not base:
        unknown.append(a)
        continue
    for i, c in chances("fishing", a, {}).items():
        if wanted(i) and c >= 0.005 and (a == z or abs(whole.get(z, {}).get(i, 0) - c) > 0.01):
            water[i].append((z, round(c, 3), base, "" if a == z else area_name[a]))
spots = collections.defaultdict(collections.Counter)
kinds = {int(r[0]): (r[1], int(r[2])) for r in sql("SELECT entry,name,Data1 FROM gameobject_template WHERE type=25")}
event = {int(r[0]) for r in sql("SELECT guid FROM game_event_gameobject WHERE eventEntry NOT IN (15,64)")}
for g, e, m, x, y in sql("SELECT guid,id,map,position_x,position_y FROM gameobject WHERE spawnMask<>0 AND id IN (%s)" % ",".join(map(str, kinds))):
    if int(g) not in event:
        z = zone_of(area_at(int(m), float(x), float(y)))
        if z in area_name and z:
            spots[int(e)][z] += 1
for e, where in spots.items():
    if max(where.values()) > 2:                 # one or two in a zone beside many elsewhere: over its border, or not worth the way
        where = collections.Counter({z: c for z, c in where.items() if c > 2})
    for i, c in chances("gameobject", kinds[e][1], {}).items():
        if wanted(i) and c >= 0.5:
            schools[i].append((kinds[e][0], round(c, 1), where))

def is_fish_listed(i):
    return i in item and is_fish(i) and (i in water or i in schools)
# cooking: what a dish is made of. Spell.dbc: reagents 52-59, effects 71-73 (24 = makes an item), the item 107-109
cooking = {r[2] for r in dbc("SkillLineAbility")[0] if r[1] == 185}
dish_spell, dish_item = {}, collections.defaultdict(list)
for r in dbc("Spell")[0]:
    if r[0] in cooking:
        fish = [i for i in r[52:60] if i > 0 and is_fish_listed(i)]
        if fish:
            dish_spell[r[0]] = fish
            for e in range(3):
                if r[71 + e] == 24 and r[107 + e]:
                    dish_item[r[107 + e]] += [i for i in fish if i not in dish_item[r[107 + e]]]
scroll = {}
for e, a, b in sql("SELECT entry,spellid_1,spellid_2 FROM item_template WHERE class=9"):
    for sp in (int(a), int(b)):
        if sp in dish_spell:
            scroll[int(e)] = dish_spell[sp]

zones = {}
def zid(z):
    if z not in zones:
        zones[z] = len(zones) + 1
    return zones[z]
body = []
for i in sorted(set(water) | set(schools)):
    same = collections.OrderedDict()                                # several waters of one zone with the same chance: one line
    for z, c, base, sub in water[i]:
        same.setdefault((z, c, base), []).append(sub)
    w = ",".join("{%d,%g,%d%s}" % (zid(z), c, base, "," + lua(", ".join(subs[:2]) + (" ..." if len(subs) > 2 else "")) if all(subs) else "") for (z, c, base), subs in same.items())
    s = ",".join("{%s,%g,{%s}}" % (lua(n), c, ",".join(str(zid(z)) for z, _ in where.most_common())) for n, c, where in sorted(schools[i], key=lambda x: (-x[1], x[0])))
    body.append("[%d]={t=%s,%sw={%s},s={%s}%s}," % (i, lua(item[i][0]), "f=1," if is_fish(i) else "", w, s, ",n=" + lua(notes[i]) if i in notes else ""))
head = ["-- GENERATED by tools/make-data.py from the server's own tables. Do not edit by hand.", "local _, ns = ...", "-- { name, continent (0 Eastern Kingdoms, 1 Kalimdor, 530 Outland, 571 Northrend, -1 a dungeon) }",
        "ns.Zones = {"] + ["{%s,%d}," % (lua(area_name[z]), continent(z)) for z in zones] + ["}", "-- [item] = { t = name, f = it is a fish (else a trophy, crate, ...), w = { { zone, chance in %, fishing skill of the water, only these parts of the zone } }, s = { { school, chance in %, "
        "zones, most schools first } }, n = when }", "ns.Fish = {"]
def fishes(name, what, t):
    return ["-- " + what, "ns.%s = {" % name] + ["[%d]={%s}," % (k, ",".join(map(str, t[k]))) for k in sorted(t)] + ["}"]
tail = fishes("Dish", "the fish in a cooked dish [item]", dish_item) + fishes("Scroll", "the fish in the dish a recipe teaches [item]", scroll) + fishes("Cooking", "the fish in the dish of a spell [spell]", dish_spell)
open(OUT, "w", encoding="utf8").write("\n".join(head + body + ["}"] + tail + [""]))
print("%d dishes, %d recipes, %d spells" % (len(dish_item), len(scroll), len(dish_spell)))
print("%d items, %d zones; areas left out: %s" % (len(body), len(zones), unknown))
