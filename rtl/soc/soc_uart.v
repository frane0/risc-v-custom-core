// 16550 UART (OpenCores uart16550, 8-bit Wishbone build) on the SoC bus.
// The eight registers sit at a 4-byte stride; data is in bits [7:0]. The
// request is held as cyc/stb until the core's own wb_ack_o, which arrives two
// cycles later for both reads and writes. Modem inputs are unused.
//
// uart_wb only re-arms its register strobe after it has seen stb low, so a
// transfer that follows an ack immediately would be acked without reaching
// the registers. stb is therefore dropped for the cycle after every ack.
module soc_uart (
    input  wire        clk,
    input  wire        reset,

    input  wire        select,
    input  wire [4:2]  address,
    input  wire [31:0] write_data,
    input  wire [3:0]  write_strobe,
    output wire [31:0] read_data,
    output wire        ready,

    output wire        irq,
    input  wire        rx,
    output wire        tx
);

    wire [7:0] wb_data_out;
    wire       wb_ack;
    wire       wb_strobe;
    reg        recovering;

    assign read_data = {24'd0, wb_data_out};
    assign ready     = wb_ack;
    assign wb_strobe = select && !recovering;

    always @(posedge clk) begin
        if (reset)
            recovering <= 1'b0;
        else
            recovering <= wb_ack;
    end

    uart_top uart (
        .wb_clk_i(clk),
        .wb_rst_i(reset),
        .wb_adr_i(address),
        .wb_dat_i(write_data[7:0]),
        .wb_dat_o(wb_data_out),
        .wb_we_i(write_strobe != 4'b0000),
        .wb_stb_i(wb_strobe),
        .wb_cyc_i(wb_strobe),
        .wb_sel_i(4'b0001),
        .wb_ack_o(wb_ack),
        .int_o(irq),
        .srx_pad_i(rx),
        .stx_pad_o(tx),
        .rts_pad_o(),
        .cts_pad_i(1'b0),
        .dtr_pad_o(),
        .dsr_pad_i(1'b0),
        .ri_pad_i(1'b0),
        .dcd_pad_i(1'b0)
    );

endmodule
