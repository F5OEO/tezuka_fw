# Raw ADC / Maia DDC selection for RX channel 0, controlled by ADC GPIO bit 0.
#
# NO FIFO variant of maiafirtoiq.tcl: pairs with xilinx_ad9361_nofifo.tcl and
# maia_nofifo.tcl. The raw path comes straight from axi_ad9361 and mux_decim_i/q
# work on axi_ad9361/l_clk (there is no util_ad9361_adc_fifo).
#
#   axi_ad9361 (l_clk) ───────────────────────────────▶ in_0 ┐
#   maia_sdr/decim_* (clk_out1) ──▶ maia_decim_cdc ───▶ in_1 ┴▶ mux_decim_i/q ──▶ adc_pack
#
# maia_decim_cdc has to stay: the DDC output is on maia_sdr_clk/clk_out1, which
# is asynchronous to l_clk. I and Q share one FIFO, so they cannot slip by a
# sample with respect to each other.
#
# Source after maia_nofifo.tcl and before cs12_cs8_nofifo.tcl.

# Disconnect the direct AD9361 -> pack connections of channel 0
ad_disconnect axi_ad9361/adc_data_i0 util_ad9361_adc_pack/fifo_wr_data_0
ad_disconnect axi_ad9361/adc_data_q0 util_ad9361_adc_pack/fifo_wr_data_1
ad_disconnect axi_ad9361/adc_valid_i0 util_ad9361_adc_pack/fifo_wr_en
ad_disconnect axi_ad9361/adc_enable_i0 util_ad9361_adc_pack/enable_0
ad_disconnect axi_ad9361/adc_enable_q0 util_ad9361_adc_pack/enable_1

# ad_disconnect removes the whole net, including the Maia input: restore it
ad_connect axi_ad9361/adc_data_i0 adc_i_slice/Din
ad_connect axi_ad9361/adc_data_q0 adc_q_slice/Din

# In order to be controlled by iio
ad_ip_instance xlslice decim_slice
ad_ip_parameter decim_slice CONFIG.DIN_FROM 0
ad_ip_parameter decim_slice CONFIG.DIN_TO 0
ad_connect axi_ad9361/up_adc_gpio_out decim_slice/Din

# DDC output: maia_sdr_clk/clk_out1 -> l_clk, {Q, I}
ad_ip_instance xlconcat decim_iq_concat
ad_ip_parameter decim_iq_concat CONFIG.NUM_PORTS 2
ad_ip_parameter decim_iq_concat CONFIG.IN0_WIDTH 16
ad_ip_parameter decim_iq_concat CONFIG.IN1_WIDTH 16
ad_connect maia_sdr/decim_re_out decim_iq_concat/In0
ad_connect maia_sdr/decim_im_out decim_iq_concat/In1

ad_ip_instance axis_data_fifo maia_decim_cdc
ad_ip_parameter maia_decim_cdc CONFIG.FIFO_DEPTH 16
ad_ip_parameter maia_decim_cdc CONFIG.FIFO_MODE 1
ad_ip_parameter maia_decim_cdc CONFIG.IS_ACLK_ASYNC 1
ad_ip_parameter maia_decim_cdc CONFIG.HAS_TLAST.VALUE_SRC USER
ad_ip_parameter maia_decim_cdc CONFIG.HAS_TLAST 0
ad_ip_parameter maia_decim_cdc CONFIG.TDATA_NUM_BYTES 4
ad_ip_parameter maia_decim_cdc CONFIG.SYNCHRONIZATION_STAGES 4

ad_connect maia_sdr_clk/clk_out1 maia_decim_cdc/s_axis_aclk
ad_connect sys_cpu_resetn maia_decim_cdc/s_axis_aresetn
ad_connect decim_iq_concat/dout maia_decim_cdc/s_axis_tdata
ad_connect maia_sdr/decim_strobe_out maia_decim_cdc/s_axis_tvalid
ad_connect axi_ad9361/l_clk maia_decim_cdc/m_axis_aclk
# always ready: tvalid is then a one-cycle strobe per sample
ad_connect maia_decim_cdc/m_axis_tready VCC

ad_ip_instance xlslice decim_i_slice
ad_ip_parameter decim_i_slice CONFIG.DIN_WIDTH 32
ad_ip_parameter decim_i_slice CONFIG.DIN_FROM 15
ad_ip_parameter decim_i_slice CONFIG.DIN_TO 0
ad_connect maia_decim_cdc/m_axis_tdata decim_i_slice/Din

ad_ip_instance xlslice decim_q_slice
ad_ip_parameter decim_q_slice CONFIG.DIN_WIDTH 32
ad_ip_parameter decim_q_slice CONFIG.DIN_FROM 31
ad_ip_parameter decim_q_slice CONFIG.DIN_TO 16
ad_connect maia_decim_cdc/m_axis_tdata decim_q_slice/Din

# I
create_bd_cell -type module -reference ad_bus_mux mux_decim_i
ad_connect mux_decim_i/select_path decim_slice/Dout
ad_connect axi_ad9361/adc_valid_i0 mux_decim_i/valid_in_0
ad_connect axi_ad9361/adc_enable_i0 mux_decim_i/enable_in_0
ad_connect axi_ad9361/adc_data_i0 mux_decim_i/data_in_0
ad_connect maia_decim_cdc/m_axis_tvalid mux_decim_i/valid_in_1
ad_connect axi_ad9361/adc_enable_i0 mux_decim_i/enable_in_1
ad_connect decim_i_slice/Dout mux_decim_i/data_in_1

# Q
create_bd_cell -type module -reference ad_bus_mux mux_decim_q
ad_connect mux_decim_q/select_path decim_slice/Dout
ad_connect axi_ad9361/adc_valid_q0 mux_decim_q/valid_in_0
ad_connect axi_ad9361/adc_enable_q0 mux_decim_q/enable_in_0
ad_connect axi_ad9361/adc_data_q0 mux_decim_q/data_in_0
ad_connect maia_decim_cdc/m_axis_tvalid mux_decim_q/valid_in_1
ad_connect axi_ad9361/adc_enable_q0 mux_decim_q/enable_in_1
ad_connect decim_q_slice/Dout mux_decim_q/data_in_1

ad_connect mux_decim_i/data_out util_ad9361_adc_pack/fifo_wr_data_0
ad_connect mux_decim_q/data_out util_ad9361_adc_pack/fifo_wr_data_1
ad_connect mux_decim_i/valid_out util_ad9361_adc_pack/fifo_wr_en
ad_connect mux_decim_i/enable_out util_ad9361_adc_pack/enable_0
ad_connect mux_decim_q/enable_out util_ad9361_adc_pack/enable_1
