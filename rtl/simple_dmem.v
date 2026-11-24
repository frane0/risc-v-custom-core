module simple_dmem #(
    parameter integer WORDS = 256,
    parameter [31:0] BASE_ADDRESS = 32'h00001000,
    parameter INIT_FILE = ""
) (
    input  wire        clk,
    input  wire [31:0] address,
    input  wire [31:0] write_data,
    input  wire [3:0]  write_strobe,
    output reg  [31:0] read_data,
    output reg         access_fault
);

    reg [31:0] memory [0:WORDS-1];
    integer i;
    integer read_word_index;
    integer write_word_index;

    initial begin
        for (i = 0; i < WORDS; i = i + 1)
            memory[i] = 32'd0;

        if (INIT_FILE != "")
            $readmemh(INIT_FILE, memory);
    end

    always @(*) begin
        read_data = 32'd0;
        access_fault = 1'b1;
        read_word_index = 0;

        if ((address >= BASE_ADDRESS) &&
            (address < (BASE_ADDRESS + (WORDS * 4)))) begin
            read_word_index = (address - BASE_ADDRESS) >> 2;
            read_data = memory[read_word_index];
            access_fault = 1'b0;
        end
    end

    always @(posedge clk) begin
        if ((write_strobe != 4'b0000) &&
            (address >= BASE_ADDRESS) &&
            (address < (BASE_ADDRESS + (WORDS * 4)))) begin
            write_word_index = (address - BASE_ADDRESS) >> 2;

            if (write_strobe[0])
                memory[write_word_index][7:0] <= write_data[7:0];
            if (write_strobe[1])
                memory[write_word_index][15:8] <= write_data[15:8];
            if (write_strobe[2])
                memory[write_word_index][23:16] <= write_data[23:16];
            if (write_strobe[3])
                memory[write_word_index][31:24] <= write_data[31:24];
        end
    end

endmodule
