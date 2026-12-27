"""Tables from tools/playtest_first_hour.gd's runs: python tools/playtest_report.py run1.json run2.json ...
Where the time went, when each milestone came, how long between rewards, what each tree or rock took."""
import collections, json, statistics as st, sys

runs = [(p.replace("\\", "/").split("/")[-1][:-5], json.load(open(p, encoding="utf8"))) for p in sys.argv[1:]]
BIG = ("talent", "tool", "build", "project", "level", "new", "tour")

def row(name, cells, w=9):
    print(f"{name:26}" + "".join(f"{str(c):>{w}}" for c in cells))

row("", [n for n, _ in runs])
print("-- share of the time, %")
modes = collections.Counter()
for _, d in runs:
    for m in d["per_minute"]:
        modes.update(m)
for m, _ in modes.most_common():
    row(m, [round(100 * sum(x.get(m, 0) for x in d["per_minute"]) / sum(sum(x.values()) for x in d["per_minute"])) for _, d in runs])

print("-- minute of the first ...")
def first(d, f):
    return next((round(e[0] / 60, 1) for e in d["events"] if f(e)), "-")
for name, f in {
    "tree felled / log": lambda e: e[1] == "item" and e[2] in ("birch", "wood"),
    "ore": lambda e: e[1] == "item" and e[2] == "ore",
    "fish": lambda e: e[1] == "item" and e[2] in ("perch", "trout"),
    "project paid": lambda e: e[1] == "project",
    "building upgraded": lambda e: e[1] == "build",
    "smithy upgraded": lambda e: e[1] == "build" and "smithy" in e[2],
    "town hall upgraded": lambda e: e[1] == "build" and "town_hall" in e[2],
    "tool forged": lambda e: e[1] == "tool",
    "sleep": lambda e: e[1] == "sleep",
    "level 5 in anything": lambda e: e[1] == "level" and e[3] >= 5,
    "talent picked": lambda e: e[1] == "talent",
    "fall through the world": lambda e: e[1] == "fell",
}.items():
    row(name, [first(d, f) for _, d in runs])

print("-- counts in the hour")
for k in ("tool", "talent", "build", "project", "level", "new", "snag", "stuck", "fell"):
    row(k, [sum(e[1] == k for e in d["events"]) for _, d in runs])
for k in ("woodcutting", "mining", "fishing"):
    row("level: " + k, [d["levels"][k] for _, d in runs])
row("km walked", [round(d["walked"] / 1000, 1) for _, d in runs])
row("swings", [d["swings"] for _, d in runs])

print("-- minutes between rewards (level, tool, building, project, new find, tour step)")
def gaps(d, kinds):
    t = [0.0] + [e[0] for e in d["events"] if e[1] in kinds] + [sum(sum(x.values()) for x in d["per_minute"])]
    return sorted(((b - a) / 60, a / 60) for a, b in zip(t, t[1:]))
row("longest", [f"{gaps(d, BIG)[-1][0]:.1f}" for _, d in runs])
row("...from minute", [f"{gaps(d, BIG)[-1][1]:.0f}" for _, d in runs])
row("gaps over 3 min", [sum(g > 3 for g, _ in gaps(d, BIG)) for _, d in runs])
row("longest without buying", [f"{gaps(d, ('tool', 'build', 'project'))[-1][0]:.1f}" for _, d in runs])
print("-- rewards in each ten minutes")
for i in range(6):
    row(f"{i * 10}-{i * 10 + 10}", [sum(e[1] in BIG and i * 600 <= e[0] < i * 600 + 600 for e in d["events"]) for _, d in runs])

print("-- a tree or rock: median swings / seconds, and how many")
items = sorted({f[0] for _, d in runs for f in d["fells"]})
for i in items:
    row(i, [(lambda f: f"{st.median(x[1] for x in f):.0f}/{st.median(x[2] for x in f):.0f}s x{len(f)}" if f else "-")([x for x in d["fells"] if x[0] == i]) for _, d in runs], 13)
print("-- seconds for one, walking and all")
for i in sorted({k for _, d in runs for k in d["rate"]}):
    row(i, [f"{d['rate'][i][0] / d['rate'][i][1]:.1f}" if i in d["rate"] and d["rate"][i][1] else "-" for _, d in runs])
