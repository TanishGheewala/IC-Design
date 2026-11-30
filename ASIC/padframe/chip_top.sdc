###############################################################################
# chip_top.sdc -- timing constraints for the padded chip (Innovus, design=chip)
#
# Same intent as ASIC/genus/constraints/soc.sdc, rewritten for the chip_top
# ports. I/O delays are now at the package pins, so they include the pad
# buffer delays (several ns for sky130_fd_io).
###############################################################################

set_max_fanout 20 [current_design]
set_max_transition 0.50 [current_design]

# ---- 50 MHz clock ----------------------------------------------------------
# Defined on the clk pad's core-side output (IN), so the clock doesn't depend
# on the pad .lib having a PAD->IN arc. If the pad has no timing model at all,
# that pin isn't timed, so fall back to the core's clk pin.
set clk_src [get_pins -quiet p05_clk/io/IN]
if {[sizeof_collection $clk_src] == 0} {
    set clk_src [get_pins u_soc/clk]
}
create_clock -name clk -period 20.000 $clk_src
set_clock_uncertainty 0.3 [get_clocks clk]
set_clock_transition  0.1 [get_clocks clk]

# ---- Asynchronous inputs (synchronized inside the core) -------------------
#   tdi = UART RX, rst_n, GPIO inputs; tck/tms are disabled pads.
set_false_path -from [get_ports {tdi rst_n tck tms}]
set_false_path -from [get_ports {gpio[*]}]

# ---- SPI flash interface (synchronous to clk) ------------------------------
#   qspi_io[1] = MISO (input), qspi_io[0] = MOSI
set_input_delay  -clock clk -max 2.0 [get_ports {qspi_io[1]}]
set_input_delay  -clock clk -min 0.2 [get_ports {qspi_io[1]}]

set_output_delay -clock clk -max 2.0 [get_ports {qspi_sclk qspi_cs_n qspi_io[0]}]
set_output_delay -clock clk -min 0.2 [get_ports {qspi_sclk qspi_cs_n qspi_io[0]}]

# qspi_io[2]/[3] are tied high (WP#/HOLD#), so no timing.
set_false_path -to [get_ports {qspi_io[2] qspi_io[3]}]

# ---- UART TX and GPIO outputs ----------------------------------------------
set_output_delay -clock clk -max 2.0 [get_ports {tdo gpio[*]}]
set_output_delay -clock clk -min 0.2 [get_ports {tdo gpio[*]}]

# ---- Board environment -----------------------------------------------------
# External signals rise slower than on-chip ones. Load = pin + trace + one
# device input, ~5 pF (liberty cap unit for sky130 is pF).
set_input_transition 1.0 [all_inputs]
set_load 5.0 [all_outputs]
