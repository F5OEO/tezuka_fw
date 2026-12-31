# Instantiates and connects dual-channel cs12_8mux blocks for 8-bit/12-bit packed streaming.
# Slices ADC GPIO bit 0 to synchronously drive zero_count and prevent cross-channel buffer drift.
#
# NO FIFO variant: pairs with xilinx_ad9361_nofifo.tcl, everything runs on
# axi_ad9361/l_clk. Source after maiafirtoiq_nofifo.tcl: channel 0 comes from
# mux_decim_i/q (raw ADC or Maia DDC), channel 1 straight from axi_ad9361.

# First delete existing connections

ad_disconnect mux_decim_i/data_out util_ad9361_adc_pack/fifo_wr_data_0
ad_disconnect mux_decim_q/data_out util_ad9361_adc_pack/fifo_wr_data_1
ad_disconnect axi_ad9361/adc_data_i1 util_ad9361_adc_pack/fifo_wr_data_2
ad_disconnect axi_ad9361/adc_data_q1 util_ad9361_adc_pack/fifo_wr_data_3

ad_disconnect mux_decim_i/valid_out util_ad9361_adc_pack/fifo_wr_en

ad_disconnect mux_decim_i/enable_out util_ad9361_adc_pack/enable_0
ad_disconnect mux_decim_q/enable_out util_ad9361_adc_pack/enable_1
ad_disconnect axi_ad9361/adc_enable_i1 util_ad9361_adc_pack/enable_2
ad_disconnect axi_ad9361/adc_enable_q1 util_ad9361_adc_pack/enable_3

# Generate synchronous reset for zero_count from ADC GPIO 0
ad_ip_instance xlslice cs12_zero_count_slice
ad_ip_parameter cs12_zero_count_slice CONFIG.DIN_FROM 0
ad_ip_parameter cs12_zero_count_slice CONFIG.DIN_TO 0
ad_connect axi_ad9361/up_adc_gpio_out cs12_zero_count_slice/Din

# axi_ad9361 only exposes an active-high 'rst'; cs12_8mux/cs12_sync_frame want rst_n
ad_ip_instance util_vector_logic cs12_rst_inv [list \
  C_OPERATION {not} \
  C_SIZE 1]
ad_connect axi_ad9361/rst cs12_rst_inv/Op1

### CHANNEL 0 ###

create_bd_cell -type module -reference cs12_8mux cs12_8mux_chan0

# Inputs
ad_connect axi_ad9361/adc_enable_i0 cs12_8mux_chan0/Enable0
ad_connect axi_ad9361/adc_enable_q0 cs12_8mux_chan0/Enable1
ad_connect mux_decim_i/data_out cs12_8mux_chan0/I0
ad_connect mux_decim_q/data_out cs12_8mux_chan0/Q0

ad_connect mux_decim_i/valid_out cs12_8mux_chan0/valid_in
ad_connect cs12_8mux_chan0/clk axi_ad9361/l_clk
ad_connect cs12_8mux_chan0/rst_n cs12_rst_inv/Res
ad_connect cs12_zero_count_slice/Dout cs12_8mux_chan0/zero_count

# Outputs (data routed through cs12_sync_frame: inserts a CS12 sync burst every period)
create_bd_cell -type module -reference cs12_sync_frame cs12_sync_chan0
ad_connect cs12_sync_chan0/clk           axi_ad9361/l_clk
ad_connect cs12_sync_chan0/rst_n         cs12_rst_inv/Res
ad_connect axi_ad9361/adc_enable_i0 cs12_sync_chan0/Enable0
ad_connect axi_ad9361/adc_enable_q0 cs12_sync_chan0/Enable1
ad_connect cs12_8mux_chan0/frame_start   cs12_sync_chan0/frame_start
ad_connect cs12_8mux_chan0/valid_out     cs12_sync_chan0/valid_in
ad_connect cs12_8mux_chan0/data_out0     cs12_sync_chan0/data_in0
ad_connect cs12_8mux_chan0/data_out1     cs12_sync_chan0/data_in1
ad_connect cs12_sync_chan0/data_out0     util_ad9361_adc_pack/fifo_wr_data_0
ad_connect cs12_sync_chan0/data_out1     util_ad9361_adc_pack/fifo_wr_data_1
ad_connect cs12_8mux_chan0/Enable_O1 util_ad9361_adc_pack/enable_0
ad_connect cs12_8mux_chan0/Enable_O2 util_ad9361_adc_pack/enable_1


### CHANNEL 1 ###

create_bd_cell -type module -reference cs12_8mux cs12_8mux_chan1

# Inputs
ad_connect axi_ad9361/adc_enable_i1 cs12_8mux_chan1/Enable0
ad_connect axi_ad9361/adc_enable_q1 cs12_8mux_chan1/Enable1
ad_connect axi_ad9361/adc_data_i1 cs12_8mux_chan1/I0
ad_connect axi_ad9361/adc_data_q1 cs12_8mux_chan1/Q0

ad_connect mux_decim_i/valid_out cs12_8mux_chan1/valid_in
ad_connect cs12_8mux_chan1/clk axi_ad9361/l_clk
ad_connect cs12_8mux_chan1/rst_n cs12_rst_inv/Res
ad_connect cs12_zero_count_slice/Dout cs12_8mux_chan1/zero_count

# Outputs (data routed through cs12_sync_frame: inserts a CS12 sync burst every period)
create_bd_cell -type module -reference cs12_sync_frame cs12_sync_chan1
ad_connect cs12_sync_chan1/clk           axi_ad9361/l_clk
ad_connect cs12_sync_chan1/rst_n         cs12_rst_inv/Res
ad_connect axi_ad9361/adc_enable_i1 cs12_sync_chan1/Enable0
ad_connect axi_ad9361/adc_enable_q1 cs12_sync_chan1/Enable1
ad_connect cs12_8mux_chan1/frame_start   cs12_sync_chan1/frame_start
ad_connect cs12_8mux_chan1/valid_out     cs12_sync_chan1/valid_in
ad_connect cs12_8mux_chan1/data_out0     cs12_sync_chan1/data_in0
ad_connect cs12_8mux_chan1/data_out1     cs12_sync_chan1/data_in1
ad_connect cs12_sync_chan1/data_out0     util_ad9361_adc_pack/fifo_wr_data_2
ad_connect cs12_sync_chan1/data_out1     util_ad9361_adc_pack/fifo_wr_data_3
ad_connect cs12_8mux_chan1/Enable_O1 util_ad9361_adc_pack/enable_2
ad_connect cs12_8mux_chan1/Enable_O2 util_ad9361_adc_pack/enable_3

# OR BETWEEN 2 CHANNELS
ad_ip_instance util_vector_logic channels_or [list \
	  C_OPERATION {or} \
	  C_SIZE 1]
ad_connect cs12_8mux_chan0/valid_out channels_or/Op1
ad_connect cs12_8mux_chan1/valid_out channels_or/Op2
ad_connect channels_or/Res util_ad9361_adc_pack/fifo_wr_en
