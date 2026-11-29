"""Run DRC and summarize it: python3 drc_summary.py [geq.kicad_pcb]"""
import json, subprocess, sys
from collections import Counter

pcb = sys.argv[1] if len(sys.argv) > 1 else "geq.kicad_pcb"
subprocess.run(["kicad-cli", "pcb", "drc", "--schematic-parity", "--format", "json", "-o", "drc.json", pcb],
               check=True, capture_output=True)
d = json.load(open("drc.json"))
# no footprint library table in a headless setup, and silkscreen is cosmetic
skip = {"lib_footprint_issues", "lib_footprint_mismatch", "silk_over_copper", "silk_overlap", "silk_edge_clearance"}
v = [x for x in d["violations"] if x["type"] not in skip]
print("violations:", dict(Counter(x["type"] for x in v)) or "none")
print("cosmetic/skipped:", dict(Counter(x["type"] for x in d["violations"] if x["type"] in skip)))
print("unconnected:", len(d["unconnected_items"]))
for u in d["unconnected_items"]:
    print("  ", " <-> ".join(i["description"] for i in u["items"]))
print("schematic parity:", len(d.get("schematic_parity", [])))
for p in d.get("schematic_parity", [])[:10]:
    print("  ", p["description"], [i["description"] for i in p["items"]][:2])
for x in v[:25]:
    print(x["type"], "|", " / ".join(i["description"] for i in x["items"][:2]))
