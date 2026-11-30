###############################################################################
# chip.io -- Innovus I/O placement file for chip_top (QFP-32)
#
# Loaded by step_floorplan in run_innovus.tcl (loadIoFile) after the die is
# sized. Pads are spread evenly along each side (no offsets given), so this
# file doesn't depend on the die size.
#
# io_order = counterclockwise lists each side in package-pin order, matching
# the QFP-32 drawing (pin 1 at the top of the left side):
#   left   : top -> bottom   (pins  1- 8)
#   bottom : left -> right   (pins  9-16)
#   right  : bottom -> top   (pins 17-24)
#   top    : right -> left   (pins 25-32)
#
# Two kinds of entries:
#   name="pNN_x/io"            signal pad from chip_top.v (no cell= needed)
#   name="..." cell="..."      physical-only cell, created here: corners, power
#                              pads, and the VCCHIB/VSWITCH connect slice.
#
# Power-pad mapping for the package VDD/GND pins:
#   pins  7/ 8 and 18/17 : vccd / vssd   1.8 V core   (feeds the VDD/VSS core ring)
#   pins 32/31           : vddio / vssio 3.3 V pad I/O supply
#   pins 28/27           : vdda / vssa   3.3 V pad ESD/analog supply
#
# Orientation is left to Innovus (default per side). step_floorplan checks each
# side afterwards, flips the pads if their core-side pins face outward, and
# prints what it did.
#
# Keep cell names in sync with IO_* in ASIC/innovus/config.tcl.
###############################################################################
(globals
    version = 3
    io_order = counterclockwise
)

(iopad
    (topleft
        (inst name="corner_tl" cell="sky130_ef_io__corner_pad")
    )
    (left
        # 1  TCK  (reserved)
        (inst name="p01_tck/io")
        # 2  TMS  (reserved)
        (inst name="p02_tms/io")
        # 3  TDI  = UART RX
        (inst name="p03_tdi/io")
        # 4  TDO  = UART TX
        (inst name="p04_tdo/io")
        # 5  CLK
        (inst name="p05_clk/io")
        # 6  RST  (rst_n)
        (inst name="p06_rst/io")
        # 7  VDD  1.8 V core
        (inst name="pwr_vccd_l" cell="sky130_ef_io__vccd_lvc_clamped_pad")
        # 8  GND  core
        (inst name="pwr_vssd_l" cell="sky130_ef_io__vssd_lvc_clamped_pad")
    )
    (bottomleft
        (inst name="corner_bl" cell="sky130_ef_io__corner_pad")
    )
    (bottom
        # 9  GPIO0
        (inst name="p09_gpio0/io")
        # 10 GPIO1
        (inst name="p10_gpio1/io")
        # 11 GPIO2
        (inst name="p11_gpio2/io")
        # 12 GPIO3
        (inst name="p12_gpio3/io")
        # 13 GPIO4
        (inst name="p13_gpio4/io")
        # 14 GPIO5
        (inst name="p14_gpio5/io")
        # 15 GPIO6
        (inst name="p15_gpio6/io")
        # 16 GPIO7
        (inst name="p16_gpio7/io")
    )
    (bottomright
        (inst name="corner_br" cell="sky130_ef_io__corner_pad")
    )
    (right
        # 17 GND  core
        (inst name="pwr_vssd_r" cell="sky130_ef_io__vssd_lvc_clamped_pad")
        # 18 VDD  1.8 V core
        (inst name="pwr_vccd_r" cell="sky130_ef_io__vccd_lvc_clamped_pad")
        # 19 IO3  (HOLD# = 1)
        (inst name="p19_qspi_io3/io")
        # 20 IO2  (WP#   = 1)
        (inst name="p20_qspi_io2/io")
        # 21 IO1  = MISO
        (inst name="p21_qspi_io1/io")
        # 22 IO0  = MOSI
        (inst name="p22_qspi_io0/io")
        # 23 CS#
        (inst name="p23_qspi_cs_n/io")
        # 24 SCLK
        (inst name="p24_qspi_sclk/io")
    )
    (topright
        (inst name="corner_tr" cell="sky130_ef_io__corner_pad")
    )
    (top
        # 25, 26: no pad. This slot holds the one slice that shorts the
        # VCCHIB bus to VCCD and VSWITCH to VDDIO. The ring is one unbroken
        # loop, so one slice covers the whole ring.
        (inst name="ring_connect" cell="sky130_ef_io__connect_vcchib_vccd_and_vswitch_vddio_slice_20um")
        # 27 GND  analog/ESD
        (inst name="pwr_vssa"   cell="sky130_ef_io__vssa_hvc_clamped_pad")
        # 28 VDD  3.3 V analog/ESD
        (inst name="pwr_vdda"   cell="sky130_ef_io__vdda_hvc_clamped_pad")
        # 29 GPIO9
        (inst name="p29_gpio9/io")
        # 30 GPIO8
        (inst name="p30_gpio8/io")
        # 31 GND  I/O
        (inst name="pwr_vssio"  cell="sky130_ef_io__vssio_hvc_clamped_pad")
        # 32 VDD  3.3 V I/O
        (inst name="pwr_vddio"  cell="sky130_ef_io__vddio_hvc_clamped_pad")
    )
)
