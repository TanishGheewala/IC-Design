# Sign-off checks

Run after `ASIC/innovus/run_innovus.sh soc` has finished. Nothing here changes the
P&R database, netlists, GDS or the P&R reports; every check only reads them.

```bash
cd ASIC/signoff
./run_signoff.sh                  # all checks for soc
./run_signoff.sh soc lvs          # one check
./run_signoff.sh soc innovus drc  # several
```

| Step | Tool | What it checks | Report |
|---|---|---|---|
| `innovus` | Innovus ([../innovus/signoff.tcl](../innovus/signoff.tcl)) | QRC extraction + setup/hold STA, post-route power (vectorless + GLS VCD), ERC | `innovus/reports/soc/signoff/` |
| `drc` | KLayout, open_pdks `sky130A_mr.drc` | Full-chip layout rules, including the SRAM GDS | `runs/soc/klayout_drc.lyrdb` |
| `drc_magic` | Magic, `drc(full)` style | Reference sky130 sign-off DRC (SRAM as an abstract) | `runs/soc/magic_drc.rpt` |
| `lvs` | Magic extract + Netgen | Layout netlist vs `soc_pnr_lvs.v`: devices, nets, power connections | `runs/soc/netgen_lvs.rpt` |

## Power with real activity

```bash
cd ASIC/gls
./run_gls.sh -m sdf -v                                    # whole run -> sim/sdfmax_pnr/activity.vcd
VCD_START=2000000 VCD_STOP=3000000 ./run_gls.sh -m sdf -v # only 2 ms..3 ms of sim time (smaller file)
cd ../signoff && ./run_signoff.sh soc innovus             # picks the VCD up automatically
```

Pick a window where the CPU is running the program, not the UART/flash boot, or the
power number will mostly describe the bootloader.

## Things to know

- **QRC:** open_pdks doesn't include a Cadence QRC techfile for sky130. Set `QRC_TECH=/path/to/qrcTechFile`
  if the lab has one. Without it, the `innovus` step still runs and
  `signoff/timing_qrc/extraction_mode.txt` says the RC is estimated.
- **SRAM:** Magic DRC and LVS treat the OpenRAM macro as a black box (pins only). Its
  internals are the macro vendor's responsibility. KLayout DRC reads the full SRAM GDS, so
  errors that fall inside an SRAM's outline are usually the macro's own waived bitcell rules.
- **ERC:** sky130 open_pdks has no separate ERC rule deck. ERC is covered by the Innovus checks
  (PG connectivity, power vias, well taps, floating/multi-driven nets, max tran/cap/fanout) plus
  LVS, which catches shorts and opens in the real layout, including VDD/VSS.
- Tools needed on the lab machine: `innovus`, `klayout`, `magic`, `netgen`. A missing tool marks that
  step SKIPPED in the summary instead of stopping the others.
