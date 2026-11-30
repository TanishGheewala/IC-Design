###############################################################################
# magic_signoff.tcl -- Magic batch script used by run_signoff.sh
#
#   MAGIC_MODE=drc      full sky130 DRC (Magic's sign-off rule deck) on the GDS
#   MAGIC_MODE=extract  extract a transistor-level SPICE netlist from the GDS
#                       for Netgen LVS
#
# Inputs come from environment variables set by run_signoff.sh:
#   GDS, TOP, SRAM_LEF, RUN_DIR, MAGIC_MODE
#
# The SRAM macros are read as ABSTRACT views (pins + blockages from the LEF)
# instead of their full GDS: OpenRAM bitcells use foundry-waived rules that
# Magic flags as errors, and extracting millions of bitcell transistors adds
# hours for no benefit. The SRAM is treated as a black box (checked by its
# vendor); everything around it is checked in full.
###############################################################################
crashbackups stop
locking disable
drc off

set gds      $env(GDS)
set top      $env(TOP)
set run_dir  $env(RUN_DIR)
set mode     $env(MAGIC_MODE)

# SRAM abstract first, then the GDS. "noduplicates" makes gds read keep the
# LEF version of any cell already loaded (the SRAM) instead of replacing it.
if {[info exists env(SRAM_LEF)] && $env(SRAM_LEF) ne "" && [file exists $env(SRAM_LEF)]} {
    lef read $env(SRAM_LEF)
}
gds readonly true
gds noduplicates true
gds read $gds
load $top
select top cell

if {$mode eq "drc"} {
    # ---- DRC ---------------------------------------------------------------
    drc euclidean on
    drc style drc(full)       ;# complete sky130 rule set (not the fast subset)
    drc on
    drc check
    drc catchup               ;# wait until the whole layout is checked
    set count [drc list count total]

    set fp [open $run_dir/magic_drc.rpt w]
    puts $fp "Magic DRC -- $top ($gds)"
    puts $fp "Total DRC errors: $count"
    puts $fp ""
    # drc listall why -> {rule-text {box box ...} rule-text {...} ...}
    # Boxes are llx lly urx ury in Magic internal units (open the GDS in
    # Magic and use "drc find" to step through them visually).
    puts $fp "(box coordinates: llx lly urx ury in Magic internal units)"
    puts $fp ""
    foreach {why boxes} [drc listall why] {
        puts $fp "$why  ([llength $boxes] errors)"
        foreach b [lrange $boxes 0 19] {
            puts $fp "    $b"
        }
        if {[llength $boxes] > 20} { puts $fp "    ... ([llength $boxes] total)" }
    }
    close $fp
    puts "MAGIC_DRC_COUNT $count"
} elseif {$mode eq "extract"} {
    # ---- Extraction for LVS ------------------------------------------------
    # Connectivity + devices only (no parasitics) -- that's what LVS compares.
    extract path $run_dir
    extract do local
    extract no capacitance
    extract no coupling
    extract no resistance
    extract no adjust
    extract all
    ext2spice lvs             ;# LVS-style netlist: hierarchy kept, no parasitics
    ext2spice blackbox on     ;# abstract cells (the SRAM) become empty subckts
    ext2spice -p $run_dir -o $run_dir/${top}_extracted.spice
    puts "MAGIC_EXTRACT_DONE $run_dir/${top}_extracted.spice"
} else {
    puts "ERROR: unknown MAGIC_MODE '$mode' (drc | extract)"
}
quit -noprompt
