# ============================================================================
# Digilent Pmod VGA on AUP-ZU3 PmodA (J1) + PmodB (J2) - LVCMOS33
# ============================================================================

# Header J1 -> PmodA (Red[3:0] on top row, Blue[3:0] on bottom row)
set_property -dict { PACKAGE_PIN J12 IOSTANDARD LVCMOS33 } [get_ports { red_0[0]   }]; # JA Pin 1
set_property -dict { PACKAGE_PIN H12 IOSTANDARD LVCMOS33 } [get_ports { red_0[1]   }]; # JA Pin 2
set_property -dict { PACKAGE_PIN H11 IOSTANDARD LVCMOS33 } [get_ports { red_0[2]   }]; # JA Pin 3
set_property -dict { PACKAGE_PIN G10 IOSTANDARD LVCMOS33 } [get_ports { red_0[3]   }]; # JA Pin 4

set_property -dict { PACKAGE_PIN K13 IOSTANDARD LVCMOS33 } [get_ports { blue_0[0]  }]; # JA Pin 7
set_property -dict { PACKAGE_PIN K12 IOSTANDARD LVCMOS33 } [get_ports { blue_0[1]  }]; # JA Pin 8
set_property -dict { PACKAGE_PIN J11 IOSTANDARD LVCMOS33 } [get_ports { blue_0[2]  }]; # JA Pin 9
set_property -dict { PACKAGE_PIN J10 IOSTANDARD LVCMOS33 } [get_ports { blue_0[3]  }]; # JA Pin 10

# Header J2 -> PmodB (Green[3:0] on top row, HS/VS on bottom row)
set_property -dict { PACKAGE_PIN E12 IOSTANDARD LVCMOS33 } [get_ports { green_0[0] }]; # JB Pin 1
set_property -dict { PACKAGE_PIN D11 IOSTANDARD LVCMOS33 } [get_ports { green_0[1] }]; # JB Pin 2
set_property -dict { PACKAGE_PIN B11 IOSTANDARD LVCMOS33 } [get_ports { green_0[2] }]; # JB Pin 3
set_property -dict { PACKAGE_PIN A10 IOSTANDARD LVCMOS33 } [get_ports { green_0[3] }]; # JB Pin 4

set_property -dict { PACKAGE_PIN C11 IOSTANDARD LVCMOS33 } [get_ports { hs_0       }]; # JB Pin 7
set_property -dict { PACKAGE_PIN B10 IOSTANDARD LVCMOS33 } [get_ports { vs_0       }]; # JB Pin 8

# ============================================================================
# Onboard Pushbuttons -> GPIO[3:0] (LVCMOS12)
# ============================================================================
set_property -dict { PACKAGE_PIN AB6 IOSTANDARD LVCMOS12 DRIVE 4 SLEW SLOW } [get_ports { gpio_inout_0[0] }];
set_property -dict { PACKAGE_PIN AB7 IOSTANDARD LVCMOS12 DRIVE 4 SLEW SLOW } [get_ports { gpio_inout_0[1] }];
set_property -dict { PACKAGE_PIN AB2 IOSTANDARD LVCMOS12 DRIVE 4 SLEW SLOW } [get_ports { gpio_inout_0[2] }];
set_property -dict { PACKAGE_PIN AC6 IOSTANDARD LVCMOS12 DRIVE 4 SLEW SLOW } [get_ports { gpio_inout_0[3] }];

# ============================================================================
# Remaining Bidirectional GPIO[9:4] -> JAB (LVCMOS33)
# ============================================================================
set_property -dict { PACKAGE_PIN F12 IOSTANDARD LVCMOS33 } [get_ports { gpio_inout_0[4] }]; # JAB 0
set_property -dict { PACKAGE_PIN G11 IOSTANDARD LVCMOS33 } [get_ports { gpio_inout_0[5] }]; # JAB 1
set_property -dict { PACKAGE_PIN E10 IOSTANDARD LVCMOS33 } [get_ports { gpio_inout_0[6] }]; # JAB 2
set_property -dict { PACKAGE_PIN D10 IOSTANDARD LVCMOS33 } [get_ports { gpio_inout_0[7] }]; # JAB 3
set_property -dict { PACKAGE_PIN F10 IOSTANDARD LVCMOS33 } [get_ports { gpio_inout_0[8] }]; # JAB 4
set_property -dict { PACKAGE_PIN F11 IOSTANDARD LVCMOS33 } [get_ports { gpio_inout_0[9] }]; # JAB 5