"""compare.py <stock dir> <new dir>: fail if the new kernel breaks the module ABI of the stock one."""
import sys
def crcs(d):
    r = {}
    for line in open(d + "/vmlinux.symvers"):
        f = line.rstrip("\n").split("\t"); r[f[1]] = f[0]
    return r
def layout(d):
    r, cur = {}, None
    for line in open(d + "/layout.txt"):
        line = line.rstrip("\n")
        if line.startswith("== "): cur = r.setdefault(line[3:], [])
        elif line: cur.append(line)
    return r
a, b = crcs(sys.argv[1]), crcs(sys.argv[2])
bad = sorted(s for s in b if s in a and a[s] != b[s])
print(f"exported symbols: stock {len(a)}, new {len(b)} (only the listed ones), changed {len(bad)}")
print("\n".join(bad[:60]))
la, lb = layout(sys.argv[1]), layout(sys.argv[2])
moved = 0
for name in la:
    if name == "sizes": continue
    new = set(lb.get(name, []))
    gone = [m for m in la[name] if m not in new]
    extra = [m for m in lb.get(name, []) if m not in set(la[name])]
    if gone or extra: print(f"struct {name}:")
    for m in gone: print("  moved or gone:", m)
    for m in extra: print("  added:", m)
    moved += len(gone)
sa, sb = (dict(x.split("\t")[:2] for x in l["sizes"]) for l in (la, lb))
print("structs with another size:", {k: (v, sb.get(k)) for k, v in sa.items() if sb.get(k) != v})
if min(len(a), len(sa)) < 1000: sys.exit("too little data to compare")
sys.exit(1 if bad or moved else 0)
