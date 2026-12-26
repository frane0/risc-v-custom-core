// Convert NEORV32 XBUS (pipelined Wishbone subset) into the custom SoC
// request/ready/fault data port. Instruction fetches and data accesses share
// this single master. ACK/ERR pulse for one cycle after the slave finishes.
module neorv32_xbus_bridge (
    input  wire        clk,
    input  wire        reset,

    input  wire [31:0] xbus_adr,
    input  wire [31:0] xbus_dat_o,
    input  wire        xbus_we,
    input  wire [3:0]  xbus_sel,
    input  wire        xbus_stb,
    input  wire        xbus_cyc,
    output reg  [31:0] xbus_dat_i,
    output reg         xbus_ack,
    output reg         xbus_err,

    output wire [31:0] address,
    output wire        request,
    output wire [31:0] write_data,
    output wire [3:0]  write_strobe,
    input  wire [31:0] read_data,
    input  wire        ready,
    input  wire        access_fault
);

    reg        busy;
    wire       start = xbus_cyc && xbus_stb && !busy && !xbus_ack && !xbus_err;

    assign address      = xbus_adr;
    assign write_data   = xbus_dat_o;
    assign write_strobe = (busy && xbus_we) ? xbus_sel : 4'b0000;
    assign request      = busy;

    always @(posedge clk) begin
        if (reset) begin
            busy      <= 1'b0;
            xbus_ack  <= 1'b0;
            xbus_err  <= 1'b0;
            xbus_dat_i <= 32'd0;
        end else begin
            xbus_ack <= 1'b0;
            xbus_err <= 1'b0;
            if (start) begin
                busy <= 1'b1;
            end else if (busy && access_fault) begin
                busy     <= 1'b0;
                xbus_err <= 1'b1;
            end else if (busy && ready) begin
                busy       <= 1'b0;
                xbus_ack   <= 1'b1;
                xbus_dat_i <= read_data;
            end
        end
    end

endmodule
