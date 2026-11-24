`include "rv32i_defs.vh"

module rv32i_core #(
    parameter [31:0] RESET_PC = 32'h00000000
) (
    input  wire        clk,
    input  wire        reset,

    output wire [31:0] instruction_address,
    input  wire [31:0] instruction_read_data,
    input  wire        instruction_access_fault,

    output wire [31:0] data_address,
    output wire [31:0] data_write_data,
    output wire [3:0]  data_write_strobe,
    input  wire [31:0] data_read_data,
    input  wire        data_access_fault,

    output reg         trap_valid,
    output reg  [31:0] trap_cause,
    output reg  [31:0] trap_pc,
    output reg  [31:0] trap_value,

    output wire        trace_valid,
    output wire [31:0] trace_pc,
    output wire [31:0] trace_instruction,
    output wire        trace_rd_write,
    output wire [4:0]  trace_rd_address,
    output wire [31:0] trace_rd_data
);

    reg [31:0] program_counter;

    wire [4:0] rs1_address;
    wire [4:0] rs2_address;
    wire [4:0] rd_address;
    wire [31:0] rs1_data;
    wire [31:0] rs2_data;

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

    wire [31:0] immediate;
    reg  [31:0] alu_operand_a;
    wire [31:0] alu_operand_b;
    wire [31:0] alu_result;

    reg         branch_condition;
    wire        control_flow_taken;
    wire [31:0] direct_target;
    wire [31:0] indirect_target;
    wire [31:0] control_flow_target;
    wire [31:0] next_program_counter;

    reg  [31:0] shifted_load_data;
    reg  [31:0] load_data;
    reg  [31:0] store_data_unqualified;
    reg  [3:0]  store_strobe_unqualified;
    reg  [31:0] writeback_data;

    reg         trap_event;
    reg  [31:0] trap_event_cause;
    reg  [31:0] trap_event_value;

    wire        data_misaligned;
    wire        control_flow_misaligned;
    wire        register_write_commit;

    assign instruction_address = program_counter;
    assign rs1_address = instruction_read_data[19:15];
    assign rs2_address = instruction_read_data[24:20];
    assign rd_address  = instruction_read_data[11:7];

    rv32i_decoder decoder (
        .instruction(instruction_read_data),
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
        .breakpoint(breakpoint)
    );

    rv32i_imm_gen immediate_generator (
        .instruction(instruction_read_data),
        .immediate_select(immediate_select),
        .immediate(immediate)
    );

    always @(*) begin
        case (operand_a_select)
            `OPA_RS1:  alu_operand_a = rs1_data;
            `OPA_PC:   alu_operand_a = program_counter;
            `OPA_ZERO: alu_operand_a = 32'd0;
            default:   alu_operand_a = 32'd0;
        endcase
    end

    assign alu_operand_b = operand_b_is_immediate ? immediate : rs2_data;

    rv32i_alu alu (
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

    assign direct_target = program_counter + immediate;
    assign indirect_target = (rs1_data + immediate) & 32'hfffffffe;
    assign control_flow_taken = jump || jump_register || (branch && branch_condition);
    assign control_flow_target = jump_register ? indirect_target : direct_target;
    assign control_flow_misaligned = control_flow_taken &&
                                     (control_flow_target[1:0] != 2'b00);
    assign next_program_counter = control_flow_taken ? control_flow_target
                                                      : program_counter + 32'd4;

    assign data_address = alu_result;

    always @(*) begin
        case (data_address[1:0])
            2'b00: shifted_load_data = data_read_data;
            2'b01: shifted_load_data = data_read_data >> 8;
            2'b10: shifted_load_data = data_read_data >> 16;
            2'b11: shifted_load_data = data_read_data >> 24;
            default: shifted_load_data = data_read_data;
        endcase

        case (memory_size)
            2'b00: begin
                load_data = memory_unsigned
                          ? {24'd0, shifted_load_data[7:0]}
                          : {{24{shifted_load_data[7]}}, shifted_load_data[7:0]};
            end
            2'b01: begin
                load_data = memory_unsigned
                          ? {16'd0, shifted_load_data[15:0]}
                          : {{16{shifted_load_data[15]}}, shifted_load_data[15:0]};
            end
            default: load_data = shifted_load_data;
        endcase
    end

    always @(*) begin
        store_data_unqualified = 32'd0;
        store_strobe_unqualified = 4'b0000;

        case (memory_size)
            2'b00: begin
                case (data_address[1:0])
                    2'b00: begin
                        store_data_unqualified = {24'd0, rs2_data[7:0]};
                        store_strobe_unqualified = 4'b0001;
                    end
                    2'b01: begin
                        store_data_unqualified = {16'd0, rs2_data[7:0], 8'd0};
                        store_strobe_unqualified = 4'b0010;
                    end
                    2'b10: begin
                        store_data_unqualified = {8'd0, rs2_data[7:0], 16'd0};
                        store_strobe_unqualified = 4'b0100;
                    end
                    2'b11: begin
                        store_data_unqualified = {rs2_data[7:0], 24'd0};
                        store_strobe_unqualified = 4'b1000;
                    end
                    default: begin
                        store_data_unqualified = 32'd0;
                        store_strobe_unqualified = 4'b0000;
                    end
                endcase
            end
            2'b01: begin
                if (data_address[1] == 1'b0) begin
                    store_data_unqualified = {16'd0, rs2_data[15:0]};
                    store_strobe_unqualified = 4'b0011;
                end else begin
                    store_data_unqualified = {rs2_data[15:0], 16'd0};
                    store_strobe_unqualified = 4'b1100;
                end
            end
            2'b10: begin
                store_data_unqualified = rs2_data;
                store_strobe_unqualified = 4'b1111;
            end
            default: begin
                store_data_unqualified = 32'd0;
                store_strobe_unqualified = 4'b0000;
            end
        endcase
    end

    assign data_misaligned = (memory_size == 2'b01 && data_address[0]) ||
                             (memory_size == 2'b10 && (data_address[1:0] != 2'b00));

    always @(*) begin
        case (writeback_select)
            `WB_ALU: writeback_data = alu_result;
            `WB_MEM: writeback_data = load_data;
            `WB_PC4: writeback_data = program_counter + 32'd4;
            default: writeback_data = 32'd0;
        endcase
    end

    always @(*) begin
        trap_event       = 1'b0;
        trap_event_cause = 32'd0;
        trap_event_value = 32'd0;

        if (program_counter[1:0] != 2'b00) begin
            trap_event       = 1'b1;
            trap_event_cause = `CAUSE_INSTR_MISALIGNED;
            trap_event_value = program_counter;
        end else if (instruction_access_fault) begin
            trap_event       = 1'b1;
            trap_event_cause = `CAUSE_INSTR_ACCESS;
            trap_event_value = program_counter;
        end else if (illegal_instruction) begin
            trap_event       = 1'b1;
            trap_event_cause = `CAUSE_ILLEGAL_INSTR;
            trap_event_value = instruction_read_data;
        end else if (breakpoint) begin
            trap_event       = 1'b1;
            trap_event_cause = `CAUSE_BREAKPOINT;
            trap_event_value = program_counter;
        end else if (environment_call) begin
            trap_event       = 1'b1;
            trap_event_cause = `CAUSE_ECALL_U;
            trap_event_value = 32'd0;
        end else if (control_flow_misaligned) begin
            trap_event       = 1'b1;
            trap_event_cause = `CAUSE_INSTR_MISALIGNED;
            trap_event_value = control_flow_target;
        end else if ((memory_read || memory_write) && data_misaligned) begin
            trap_event       = 1'b1;
            trap_event_cause = memory_read ? `CAUSE_LOAD_MISALIGNED
                                           : `CAUSE_STORE_MISALIGNED;
            trap_event_value = data_address;
        end else if ((memory_read || memory_write) && data_access_fault) begin
            trap_event       = 1'b1;
            trap_event_cause = memory_read ? `CAUSE_LOAD_ACCESS
                                           : `CAUSE_STORE_ACCESS;
            trap_event_value = data_address;
        end
    end

    assign register_write_commit = register_write && !reset &&
                                   !trap_valid && !trap_event;

    rv32i_regfile register_file (
        .clk(clk),
        .write_enable(register_write_commit),
        .read_addr_1(rs1_address),
        .read_addr_2(rs2_address),
        .write_addr(rd_address),
        .write_data(writeback_data),
        .read_data_1(rs1_data),
        .read_data_2(rs2_data)
    );

    assign data_write_data = store_data_unqualified;
    assign data_write_strobe = (memory_write && !reset &&
                                !trap_valid && !trap_event)
                             ? store_strobe_unqualified : 4'b0000;

    assign trace_valid       = !reset && !trap_valid && !trap_event;
    assign trace_pc          = program_counter;
    assign trace_instruction = instruction_read_data;
    assign trace_rd_write    = trace_valid && register_write &&
                               (rd_address != 5'd0);
    assign trace_rd_address  = rd_address;
    assign trace_rd_data     = writeback_data;

    always @(posedge clk) begin
        if (reset) begin
            program_counter <= RESET_PC;
            trap_valid      <= 1'b0;
            trap_cause      <= 32'd0;
            trap_pc         <= 32'd0;
            trap_value      <= 32'd0;
        end else if (!trap_valid) begin
            if (trap_event) begin
                trap_valid <= 1'b1;
                trap_cause <= trap_event_cause;
                trap_pc    <= program_counter;
                trap_value <= trap_event_value;
            end else begin
                program_counter <= next_program_counter;
            end
        end
    end

endmodule
