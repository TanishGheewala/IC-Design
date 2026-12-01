###############################################################################
# run_innovus.tcl  --  Place-and-route flow for the IC-Design chip (Innovus)
#
# Launch with:   ./run_innovus.sh <design>        (design = alu | core | system | soc | chip)
#
# Consumes the Genus handoff (ASIC/genus/out/<design>/<design>_netlist.v + .sdc)
# and runs:  init -> floorplan -> (SRAM place) -> well taps/end caps -> power ->
#            place (+ tie cells) -> CTS (+ hold fix) -> route (+ setup/hold
#            fix, fillers) -> timing -> verify (DRC + connectivity) ->
#            save + GDS/netlist/SPEF out.
#
# The flow is written as one proc per step with a run-all driver at the bottom,
# so you can also source this file interactively and call steps one at a time
# while debugging (e.g.  step_init ; step_floorplan ; ...).
###############################################################################

source $env(INNOVUS_DIR)/config.tcl
file mkdir $OUT_DIR $RPT_DIR $DBS_DIR

# Cap to 4 threads for the dual-core workstation (same as Genus).
setMultiCpuUsage -localCpu 4

###############################################################################
# Sanity checks -- fail early with a clear message instead of deep in the tool
###############################################################################
proc check_file {label path} {
    if {![file exists $path]} {
        puts "ERROR: $label not found:\n    $path"
        puts "       (Run Genus first, or fix the path in config.tcl.)"
        exit 1
    }
}

proc step_check {} {
    global NETLIST SDC_FILE TECH_LEF STD_CELL_LEF STD_LIB STD_GDS GDS_MAP
    global HAS_SRAM SRAM_LEF SRAM_LIB SRAM_GDS DESIGN TOP_MODULE QRC_TECH
    global HAS_PADS
    puts "=== checking inputs for design '$DESIGN' (top: $TOP_MODULE) ==="
    foreach f $NETLIST { check_file "Netlist" $f }
    check_file "SDC"            $SDC_FILE
    check_file "Tech LEF"       $TECH_LEF
    check_file "Std-cell LEF"   $STD_CELL_LEF
    check_file "Std-cell .lib"  $STD_LIB
    # GDS inputs are only used at the very end (streamOut); check them now so a
    # missing file doesn't fail the run after hours of P&R.
    check_file "Std-cell GDS"   $STD_GDS
    check_file "GDS layer map"  $GDS_MAP
    if {$HAS_SRAM} {
        check_file "SRAM LEF"   $SRAM_LEF
        check_file "SRAM .lib"  $SRAM_LIB
        check_file "SRAM GDS"   $SRAM_GDS
    }
    if {$QRC_TECH ne ""} {
        check_file "RC tech file" $QRC_TECH
    } else {
        puts "  NOTE: no QRC_TECH set -> RC is estimated from the LEF (rough post-route timing)."
    }
    if {$HAS_PADS} { check_pad_inputs }
}

# Return the LEF macro names / liberty cell names defined in a list of files.
proc lef_macros {files} {
    set names {}
    foreach f $files {
        set fp [open $f r]
        foreach line [split [read $fp] "\n"] {
            if {[regexp {^\s*MACRO\s+(\S+)} $line -> m]} { lappend names $m }
        }
        close $fp
    }
    return $names
}
proc lib_cells {files} {
    set names {}
    foreach f $files {
        set fp [open $f r]
        set txt [read $fp]
        close $fp
        foreach {- c} [regexp -all -inline {\mcell\s*\(\s*"?([A-Za-z0-9_]+)"?\s*\)} $txt] {
            lappend names $c
        }
    }
    return $names
}

# Pad-ring inputs: files exist, and every pad cell the netlist/chip.io use is
# really in the IO LEF (cell names vary between open_pdks versions).
proc check_pad_inputs {} {
    global IO_LEFS IO_LIBS IO_GDS IO_FILE
    global IO_GPIO_CELL IO_CORNER_CELL IO_POWER_CELLS IO_CONNECT_CELL IO_FILLER_CELLS
    foreach f $IO_LEFS { check_file "IO LEF" $f }
    foreach f $IO_GDS  { check_file "IO GDS" $f }
    check_file "IO placement file" $IO_FILE
    if {[llength $IO_LIBS] == 0} {
        puts "ERROR: no IO liberty files found (IO_LIBS is empty)."
        puts "       ls \$PDK_ROOT/libs.ref/sky130_fd_io/lib and set IO_LIBS."
        exit 1
    }
    foreach f $IO_LIBS { check_file "IO .lib" $f }
    puts "  IO libs: [join $IO_LIBS "\n           "]"

    set macros [lef_macros $IO_LEFS]
    set need [concat $IO_GPIO_CELL $IO_CORNER_CELL $IO_POWER_CELLS \
                     $IO_CONNECT_CELL $IO_FILLER_CELLS]
    set missing {}
    foreach c $need {
        if {[lsearch -exact $macros $c] < 0} { lappend missing $c }
    }
    if {[llength $missing]} {
        puts "ERROR: these pad cells are not in the IO LEFs:"
        foreach c $missing { puts "    $c" }
        puts "       Available sky130_ef_io cells:"
        foreach m [lsort [lsearch -all -inline $macros sky130_ef_io__*]] { puts "    $m" }
        puts "       Fix the IO_* cell names in config.tcl (and chip.io / chip_top.v)."
        exit 1
    }
    # No timing model for the signal pad = I/O paths are untimed. Allowed, but say so.
    if {[lsearch -exact [lib_cells $IO_LIBS] $IO_GPIO_CELL] < 0} {
        puts "  WARNING: $IO_GPIO_CELL has no timing model in IO_LIBS -> pad delays"
        puts "           are not timed, and the clock falls back to u_soc/clk (see chip_top.sdc)."
    }
}

# Tie logical power nets to the physical P/G pins. Called again after cells
# are added (tie cells, fillers) so every new instance gets connected too.
proc connect_global_nets {} {
    global POWER_NET GROUND_NET HAS_SRAM
    # sky130_fd_sc_hd std cells: VPWR/VPB (power), VGND/VNB (ground).
    # Constants (1'b0/1'b1) are NOT tied straight to the rails here; addTieHiLo
    # in step_place drives them from tie cells instead.
    clearGlobalNets
    globalNetConnect $POWER_NET  -type pgpin -pin VPWR -all
    globalNetConnect $GROUND_NET -type pgpin -pin VGND -all
    globalNetConnect $POWER_NET  -type pgpin -pin VPB  -all
    globalNetConnect $GROUND_NET -type pgpin -pin VNB  -all

    # SRAM macro power pins (vccd1/vssd1) tie to the same supplies.
    if {$HAS_SRAM} {
        globalNetConnect $POWER_NET  -type pgpin -pin vccd1 -all
        globalNetConnect $GROUND_NET -type pgpin -pin vssd1 -all
    }

    # Pad-ring supply buses (sky130_ef_io). Every pad, corner and slice has
    # these pins; the buses connect by abutment, these just name the nets.
    #   VCCD/VCCHIB -> VDD (1.8 V core; VCCHIB is shorted to VCCD by the connect slice)
    #   VSSD        -> VSS
    #   VDDIO/VSWITCH -> VDDIO (3.3 V; VSWITCH is shorted to VDDIO by the connect slice)
    global HAS_PADS
    if {$HAS_PADS} {
        foreach {net pin} [list \
            $POWER_NET  VCCD    $POWER_NET  VCCHIB  $GROUND_NET VSSD \
            VDDIO       VDDIO   VDDIO       VSWITCH VSSIO       VSSIO \
            VDDIO_Q     VDDIO_Q VSSIO_Q     VSSIO_Q \
            VDDA        VDDA    VSSA        VSSA ] {
            globalNetConnect $net -type pgpin -pin $pin -all
        }
    }
}

###############################################################################
# 1. init -- build the MMMC view, read LEF + netlist, initialize the design
###############################################################################
proc step_init {} {
    global OUT_DIR SDC_FILE STD_LIB SRAM_LIB HAS_SRAM QRC_TECH
    global TECH_LEF STD_CELL_LEF SRAM_LEF NETLIST TOP_MODULE
    global POWER_NET GROUND_NET
    global init_mmmc_file init_lef_file init_verilog init_top_cell init_pwr_net init_gnd_net
    global init_design_uniquify
    global MIN_ROUTE_LAYER MAX_ROUTE_LAYER DONT_USE_CELLS
    global HAS_PADS IO_LEFS IO_LIBS IO_POWER_NETS IO_GROUND_NETS

    # ---- Multi-Mode Multi-Corner setup (one typical corner) -----------------
    set libs [list $STD_LIB]
    if {$HAS_SRAM} { lappend libs $SRAM_LIB }
    if {$HAS_PADS} { set libs [concat $libs $IO_LIBS] }

    set mmmc $OUT_DIR/mmmc.tcl
    set fp [open $mmmc w]
    puts $fp "create_library_set -name libs_tt -timing \[list $libs\]"
    # RC tech: a QRC techfile (-qx_tech_file) or a cap table (-cap_table).
    set rc_opt ""
    if {$QRC_TECH ne ""} {
        if {[string match -nocase "*captable*" $QRC_TECH] || [string match -nocase "*.capTbl" $QRC_TECH]} {
            set rc_opt "-cap_table $QRC_TECH"
        } else {
            set rc_opt "-qx_tech_file $QRC_TECH"
        }
    }
    puts $fp "create_rc_corner     -name rc_typ -T 25 $rc_opt"
    puts $fp "create_delay_corner  -name corner_tt -library_set libs_tt -rc_corner rc_typ"
    puts $fp "create_constraint_mode -name func -sdc_files \[list $SDC_FILE\]"
    puts $fp "create_analysis_view -name view_tt -delay_corner corner_tt -constraint_mode func"
    puts $fp "set_analysis_view -setup {view_tt} -hold {view_tt}"
    close $fp

    # ---- Physical + logical inputs for init_design --------------------------
    set lefs [list $TECH_LEF $STD_CELL_LEF]
    if {$HAS_SRAM} { lappend lefs $SRAM_LEF }
    if {$HAS_PADS} { set lefs [concat $lefs $IO_LEFS] }

    set init_mmmc_file $mmmc
    set init_lef_file  $lefs
    set init_verilog   $NETLIST
    set init_top_cell  $TOP_MODULE
    set init_pwr_net   $POWER_NET
    set init_gnd_net   $GROUND_NET
    if {$HAS_PADS} {
        set init_pwr_net [concat $POWER_NET  $IO_POWER_NETS]
        set init_gnd_net [concat $GROUND_NET $IO_GROUND_NETS]
    }

    # CTS ("netlist must be uniquified") and optimization need every module
    # to be instantiated only once. chip_top.v reuses its pad wrappers
    # (chip_pad_bidir x10, ...), so let init_design make unique copies
    # (chip_pad_bidir_0, _1, ...). Instance names don't change, so chip.io
    # still matches. No effect on the Genus netlists, which are already unique.
    set init_design_uniquify 1

    init_design
    setDesignMode -bottomRoutingLayer $MIN_ROUTE_LAYER -topRoutingLayer $MAX_ROUTE_LAYER

    # Keep the optimizer away from cells that break DRC/power (see config.tcl).
    # Set before place_opt_design so no step (place/CTS/postRoute) can use them.
    foreach pat $DONT_USE_CELLS {
        setDontUse $pat true
    }

    # On-chip-variation timing with clock pessimism removal (CPPR). Post-route
    # optimization turns on SI (crosstalk) aware delay calculation, and the
    # delay engine (AAE) only allows SI optimization in OCV mode. Set here so
    # the whole flow is timed the same way, not just the post-route steps.
    setAnalysisMode -analysisType onChipVariation -cppr both
}

###############################################################################
# 2. floorplan -- size the core from target utilization, then connect power
###############################################################################
proc step_floorplan {} {
    global TARGET_UTIL ASPECT CORE_MARGIN CORE_SITE HAS_PADS IO_CORE_GAP

    if {$HAS_PADS} {
        # Same core size as the unpadded soc run (same util/aspect), with the
        # core-to-die margin widened to fit the pad ring plus a routing gap.
        # Margins measured from the die edge, not from the pad ring.
        set depth [pad_ring_depth]
        set m [expr {$depth + $IO_CORE_GAP}]
        puts "  pad ring depth ${depth} um + gap ${IO_CORE_GAP} um -> core margin ${m} um"
        floorPlan -site $CORE_SITE -coreMarginsBy die \
                  -r $ASPECT $TARGET_UTIL $m $m $m $m
        place_pad_ring
    } else {
        floorPlan -site $CORE_SITE -r $ASPECT $TARGET_UTIL \
                  $CORE_MARGIN $CORE_MARGIN $CORE_MARGIN $CORE_MARGIN
    }

    connect_global_nets
}

###############################################################################
# 2b. pad ring (DESIGN=chip only) -- helpers used by step_floorplan
###############################################################################

# Depth of the pad ring = the largest pad/corner dimension in the LEF
# (pads are narrower than they are deep, so max(w,h) is the depth).
proc pad_ring_depth {} {
    global IO_GPIO_CELL IO_CORNER_CELL IO_POWER_CELLS
    set depth 0
    foreach c [concat $IO_GPIO_CELL $IO_CORNER_CELL $IO_POWER_CELLS] {
        set sz [lindex [dbGet [dbGet -p head.libCells.name $c].size] 0]
        foreach v $sz { if {$v > $depth} { set depth $v } }
    }
    return $depth
}

# Which die edge an instance sits on: left | right | bottom | top.
proc pad_side {inst} {
    lassign [lindex [dbGet top.fPlan.box] 0] dx1 dy1 dx2 dy2
    lassign [lindex [dbGet $inst.box] 0] x1 y1 x2 y2
    set cx [expr {($x1 + $x2) / 2.0}]
    set cy [expr {($y1 + $y2) / 2.0}]
    set d [list [list left [expr {$cx - $dx1}]] [list right  [expr {$dx2 - $cx}]] \
                [list bottom [expr {$cy - $dy1}]] [list top [expr {$dy2 - $cy}]]]
    return [lindex [lsort -real -index 1 $d] 0 0]
}

# How far a point is from the die edge of a given side, toward the core.
proc inward {side pt} {
    lassign $pt x y
    switch $side {
        left   { return $x }
        right  { return [expr {-$x}] }
        bottom { return $y }
        top    { return [expr {-$y}] }
    }
}

proc place_pad_ring {} {
    global IO_FILE IO_GPIO_CELL IO_CORNER_CELL IO_FILLER_CELLS
    global IO_POWER_CELLS IO_CONNECT_CELL

    # Keep the die from floorPlan; chip.io only places pads on it.
    loadIoFile $IO_FILE -noAdjustDieSize

    # ---- Every instance named in chip.io must exist and be placed ----------
    set fp [open $IO_FILE r]; set txt [read $fp]; close $fp
    set bad {}
    # (only real "(inst name=..." lines, not the examples in the header comment)
    foreach {- name} [regexp -all -line -inline {^\s*\(inst\s+name\s*=\s*"([^"]+)"} $txt] {
        set inst [dbGet -p top.insts.name $name]
        if {$inst eq "0x0" || $inst eq ""} {
            lappend bad "$name (not found)"
        } elseif {[dbGet $inst.pStatus] eq "unplaced"} {
            lappend bad "$name (unplaced)"
        } else {
            dbSet $inst.pStatus fixed
        }
    }
    # ...and every signal pad in the netlist must be in chip.io.
    foreach inst [dbGet -p2 top.insts.cell.name $IO_GPIO_CELL] {
        if {[dbGet $inst.pStatus] eq "unplaced"} {
            lappend bad "[dbGet $inst.name] (in netlist, missing from chip.io)"
        }
    }
    if {[llength $bad]} {
        puts "ERROR: pad ring placement problems:"
        foreach b $bad { puts "    $b" }
        exit 1
    }

    # ---- Orientation: core-side pins must face the core --------------------
    # Innovus picks a default orientation per side. Check it on the signal
    # pads (their IN pin is on the core side, PAD on the outside); if a side
    # is backwards, rotate every pad on that side 180 degrees in place.
    foreach s {left right bottom top} { set ok($s) 0; set wrong($s) 0 }
    foreach inst [dbGet -p2 top.insts.cell.name $IO_GPIO_CELL] {
        set s   [pad_side $inst]
        set pad [lindex [dbGet [dbGet -p $inst.instTerms.name */PAD].pt] 0]
        set in  [lindex [dbGet [dbGet -p $inst.instTerms.name */IN].pt] 0]
        if {[inward $s $in] > [inward $s $pad]} { incr ok($s) } else { incr wrong($s) }
    }
    array set rot180 {R0 R180 R180 R0 R90 R270 R270 R90 MX MY MY MX MX90 MY90 MY90 MX90}
    # Everything in the ring except corners (fillers aren't placed yet).
    set ring_cells [concat $IO_GPIO_CELL $IO_POWER_CELLS $IO_CONNECT_CELL]
    set flipped 0
    foreach s {left right bottom top} {
        if {$ok($s) && $wrong($s)} {
            puts "ERROR: pads on the $s side have mixed orientations; fix chip.io (orientation=...)."
            exit 1
        }
        if {!$wrong($s)} continue
        puts "  pads on the $s side face outward -> rotating them 180 degrees"
        incr flipped
        foreach inst [dbGet top.insts] {
            if {[lsearch -exact $ring_cells [dbGet $inst.cell.name]] < 0} continue
            if {[pad_side $inst] ne $s} continue
            lassign [lindex [dbGet $inst.box] 0] x1 y1
            placeInstance [dbGet $inst.name] $x1 $y1 $rot180([dbGet $inst.orient]) -fixed
        }
    }
    if {$flipped} {
        puts "  NOTE: pads were re-oriented. Check the 4 corner cells in the GUI too:"
        puts "        their bus rails must line up with the neighbouring pads."
    }

    # ---- Close the ring with bus slices (largest first) --------------------
    # The last (1 um) pass uses -fillAnyGap so no sub-micron gap breaks the buses.
    set last [lindex $IO_FILLER_CELLS end]
    foreach c [lrange $IO_FILLER_CELLS 0 end-1] {
        addIoFiller -cell $c -prefix IOFILL
    }
    addIoFiller -cell $last -prefix IOFILL -fillAnyGap
}

###############################################################################
# 3. SRAM placement -- place the 4 SRAM macros in the 4 corners of the core,
#    opening a central courtyard for the RISC-V core so every bank is
#    roughly equidistant from the datapath.
###############################################################################
proc snap_grid {val} {
    # Snap to Sky130 0.005 um manufacturing grid cleanly.
    return [format "%.3f" [expr {round($val * 200.0) / 200.0}]]
}

proc step_place_sram {} {
    global HAS_SRAM SRAM_NAME
    if {!$HAS_SRAM} { puts "  (no SRAM in this design, skipping)"; return }

    set edge 30
    set halo 15

    # Discover all SRAM macro instances and sort deterministically.
    set insts [dbGet -p2 top.insts.cell.name $SRAM_NAME]
    if {$insts eq "0x0" || [llength $insts] == 0} {
        puts "ERROR: no instances of $SRAM_NAME found in the netlist."
        exit 1
    }
    set names [lsort [dbGet $insts.name]]
    if {[llength $names] != 4} {
        puts "ERROR: 4-corner placement expects 4 SRAMs, found [llength $names]: $names"
        exit 1
    }

    # Macro dimensions from LEF (683.1 x 416.54 um)
    set size [dbGet [dbGet -p head.libCells.name $SRAM_NAME].size]
    set mw [lindex $size 0 0]
    set mh [lindex $size 0 1]

    # Core box: {{llx lly urx ury}}
    set core [dbGet top.fPlan.coreBox]
    set llx [lindex $core 0 0]; set lly [lindex $core 0 1]
    set urx [lindex $core 0 2]; set ury [lindex $core 0 3]

    set center_w [expr {($urx - $llx) - 2*$edge - 2*$mw}]
    set center_h [expr {($ury - $lly) - 2*$edge - 2*$mh}]
    puts "  core: ($llx, $lly) - ($urx, $ury); macro: ${mw}x${mh} um"
    puts "  center courtyard between corners: ${center_w} x ${center_h} um"

    # Require at least 120 um clear channel in both X and Y between corner macros
    # (halo 15 um on each side takes 30 um, leaving >= 90 um for std-cell rows).
    if {$center_w < 120 || $center_h < 120} {
        puts "ERROR: center gap (${center_w}x${center_h} um) is too narrow for 4 corners."
        puts "       Lower TARGET_UTIL in config.tcl (e.g. 0.55) and re-run."
        exit 1
    }

    # Corner coordinates snapped to 0.005 um grid
    set x_left  [snap_grid [expr {$llx + $edge}]]
    set x_right [snap_grid [expr {$urx - $edge - $mw}]]
    set y_bot   [snap_grid [expr {$lly + $edge}]]
    set y_top   [snap_grid [expr {$ury - $edge - $mh}]]

    # Orientations -- rotate/mirror each macro so its pins face the center.
    #   FIX (orientation): the old values (R0, MY, MX, R180) assumed the pins
    set orient_bl R180   ;# bottom->top, left->right : pins face up/right
    set orient_br MX     ;# bottom->top, left stays  : pins face up/left
    set orient_tl MY     ;# left->right, bottom stays: pins face down/right
    set orient_tr R0     ;# already bottom/left      : pins face down/left

    # With lsort on your 4 banks:
    #   0 = dut/data_memory/bank0       -> Bottom-Left
    #   1 = dut/instruction_rom/bank0   -> Bottom-Right
    #   2 = dut/instruction_rom/bank1   -> Top-Left
    #   3 = dut/instruction_rom/bank2   -> Top-Right
    set corners [list \
        [list [lindex $names 0] $x_left  $y_bot $orient_bl] \
        [list [lindex $names 1] $x_right $y_bot $orient_br] \
        [list [lindex $names 2] $x_left  $y_top $orient_tl] \
        [list [lindex $names 3] $x_right $y_top $orient_tr] \
    ]

    foreach item $corners {
        lassign $item inst x y orient
        puts "  placing $inst at ($x, $y) $orient"
        placeInstance $inst $x $y $orient -fixed
    }

    addHaloToBlock $halo $halo $halo $halo -allMacro

    # FIX (core in center): nothing told the placer to keep the CPU core in
    # the middle, so its cells could spread anywhere. A soft guide pulls
    # dut/core0 into the central courtyard, between the inner edges of the
    # four macros (inside their halos). It is soft, so cells may still spill
    # into the channels between macros if the courtyard fills up.
    set cx1 [expr {$x_left  + $mw + $halo}]
    set cy1 [expr {$y_bot   + $mh + $halo}]
    set cx2 [expr {$x_right - $halo}]
    set cy2 [expr {$y_top   - $halo}]
    # (CORE_PREFIX is "u_soc/" when the soc sits inside chip_top.)
    global CORE_PREFIX
    puts "  core guide: ${CORE_PREFIX}dut/core0 -> ($cx1, $cy1) - ($cx2, $cy2)"
    createGuide ${CORE_PREFIX}dut/core0 $cx1 $cy1 $cx2 $cy2

    # FIX (dead strips): with the pins now facing the center, the strips
    # between each macro's back side and the core edge only lead away from
    # the logic. Hard blockages there keep std cells out of them.
    # Two boxes per macro: one along the horizontal edge, one along the vertical.
    set xl_out [expr {$x_left  + $mw}]   ;# right edge of the left macros
    set xr_out [expr {$x_right + $mw}]   ;# right edge of the right macros
    set yb_out [expr {$y_bot   + $mh}]   ;# top edge of the bottom macros
    set yt_out [expr {$y_top   + $mh}]   ;# top edge of the top macros
    set blockages [list \
        [list $llx     $lly    $xl_out $y_bot ] \
        [list $llx     $lly    $x_left $yb_out] \
        [list $x_right $lly    $urx    $y_bot ] \
        [list $xr_out  $lly    $urx    $yb_out] \
        [list $llx     $yt_out $xl_out $ury   ] \
        [list $llx     $y_top  $x_left $ury   ] \
        [list $x_right $yt_out $urx    $ury   ] \
        [list $xr_out  $y_top  $urx    $ury   ] \
    ]
    # In order: BL below, BL left, BR below, BR right,
    #           TL above, TL left, TR above, TR right.
    foreach box $blockages {
        createPlaceBlockage -type hard -box $box
    }
}

###############################################################################
# 3b. well taps + end caps -- sky130_fd_sc_hd cells have no built-in well
#     taps, so taps go in every row at TAP_INTERVAL; end caps close each row.
#     Done after macro placement so they avoid the macros and halos.
###############################################################################
proc step_physical_cells {} {
    global TAP_CELL TAP_INTERVAL ENDCAP_CELL
    addEndCap -preCap $ENDCAP_CELL -postCap $ENDCAP_CELL -prefix ENDCAP
    addWellTap -cell $TAP_CELL -cellInterval $TAP_INTERVAL -prefix WELLTAP
    connect_global_nets
}

###############################################################################
# 4. power grid -- core rings + vertical/horizontal stripes, then sroute to
#    hook up the stripes, std-cell rails and macro pins.
###############################################################################
proc step_power {} {
    global POWER_NET GROUND_NET DESIGN

    # Ring around the core on metal4/metal5.
    addRing -nets [list $POWER_NET $GROUND_NET] \
            -type core_rings -follow core \
            -layer {top met5 bottom met5 left met4 right met4} \
            -width 3 -spacing 2 -offset 2

    # Vertical power stripes on met4 across the core. The SRAM macros block
    # met4, so stripes are cut at the macros (not switched to another layer).
    addStripe -nets [list $POWER_NET $GROUND_NET] \
              -layer met4 -direction vertical \
              -width 1.6 -spacing 2 -set_to_set_distance 50 \
              -start_from left -switch_layer_over_obs false

    # Horizontal power stripes on met5 (met5 is free over the SRAMs, so these
    # also run across the macros and feed their met4 power pins).
    addStripe -nets [list $POWER_NET $GROUND_NET] \
              -layer met5 -direction horizontal \
              -width 3 -spacing 2 -set_to_set_distance 100 \
              -start_from bottom -switch_layer_over_obs false

    # Connect stripes + follow-pin rails + macro pins. padPin also ties the core
    # ring to the core-side pins of the vccd/vssd pads (DESIGN=chip).
    setSrouteMode -viaConnectToShape { ring stripe }
    sroute -connect { blockPin padPin padRing corePin floatingStripe } \
           -layerChangeRange { met1 met5 } \
           -nets [list $POWER_NET $GROUND_NET]

    # Fill two met1 MinHole DRC holes in the VSS via stack at (54.06-54.96, 1006.47-1006.84) on soc; re-check if the floorplan changes.
    # Sized 0.65 wide and centered at 1006.75 so it still covers the holes if Innovus snaps it ~0.14 um down (as it did on the last run).
    if {$DESIGN eq "soc"} {
        setEdit -nets $GROUND_NET -layer_horizontal met1 -width_horizontal 0.65
        editAddRoute    54.06 1006.75
        editCommitRoute 54.96 1006.75
    }
}

###############################################################################
# 5. place -- standard-cell placement with optimization
###############################################################################
proc step_place {} {
    global TIE_CELL HAS_SRAM SRAM_NAME HAS_PADS
    # Unpadded blocks: let the placer put the top-level pins on the die edge.
    # Padded chip: the top-level ports are the pads' PAD terminals, which
    # chip.io already placed, so there are no free pins to place.
    if {!$HAS_PADS} {
        setPlaceMode -place_global_place_io_pins true
    }
    # Timing-driven global placement at high effort: spends more runtime
    # pulling cells on critical paths closer together.
    setPlaceMode -place_global_timing_effort high
    # Constant 1'b0/1'b1 nets get driven by tie cells, not wired to the rails.
    setTieHiLoMode -cell $TIE_CELL -maxFanout 10

    # Optimize to +100 ps instead of 0, so small changes later in the flow
    # (CTS, routing, SI) don't push near-zero paths negative. Applies to
    # every optDesign/place_opt/clock_opt run after this point.
    setOptMode -setupTargetSlack 0.10

    # The critical paths launch from the SRAM read ports on the falling
    # edge and only get half a cycle (SRAM dout -> decode -> regfile ->
    # ALU -> regfile). Give them their own path group at high effort so
    # the optimizer works on them first instead of averaging them in with
    # the easy reg2reg paths.
    if {$HAS_SRAM} {
        set srams [get_cells -hier -filter "ref_name == $SRAM_NAME"]
        if {[sizeof_collection $srams] > 0} {
            group_path -name sram2reg -from $srams
            setPathGroupOptions sram2reg -effortLevel high
        }
    }

    place_opt_design
    addTieHiLo -cell $TIE_CELL -prefix TIE
    connect_global_nets
    checkPlace
}

###############################################################################
# 6. CTS -- only meaningful if the design has clocked logic.  The ALU is purely
#    combinational (virtual clock only), so this becomes a no-op there.
###############################################################################
proc step_cts {} {
    if {[llength [all_registers]] == 0} {
        puts "  no registers in this design -> skipping clock tree synthesis."
        return
    }
    global CTS_BUFFER_CELLS CTS_INVERTER_CELLS

    # Build the clock tree from the sky130 clock buffers/inverters only.
    set_ccopt_property buffer_cells   $CTS_BUFFER_CELLS
    set_ccopt_property inverter_cells $CTS_INVERTER_CELLS

    # Clock tree spec from the SDC clocks. The legacy UI (what this script
    # uses) calls it create_ccopt_clock_tree_spec; Stylus calls it
    # create_clock_tree_spec. Use whichever this Innovus has.
    if {[llength [info commands create_ccopt_clock_tree_spec]] > 0} {
        create_ccopt_clock_tree_spec
    } else {
        create_clock_tree_spec
    }
    # Newer releases: place_opt_design leaves the DB in the "PODv2" flow, which
    # ccopt_design rejects. clock_opt_design is its CTS step and includes the
    # post-CTS setup fix. Older releases only have ccopt_design + optDesign.
    if {[llength [info commands clock_opt_design]] > 0} {
        clock_opt_design
    } else {
        ccopt_design
        optDesign -postCTS
    }
    # The real clock tree changes timing: fix hold after the setup fix.
    optDesign -postCTS -hold
}

###############################################################################
# 7. route -- global + detailed route, then post-route optimization
###############################################################################
proc step_route {} {
    global MAX_ROUTE_LAYER ANTENNA_CELL FILLER_CELLS MIN_ROUTE_LAYER

    setNanoRouteMode -routeWithTimingDriven true

    # sky130 antenna rules: fix by layer hopping, and insert diodes where needed.
    setNanoRouteMode -routeWithViaInPin "1:1"
    setNanoRouteMode -routeWithViaOnlyForStandardCellPin "1:1"
    setNanoRouteMode -drouteFixAntenna true
    setNanoRouteMode -routeInsertAntennaDiode true
    setNanoRouteMode -routeAntennaCellName $ANTENNA_CELL

    routeDesign

    # Post-route setup fix. Useful skew lets the optimizer shift clock arrival
    # at registers (borrowing slack from the next stage) on top of resizing and
    # buffering -- aimed at the long SRAM dout -> decoder -> ALU -> regfile path.
    # Two passes: the second picks up paths the first pass's changes exposed.
    setOptMode -usefulSkew true
    optDesign -postRoute
    optDesign -postRoute

    # Hold fix last: setup fixes and skewed clocks can create new hold paths.
    optDesign -postRoute -hold

    # DRC cleanup pass. The opt passes above resize/buffer cells and reroute
    # them in ECO mode, which can leave a few met2 spacing/short violations
    # where signal wires squeeze between a VSS power via and the SRAM macro
    # edge (seen at the left edge of the right-hand macros).
    #   NOTE: "ecoRoute -fixDrc" made this Innovus (23.1) exit with an error,
    #   so use the plain form: delete just the violating wire pieces, then
    #   ecoRoute (no options) reroutes only those broken nets. Placement is
    #   not touched. Wrapped in catch so a failure here can't kill the run --
    #   if it does fail, check soc_conn.rpt for opens before using the GDS.
    if {[catch {
        verify_drc -limit 1000
        editDeleteViolations
        ecoRoute
    } err]} {
        puts "WARNING: DRC cleanup pass failed, skipped: $err"
    }

    # Fill the gaps left in the rows (keeps n-well and power rails continuous).
    addFiller -cell $FILLER_CELLS -prefix FILLER
    connect_global_nets
}

###############################################################################
# 8. timing -- setup + hold summary reports
###############################################################################
proc step_timing {} {
    global RPT_DIR DESIGN
    timeDesign -postRoute                 -outDir $RPT_DIR/timing_setup
    timeDesign -postRoute -hold           -outDir $RPT_DIR/timing_hold
    # -max_paths = total paths reported (-nworst is paths per endpoint)
    report_timing -max_paths 10 > $RPT_DIR/${DESIGN}_timing.rpt
}

###############################################################################
# 9. verify -- DRC (geometry) and connectivity (opens/shorts)
###############################################################################
proc step_verify {} {
    global RPT_DIR DESIGN
    # Default limit stops at 1000 violations, which hides the real count.
    verify_drc          -limit 100000 -report $RPT_DIR/${DESIGN}_drc.rpt
    verifyConnectivity  -type all -report $RPT_DIR/${DESIGN}_conn.rpt
    verifyProcessAntenna -reportfile $RPT_DIR/${DESIGN}_antenna.rpt

    # Some releases only take -outdir for checkDesign.
    if {[catch {checkDesign -all -outfile $RPT_DIR/${DESIGN}_checkdesign.rpt}]} {
        checkDesign -all -outdir $RPT_DIR/checkdesign
    }
}

###############################################################################
# SDF for timing gate-level simulation (ASIC/gls/run_gls.sh -m sdf)
#   -edges check_edge : keep posedge/negedge on timing checks so they match the
#                       sky130 $setuphold/$width entries in the Verilog models
#   -recompute_parallel_arcs : merge parallel arcs Xcelium can't annotate twice
# Also callable on a restored database via write_sdf.tcl (no P&R re-run).
###############################################################################
proc write_gls_sdf {} {
    global OUT_DIR DESIGN
    write_sdf -view view_tt -precision 4 \
        -edges check_edge -recompute_parallel_arcs \
        $OUT_DIR/${DESIGN}.sdf
    puts "=== SDF written: $OUT_DIR/${DESIGN}.sdf ==="
}

###############################################################################
# 10. save -- design database, final netlist, SPEF, DEF and GDSII
###############################################################################
proc step_save {} {
    global DBS_DIR OUT_DIR DESIGN GDS_MAP STD_GDS SRAM_GDS HAS_SRAM
    global TAP_CELL ENDCAP_CELL FILLER_CELLS
    global HAS_PADS IO_GDS IO_CORNER_CELL IO_POWER_CELLS IO_CONNECT_CELL IO_FILLER_CELLS

    saveDesign $DBS_DIR/${DESIGN}_final.enc

    # Logical netlist (timing / LEC) and an LVS netlist with power pins and
    # the physical-only cells (taps, end caps, fillers) included.
    saveNetlist $OUT_DIR/${DESIGN}_pnr_netlist.v
    set phys_cells [concat $TAP_CELL $ENDCAP_CELL $FILLER_CELLS]
    # Physical-only pad-ring cells (created by chip.io / addIoFiller) also
    # belong in the LVS netlist.
    if {$HAS_PADS} {
        set phys_cells [concat $phys_cells $IO_CORNER_CELL $IO_POWER_CELLS \
                               $IO_CONNECT_CELL $IO_FILLER_CELLS]
    }
    set phys_cells [lsort -unique $phys_cells]
    saveNetlist $OUT_DIR/${DESIGN}_pnr_lvs.v \
        -includePowerGround -includePhysicalCell $phys_cells

    # Re-extract so the SPEF includes the hold buffers and fillers added
    # after the last extraction.
    extractRC
    rcOut -spef $OUT_DIR/${DESIGN}.spef
    write_gls_sdf
    defOut -floorplan -netlist -routing $OUT_DIR/${DESIGN}.def

    set merge [list $STD_GDS]
    if {$HAS_SRAM} { lappend merge $SRAM_GDS }
    if {$HAS_PADS} { set merge [concat $merge $IO_GDS] }
    streamOut $OUT_DIR/${DESIGN}.gds \
        -mapFile $GDS_MAP \
        -merge $merge \
        -units 1000 -mode ALL
    puts "=== GDSII written: $OUT_DIR/${DESIGN}.gds ==="
}

###############################################################################
# Run-all driver
###############################################################################
proc run_all {} {
    step_check
    step_init
    step_floorplan
    step_place_sram
    step_physical_cells
    step_power
    step_place
    step_cts
    step_route
    step_timing
    step_verify
    step_save
    puts "\n=== P&R flow complete for design '$::DESIGN' ===\n"
}

# Run everything unless the user sourced this file to drive steps by hand.
# A Tcl error anywhere stops the run with a non-zero exit code instead of
# leaving Innovus sitting at its prompt.
if {![info exists ::INTERACTIVE]} {
    if {[catch {run_all} err]} {
        puts "ERROR: P&R flow stopped: $err"
        puts $::errorInfo
        exit 1
    }
    exit
}
