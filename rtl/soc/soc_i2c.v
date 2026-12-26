// OpenCores I2C master (Richard Herveille) on the SoC bus.
// The five architectural registers sit at a 4-byte stride; data is in bits
// [7:0]. Wishbone ack is registered, so a held request completes in two
// wait cycles. SCL and SDA are open-drain: the pad is driven low or released.
// Asynchronous reset of the core is active low (ARST_LVL = 0).
module soc_i2c (
    input  wire        clk,
    input  wire        reset,

    input  wire        select,
    input  wire [4:2]  address,
    input  wire [31:0] write_data,
    input  wire [3:0]  write_strobe,
    output wire [31:0] read_data,
    output wire        ready,

    output wire        irq,
    inout  wire        scl,
    inout  wire        sda
);

    wire [7:0] wb_data_out;
    wire       wb_ack;
    wire       scl_pad_o;
    wire       scl_padoen_o;
    wire       sda_pad_o;
    wire       sda_padoen_o;

    assign read_data = {24'd0, wb_data_out};
    assign ready     = wb_ack;
    assign scl       = scl_padoen_o ? 1'bz : scl_pad_o;
    assign sda       = sda_padoen_o ? 1'bz : sda_pad_o;

    i2c_master_top i2c (
        .wb_clk_i(clk),
        .wb_rst_i(reset),
        .arst_i(!reset),
        .wb_adr_i(address),
        .wb_dat_i(write_data[7:0]),
        .wb_dat_o(wb_data_out),
        .wb_we_i(write_strobe != 4'b0000),
        .wb_stb_i(select),
        .wb_cyc_i(select),
        .wb_ack_o(wb_ack),
        .wb_inta_o(irq),
        .scl_pad_i(scl),
        .scl_pad_o(scl_pad_o),
        .scl_padoen_o(scl_padoen_o),
        .sda_pad_i(sda),
        .sda_pad_o(sda_pad_o),
        .sda_padoen_o(sda_padoen_o)
    );

endmodule
