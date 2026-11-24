`include "rv32i_defs.vh"

module rv32i_decoder (
    input  wire [31:0] instruction,
    output reg         illegal_instruction,
    output reg  [3:0]  alu_operation,
    output reg  [1:0]  operand_a_select,
    output reg         operand_b_is_immediate,
    output reg  [2:0]  immediate_select,
    output reg         register_write,
    output reg  [1:0]  writeback_select,
    output reg         branch,
    output reg  [2:0]  branch_operation,
    output reg         jump,
    output reg         jump_register,
    output reg         memory_read,
    output reg         memory_write,
    output reg  [1:0]  memory_size,
    output reg         memory_unsigned,
    output reg         environment_call,
    output reg         breakpoint
);

    localparam [6:0] OPCODE_LOAD     = 7'b0000011;
    localparam [6:0] OPCODE_MISC_MEM = 7'b0001111;
    localparam [6:0] OPCODE_OP_IMM   = 7'b0010011;
    localparam [6:0] OPCODE_AUIPC    = 7'b0010111;
    localparam [6:0] OPCODE_STORE    = 7'b0100011;
    localparam [6:0] OPCODE_OP       = 7'b0110011;
    localparam [6:0] OPCODE_LUI      = 7'b0110111;
    localparam [6:0] OPCODE_BRANCH   = 7'b1100011;
    localparam [6:0] OPCODE_JALR     = 7'b1100111;
    localparam [6:0] OPCODE_JAL      = 7'b1101111;
    localparam [6:0] OPCODE_SYSTEM   = 7'b1110011;

    wire [6:0] opcode;
    wire [2:0] funct3;
    wire [6:0] funct7;

    assign opcode = instruction[6:0];
    assign funct3 = instruction[14:12];
    assign funct7 = instruction[31:25];

    always @(*) begin
        illegal_instruction   = 1'b1;
        alu_operation         = `ALU_ADD;
        operand_a_select      = `OPA_RS1;
        operand_b_is_immediate = 1'b0;
        immediate_select      = `IMM_I;
        register_write        = 1'b0;
        writeback_select      = `WB_ALU;
        branch                = 1'b0;
        branch_operation      = 3'b000;
        jump                  = 1'b0;
        jump_register         = 1'b0;
        memory_read           = 1'b0;
        memory_write          = 1'b0;
        memory_size           = 2'b10;
        memory_unsigned       = 1'b0;
        environment_call      = 1'b0;
        breakpoint            = 1'b0;

        case (opcode)
            OPCODE_LUI: begin
                illegal_instruction    = 1'b0;
                alu_operation          = `ALU_ADD;
                operand_a_select       = `OPA_ZERO;
                operand_b_is_immediate = 1'b1;
                immediate_select       = `IMM_U;
                register_write         = 1'b1;
            end

            OPCODE_AUIPC: begin
                illegal_instruction    = 1'b0;
                alu_operation          = `ALU_ADD;
                operand_a_select       = `OPA_PC;
                operand_b_is_immediate = 1'b1;
                immediate_select       = `IMM_U;
                register_write         = 1'b1;
            end

            OPCODE_JAL: begin
                illegal_instruction = 1'b0;
                immediate_select    = `IMM_J;
                register_write      = 1'b1;
                writeback_select    = `WB_PC4;
                jump                = 1'b1;
            end

            OPCODE_JALR: begin
                if (funct3 == 3'b000) begin
                    illegal_instruction = 1'b0;
                    immediate_select    = `IMM_I;
                    register_write      = 1'b1;
                    writeback_select    = `WB_PC4;
                    jump_register       = 1'b1;
                end
            end

            OPCODE_BRANCH: begin
                case (funct3)
                    3'b000, // BEQ
                    3'b001, // BNE
                    3'b100, // BLT
                    3'b101, // BGE
                    3'b110, // BLTU
                    3'b111: begin // BGEU
                        illegal_instruction = 1'b0;
                        immediate_select    = `IMM_B;
                        branch_operation    = funct3;
                        branch              = 1'b1;
                    end
                    default: begin
                        illegal_instruction = 1'b1;
                    end
                endcase
            end

            OPCODE_LOAD: begin
                case (funct3)
                    3'b000, // LB
                    3'b001, // LH
                    3'b010, // LW
                    3'b100, // LBU
                    3'b101: begin // LHU
                        illegal_instruction    = 1'b0;
                        alu_operation          = `ALU_ADD;
                        operand_b_is_immediate = 1'b1;
                        immediate_select       = `IMM_I;
                        register_write         = 1'b1;
                        writeback_select       = `WB_MEM;
                        memory_read            = 1'b1;
                        memory_size            = funct3[1:0];
                        memory_unsigned        = funct3[2];
                    end
                    default: begin
                        illegal_instruction = 1'b1;
                    end
                endcase
            end

            OPCODE_STORE: begin
                case (funct3)
                    3'b000, // SB
                    3'b001, // SH
                    3'b010: begin // SW
                        illegal_instruction    = 1'b0;
                        alu_operation          = `ALU_ADD;
                        operand_b_is_immediate = 1'b1;
                        immediate_select       = `IMM_S;
                        memory_write           = 1'b1;
                        memory_size            = funct3[1:0];
                    end
                    default: begin
                        illegal_instruction = 1'b1;
                    end
                endcase
            end

            OPCODE_OP_IMM: begin
                operand_b_is_immediate = 1'b1;
                immediate_select       = `IMM_I;
                register_write         = 1'b1;

                case (funct3)
                    3'b000: begin // ADDI
                        illegal_instruction = 1'b0;
                        alu_operation       = `ALU_ADD;
                    end
                    3'b010: begin // SLTI
                        illegal_instruction = 1'b0;
                        alu_operation       = `ALU_SLT;
                    end
                    3'b011: begin // SLTIU
                        illegal_instruction = 1'b0;
                        alu_operation       = `ALU_SLTU;
                    end
                    3'b100: begin // XORI
                        illegal_instruction = 1'b0;
                        alu_operation       = `ALU_XOR;
                    end
                    3'b110: begin // ORI
                        illegal_instruction = 1'b0;
                        alu_operation       = `ALU_OR;
                    end
                    3'b111: begin // ANDI
                        illegal_instruction = 1'b0;
                        alu_operation       = `ALU_AND;
                    end
                    3'b001: begin // SLLI
                        if (funct7 == 7'b0000000) begin
                            illegal_instruction = 1'b0;
                            alu_operation       = `ALU_SLL;
                        end
                    end
                    3'b101: begin
                        if (funct7 == 7'b0000000) begin // SRLI
                            illegal_instruction = 1'b0;
                            alu_operation       = `ALU_SRL;
                        end else if (funct7 == 7'b0100000) begin // SRAI
                            illegal_instruction = 1'b0;
                            alu_operation       = `ALU_SRA;
                        end
                    end
                    default: begin
                        illegal_instruction = 1'b1;
                    end
                endcase
            end

            OPCODE_OP: begin
                register_write = 1'b1;

                case (funct3)
                    3'b000: begin
                        if (funct7 == 7'b0000000) begin // ADD
                            illegal_instruction = 1'b0;
                            alu_operation       = `ALU_ADD;
                        end else if (funct7 == 7'b0100000) begin // SUB
                            illegal_instruction = 1'b0;
                            alu_operation       = `ALU_SUB;
                        end
                    end
                    3'b001: begin // SLL
                        if (funct7 == 7'b0000000) begin
                            illegal_instruction = 1'b0;
                            alu_operation       = `ALU_SLL;
                        end
                    end
                    3'b010: begin // SLT
                        if (funct7 == 7'b0000000) begin
                            illegal_instruction = 1'b0;
                            alu_operation       = `ALU_SLT;
                        end
                    end
                    3'b011: begin // SLTU
                        if (funct7 == 7'b0000000) begin
                            illegal_instruction = 1'b0;
                            alu_operation       = `ALU_SLTU;
                        end
                    end
                    3'b100: begin // XOR
                        if (funct7 == 7'b0000000) begin
                            illegal_instruction = 1'b0;
                            alu_operation       = `ALU_XOR;
                        end
                    end
                    3'b101: begin
                        if (funct7 == 7'b0000000) begin // SRL
                            illegal_instruction = 1'b0;
                            alu_operation       = `ALU_SRL;
                        end else if (funct7 == 7'b0100000) begin // SRA
                            illegal_instruction = 1'b0;
                            alu_operation       = `ALU_SRA;
                        end
                    end
                    3'b110: begin // OR
                        if (funct7 == 7'b0000000) begin
                            illegal_instruction = 1'b0;
                            alu_operation       = `ALU_OR;
                        end
                    end
                    3'b111: begin // AND
                        if (funct7 == 7'b0000000) begin
                            illegal_instruction = 1'b0;
                            alu_operation       = `ALU_AND;
                        end
                    end
                    default: begin
                        illegal_instruction = 1'b1;
                    end
                endcase
            end

            OPCODE_MISC_MEM: begin
                // FENCE is a no-op for the local, strongly ordered memories.
                if (funct3 == 3'b000)
                    illegal_instruction = 1'b0;
            end

            OPCODE_SYSTEM: begin
                if (instruction == 32'h00000073) begin
                    illegal_instruction = 1'b0;
                    environment_call    = 1'b1;
                end else if (instruction == 32'h00100073) begin
                    illegal_instruction = 1'b0;
                    breakpoint          = 1'b1;
                end
            end

            default: begin
                illegal_instruction = 1'b1;
            end
        endcase
    end

endmodule
