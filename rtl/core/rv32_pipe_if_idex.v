module rv32_pipe_if_idex(
    input  wire        clk,
    input  wire        reset,
    input  wire        stall,
    input  wire        flush,

    input  wire        if_valid,
    input  wire [31:0] if_instruction,
    input  wire [31:0] if_pc,
    input  wire        if_exc_valid,
    input  wire [31:0] if_exc_cause,

    output  reg        idex_valid,
    output  reg [31:0] idex_instruction,
    output  reg [31:0] idex_pc,
    output  reg        idex_exc_valid,
    output  reg [31:0] idex_exc_cause
);

    always @(posedge clk) begin
        if(reset || flush) begin
            idex_valid          <= 1'b0;
            idex_exc_valid      <= 1'b0;
        end else if(!stall) begin
            idex_valid          <= if_valid;
            idex_instruction    <= if_instruction;
            idex_pc             <= if_pc;
            idex_exc_valid      <= if_exc_valid;
            idex_exc_cause      <= if_exc_cause;
        end
    end

    
endmodule