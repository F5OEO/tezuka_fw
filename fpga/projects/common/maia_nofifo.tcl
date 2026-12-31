#CLOCK MAIA

create_bd_cell -type ip -vlnv xilinx.com:ip:clk_wiz:6.0 maia_sdr_clk
set_property -dict [list CONFIG.USE_PHASE_ALIGNMENT {false} CONFIG.ENABLE_CLOCK_MONITOR {false} CONFIG.PRIM_SOURCE {Global_buffer} \
                        CONFIG.CLKOUT2_USED {true} CONFIG.CLKOUT3_USED {true} CONFIG.NUM_OUT_CLKS {3} \
                        CONFIG.CLKOUT1_REQUESTED_OUT_FREQ {62.500} CONFIG.CLKOUT2_REQUESTED_OUT_FREQ {125.000} \
                        CONFIG.CLKOUT3_REQUESTED_OUT_FREQ {187.5} \
                        CONFIG.PRIMITIVE {MMCM} CONFIG.MMCM_DIVCLK_DIVIDE {1} CONFIG.MMCM_CLKFBOUT_MULT_F {11.250} \
                        CONFIG.MMCM_CLKOUT0_DIVIDE_F {18.000} CONFIG.MMCM_CLKOUT1_DIVIDE {9} \
                        CONFIG.MMCM_CLKOUT3_DIVIDE {6} \
                        CONFIG.CLKOUT1_JITTER {133.663} CONFIG.CLKOUT1_PHASE_ERROR {91.100} \
                        CONFIG.CLKOUT2_JITTER {116.571} CONFIG.CLKOUT2_PHASE_ERROR {91.100} \
                        CONFIG.CLKOUT3_JITTER {108.217} CONFIG.CLKOUT3_PHASE_ERROR {91.100}] [get_bd_cells maia_sdr_clk]

# INSTANCIATE MAIA

if {[info exists fftraw]} {
    ad_ip_instance maia_sdr_maia_iio_lite_fft maia_sdr
} else {
    ad_ip_instance maia_sdr_maia_iio_lite maia_sdr
}

# GET ONLY 12 BITS
ad_ip_instance xlslice adc_i_slice
ad_ip_parameter adc_i_slice CONFIG.DIN_WIDTH 16
ad_ip_parameter adc_i_slice CONFIG.DOUT_WIDTH 12
ad_ip_parameter adc_i_slice CONFIG.DIN_FROM 11

ad_ip_instance xlslice adc_q_slice
ad_ip_parameter adc_q_slice CONFIG.DIN_TO 0
ad_ip_parameter adc_q_slice CONFIG.DIN_WIDTH 16
ad_ip_parameter adc_q_slice CONFIG.DOUT_WIDTH 12
ad_ip_parameter adc_q_slice CONFIG.DIN_FROM 11

# NO FIFO: read straight off axi_ad9361 (l_clk domain) instead of
# util_ad9361_adc_fifo/dout_data_0/1. maia_sdr/sampling_clk below is a
# synchronous integer division of axi_ad9361/l_clk (via util_clkdiv, off the
# same source clock), so this is assumed not to be a real CDC hazard the way
# the divclk+wfifo pair guarded against on the DMA-facing side -- but that
# assumption has NOT been checked against util_clkdiv's actual RTL/timing
# (edge alignment, phase relationship) or verified with Vivado timing
# analysis. Treat as unverified until checked; the original wfifo also gave
# metastability protection via dual-port RAM + gray-coded pointers that a
# bare wire does not.
ad_connect axi_ad9361/adc_data_i0 adc_i_slice/Din
ad_connect axi_ad9361/adc_data_q0 adc_q_slice/Din

ad_connect  adc_i_slice/Dout maia_sdr/re_in
ad_connect  adc_q_slice/Dout maia_sdr/im_in

# CLK CONNECT

# Minimal clock-only compromise: keep util_clkdiv (a synchronous divider off
# axi_ad9361/l_clk) purely to give maia_sdr a genuine free-running sample-rate
# clock — its Amaranth 'sampling' clock domain samples re_in/im_in
# unconditionally every edge, with no valid/enable input, so it cannot run
# directly off the TDM'd, periodic-valid l_clk the way util_cpack2/util_upack2
# do in xilinx_ad9361_nofifo.tcl. No util_wfifo/util_rfifo CDC-FIFO here though.

# Divider selected by the RX mode only: dac_r1_mode stays at 0, the DAC side is
# never taken out of reset without TX (xilinx_ad9361_nofifo.tcl).

ad_ip_instance util_clkdiv util_ad9361_divclk
if {[info exists lvds]} {
ad_ip_parameter util_ad9361_divclk CONFIG.SEL_0_DIV 4
ad_ip_parameter util_ad9361_divclk CONFIG.SEL_1_DIV 2
} else {
ad_ip_parameter util_ad9361_divclk CONFIG.SEL_0_DIV 2
ad_ip_parameter util_ad9361_divclk CONFIG.SEL_1_DIV 1
}

ad_connect axi_ad9361/adc_r1_mode util_ad9361_divclk/clk_sel
ad_connect axi_ad9361/l_clk util_ad9361_divclk/clk

# reset at divided clock (used by the vcxo_ctrl.tcl of some boards)
ad_ip_instance proc_sys_reset util_ad9361_divclk_reset
ad_connect sys_rstgen/peripheral_aresetn util_ad9361_divclk_reset/ext_reset_in
ad_connect util_ad9361_divclk/clk_out util_ad9361_divclk_reset/slowest_sync_clk

ad_connect maia_sdr/sampling_clk  util_ad9361_divclk/clk_out

ad_connect  sys_cpu_clk maia_sdr/s_axi_lite_clk
ad_connect  sys_cpu_reset maia_sdr/s_axi_lite_rst
ad_connect  maia_sdr_clk/clk_out1 maia_sdr/clk
ad_connect  maia_sdr_clk/clk_out2 maia_sdr/clk2x_clk
ad_connect  maia_sdr_clk/clk_out3 maia_sdr/clk3x_clk

ad_connect  sys_cpu_clk maia_sdr_clk/clk_in1
ad_connect  sys_cpu_reset maia_sdr_clk/reset


ad_cpu_interconnect 0x7C460000 maia_sdr


# CONNECT TO HP_AXIS
ad_ip_parameter sys_ps7 CONFIG.PCW_USE_S_AXI_HP1 {1}
ad_connect maia_sdr_clk/clk_out1 sys_ps7/S_AXI_HP1_ACLK
ad_connect maia_sdr/m_axi_spectrometer sys_ps7/S_AXI_HP1

ad_mem_hp2_interconnect sys_cpu_clk sys_ps7/S_AXI_HP2
ad_mem_hp2_interconnect sys_cpu_clk maia_sdr/m_axi_recorder
ad_mem_hp2_interconnect sys_cpu_clk axi_ad9361_adc_dma/m_dest_axi

# AXI HP1
create_bd_addr_seg -range 0x20000000 -offset 0x00000000 \
                    [get_bd_addr_spaces maia_sdr/m_axi_spectrometer] \
                    [get_bd_addr_segs sys_ps7/S_AXI_HP1/HP1_DDR_LOWOCM] \
                    SEG_sys_ps7_HP1_DDR_LOWOCM


# Add IRQ
ad_cpu_interrupt ps-11 mb-11 maia_sdr/interrupt_out
