// AD9361 single-ended CMOS (dual port, full duplex) on a board routed for LVDS.
//
// The AD9361 data port balls are shared by both modes, so the top-level ports
// keep their LVDS names (and system_top.v / system_constr.xdc are unchanged);
// this module only maps them to the 12-bit CMOS buses. Same mapping as the ADI
// adrv9361z7035 LVDS and CMOS constraint files: for each pair k,
//   P -> D[2k+1], N -> D[2k]
// Clock and frame use the P pin. RX only: the TX pins are driven low in
// xilinx_ad9361_nofifo.tcl.
//
// The device tree must select CMOS with swapped ports (adi,full-port-enable and
// adi,swap-ports-enable, no adi,lvds-mode-enable), so that RX stays on P1.
module ad9361_cmos_pins (
    // board pins
    input         rx_clk_in_p,
    input         rx_clk_in_n,
    input         rx_frame_in_p,
    input         rx_frame_in_n,
    input  [ 5:0] rx_data_in_p,
    input  [ 5:0] rx_data_in_n,

    // axi_ad9361 CMOS interface
    output        rx_clk_in,
    output        rx_frame_in,
    output [11:0] rx_data_in
);

    assign rx_clk_in      = rx_clk_in_p;
    assign rx_frame_in    = rx_frame_in_p;

    genvar k;
    generate
        for (k = 0; k < 6; k = k + 1) begin : g_pair
            assign rx_data_in[2*k+1] = rx_data_in_p[k];
            assign rx_data_in[2*k]   = rx_data_in_n[k];
        end
    endgenerate

endmodule
