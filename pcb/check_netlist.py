"""Compare the netlist KiCad derives from geq.kicad_sch with design.py.

  kicad-cli sch export netlist -o geq.net geq.kicad_sch && python3 check_netlist.py
"""

import sys

import design
import sexp


def kicad_nets(path, raw=False):
    tree = sexp.parse(open(path).read())
    out = {}
    for net in sexp.find(sexp.first(tree, "nets"), "net"):
        name = sexp.first(net, "name")[1]
        for node in sexp.find(net, "node"):
            ref, pin = sexp.first(node, "ref")[1], sexp.first(node, "pin")[1]
            if raw:
                out[(ref, pin)] = name
            elif not name.startswith("unconnected-"):
                out[(ref, pin)] = name.lstrip("/")
    return out


def main():
    got = kicad_nets(sys.argv[1] if len(sys.argv) > 1 else "geq.net")
    want = {(p.ref, num): net for p in design.PARTS for num, net in p.pins.items() if net}
    bad = 0
    for key in sorted(set(want) | set(got)):
        if key[0].startswith("#"):
            continue
        if want.get(key) != got.get(key):
            print(f"{key[0]}.{key[1]}: design {want.get(key)!r}, schematic {got.get(key)!r}")
            bad += 1
    nets = {n for n in want.values()}
    print(f"{len(want)} pin connections on {len(nets)} nets checked, {bad} mismatches")
    sys.exit(1 if bad else 0)


if __name__ == "__main__":
    main()
