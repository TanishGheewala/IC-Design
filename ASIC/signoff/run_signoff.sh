#!/usr/bin/env bash
###############################################################################
# run_signoff.sh -- sign-off checks on a finished P&R run
#
# Usage:  ./run_signoff.sh [design] [step ...]
#   design   alu | core | soc ... (default soc)
#   steps    any of the following (default: all)
#     innovus    QRC extraction + STA, post-route power (vectorless + GLS VCD),
#                and ERC checks -- runs ASIC/innovus/signoff.tcl on the saved DB
#     drc        KLayout DRC with the sky130 open_pdks rule deck (full GDS)
#     drc_magic  Magic DRC, the reference sky130 sign-off DRC (SRAM as abstract)
#     lvs        Magic extraction + Netgen LVS against soc_pnr_lvs.v
#     all        every step above
#
# Examples:
#   ./run_signoff.sh                   # everything for soc
#   ./run_signoff.sh soc lvs           # just LVS
#   ./run_signoff.sh soc innovus drc   # Innovus reports + KLayout DRC
#
# Everything here only READS the P&R outputs (innovus/out/<design>/ and the
# saved database); nothing in the P&R run is changed.
#
# Environment overrides:
#   PDK_ROOT          sky130A install   (default /opt/open_pdks/sky130/sky130A)
#   SRAM_DIR          SRAM LEF/LIB/GDS  (default ASIC/macros)
#   KLAYOUT_DRC_DECK  KLayout deck      (default: found under $PDK_ROOT/libs.tech/klayout)
#   DRC_THREADS       KLayout threads   (default 4)
#   QRC_TECH, POWER_VCD, VCD_SCOPE, VCD_START, VCD_END  -> see ASIC/innovus/signoff.tcl
#
# Output: ASIC/signoff/runs/<design>/  (DRC/LVS)  and
#         ASIC/innovus/reports/<design>/signoff/  (timing, power, ERC)
###############################################################################
set -uo pipefail

SIGNOFF_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
REPO_ROOT=$(cd "$SIGNOFF_DIR/../.." && pwd)
ASIC_DIR="$REPO_ROOT/ASIC"
INNOVUS_DIR="$ASIC_DIR/innovus"

DESIGN=${1:-soc}; [[ $# -gt 0 ]] && shift
STEPS=("$@"); [[ ${#STEPS[@]} -eq 0 ]] && STEPS=(all)
[[ " ${STEPS[*]} " == *" all "* ]] && STEPS=(innovus drc drc_magic lvs)

PDK_ROOT=${PDK_ROOT:-/opt/open_pdks/sky130/sky130A}
SRAM_DIR=${SRAM_DIR:-$ASIC_DIR/macros}
SRAM_LEF="$SRAM_DIR/sky130_sram_2kbyte_1rw1r_32x512_8.lef"
DRC_THREADS=${DRC_THREADS:-4}

# Top cell name: same table as innovus/config.tcl (TOP_OF array, *_top names)
TOP=$(awk -v d="$DESIGN" '$1==d && $2 ~ /_top$/ {print $2; exit}' "$INNOVUS_DIR/config.tcl")
[[ -n $TOP ]] || { echo "ERROR: unknown design '$DESIGN' (not in innovus/config.tcl TOP_OF)"; exit 1; }

GDS="$INNOVUS_DIR/out/$DESIGN/$DESIGN.gds"
LVS_V="$INNOVUS_DIR/out/$DESIGN/${DESIGN}_pnr_lvs.v"
RUN_DIR="$SIGNOFF_DIR/runs/$DESIGN"
mkdir -p "$RUN_DIR"

declare -A RESULT
need() {  # need <step> <file|cmd> ... : mark step SKIPPED if anything is missing
    local step=$1; shift
    for x in "$@"; do
        if [[ $x == /* ]]; then
            [[ -e $x ]] || { echo "[$step] missing file: $x"; RESULT[$step]="SKIPPED (missing $x)"; return 1; }
        else
            command -v "$x" >/dev/null 2>&1 || { echo "[$step] '$x' not in PATH"; RESULT[$step]="SKIPPED ($x not in PATH)"; return 1; }
        fi
    done
}

# ---------------------------------------------------------------------------
# innovus: QRC STA + post-route power + ERC (ASIC/innovus/signoff.tcl)
# ---------------------------------------------------------------------------
step_innovus() {
    need innovus innovus "$INNOVUS_DIR/dbs/$DESIGN/${DESIGN}_final.enc.dat" || return
    echo "=== [innovus] QRC STA + power + ERC on the saved $DESIGN database ==="
    mkdir -p "$INNOVUS_DIR/logs"
    local log="$INNOVUS_DIR/logs/signoff_${DESIGN}.log"
    ( cd "$INNOVUS_DIR" && DESIGN=$DESIGN INNOVUS_DIR=$INNOVUS_DIR REPO_ROOT=$REPO_ROOT \
        innovus -nowin -files signoff.tcl -log "$log" -overwrite ) > "$RUN_DIR/innovus_signoff.out" 2>&1
    local rc=$?
    if [[ $rc -ne 0 ]]; then
        RESULT[innovus]="FAIL (innovus exit $rc, see $log)"
    elif grep -q "steps that FAILED" "$log"; then
        RESULT[innovus]="PARTIAL: $(grep 'steps that FAILED' "$log" | tail -1 | sed 's/=//g')"
    else
        RESULT[innovus]="DONE -> $INNOVUS_DIR/reports/$DESIGN/signoff/"
    fi
}

# ---------------------------------------------------------------------------
# drc: KLayout with the open_pdks sky130 deck
# ---------------------------------------------------------------------------
step_drc() {
    local deck=${KLAYOUT_DRC_DECK:-}
    if [[ -z $deck ]]; then
        for d in "$PDK_ROOT/libs.tech/klayout/drc/sky130A_mr.drc" \
                 "$PDK_ROOT/libs.tech/klayout/sky130A_mr.drc"; do
            [[ -f $d ]] && { deck=$d; break; }
        done
    fi
    [[ -n $deck ]] || { RESULT[drc]="SKIPPED (no sky130A_mr.drc deck; set KLAYOUT_DRC_DECK)"; return; }
    need drc klayout "$GDS" "$deck" || return
    echo "=== [drc] KLayout DRC: $deck ==="
    local rpt="$RUN_DIR/klayout_drc.lyrdb"
    rm -f "$rpt"
    # feol/beol: front-end (devices) + back-end (metal) rules; offgrid: 5 nm grid check
    klayout -b -r "$deck" \
        -rd input="$GDS" -rd topcell="$TOP" -rd report="$rpt" \
        -rd feol=true -rd beol=true -rd offgrid=true -rd thr="$DRC_THREADS" \
        > "$RUN_DIR/klayout_drc.log" 2>&1
    if [[ ! -f $rpt ]]; then
        RESULT[drc]="FAIL (no report written, see $RUN_DIR/klayout_drc.log)"; return
    fi
    local n; n=$(grep -c '<item>' "$rpt" || true)
    if [[ $n -eq 0 ]]; then RESULT[drc]="PASS (0 violations)"
    else RESULT[drc]="FAIL ($n violations, open $rpt in KLayout's Marker Browser)"; fi
}

# ---------------------------------------------------------------------------
# drc_magic: Magic full DRC
# ---------------------------------------------------------------------------
step_drc_magic() {
    local rc_file="$PDK_ROOT/libs.tech/magic/sky130A.magicrc"
    need drc_magic magic "$GDS" "$rc_file" || return
    echo "=== [drc_magic] Magic DRC (can take a long time on the full chip) ==="
    rm -f "$RUN_DIR/magic_drc.rpt"
    ( cd "$RUN_DIR" && GDS=$GDS TOP=$TOP SRAM_LEF=$SRAM_LEF RUN_DIR=$RUN_DIR MAGIC_MODE=drc \
        magic -dnull -noconsole -rcfile "$rc_file" "$SIGNOFF_DIR/magic_signoff.tcl" ) \
        > "$RUN_DIR/magic_drc.log" 2>&1
    local n; n=$(grep -oE 'MAGIC_DRC_COUNT [0-9]+' "$RUN_DIR/magic_drc.log" | awk '{print $2}' | tail -1)
    if [[ -z $n ]]; then RESULT[drc_magic]="FAIL (no result, see $RUN_DIR/magic_drc.log)"
    elif [[ $n -eq 0 ]]; then RESULT[drc_magic]="PASS (0 errors)"
    else RESULT[drc_magic]="FAIL ($n errors, see $RUN_DIR/magic_drc.rpt)"; fi
}

# ---------------------------------------------------------------------------
# lvs: Magic extraction -> Netgen compare
# ---------------------------------------------------------------------------
step_lvs() {
    local rc_file="$PDK_ROOT/libs.tech/magic/sky130A.magicrc"
    local setup="$PDK_ROOT/libs.tech/netgen/sky130A_setup.tcl"
    local std_spice="$PDK_ROOT/libs.ref/sky130_fd_sc_hd/spice/sky130_fd_sc_hd.spice"
    need lvs magic netgen "$GDS" "$LVS_V" "$rc_file" "$setup" "$std_spice" || return
    local ext="$RUN_DIR/${TOP}_extracted.spice"
    local rpt="$RUN_DIR/netgen_lvs.rpt"
    rm -f "$ext" "$rpt" "${rpt%.rpt}.json"

    echo "=== [lvs] 1/2 Magic extraction ==="
    ( cd "$RUN_DIR" && GDS=$GDS TOP=$TOP SRAM_LEF=$SRAM_LEF RUN_DIR=$RUN_DIR MAGIC_MODE=extract \
        magic -dnull -noconsole -rcfile "$rc_file" "$SIGNOFF_DIR/magic_signoff.tcl" ) \
        > "$RUN_DIR/magic_extract.log" 2>&1
    [[ -s $ext ]] || { RESULT[lvs]="FAIL (extraction failed, see $RUN_DIR/magic_extract.log)"; return; }

    echo "=== [lvs] 2/2 Netgen compare ==="
    ( cd "$RUN_DIR" && EXT_SPICE=$ext LVS_V=$LVS_V STD_SPICE=$std_spice SETUP=$setup \
        TOP=$TOP REPORT=$rpt netgen -batch source "$SIGNOFF_DIR/netgen_lvs.tcl" ) \
        > "$RUN_DIR/netgen_lvs.log" 2>&1
    # Netgen ends the report with one "Final result:" line for the top cell.
    local final; final=$(grep -i "Final result" "$rpt" 2>/dev/null | tail -1)
    if [[ ! -f $rpt ]]; then
        RESULT[lvs]="FAIL (no report, see $RUN_DIR/netgen_lvs.log)"
    elif [[ $final == *"match uniquely"* ]] && ! grep -qi "property errors\|pin.*mismatch" "$rpt"; then
        RESULT[lvs]="PASS (circuits match uniquely)"
    elif [[ $final == *"match uniquely"* ]]; then
        RESULT[lvs]="MATCH WITH WARNINGS (pin or property differences, see $rpt)"
    else
        RESULT[lvs]="FAIL (${final:-no final result}, see $rpt)"
    fi
}

# ---------------------------------------------------------------------------
echo "=== sign-off for $DESIGN (top $TOP), steps: ${STEPS[*]} ==="
for s in "${STEPS[@]}"; do
    case $s in
        innovus|drc|drc_magic|lvs) "step_$s" ;;
        *) echo "ERROR: unknown step '$s' (innovus drc drc_magic lvs all)"; exit 1 ;;
    esac
done

echo
echo "============================== SIGN-OFF SUMMARY =============================="
fail=0
for s in "${STEPS[@]}"; do
    printf '  %-10s %s\n' "$s" "${RESULT[$s]:-not run}"
    [[ ${RESULT[$s]:-} == FAIL* || ${RESULT[$s]:-} == SKIPPED* ]] && fail=1
done
echo "  logs/reports: $RUN_DIR"
echo "=============================================================================="
exit $fail
