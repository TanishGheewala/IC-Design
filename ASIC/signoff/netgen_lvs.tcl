###############################################################################
# netgen_lvs.tcl -- Netgen LVS used by run_signoff.sh
#
# Compares the netlist Magic extracted from the GDS (what was actually drawn)
# against the Innovus LVS netlist (soc_pnr_lvs.v: what should be there, with
# power pins and physical cells). A match means every transistor, net and
# power connection in the layout agrees with the design -- this is also where
# shorts between nets (including VDD/VSS) and floating/open nets show up.
#
# Environment (from run_signoff.sh):
#   EXT_SPICE  Magic-extracted netlist      LVS_V    Innovus LVS Verilog
#   STD_SPICE  sky130_fd_sc_hd SPICE models  SETUP   sky130A netgen setup file
#   TOP        top cell name                 REPORT  output report path
###############################################################################
set top $env(TOP)

# Layout side
set layout [readnet spice $env(EXT_SPICE)]

# Schematic side: the Verilog references std cells by name, so load their
# transistor-level SPICE into the same netlist. The SRAM has no model here,
# so it stays an empty black box on both sides (pins still compared).
set schem [readnet verilog $env(LVS_V)]
readnet spice $env(STD_SPICE) $schem

lvs "$layout $top" "$schem $top" $env(SETUP) $env(REPORT) -json -blackbox
