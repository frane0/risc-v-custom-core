// General-purpose I/O.
//   +0x0 output register (read/write)
//   +0x4 input pins, synchronized (read-only)
// Reads take one wait cycle.
module soc_gpio (
    input  wire        clk,
    input  wire        reset,

    input  wire        select,
    input  wire [3:2]  address,
    input  wire [31:0] write_data,
    input  wire [3:0]  write_strobe,
    output reg  [31:0] read_data,
    output wire        ready,

    output reg  [31:0] gpio_out,
    input  wire [31:0] gpio_in
);

    reg [31:0] in_meta;
    reg [31:0] in_sync;
    reg        read_done;

    wire        write     = select && (write_strobe != 4'b0000);
    wire [31:0] lane_mask = {{8{write_strobe[3]}}, {8{write_strobe[2]}},
                             {8{write_strobe[1]}}, {8{write_strobe[0]}}};

    assign ready = write || read_done;

    always @(posedge clk) begin
        if (reset) begin
            gpio_out  <= 32'd0;
            read_done <= 1'b0;
        end else begin
            if (write && (address == 2'd0))
                gpio_out <= (gpio_out & ~lane_mask) | (write_data & lane_mask);
            read_done <= select && !write && !read_done;
        end

        in_meta <= gpio_in;
        in_sync <= in_meta;

        case (address)
            2'd0:    read_data <= gpio_out;
            2'd1:    read_data <= in_sync;
            default: read_data <= 32'd0;
        endcase
    end

endmodule
