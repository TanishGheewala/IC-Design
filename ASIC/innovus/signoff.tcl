###############################################################################
# signoff.tcl -- post-P&R reports on the SAVED final database:
#                QRC extraction + STA, post-route power, and ERC checks.
#
#   cd ASIC/innovus
#   DESIGN=soc INNOVUS_DIR=$PWD REPO_ROOT=$(cd ../.. && pwd) \
#       innovus -nowin -files signoff.tcl -log logs/signoff_soc.log
#   (or just:  ../signoff/run_signoff.sh soc innovus)
#
# READ-ONLY: restores dbs/<design>/<design>_final.enc.dat, runs reports, and
# exits WITHOUT saving. The P&R database, netlists, GDS and the reports from
# run_innovus.tcl are never modified, so this can't change your timing / DRC.
#
# Optional environment variables:
#   QRC_TECH    QRC techfile (qrcTechFile) or cap table for sky130. Without it
#               extraction falls back to Innovus' built-in LEF-based estimate
#               and the report says so. (open_pdks does NOT ship a QRC file;
#               get the lab's sky130 qrcTechFile if one exists.)
#   QRC_EFFORT  extraction effort with a QRC file: high (default, integrated
#               Quantus) or signoff (standalone Quantus, needs its license).
#   POWER_VCD   activity file from GLS (ASIC/gls/run_gls.sh -v). Default: the
#               newest of gls/sim/sdfmax_pnr/activity.vcd, gls/sim/func_pnr/activity.vcd
#   VCD_SCOPE   instance of soc_synth_top inside the VCD (default soc_netlist_tb/dut)
#   VCD_START / VCD_END   window inside the VCD to average over (e.g. 2ms / 3ms)
#
# Reports: reports/<design>/signoff/{timing_qrc, power, erc}/
###############################################################################
foreach {var dflt} [list INNOVUS_DIR [pwd] DESIGN soc] {
    if {![info exists ::env($var)]} { set ::env($var) $dflt }
}
if {![info exists ::env(REPO_ROOT)]} {
    set ::env(REPO_ROOT) [file normalize $::env(INNOVUS_DIR)/../..]
}

# Load config + procs only (INTERACTIVE stops run_innovus.tcl running the flow)
set ::INTERACTIVE 1
source $::env(INNOVUS_DIR)/run_innovus.tcl

set SO_DIR $RPT_DIR/signoff
file mkdir $SO_DIR/timing_qrc $SO_DIR/power $SO_DIR/erc

# Run one report command; a failure is logged and the script moves on, so one
# unsupported option doesn't throw away the rest of the sign-off reports.
set ::SO_FAILED {}
proc so_try {label script} {
    puts "--- signoff: $label"
    if {[catch {uplevel 1 $script} err]} {
        puts "WARNING: signoff step '$label' failed: $err"
        lappend ::SO_FAILED $label
    }
}

set db $DBS_DIR/${DESIGN}_final.enc.dat
if {![file exists $db]} {
    puts "ERROR: no saved database at $db -- run ./run_innovus.sh $DESIGN first"
    exit 1
}
restoreDesign $db $TOP_MODULE

###############################################################################
# 1. QRC extraction + STA
#    Re-extracts the routed wires with the QRC techfile (real sky130 layer
#    R/C) instead of the LEF estimate the P&R flow uses, then re-times setup
#    and hold. Same view/corner (view_tt) as P&R -- no extra corners.
###############################################################################
proc signoff_qrc_sta {} {
    global QRC_TECH SO_DIR DESIGN
    set out $SO_DIR/timing_qrc
    set fp [open $out/extraction_mode.txt w]

    if {$QRC_TECH ne ""} {
        # Point the existing rc corner at the techfile (the saved DB may have
        # been built without one).
        if {[string match -nocase "*captable*" $QRC_TECH] || [string match -nocase "*.capTbl" $QRC_TECH]} {
            update_rc_corner -name rc_typ -cap_table $QRC_TECH
            set effort medium   ;# cap tables are used by the medium engine
        } else {
            update_rc_corner -name rc_typ -qx_tech_file $QRC_TECH
            set effort [expr {[info exists ::env(QRC_EFFORT)] ? $::env(QRC_EFFORT) : "high"}]
        }
        puts $fp "RC source: $QRC_TECH (effort $effort)"
    } else {
        set effort low
        puts $fp "RC source: NONE -- QRC_TECH not set, using Innovus' LEF-based estimate."
        puts $fp "These numbers are NOT QRC sign-off quality."
        puts "WARNING: QRC_TECH not set -- timing below uses estimated RC, not QRC."
    }
    close $fp

    # postRoute engine: extract from the actual routed geometry.
    setExtractRCMode -engine postRoute -effortLevel $effort
    extractRC

    timeDesign -postRoute       -outDir $out/setup -prefix ${DESIGN}_qrc
    timeDesign -postRoute -hold -outDir $out/hold  -prefix ${DESIGN}_qrc
    report_timing -max_paths 10 > $out/${DESIGN}_qrc_timing.rpt
}

###############################################################################
# 2. Post-route power
#    Uses the real clock tree, routed wire caps and final cell sizes.
#    Run twice:
#      a) vectorless  -- default toggle rates (like the Genus report, but
#                        post-layout). Always produced.
#      b) VCD-based   -- toggle rates measured in the GLS run. Produced only
#                        when a VCD is found (run_gls.sh -v makes one).
###############################################################################
proc find_vcd {} {
    if {[info exists ::env(POWER_VCD)]} { return $::env(POWER_VCD) }
    set best ""; set best_t 0
    foreach run {sdfmax_pnr func_pnr} {
        set f $::env(REPO_ROOT)/ASIC/gls/sim/$run/activity.vcd
        if {[file exists $f] && [file mtime $f] > $best_t} {
            set best $f; set best_t [file mtime $f]
        }
    }
    return $best
}

proc power_setup {out} {
    set_power_analysis_mode -reset
    # static (average) power on the same view the timing uses
    set_power_analysis_mode -method static -analysis_view view_tt \
        -corner max -create_binary_db false -write_static_currents false \
        -honor_negative_energy true -ignore_control_signals true
    set_power_output_dir $out
}

proc signoff_power {} {
    global SO_DIR DESIGN
    set out $SO_DIR/power

    # Clock period from the SDC, so default activity is per-cycle correct.
    if {[catch {set period [get_property [get_clocks clk] period]}]} { set period 20.0 }

    # a) vectorless: primary inputs toggle 20% of cycles, propagated through
    #    the logic; registers/clock come from the clock definition.
    power_setup $out/vectorless
    set_default_switching_activity -reset
    set_default_switching_activity -input_activity 0.2 -period $period
    read_activity_file -reset
    propagate_activity
    report_power -outfile $out/vectorless/${DESIGN}_power.rpt -sort total
    so_try "power hierarchy (vectorless)" {
        report_power -hierarchy all -outfile $out/vectorless/${DESIGN}_power_hier.rpt
    }

    # b) VCD from gate-level simulation
    set vcd [find_vcd]
    if {$vcd eq "" || ![file exists $vcd]} {
        puts "NOTE: no GLS VCD found (run ASIC/gls/run_gls.sh -v), skipping VCD power."
        set fp [open $out/vcd_power_SKIPPED.txt w]
        puts $fp "No VCD found. Make one with: cd ASIC/gls && ./run_gls.sh -m sdf -v"
        close $fp
        return
    }
    set scope [expr {[info exists ::env(VCD_SCOPE)] ? $::env(VCD_SCOPE) : "soc_netlist_tb/dut"}]
    set win {}
    if {[info exists ::env(VCD_START)]} { lappend win -start $::env(VCD_START) }
    if {[info exists ::env(VCD_END)]}   { lappend win -end   $::env(VCD_END) }

    power_setup $out/vcd
    set_default_switching_activity -reset
    read_activity_file -reset
    puts "=== reading VCD $vcd (scope $scope) ==="
    read_activity_file -format VCD -scope $scope {*}$win $vcd
    report_power -outfile $out/vcd/${DESIGN}_power.rpt -sort total
    so_try "power hierarchy (vcd)" {
        report_power -hierarchy all -outfile $out/vcd/${DESIGN}_power_hier.rpt
    }
    set fp [open $out/vcd/vcd_source.txt w]
    puts $fp "VCD:   $vcd"
    puts $fp "scope: $scope"
    puts $fp "window: [expr {$win eq {} ? {whole file} : $win}]"
    close $fp
}

###############################################################################
# 3. ERC -- electrical rule checks on the finished layout
#    (sky130 open_pdks has no separate ERC deck; these cover the electrical
#     rules Innovus can check. Power shorts / floating nets in the real GDS
#     are also caught by the Netgen LVS in ASIC/signoff/run_signoff.sh.)
###############################################################################
proc signoff_erc {} {
    global SO_DIR DESIGN POWER_NET GROUND_NET TAP_CELL TAP_INTERVAL
    set out $SO_DIR/erc

    # Power/ground network: every VDD/VSS pin connected, no opens in the
    # rings/stripes/rails, no dangling special wires.
    so_try "PG connectivity" {
        verifyConnectivity -type special -nets [list $POWER_NET $GROUND_NET] \
            -report $out/${DESIGN}_pg_connectivity.rpt
    }
    # Missing vias where power stripes on different layers cross.
    so_try "power vias" {
        verifyPowerVia -report $out/${DESIGN}_power_via.rpt
    }
    # Latch-up: every std cell within reach of a well tap (n-well/p-sub tied).
    # TAP_INTERVAL is the tap spacing used in P&R; rule = max allowed distance.
    so_try "well taps" {
        verifyWellTap -cell $TAP_CELL -rule $TAP_INTERVAL \
            -report $out/${DESIGN}_welltap.rpt
    }
    # Netlist electrical issues: floating inputs, multiply-driven nets,
    # outputs driving nothing, unconnected P/G pins on instances.
    so_try "netlist / PG pin checks" {
        if {[catch {checkDesign -netlist -powerGround -noHtml \
                        -outfile $out/${DESIGN}_checkdesign.rpt}]} {
            checkDesign -netlist -powerGround -outdir $out/checkdesign
        }
    }
    # Electrical design rules from the libraries/SDC: max transition, max
    # capacitance, max fanout violators.
    so_try "max tran/cap/fanout" {
        report_constraint -all_violators > $out/${DESIGN}_electrical_drv.rpt
    }
}

###############################################################################
# Run
###############################################################################
so_try "QRC extraction + STA" { signoff_qrc_sta }
so_try "post-route power"     { signoff_power }
so_try "ERC"                  { signoff_erc }

puts "\n=== signoff reports in $SO_DIR ==="
if {[llength $::SO_FAILED]} {
    puts "=== steps that FAILED (see WARNING lines above): [join $::SO_FAILED {, }] ==="
}
# No saveDesign: exit leaves the P&R database exactly as it was.
exit
