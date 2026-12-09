module simple_imem #(
    parameter integer WORDS = 256,
    parameter [31:0] BASE_ADDRESS = 32'h00000000,
    parameter INIT_FILE = "",
    parameter integer INIT_WORDS = WORDS
) (
    input  wire [31:0] address,
    output reg  [31:0] read_data,
    output reg         access_fault
);

    reg [31:0] memory [0:WORDS-1];
    integer i;
    integer word_index;

    initial begin
        for (i = 0; i < WORDS; i = i + 1)
            memory[i] = 32'h00000013; // ADDI x0, x0, 0

        if ((INIT_FILE != "") && (INIT_WORDS > 0))
            $readmemh(INIT_FILE, memory, 0, INIT_WORDS - 1);
    end

    always @(*) begin
        read_data = 32'h00000013;
        access_fault = 1'b1;
        word_index = 0;

        if ((address >= BASE_ADDRESS) &&
            (address < (BASE_ADDRESS + (WORDS * 4)))) begin
            word_index = (address - BASE_ADDRESS) >> 2;
            read_data = memory[word_index];
            access_fault = 1'b0;
        end
    end

endmodule
