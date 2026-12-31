# AD9361 in CMOS mode on a board routed for LVDS (see ad9361_cmos_pins.v).
# Read after the board system_constr.xdc: keeps its pin locations, overrides the
# I/O standard and the rx_clk period (CMOS DATA_CLK is 125 MHz at most).
set ad9361_rx_pins [get_ports {rx_clk_in_* rx_frame_in_* rx_data_in_*}]
set ad9361_tx_pins [get_ports {tx_clk_out_* tx_frame_out_* tx_data_out_*}]
set_property DIFF_TERM FALSE $ad9361_rx_pins
set_property IOSTANDARD LVCMOS25 $ad9361_rx_pins
set_property IOSTANDARD LVCMOS25 $ad9361_tx_pins

create_clock -name rx_clk -period 8 [get_ports rx_clk_in_p]
