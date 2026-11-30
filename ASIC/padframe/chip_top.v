//=============================================================================
// chip_top.v -- pad ring around soc_synth_top (QFP-32 package)
//
// Hand-written STRUCTURAL netlist (no behavioral code). Innovus reads it
// together with the Genus core netlist:
//     ASIC/genus/out/soc/soc_netlist.v   (defines soc_synth_top)
//     ASIC/padframe/chip_top.v           (this file)
//
// Only SIGNAL pads are in this netlist. Power pads, corners and the pad-ring
// filler/connect slices are physical-only and are created by chip.io. Their
// supply pins (and the supply pins of these pads) are hooked up by
// globalNetConnect in run_innovus.tcl.
//
// Package pin -> pad -> core mapping (see the QFP-32 drawing):
//
//   pin  name     pad instance       type      core signal
//   ---  -------  -----------------  --------  ----------------------------
//    1   TCK      p01_tck            off       (reserved: no JTAG in the RTL)
//    2   TMS      p02_tms            off       (reserved: no JTAG in the RTL)
//    3   TDI      p03_tdi            in        rx      (UART debug RX)
//    4   TDO      p04_tdo            out       tx      (UART debug TX)
//    5   CLK      p05_clk            in        clk
//    6   RST      p06_rst            in        rst_n   (ACTIVE LOW)
//    7   VDD      pwr_vccd_l         power     1.8 V core   (chip.io)
//    8   GND      pwr_vssd_l         power     core ground  (chip.io)
//   9-16 GPIO0-7  p09_gpio0..p16_gpio7  bidir  gpio_in/out/oe[0..7]
//   17   GND      pwr_vssd_r         power     core ground  (chip.io)
//   18   VDD      pwr_vccd_r         power     1.8 V core   (chip.io)
//   19   IO3      p19_qspi_io3       out-hi    1 (flash HOLD# deasserted)
//   20   IO2      p20_qspi_io2       out-hi    1 (flash WP#  deasserted)
//   21   IO1      p21_qspi_io1       in        miso    (flash DO)
//   22   IO0      p22_qspi_io0       out       mosi    (flash DI)
//   23   CS#      p23_qspi_cs_n      out       cs_n
//   24   SCLK     p24_qspi_sclk      out       sclk
//  25-26 --       (no pad)
//   27   GND      pwr_vssa           power     analog/ESD ground (chip.io)
//   28   VDD      pwr_vdda           power     3.3 V analog/ESD  (chip.io)
//   29   GPIO9    p29_gpio9          bidir     gpio[9]
//   30   GPIO8    p30_gpio8          bidir     gpio[8]
//   31   GND      pwr_vssio          power     I/O ground        (chip.io)
//   32   VDD      pwr_vddio          power     3.3 V I/O supply  (chip.io)
//
// Pad cell: sky130_ef_io__gpiov2_pad_wrapped (Efabless wrapper of
// sky130_fd_io__top_gpiov2). Tie-offs follow Caravel's chip_io.v:
//   * 1.8 V-domain controls (OUT, OE_N, DM, INP_DIS, ...) come from a
//     sky130_fd_sc_hd__conb_1 tie cell inside each pad wrapper.
//   * 3.3 V-domain controls (ENABLE_H, HLD_H_N, ENABLE_VDDA_H, ENABLE_INP_H,
//     ENABLE_VSWITCH_H) come from the pad's own TIE_HI_ESD / TIE_LO_ESD.
//     A 1.8 V tie cell must NOT drive these.
//   * There is no power-on-reset, so ENABLE_H is tied high: the pads are
//     enabled as soon as VDDIO comes up.
//
// DM[2:0] drive modes used:
//   3'b000  disabled (no input, no output)       -> "off" pads
//   3'b001  input only                           -> "in" pads
//   3'b110  strong push-pull, input still active -> "out"/"bidir" pads
//
// Hierarchy: each package pin is one small wrapper module (pad cell "io" +
// tie cell "tie"). chip.io places the leaf pad cells, e.g. "p05_clk/io".
//=============================================================================

//-----------------------------------------------------------------------------
// Input-only pad: PAD -> to_core
//-----------------------------------------------------------------------------
module chip_pad_in (pad, to_core, amux_a, amux_b);
    inout  pad;
    output to_core;
    inout  amux_a, amux_b;

    wire hi, lo, hi_h, lo_h;

    sky130_fd_sc_hd__conb_1 tie (.HI(hi), .LO(lo));

    sky130_ef_io__gpiov2_pad_wrapped io (
        .AMUXBUS_A(amux_a), .AMUXBUS_B(amux_b),
        .PAD(pad),
        .IN(to_core), .IN_H(),
        .OUT(lo), .OE_N(hi),
        .DM({lo, lo, hi}),                       // 001: input only
        .INP_DIS(lo), .IB_MODE_SEL(lo), .VTRIP_SEL(lo),
        .SLOW(lo), .HLD_OVR(lo),
        .ANALOG_EN(lo), .ANALOG_SEL(lo), .ANALOG_POL(lo),
        .ENABLE_VDDIO(hi),
        .ENABLE_H(hi_h), .HLD_H_N(hi_h), .ENABLE_VDDA_H(hi_h),
        .ENABLE_INP_H(lo_h), .ENABLE_VSWITCH_H(lo_h),
        .TIE_HI_ESD(hi_h), .TIE_LO_ESD(lo_h),
        .PAD_A_NOESD_H(), .PAD_A_ESD_0_H(), .PAD_A_ESD_1_H()
    );
endmodule

//-----------------------------------------------------------------------------
// Output-only pad: from_core -> PAD (input buffer disabled)
//-----------------------------------------------------------------------------
module chip_pad_out (pad, from_core, amux_a, amux_b);
    inout  pad;
    input  from_core;
    inout  amux_a, amux_b;

    wire hi, lo, hi_h, lo_h;

    sky130_fd_sc_hd__conb_1 tie (.HI(hi), .LO(lo));

    sky130_ef_io__gpiov2_pad_wrapped io (
        .AMUXBUS_A(amux_a), .AMUXBUS_B(amux_b),
        .PAD(pad),
        .IN(), .IN_H(),
        .OUT(from_core), .OE_N(lo),
        .DM({hi, hi, lo}),                       // 110: strong push-pull
        .INP_DIS(hi), .IB_MODE_SEL(lo), .VTRIP_SEL(lo),
        .SLOW(lo), .HLD_OVR(lo),
        .ANALOG_EN(lo), .ANALOG_SEL(lo), .ANALOG_POL(lo),
        .ENABLE_VDDIO(hi),
        .ENABLE_H(hi_h), .HLD_H_N(hi_h), .ENABLE_VDDA_H(hi_h),
        .ENABLE_INP_H(lo_h), .ENABLE_VSWITCH_H(lo_h),
        .TIE_HI_ESD(hi_h), .TIE_LO_ESD(lo_h),
        .PAD_A_NOESD_H(), .PAD_A_ESD_0_H(), .PAD_A_ESD_1_H()
    );
endmodule

//-----------------------------------------------------------------------------
// Output pad that always drives 1 (flash WP# / HOLD# held inactive)
//-----------------------------------------------------------------------------
module chip_pad_out_hi (pad, amux_a, amux_b);
    inout  pad;
    inout  amux_a, amux_b;

    wire hi, lo, hi_h, lo_h;

    sky130_fd_sc_hd__conb_1 tie (.HI(hi), .LO(lo));

    sky130_ef_io__gpiov2_pad_wrapped io (
        .AMUXBUS_A(amux_a), .AMUXBUS_B(amux_b),
        .PAD(pad),
        .IN(), .IN_H(),
        .OUT(hi), .OE_N(lo),
        .DM({hi, hi, lo}),                       // 110: strong push-pull
        .INP_DIS(hi), .IB_MODE_SEL(lo), .VTRIP_SEL(lo),
        .SLOW(lo), .HLD_OVR(lo),
        .ANALOG_EN(lo), .ANALOG_SEL(lo), .ANALOG_POL(lo),
        .ENABLE_VDDIO(hi),
        .ENABLE_H(hi_h), .HLD_H_N(hi_h), .ENABLE_VDDA_H(hi_h),
        .ENABLE_INP_H(lo_h), .ENABLE_VSWITCH_H(lo_h),
        .TIE_HI_ESD(hi_h), .TIE_LO_ESD(lo_h),
        .PAD_A_NOESD_H(), .PAD_A_ESD_0_H(), .PAD_A_ESD_1_H()
    );
endmodule

//-----------------------------------------------------------------------------
// Bidirectional pad: from_core/oe -> PAD, PAD -> to_core (input always on)
//   oe is active HIGH from the core; the pad wants OE_N, so invert it here.
//-----------------------------------------------------------------------------
module chip_pad_bidir (pad, from_core, oe, to_core, amux_a, amux_b);
    inout  pad;
    input  from_core;
    input  oe;
    output to_core;
    inout  amux_a, amux_b;

    wire hi, lo, hi_h, lo_h, oe_n;

    sky130_fd_sc_hd__conb_1 tie (.HI(hi), .LO(lo));
    sky130_fd_sc_hd__inv_2  oe_inv (.A(oe), .Y(oe_n));

    sky130_ef_io__gpiov2_pad_wrapped io (
        .AMUXBUS_A(amux_a), .AMUXBUS_B(amux_b),
        .PAD(pad),
        .IN(to_core), .IN_H(),
        .OUT(from_core), .OE_N(oe_n),
        .DM({hi, hi, lo}),                       // 110: strong push-pull
        .INP_DIS(lo), .IB_MODE_SEL(lo), .VTRIP_SEL(lo),
        .SLOW(lo), .HLD_OVR(lo),
        .ANALOG_EN(lo), .ANALOG_SEL(lo), .ANALOG_POL(lo),
        .ENABLE_VDDIO(hi),
        .ENABLE_H(hi_h), .HLD_H_N(hi_h), .ENABLE_VDDA_H(hi_h),
        .ENABLE_INP_H(lo_h), .ENABLE_VSWITCH_H(lo_h),
        .TIE_HI_ESD(hi_h), .TIE_LO_ESD(lo_h),
        .PAD_A_NOESD_H(), .PAD_A_ESD_0_H(), .PAD_A_ESD_1_H()
    );
endmodule

//-----------------------------------------------------------------------------
// Reserved pad: fully disabled (high-Z, input buffer off, so a floating
// package pin can't cause crowbar current). Used for TCK/TMS until JTAG exists.
//-----------------------------------------------------------------------------
module chip_pad_off (pad, amux_a, amux_b);
    inout  pad;
    inout  amux_a, amux_b;

    wire hi, lo, hi_h, lo_h;

    sky130_fd_sc_hd__conb_1 tie (.HI(hi), .LO(lo));

    sky130_ef_io__gpiov2_pad_wrapped io (
        .AMUXBUS_A(amux_a), .AMUXBUS_B(amux_b),
        .PAD(pad),
        .IN(), .IN_H(),
        .OUT(lo), .OE_N(hi),
        .DM({lo, lo, lo}),                       // 000: disabled
        .INP_DIS(hi), .IB_MODE_SEL(lo), .VTRIP_SEL(lo),
        .SLOW(lo), .HLD_OVR(lo),
        .ANALOG_EN(lo), .ANALOG_SEL(lo), .ANALOG_POL(lo),
        .ENABLE_VDDIO(hi),
        .ENABLE_H(hi_h), .HLD_H_N(hi_h), .ENABLE_VDDA_H(hi_h),
        .ENABLE_INP_H(lo_h), .ENABLE_VSWITCH_H(lo_h),
        .TIE_HI_ESD(hi_h), .TIE_LO_ESD(lo_h),
        .PAD_A_NOESD_H(), .PAD_A_ESD_0_H(), .PAD_A_ESD_1_H()
    );
endmodule

//=============================================================================
// Top level
//=============================================================================
module chip_top (
    tck, tms, tdi, tdo, clk, rst_n,
    gpio,
    qspi_io, qspi_cs_n, qspi_sclk
);
    input        tck;        // pin 1  (reserved)
    input        tms;        // pin 2  (reserved)
    input        tdi;        // pin 3  UART RX
    output       tdo;        // pin 4  UART TX
    input        clk;        // pin 5
    input        rst_n;      // pin 6  "RST" on the package, active low
    inout  [9:0] gpio;       // pins 9-16 (GPIO0-7), 30 (GPIO8), 29 (GPIO9)
    inout  [3:0] qspi_io;    // pins 22 (IO0) .. 19 (IO3)
    output       qspi_cs_n;  // pin 23
    output       qspi_sclk;  // pin 24

    // Analog mux buses run around the whole ring by abutment. Unused here;
    // tie every pad's AMUXBUS pins to one net each so they're consistent.
    wire amuxbus_a, amuxbus_b;

    // Core-side nets
    wire       clk_core, rst_n_core, rx_core, tx_core;
    wire       sclk_core, mosi_core, miso_core, cs_n_core;
    wire [9:0] gpio_in_core, gpio_out_core, gpio_oe_core;

    soc_synth_top u_soc (
        .clk      (clk_core),
        .rst_n    (rst_n_core),
        .rx       (rx_core),
        .tx       (tx_core),
        .sclk     (sclk_core),
        .mosi     (mosi_core),
        .miso     (miso_core),
        .cs_n     (cs_n_core),
        .gpio_in  (gpio_in_core),
        .gpio_out (gpio_out_core),
        .gpio_oe  (gpio_oe_core)
    );

    // ---- Left side: pins 1-8 (7/8 are power, in chip.io) -------------------
    chip_pad_off  p01_tck   (.pad(tck),   .amux_a(amuxbus_a), .amux_b(amuxbus_b));
    chip_pad_off  p02_tms   (.pad(tms),   .amux_a(amuxbus_a), .amux_b(amuxbus_b));
    chip_pad_in   p03_tdi   (.pad(tdi),   .to_core(rx_core),    .amux_a(amuxbus_a), .amux_b(amuxbus_b));
    chip_pad_out  p04_tdo   (.pad(tdo),   .from_core(tx_core),  .amux_a(amuxbus_a), .amux_b(amuxbus_b));
    chip_pad_in   p05_clk   (.pad(clk),   .to_core(clk_core),   .amux_a(amuxbus_a), .amux_b(amuxbus_b));
    chip_pad_in   p06_rst   (.pad(rst_n), .to_core(rst_n_core), .amux_a(amuxbus_a), .amux_b(amuxbus_b));

    // ---- Bottom side: pins 9-16 = GPIO0-7 ----------------------------------
    chip_pad_bidir p09_gpio0 (.pad(gpio[0]), .from_core(gpio_out_core[0]), .oe(gpio_oe_core[0]), .to_core(gpio_in_core[0]), .amux_a(amuxbus_a), .amux_b(amuxbus_b));
    chip_pad_bidir p10_gpio1 (.pad(gpio[1]), .from_core(gpio_out_core[1]), .oe(gpio_oe_core[1]), .to_core(gpio_in_core[1]), .amux_a(amuxbus_a), .amux_b(amuxbus_b));
    chip_pad_bidir p11_gpio2 (.pad(gpio[2]), .from_core(gpio_out_core[2]), .oe(gpio_oe_core[2]), .to_core(gpio_in_core[2]), .amux_a(amuxbus_a), .amux_b(amuxbus_b));
    chip_pad_bidir p12_gpio3 (.pad(gpio[3]), .from_core(gpio_out_core[3]), .oe(gpio_oe_core[3]), .to_core(gpio_in_core[3]), .amux_a(amuxbus_a), .amux_b(amuxbus_b));
    chip_pad_bidir p13_gpio4 (.pad(gpio[4]), .from_core(gpio_out_core[4]), .oe(gpio_oe_core[4]), .to_core(gpio_in_core[4]), .amux_a(amuxbus_a), .amux_b(amuxbus_b));
    chip_pad_bidir p14_gpio5 (.pad(gpio[5]), .from_core(gpio_out_core[5]), .oe(gpio_oe_core[5]), .to_core(gpio_in_core[5]), .amux_a(amuxbus_a), .amux_b(amuxbus_b));
    chip_pad_bidir p15_gpio6 (.pad(gpio[6]), .from_core(gpio_out_core[6]), .oe(gpio_oe_core[6]), .to_core(gpio_in_core[6]), .amux_a(amuxbus_a), .amux_b(amuxbus_b));
    chip_pad_bidir p16_gpio7 (.pad(gpio[7]), .from_core(gpio_out_core[7]), .oe(gpio_oe_core[7]), .to_core(gpio_in_core[7]), .amux_a(amuxbus_a), .amux_b(amuxbus_b));

    // ---- Right side: pins 17-24 (17/18 are power) = QSPI flash -------------
    // The SPI master is single-bit: IO0 = MOSI (flash DI), IO1 = MISO (flash
    // DO). IO2/IO3 are the flash WP#/HOLD# pins in single-SPI mode and must
    // stay high, so those pads just drive 1.
    chip_pad_out_hi p19_qspi_io3  (.pad(qspi_io[3]), .amux_a(amuxbus_a), .amux_b(amuxbus_b));
    chip_pad_out_hi p20_qspi_io2  (.pad(qspi_io[2]), .amux_a(amuxbus_a), .amux_b(amuxbus_b));
    chip_pad_in     p21_qspi_io1  (.pad(qspi_io[1]), .to_core(miso_core),   .amux_a(amuxbus_a), .amux_b(amuxbus_b));
    chip_pad_out    p22_qspi_io0  (.pad(qspi_io[0]), .from_core(mosi_core), .amux_a(amuxbus_a), .amux_b(amuxbus_b));
    chip_pad_out    p23_qspi_cs_n (.pad(qspi_cs_n),  .from_core(cs_n_core), .amux_a(amuxbus_a), .amux_b(amuxbus_b));
    chip_pad_out    p24_qspi_sclk (.pad(qspi_sclk),  .from_core(sclk_core), .amux_a(amuxbus_a), .amux_b(amuxbus_b));

    // ---- Top side: pins 25-32 (25/26 no pad; 27/28/31/32 are power) --------
    chip_pad_bidir p29_gpio9 (.pad(gpio[9]), .from_core(gpio_out_core[9]), .oe(gpio_oe_core[9]), .to_core(gpio_in_core[9]), .amux_a(amuxbus_a), .amux_b(amuxbus_b));
    chip_pad_bidir p30_gpio8 (.pad(gpio[8]), .from_core(gpio_out_core[8]), .oe(gpio_oe_core[8]), .to_core(gpio_in_core[8]), .amux_a(amuxbus_a), .amux_b(amuxbus_b));

endmodule
