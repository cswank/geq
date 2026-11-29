"""Load KiCad library symbols (resolving `extends`) and read their pins."""

import copy
import os

import sexp

SYMBOL_DIR = os.environ.get("KICAD10_SYMBOL_DIR") or os.environ.get("KICAD_SYMBOL_DIR")
FOOTPRINT_DIR = os.environ.get("KICAD10_FOOTPRINT_DIR") or os.environ.get("KICAD_FOOTPRINT_DIR")

_libs = {}


def _lib(name):
    if name not in _libs:
        with open(os.path.join(SYMBOL_DIR, name + ".kicad_sym")) as f:
            tree = sexp.parse(f.read())
        _libs[name] = {s[1]: s for s in sexp.find(tree, "symbol")}
    return _libs[name]


def symbol(lib_id):
    """The flattened symbol, renamed to `lib_id` as schematics embed it."""
    lib, name = lib_id.split(":")
    sym = copy.deepcopy(_lib(lib)[name])
    parent = sexp.first(sym, "extends")
    if parent:
        base = copy.deepcopy(symbol(f"{lib}:{parent[1]}"))
        props = {p[1]: p for p in sexp.find(sym, "property")}
        out = [sexp.Sym("symbol"), lib_id]
        for c in base[2:]:
            if isinstance(c, list) and c[0] == "property" and c[1] in props:
                out.append(props.pop(c[1]))
            elif isinstance(c, list) and c[0] == "symbol":
                c[1] = name + c[1][c[1].rfind("_", 0, c[1].rfind("_")):]
                out.append(c)
            else:
                out.append(c)
        out[2:2] = list(props.values())
        sym = out
    sym[1] = lib_id
    return sym


def pins(lib_id, unit=1):
    """{pin number: (name, x, y, angle, type)} for a unit (0 = shared)."""
    sym = symbol(lib_id)
    out = {}
    for sub in sexp.find(sym, "symbol"):
        u = int(sub[1].rsplit("_", 2)[-2])
        if u not in (0, unit):
            continue
        for p in sexp.find(sub, "pin"):
            at = sexp.first(p, "at")
            num = sexp.first(p, "number")[1]
            name = sexp.first(p, "name")[1]
            out[num] = (name, float(at[1]), float(at[2]), float(at[3]) if len(at) > 3 else 0.0, str(p[1]))
    return out
