`include "rv32_defs.vh"

module rv32_if_stage #(
    parameter [31:0] RESET_PC = 32'h00000000
) (
    input  wire        clk,
    input  wire        reset,
    input  wire        stall,

    // Trap/MRET redirect from MEM/WB
    input  wire        trap_redirect_valid,
    input  wire [31:0] trap_redirect_target,

    // Branch/jump redirect from ID/EX
    input  wire        branch_redirect_valid,
    input  wire [31:0] branch_redirect_target,

    output wire [31:0] instruction_address,
    // PC of the next cycle, for synchronous instruction memories
    output wire [31:0] instruction_next_address,
    input  wire [31:0] instruction_read_data,
    input  wire        instruction_ready,
    input  wire        instruction_access_fault,

    output wire        if_valid,
    output wire [31:0] if_instruction,
    output wire [31:0] if_pc,
    output reg         if_exc_valid,
    output reg  [31:0] if_exc_cause
);

    reg  [31:0] program_counter;
    reg  [31:0] next_program_counter;

    wire fetch_done;

    assign instruction_address      = program_counter;
    assign instruction_next_address = next_program_counter;

    // A faulting fetch completes without waiting for the instruction word.
    assign fetch_done     = instruction_ready || if_exc_valid;
    assign if_valid       = !reset && fetch_done;
    assign if_pc          = program_counter;
    assign if_instruction = instruction_read_data;

    always @(*) begin
        if_exc_valid = 1'b0;
        if_exc_cause = 32'd0;

        if (program_counter[1:0] != 2'b00) begin
            if_exc_valid = 1'b1;
            if_exc_cause = `CAUSE_INSTR_MISALIGNED;
        end else if (instruction_access_fault) begin
            if_exc_valid = 1'b1;
            if_exc_cause = `CAUSE_INSTR_ACCESS;
        end
    end

    // A stalled IF always implies a stalled ID/EX, so a branch held there
    // re-asserts its redirect once the stall clears. Traps must not wait.
    always @(*) begin
        if (trap_redirect_valid)
            next_program_counter = trap_redirect_target;
        else if (stall)
            next_program_counter = program_counter;
        else if (branch_redirect_valid)
            next_program_counter = branch_redirect_target;
        else if (!fetch_done)
            next_program_counter = program_counter;
        else
            next_program_counter = program_counter + 32'd4;
    end

    always @(posedge clk) begin
        if (reset)
            program_counter <= RESET_PC;
        else
            program_counter <= next_program_counter;
    end

endmodule
