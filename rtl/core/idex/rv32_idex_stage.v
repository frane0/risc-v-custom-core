`include "rv32_defs.vh"

module rv32_idex_stage (
    input  wire        clk,
    input  wire        reset,

    // From the IF -> ID/EX pipeline register
    input  wire        idex_valid,
    input  wire [31:0] idex_instruction,
    input  wire [31:0] idex_pc,
    input  wire        idex_exc_valid,
    input  wire [31:0] idex_exc_cause,

    // Register file write port, driven by MEM/WB
    input  wire        wb_write_enable,
    input  wire [4:0]  wb_write_address,
    input  wire [31:0] wb_write_data,

    // MEM/WB -> ID/EX forwarding selects from the hazard unit
    input  wire        forward_rs1,
    input  wire        forward_rs2,

    input  wire [1:0]  privilege_mode,

    // Trap/MRET flush of the instruction held in ID/EX
    input  wire        mdu_abort,
    // MEM/WB is waiting on the bus; forwarded operands are not final yet
    input  wire        pipeline_hold,

    // To the hazard unit
    output wire [4:0]  rs1_address,
    output wire [4:0]  rs2_address,
    output wire        mdu_stall,

    // To the IF stage
    output wire        branch_redirect_valid,
    output wire [31:0] branch_redirect_target,

    // To the ID/EX -> MEM/WB pipeline register
    output reg         ex_exc_valid,
    output reg  [31:0] ex_exc_cause,
    output reg  [31:0] ex_exc_tval,
    output wire [4:0]  ex_rd,
    output wire        ex_reg_write,
    output wire [31:0] ex_result,
    output wire        ex_mem_read,
    output wire        ex_mem_write,
    output wire [1:0]  ex_mem_size,
    output wire        ex_mem_unsigned,
    output wire [31:0] ex_store_data,
    output wire        ex_csr_enable,
    output wire [1:0]  ex_csr_op,
    output wire        ex_csr_write_intent,
    output wire        ex_mret
);

    wire        illegal_instruction;
    wire [3:0]  alu_operation;
    wire [1:0]  operand_a_select;
    wire        operand_b_is_immediate;
    wire [2:0]  immediate_select;
    wire        register_write;
    wire [1:0]  writeback_select;
    wire        branch;
    wire [2:0]  branch_operation;
    wire        jump;
    wire        jump_register;
    wire        memory_read;
    wire        memory_write;
    wire [1:0]  memory_size;
    wire        memory_unsigned;
    wire        environment_call;
    wire        breakpoint;
    wire        mret;
    wire        mdu_enable;
    wire        mdu_request;
    wire        mdu_ready;
    wire [31:0] mdu_result;
    wire        csr_enable;
    wire [1:0]  csr_op;
    wire        csr_use_imm;
    wire        csr_write_intent;

    wire [31:0] immediate;
    wire [31:0] regfile_rs1_data;
    wire [31:0] regfile_rs2_data;
    wire [31:0] rs1_data;
    wire [31:0] rs2_data;

    reg  [31:0] alu_operand_a;
    wire [31:0] alu_operand_b;
    wire [31:0] alu_result;

    reg         branch_condition;
    wire        control_flow_taken;
    wire [31:0] direct_target;
    wire [31:0] indirect_target;
    wire [31:0] control_flow_target;
    wire        control_flow_misaligned;
    wire        data_misaligned;
    wire        instruction_commits;

    assign rs1_address = idex_instruction[19:15];
    assign rs2_address = idex_instruction[24:20];
    assign ex_rd       = idex_instruction[11:7];

    rv32_decoder decoder (
        .instruction(idex_instruction),
        .illegal_instruction(illegal_instruction),
        .alu_operation(alu_operation),
        .operand_a_select(operand_a_select),
        .operand_b_is_immediate(operand_b_is_immediate),
        .immediate_select(immediate_select),
        .register_write(register_write),
        .writeback_select(writeback_select),
        .branch(branch),
        .branch_operation(branch_operation),
        .jump(jump),
        .jump_register(jump_register),
        .memory_read(memory_read),
        .memory_write(memory_write),
        .memory_size(memory_size),
        .memory_unsigned(memory_unsigned),
        .environment_call(environment_call),
        .breakpoint(breakpoint),
        .mret(mret),
        .mdu_enable(mdu_enable),
        .csr_enable(csr_enable),
        .csr_op(csr_op),
        .csr_use_imm(csr_use_imm),
        .csr_write_intent(csr_write_intent),
        .csr_read_intent()
    );

    rv32_imm_gen immediate_generator (
        .instruction(idex_instruction),
        .immediate_select(immediate_select),
        .immediate(immediate)
    );

    rv32_regfile register_file (
        .clk(clk),
        .write_enable(wb_write_enable),
        .read_addr_1(rs1_address),
        .read_addr_2(rs2_address),
        .write_addr(wb_write_address),
        .write_data(wb_write_data),
        .read_data_1(regfile_rs1_data),
        .read_data_2(regfile_rs2_data)
    );

    assign rs1_data = forward_rs1 ? wb_write_data : regfile_rs1_data;
    assign rs2_data = forward_rs2 ? wb_write_data : regfile_rs2_data;

    always @(*) begin
        case (operand_a_select)
            `OPA_RS1:  alu_operand_a = rs1_data;
            `OPA_PC:   alu_operand_a = idex_pc;
            `OPA_ZERO: alu_operand_a = 32'd0;
            default:   alu_operand_a = 32'd0;
        endcase
    end

    assign alu_operand_b = operand_b_is_immediate ? immediate : rs2_data;

    rv32_alu alu (
        .a(alu_operand_a),
        .b(alu_operand_b),
        .operation(alu_operation),
        .result(alu_result)
    );

    always @(*) begin
        case (branch_operation)
            3'b000: branch_condition = (rs1_data == rs2_data);                  // BEQ
            3'b001: branch_condition = (rs1_data != rs2_data);                  // BNE
            3'b100: branch_condition = ($signed(rs1_data) < $signed(rs2_data)); // BLT
            3'b101: branch_condition = ($signed(rs1_data) >= $signed(rs2_data));// BGE
            3'b110: branch_condition = (rs1_data < rs2_data);                   // BLTU
            3'b111: branch_condition = (rs1_data >= rs2_data);                  // BGEU
            default: branch_condition = 1'b0;
        endcase
    end

    assign direct_target = idex_pc + immediate;
    assign indirect_target = (rs1_data + immediate) & 32'hfffffffe;
    assign control_flow_taken = jump || jump_register || (branch && branch_condition);
    assign control_flow_target = jump_register ? indirect_target : direct_target;
    assign control_flow_misaligned = control_flow_taken &&
                                     (control_flow_target[1:0] != 2'b00);

    assign data_misaligned = (memory_size == 2'b01 && alu_result[0]) ||
                             (memory_size == 2'b10 && (alu_result[1:0] != 2'b00));

    always @(*) begin
        ex_exc_valid = 1'b0;
        ex_exc_cause = 32'd0;
        ex_exc_tval  = 32'd0;

        if (idex_exc_valid) begin
            ex_exc_valid = 1'b1;
            ex_exc_cause = idex_exc_cause;
            ex_exc_tval  = idex_pc;
        end else if (illegal_instruction) begin
            ex_exc_valid = 1'b1;
            ex_exc_cause = `CAUSE_ILLEGAL_INSTR;
            ex_exc_tval  = idex_instruction;
        end else if (breakpoint) begin
            ex_exc_valid = 1'b1;
            ex_exc_cause = `CAUSE_BREAKPOINT;
            ex_exc_tval  = idex_pc;
        end else if (environment_call) begin
            ex_exc_valid = 1'b1;
            ex_exc_cause = (privilege_mode == `PRIV_M) ? `CAUSE_ECALL_M
                                                       : `CAUSE_ECALL_U;
            ex_exc_tval  = 32'd0;
        end else if (control_flow_misaligned) begin
            ex_exc_valid = 1'b1;
            ex_exc_cause = `CAUSE_INSTR_MISALIGNED;
            ex_exc_tval  = control_flow_target;
        end else if ((memory_read || memory_write) && data_misaligned) begin
            ex_exc_valid = 1'b1;
            ex_exc_cause = memory_read ? `CAUSE_LOAD_MISALIGNED
                                       : `CAUSE_STORE_MISALIGNED;
            ex_exc_tval  = alu_result;
        end
    end

    assign instruction_commits = idex_valid && !ex_exc_valid;

    assign branch_redirect_valid  = instruction_commits && control_flow_taken;
    assign branch_redirect_target = control_flow_target;

    assign ex_reg_write    = instruction_commits && register_write;
    assign ex_mem_read     = instruction_commits && memory_read;
    assign ex_mem_write    = instruction_commits && memory_write;
    assign ex_mem_size     = memory_size;
    assign ex_mem_unsigned = memory_unsigned;
    assign ex_store_data   = rs2_data;

    assign ex_csr_enable       = instruction_commits && csr_enable;
    assign ex_csr_op           = csr_op;
    assign ex_csr_write_intent = csr_write_intent;
    assign ex_mret             = instruction_commits && mret;

    // The MDU latches its operands when it starts, so it must not start while
    // a load it may depend on is still waiting in MEM/WB.
    assign mdu_request = instruction_commits && mdu_enable && !pipeline_hold;
    assign mdu_stall   = mdu_request && !mdu_ready;

    rv32_mdu mdu (
        .clk(clk),
        .reset(reset),
        .request(mdu_request),
        .abort(mdu_abort),
        .hold(pipeline_hold),
        .operation(idex_instruction[14:12]),
        .operand_a(rs1_data),
        .operand_b(rs2_data),
        .ready(mdu_ready),
        .result(mdu_result)
    );

    // For CSR instructions ex_result carries the operand to MEM/WB.
    assign ex_result = csr_enable                     ? (csr_use_imm ? immediate : rs1_data) :
                       mdu_enable                     ? mdu_result :
                       (writeback_select == `WB_PC4) ? idex_pc + 32'd4
                                                     : alu_result;

endmodule
