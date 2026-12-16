// Machine timer. mtime counts core clock cycles.
//   +0x0 mtime[31:0]     +0x4 mtime[63:32]
//   +0x8 mtimecmp[31:0]  +0xC mtimecmp[63:32]
// timer_irq is mtime >= mtimecmp, registered. mtimecmp resets to all ones so
// no interrupt is pending after reset. Reads take one wait cycle.
module soc_timer (
    input  wire        clk,
    input  wire        reset,

    input  wire        select,
    input  wire [3:2]  address,
    input  wire [31:0] write_data,
    input  wire [3:0]  write_strobe,
    output reg  [31:0] read_data,
    output wire        ready,

    output reg  [63:0] mtime,
    output reg         timer_irq
);

    reg [63:0] mtimecmp;
    reg        read_done;

    wire        write      = select && (write_strobe != 4'b0000);
    wire [31:0] lane_mask  = {{8{write_strobe[3]}}, {8{write_strobe[2]}},
                              {8{write_strobe[1]}}, {8{write_strobe[0]}}};
    reg  [31:0] old_word;

    always @(*) begin
        case (address)
            2'd0: old_word = mtime[31:0];
            2'd1: old_word = mtime[63:32];
            2'd2: old_word = mtimecmp[31:0];
            default: old_word = mtimecmp[63:32];
        endcase
    end

    wire [31:0] new_word = (old_word & ~lane_mask) | (write_data & lane_mask);

    assign ready = write || read_done;

    always @(posedge clk) begin
        if (reset) begin
            mtime     <= 64'd0;
            mtimecmp  <= {64{1'b1}};
            timer_irq <= 1'b0;
            read_done <= 1'b0;
        end else begin
            if (write && (address == 2'd0))
                mtime[31:0] <= new_word;
            else if (write && (address == 2'd1))
                mtime[63:32] <= new_word;
            else
                mtime <= mtime + 64'd1;

            if (write && (address == 2'd2))
                mtimecmp[31:0] <= new_word;
            if (write && (address == 2'd3))
                mtimecmp[63:32] <= new_word;

            timer_irq <= (mtime >= mtimecmp);

            read_done <= select && !write && !read_done;
        end
        read_data <= old_word;
    end

endmodule
