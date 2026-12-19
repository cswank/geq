# Run inside `nix develop` (KiCad, Freerouting and the pcbnew bindings).
#
#   make          schematic, netlist check, placed board, ERC
#   make route    autoroute (Freerouting, 1-15 min), pour GND/VMOT, widen necked-down traces,
#                 move vias out of SMD pads
#   make drc      design-rule check with schematic parity
#   make fab      Gerbers, drill, BOM and placement files, and JLCPCB's versions (jlc.py)

.PHONY: all route drc fab clean

all: geq.kicad_pcb erc

geq.kicad_sch: design.py gen_sch.py kilib.py sexp.py
	python3 gen_sch.py

geq.net: geq.kicad_sch
	kicad-cli sch export netlist -o $@ $<
	python3 check_netlist.py $@

geq.kicad_pcb: geq.net design.py gen_pcb.py
	python3 gen_pcb.py

erc: geq.kicad_sch
	kicad-cli sch erc -o erc.rpt $< | tail -1

route: geq.kicad_pcb
	python3 route.py 30
	python3 widen.py 2>&1 | grep -v Debug
	python3 vias.py 2>&1 | grep -v Debug

drc:
	python3 drc_summary.py

fab:
	rm -rf fab && mkdir -p fab
	# only the layers a fab needs: extra User/Fab/Courtyard layers confuse
	# JLCPCB's board-size detection
	kicad-cli pcb export gerbers --no-x2 --no-netlist \
		--layers F.Cu,B.Cu,F.Paste,B.Paste,F.SilkS,B.SilkS,F.Mask,B.Mask,Edge.Cuts \
		-o fab/ geq.kicad_pcb
	kicad-cli pcb export drill --excellon-separate-th -o fab/ geq.kicad_pcb
	kicad-cli pcb export pos --format csv --units mm --side both -o fab/geq-pos.csv geq.kicad_pcb
	kicad-cli sch export bom --fields 'Reference,Value,Footprint,MPN,$${QUANTITY}' \
		--group-by 'Value,Footprint,MPN' -o fab/geq-bom.csv geq.kicad_sch
	python3 jlc.py
	cd fab && python3 -c "import glob, zipfile; z = zipfile.ZipFile('geq-gerbers.zip', 'w'); [z.write(f) for f in glob.glob('*.g[tbm]?') + glob.glob('*.drl')]"

clean:
	rm -rf fab geq.dsn geq.ses erc.rpt drc.json fp-info-cache
