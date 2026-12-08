# ============================================================================
# Digilent Pmod VGA on AUP-ZU3 PmodA (J1) + PmodB (J2) - LVCMOS33
# (Verify GND/3V3 alignment on the Pmod+ silkscreen before plugging in!)
# ============================================================================

# Header J1 -> PmodA (Red[3:0] on top row, Blue[3:0] on bottom row)
set_property -dict { PACKAGE_PIN J12 IOSTANDARD LVCMOS33 } [get_ports { red[0]   }]; # JA Pin 1
set_property -dict { PACKAGE_PIN H12 IOSTANDARD LVCMOS33 } [get_ports { red[1]   }]; # JA Pin 2
set_property -dict { PACKAGE_PIN H11 IOSTANDARD LVCMOS33 } [get_ports { red[2]   }]; # JA Pin 3
set_property -dict { PACKAGE_PIN G10 IOSTANDARD LVCMOS33 } [get_ports { red[3]   }]; # JA Pin 4

set_property -dict { PACKAGE_PIN K13 IOSTANDARD LVCMOS33 } [get_ports { blue[0]  }]; # JA Pin 7
set_property -dict { PACKAGE_PIN K12 IOSTANDARD LVCMOS33 } [get_ports { blue[1]  }]; # JA Pin 8
set_property -dict { PACKAGE_PIN J11 IOSTANDARD LVCMOS33 } [get_ports { blue[2]  }]; # JA Pin 9
set_property -dict { PACKAGE_PIN J10 IOSTANDARD LVCMOS33 } [get_ports { blue[3]  }]; # JA Pin 10

# Header J2 -> PmodB (Green[3:0] on top row, HS/VS on bottom row)
set_property -dict { PACKAGE_PIN E12 IOSTANDARD LVCMOS33 } [get_ports { green[0] }]; # JB Pin 1
set_property -dict { PACKAGE_PIN D11 IOSTANDARD LVCMOS33 } [get_ports { green[1] }]; # JB Pin 2
set_property -dict { PACKAGE_PIN B11 IOSTANDARD LVCMOS33 } [get_ports { green[2] }]; # JB Pin 3
set_property -dict { PACKAGE_PIN A10 IOSTANDARD LVCMOS33 } [get_ports { green[3] }]; # JB Pin 4

set_property -dict { PACKAGE_PIN C11 IOSTANDARD LVCMOS33 } [get_ports { hs       }]; # JB Pin 7
set_property -dict { PACKAGE_PIN B10 IOSTANDARD LVCMOS33 } [get_ports { vs       }]; # JB Pin 8
# (JB Pin 9 = A12, Pin 10 = A11 are NC on Digilent Pmod VGA)

# ============================================================================
# Bidirectional GPIO[9:0] - LVCMOS33
# ============================================================================

# GPIO[3:0] -> Servo Header (accessible even with Pmod VGA plugged in)
# (Remove PULLDOWN true if you want floating/external pull-ups instead)
set_property -dict { PACKAGE_PIN A15 IOSTANDARD LVCMOS33 PULLDOWN true } [get_ports { gpio_inout[0] }]; # Servo 0
set_property -dict { PACKAGE_PIN B15 IOSTANDARD LVCMOS33 PULLDOWN true } [get_ports { gpio_inout[1] }]; # Servo 1
set_property -dict { PACKAGE_PIN B14 IOSTANDARD LVCMOS33 PULLDOWN true } [get_ports { gpio_inout[2] }]; # Servo 2
set_property -dict { PACKAGE_PIN A14 IOSTANDARD LVCMOS33 PULLDOWN true } [get_ports { gpio_inout[3] }]; # Servo 3

# GPIO[9:4] -> JAB (middle 6 pins of Pmod+ header)
set_property -dict { PACKAGE_PIN F12 IOSTANDARD LVCMOS33 } [get_ports { gpio_inout[4] }]; # JAB 0
set_property -dict { PACKAGE_PIN G11 IOSTANDARD LVCMOS33 } [get_ports { gpio_inout[5] }]; # JAB 1
set_property -dict { PACKAGE_PIN E10 IOSTANDARD LVCMOS33 } [get_ports { gpio_inout[6] }]; # JAB 2
set_property -dict { PACKAGE_PIN D10 IOSTANDARD LVCMOS33 } [get_ports { gpio_inout[7] }]; # JAB 3
set_property -dict { PACKAGE_PIN F10 IOSTANDARD LVCMOS33 } [get_ports { gpio_inout[8] }]; # JAB 4
set_property -dict { PACKAGE_PIN F11 IOSTANDARD LVCMOS33 } [get_ports { gpio_inout[9] }]; # JAB 5