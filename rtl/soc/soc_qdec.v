// Two quadrature decoders (x4 counting).
//   +0x0 count0 (signed, read/write)   +0x4 count1
//   +0x8 errors0 (read; any write clears)   +0xC errors1
// Every input goes through a two-flop synchronizer and a filter that only
// accepts a level after it has been stable for FILTER_CYCLES cycles. A step
// where A and B change together cannot be decoded and bumps the error count.
// The count goes up when A leads B. Reads take one wait cycle.
module soc_qdec #(
    parameter integer FILTER_CYCLES = 8
) (
    input  wire        clk,
    input  wire        reset,

    input  wire        select,
    input  wire [3:2]  address,
    input  wire [31:0] write_data,
    input  wire [3:0]  write_strobe,
    output reg  [31:0] read_data,
    output wire        ready,

    input  wire        enc0_a,
    input  wire        enc0_b,
    input  wire        enc1_a,
    input  wire        enc1_b
);

    wire        write = select && (write_strobe != 4'b0000);
    reg         read_done;

    wire [1:0]  step_valid;
    wire [1:0]  step_up;
    wire [1:0]  step_error;

    reg  [31:0] count0;
    reg  [31:0] count1;
    reg  [31:0] errors0;
    reg  [31:0] errors1;

    soc_qdec_channel #(.FILTER_CYCLES(FILTER_CYCLES)) channel0 (
        .clk(clk), .reset(reset), .a(enc0_a), .b(enc0_b),
        .step(step_valid[0]), .up(step_up[0]), .error(step_error[0])
    );

    soc_qdec_channel #(.FILTER_CYCLES(FILTER_CYCLES)) channel1 (
        .clk(clk), .reset(reset), .a(enc1_a), .b(enc1_b),
        .step(step_valid[1]), .up(step_up[1]), .error(step_error[1])
    );

    assign ready = write || read_done;

    always @(posedge clk) begin
        if (reset) begin
            count0    <= 32'd0;
            count1    <= 32'd0;
            errors0   <= 32'd0;
            errors1   <= 32'd0;
            read_done <= 1'b0;
        end else begin
            if (write && (address == 2'd0))
                count0 <= write_data;
            else if (step_valid[0])
                count0 <= step_up[0] ? count0 + 32'd1 : count0 - 32'd1;

            if (write && (address == 2'd1))
                count1 <= write_data;
            else if (step_valid[1])
                count1 <= step_up[1] ? count1 + 32'd1 : count1 - 32'd1;

            if (write && (address == 2'd2))
                errors0 <= 32'd0;
            else if (step_error[0])
                errors0 <= errors0 + 32'd1;

            if (write && (address == 2'd3))
                errors1 <= 32'd0;
            else if (step_error[1])
                errors1 <= errors1 + 32'd1;

            read_done <= select && !write && !read_done;
        end

        case (address)
            2'd0:    read_data <= count0;
            2'd1:    read_data <= count1;
            2'd2:    read_data <= errors0;
            default: read_data <= errors1;
        endcase
    end

endmodule

module soc_qdec_channel #(
    parameter integer FILTER_CYCLES = 8
) (
    input  wire clk,
    input  wire reset,
    input  wire a,
    input  wire b,
    output reg  step,
    output reg  up,
    output reg  error
);

    reg [1:0] meta;
    reg [1:0] sync;
    reg [1:0] filtered;
    reg [1:0] previous;
    reg [7:0] stable_count;
    reg       primed;

    always @(posedge clk) begin
        meta <= {a, b};
        sync <= meta;

        if (reset) begin
            filtered     <= 2'b00;
            previous     <= 2'b00;
            stable_count <= 8'd0;
            primed       <= 1'b0;
            step         <= 1'b0;
            up           <= 1'b0;
            error        <= 1'b0;
        end else if (!primed) begin
            // The first stable level after reset is the starting position.
            if (stable_count == FILTER_CYCLES + 1) begin
                filtered     <= sync;
                previous     <= sync;
                stable_count <= 8'd0;
                primed       <= 1'b1;
            end else
                stable_count <= stable_count + 8'd1;
        end else begin
            if (sync == filtered)
                stable_count <= 8'd0;
            else if (stable_count == FILTER_CYCLES - 1) begin
                filtered     <= sync;
                stable_count <= 8'd0;
            end else
                stable_count <= stable_count + 8'd1;

            previous <= filtered;
            // filtered = {A, B}; up when the new A differs from the old B.
            step  <= (filtered[1] != previous[1]) ^ (filtered[0] != previous[0]);
            up    <= filtered[1] ^ previous[0];
            error <= (filtered[1] != previous[1]) && (filtered[0] != previous[0]);
        end
    end

endmodule
