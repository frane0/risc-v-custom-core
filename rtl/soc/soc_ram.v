`include "soc_defs.vh"

// Word-wide dual-port block RAM. Port A feeds instruction fetch, port B the
// data bus. Both read synchronously.
//
// Fetch: the core's next-PC is read every cycle, so the word for the current
// PC is already there unless the PC was forced (only right after reset).
// Data: loads and sub-word stores read first (one wait cycle), sub-word
// stores then merge and write; full-word stores write without waiting.
// Self-modifying code is not supported.
module soc_ram #(
    parameter INIT_FILE = ""
) (
    input  wire        clk,
    input  wire        reset,

    input  wire [31:0] fetch_address,
    input  wire [31:0] fetch_next_address,
    output reg  [31:0] fetch_data,
    output wire        fetch_ready,

    input  wire        data_select,
    input  wire [31:0] data_address,
    input  wire [31:0] write_data,
    input  wire [3:0]  write_strobe,
    output reg  [31:0] read_data,
    output wire        data_ready
);

    reg [31:0] memory [0:`SOC_RAM_WORDS-1];

    reg [31:0] fetch_q_address;
    reg        fetch_q_valid;
    reg        read_phase;

    wire [`SOC_RAM_ADDR_BITS-1:0] fetch_index = fetch_next_address[`SOC_RAM_ADDR_BITS+1:2];
    wire [`SOC_RAM_ADDR_BITS-1:0] data_index  = data_address[`SOC_RAM_ADDR_BITS+1:2];

    wire is_write   = (write_strobe != 4'b0000);
    wire full_write = (write_strobe == 4'b1111);
    wire needs_read = !full_write;

    wire [31:0] lane_mask = {{8{write_strobe[3]}}, {8{write_strobe[2]}},
                             {8{write_strobe[1]}}, {8{write_strobe[0]}}};
    wire [31:0] merged    = full_write ? write_data
                                       : ((read_data & ~lane_mask) | (write_data & lane_mask));

    initial begin
        if (INIT_FILE != "")
            $readmemh(INIT_FILE, memory);
    end

    always @(posedge clk) begin
        fetch_data      <= memory[fetch_index];
        fetch_q_address <= fetch_next_address;
        fetch_q_valid   <= !reset;
    end

    assign fetch_ready = fetch_q_valid && (fetch_q_address == fetch_address);

    assign data_ready = !needs_read || read_phase;

    // Write-through on port B; the write cycle never needs the old word on
    // read_data, because sub-word stores captured it one cycle earlier.
    always @(posedge clk) begin
        if (data_select && is_write && data_ready) begin
            memory[data_index] <= merged;
            read_data          <= merged;
        end else
            read_data <= memory[data_index];
    end

    always @(posedge clk) begin
        if (reset)
            read_phase <= 1'b0;
        else
            read_phase <= data_select && needs_read && !read_phase;
    end

endmodule
