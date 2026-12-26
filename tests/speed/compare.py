"""compare.py RESULTS: middle value per app and action."""
import collections, statistics, sys
d = collections.defaultdict(lambda: collections.defaultdict(list)); names = []
for l in open(sys.argv[1]):
    p = l.split()
    if p[1] == "problem": print(l.strip()); continue
    if p[0] not in names: names.append(p[0])
    d[p[1]][p[0]].append(float(p[2]))
print(f"{'':16}" + "".join(f"{n:>18}" for n in names))
for k, v in d.items():
    if k == "done": continue
    print(f"{k:16}" + "".join(f"{statistics.median(v[n]):>11.1f} (n{len(v[n]):>2})" if v[n] else f"{'-':>18}" for n in names))
