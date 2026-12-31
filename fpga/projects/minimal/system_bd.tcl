# The AD9361 interface is CMOS on all the boards (l_clk 125 MHz at most: the
# sample path runs on l_clk and does not meet timing at the LVDS 250 MHz).
# cmos_on_lvds_pins: board routed for LVDS, see common/ad9361_cmos_pins.v. The
# device tree has to select CMOS too, the tezuka one of these boards is LVDS.

# RX only, to save power: no TX DMA, no DAC datapath, TX pins low. The device tree
# has to match (see common/xilinx_ad9361_nofifo.tcl).

# Adresses uses
# E200/E300 Vcxoctrl 0x43C00000 
# DVB 0x43C03000 switchsrc
# DVB 0x43C01000 switchdest
# DVB 0x43C02000 switchfir
# Uart16550 (or uartlite) 0x42C00000 miniserial
# 0x40000000 myiqburst 
# 0x7C460000 maia_sdr
#LIBRE  0x41200000 axi_gpio_0
#LIBRE  0x41210000 axi_gpio_1
#LIBRE  0x41220000 axi_gpio_2

switch -glob -- $project_name {
    "e310" 
    {
        set vctcxo "vctcxo"
       

    }
    "e200" 
    {
        set vctcxo "vctcxo"
       
       
    }
    "libre" {
        set cmos_on_lvds_pins "cmos_on_lvds_pins"
        set vctcxo "vctcxo"
       
    }
    "pluto" {
        
       
    }
    "plutoplus" {
        
    }
    "fishball7010" {
        set cmos_on_lvds_pins "cmos_on_lvds_pins"
        #set uartlite "uartlite"
        
        
            }     
     
    "fishball7020" {
        set cmos_on_lvds_pins "cmos_on_lvds_pins"
        set uart16550 "uart16550"
       
        set vctcxo "vctcxo"
       
        set i2c1emio "i2c1emio"
        #set sync "sync"
        #set iqburst "iqburst"

    }
    "signalsdrpro" {
       
       
    }
    "nano" {
        
    }
    "plutoskyr2" {
       set cmos_on_lvds_pins "cmos_on_lvds_pins"
       
       
    }
    "pciesdr7010" {
        set cmos_on_lvds_pins "cmos_on_lvds_pins"
    }
    "opensdrlab7010mini" {
        set cmos_on_lvds_pins "cmos_on_lvds_pins"
    }
    default {
        puts "CRITICAL WARNING: Project name '$project_name' not recognized."
        exit 1
    }
}


if {[info exists txfir] || [info exists dvb]} {
      error "txfir/dvb: no TX in this project"
}

source $::tezuka_hdl_dir/common/xilinx_init.tcl
source $::tezuka_hdl_dir/boards/$project_name/ps7.tcl
source $::tezuka_hdl_dir/common/xilinx_ad9361_nofifo.tcl
source $::tezuka_hdl_dir/boards/$project_name/ports.tcl
source $::tezuka_hdl_dir/common/maia_nofifo.tcl
if {[info exists fftraw]} {
      error "fftraw: maiaffttoiq.tcl has no NO FIFO variant"
} else {
   source $::tezuka_hdl_dir/common/maiafirtoiq_nofifo.tcl
}



if {[info exists vctcxo]} { source $::tezuka_hdl_dir/boards/$project_name/vcxo_ctrl.tcl }
source $::tezuka_hdl_dir/common/sweeper.tcl
source $::tezuka_hdl_dir/common/cs12_cs8_nofifo.tcl
if {[info exists uartlite]} { source $::tezuka_hdl_dir/common/uartlite.tcl }
if {[info exists uart16550]} { source $::tezuka_hdl_dir/common/uart16550.tcl }
if {[info exists sync]} { source $::tezuka_hdl_dir/common/sync.tcl }
if {[info exists iqburst]} { source $::tezuka_hdl_dir/common/iqburst.tcl }
if {[info exists spiquad]} { source $::tezuka_hdl_dir/common/spiquad.tcl }
if {[info exists i2c1emio]} { source $::tezuka_hdl_dir/common/i2c1emio.tcl }
