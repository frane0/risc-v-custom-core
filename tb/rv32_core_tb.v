`timescale 1ns/1ps

module rv32_core_tb;

    localparam [31:0] DATA_BASE = 32'h00001000;
    // Last instruction word holds a self-loop so unhandled traps park there.
    localparam [31:0] TRAP_PARK = 32'h000003fc;

    reg clk;
    reg reset;

    wire [31:0] instruction_address;
    wire [31:0] instruction_next_address;
    reg  [31:0] instruction_read_data;
    reg         instruction_access_fault;
    wire [31:0] data_address;
    wire        data_request;
    wire [31:0] data_write_data;
    wire [3:0]  data_write_strobe;
    reg  [31:0] data_read_data;
    wire        data_ready;
    reg         data_access_fault;
    reg  [63:0] time_value;
    reg         software_irq;
    reg         timer_irq;
    reg         external_irq;

    // Bus wait model: every data access is held for data_wait_cycles cycles.
    integer     data_wait_cycles;
    integer     data_wait_count;
    integer     store_count;
    wire        trap_valid;
    wire [31:0] trap_cause;
    wire [31:0] trap_pc;
    wire [31:0] trap_value;
    wire        trace_valid;
    wire [31:0] trace_pc;
    wire [31:0] trace_instruction;
    wire        trace_rd_write;
    wire [4:0]  trace_rd_address;
    wire [31:0] trace_rd_data;

    reg [31:0] instruction_memory [0:255];
    reg [31:0] data_memory [0:255];

    integer i;
    integer instruction_index;
    integer data_read_index;
    integer data_write_index;
    integer error_count;

    rv32_core #(
        .MTVEC_RESET(TRAP_PARK)
    ) dut (
        .clk(clk),
        .reset(reset),
        .instruction_address(instruction_address),
        .instruction_next_address(instruction_next_address),
        .instruction_read_data(instruction_read_data),
        .instruction_ready(1'b1),
        .instruction_access_fault(instruction_access_fault),
        .data_address(data_address),
        .data_request(data_request),
        .data_write_data(data_write_data),
        .data_write_strobe(data_write_strobe),
        .data_read_data(data_read_data),
        .data_ready(data_ready),
        .data_access_fault(data_access_fault),
        .time_value(time_value),
        .software_irq(software_irq),
        .timer_irq(timer_irq),
        .external_irq(external_irq),
        .trap_valid(trap_valid),
        .trap_cause(trap_cause),
        .trap_pc(trap_pc),
        .trap_value(trap_value),
        .trace_valid(trace_valid),
        .trace_pc(trace_pc),
        .trace_instruction(trace_instruction),
        .trace_rd_write(trace_rd_write),
        .trace_rd_address(trace_rd_address),
        .trace_rd_data(trace_rd_data)
    );

    always #5 clk = ~clk;

    always @(*) begin
        instruction_read_data = 32'h00000013;
        instruction_access_fault = 1'b1;
        instruction_index = 0;

        if (instruction_address < 32'h00000400) begin
            instruction_index = instruction_address >> 2;
            instruction_read_data = instruction_memory[instruction_index];
            instruction_access_fault = 1'b0;
        end
    end

    always @(*) begin
        data_read_data = 32'd0;
        data_access_fault = 1'b1;
        data_read_index = 0;

        if ((data_address >= DATA_BASE) &&
            (data_address < (DATA_BASE + 32'h00000400))) begin
            data_read_index = (data_address - DATA_BASE) >> 2;
            data_read_data = data_memory[data_read_index];
            data_access_fault = 1'b0;
        end
    end

    assign data_ready = (data_wait_count >= data_wait_cycles);

    always @(posedge clk) begin
        if (reset || !data_request || data_ready)
            data_wait_count <= 0;
        else
            data_wait_count <= data_wait_count + 1;

        if (data_request && data_ready && (data_write_strobe != 4'b0000))
            store_count <= store_count + 1;
    end

    // Model a device that drops its request once the core takes the interrupt.
    always @(posedge clk) begin
        if (dut.interrupt_take) begin
            software_irq <= 1'b0;
            timer_irq    <= 1'b0;
            external_irq <= 1'b0;
        end
    end

    always @(posedge clk) begin
        if (data_request && data_ready &&
            (data_write_strobe != 4'b0000) &&
            (data_address >= DATA_BASE) &&
            (data_address < (DATA_BASE + 32'h00000400))) begin
            data_write_index = (data_address - DATA_BASE) >> 2;

            if (data_write_strobe[0])
                data_memory[data_write_index][7:0] <= data_write_data[7:0];
            if (data_write_strobe[1])
                data_memory[data_write_index][15:8] <= data_write_data[15:8];
            if (data_write_strobe[2])
                data_memory[data_write_index][23:16] <= data_write_data[23:16];
            if (data_write_strobe[3])
                data_memory[data_write_index][31:24] <= data_write_data[31:24];
        end
    end

    function [31:0] encode_r;
        input [6:0] funct7;
        input [4:0] rs2;
        input [4:0] rs1;
        input [2:0] funct3;
        input [4:0] rd;
        input [6:0] opcode;
        begin
            encode_r = {funct7, rs2, rs1, funct3, rd, opcode};
        end
    endfunction

    function [31:0] encode_i;
        input [11:0] immediate;
        input [4:0] rs1;
        input [2:0] funct3;
        input [4:0] rd;
        input [6:0] opcode;
        begin
            encode_i = {immediate, rs1, funct3, rd, opcode};
        end
    endfunction

    function [31:0] encode_s;
        input [11:0] immediate;
        input [4:0] rs2;
        input [4:0] rs1;
        input [2:0] funct3;
        input [6:0] opcode;
        begin
            encode_s = {immediate[11:5], rs2, rs1, funct3,
                        immediate[4:0], opcode};
        end
    endfunction

    function [31:0] encode_b;
        input [12:0] immediate;
        input [4:0] rs2;
        input [4:0] rs1;
        input [2:0] funct3;
        input [6:0] opcode;
        begin
            encode_b = {immediate[12], immediate[10:5], rs2, rs1,
                        funct3, immediate[4:1], immediate[11], opcode};
        end
    endfunction

    function [31:0] encode_u;
        input [19:0] immediate;
        input [4:0] rd;
        input [6:0] opcode;
        begin
            encode_u = {immediate, rd, opcode};
        end
    endfunction

    function [31:0] encode_j;
        input [20:0] immediate;
        input [4:0] rd;
        input [6:0] opcode;
        begin
            encode_j = {immediate[20], immediate[10:1], immediate[11],
                        immediate[19:12], rd, opcode};
        end
    endfunction

    task clear_memories;
        begin
            for (i = 0; i < 256; i = i + 1) begin
                instruction_memory[i] = 32'h00000013;
                data_memory[i] = 32'd0;
            end
            instruction_memory[TRAP_PARK >> 2] = 32'h0000006f;
        end
    endtask

    task apply_reset;
        begin
            reset = 1'b1;
            repeat (2) @(posedge clk);
            @(negedge clk);
            reset = 1'b0;
        end
    endtask

    task run_cycles;
        input integer count;
        begin
            repeat (count) @(posedge clk);
            @(negedge clk);
        end
    endtask

    task expect_register;
        input [4:0] register_number;
        input [31:0] expected_value;
        input [8*40-1:0] label;
        reg [31:0] actual_value;
        begin
            if (register_number == 5'd0)
                actual_value = 32'd0;
            else
                actual_value = dut.idex_stage.register_file.registers[register_number];

            if (actual_value !== expected_value) begin
                $display("FAIL: %s expected=%h actual=%h",
                         label, expected_value, actual_value);
                error_count = error_count + 1;
            end
        end
    endtask

    task expect_value;
        input [31:0] actual_value;
        input [31:0] expected_value;
        input [8*40-1:0] label;
        begin
            if (actual_value !== expected_value) begin
                $display("FAIL: %s expected=%h actual=%h",
                         label, expected_value, actual_value);
                error_count = error_count + 1;
            end
        end
    endtask

    task expect_difference;
        input [4:0] later_register;
        input [4:0] earlier_register;
        input [31:0] expected_value;
        input [8*40-1:0] label;
        begin
            expect_value(dut.idex_stage.register_file.registers[later_register] -
                         dut.idex_stage.register_file.registers[earlier_register],
                         expected_value, label);
        end
    endtask

    // Three instructions from word `index`: pmpaddr0 = all ones, pmpcfg0 = NAPOT|RWX,
    // so U-mode may access everything.
    task open_pmp_for_user;
        input integer index;
        input [4:0] scratch;
        begin
            instruction_memory[index]     = encode_i(-12'sd1, 5'd0, 3'b000, scratch, 7'b0010011);
            instruction_memory[index + 1] = encode_i(12'h3b0, scratch, 3'b001, 5'd0, 7'b1110011);
            instruction_memory[index + 2] = encode_i(12'h3a0, 5'd31, 3'b101, 5'd0, 7'b1110011);
        end
    endtask

    task expect_trap;
        input [31:0] expected_cause;
        input [31:0] expected_pc;
        input [31:0] expected_value;
        input [8*40-1:0] label;
        begin
            if (trap_valid !== 1'b1) begin
                $display("FAIL: %s trap_valid was not asserted", label);
                error_count = error_count + 1;
            end else begin
                expect_value(trap_cause, expected_cause, label);
                expect_value(trap_pc, expected_pc, label);
                expect_value(trap_value, expected_value, label);
            end
        end
    endtask

    task test_alu_and_upper_immediates;
        begin
            $display("TEST: ALU and upper-immediate instructions");
            clear_memories;

            instruction_memory[0]  = encode_u(20'h12345, 5'd1, 7'b0110111);
            instruction_memory[1]  = encode_i(-12'sd5, 5'd0, 3'b000, 5'd2, 7'b0010011);
            instruction_memory[2]  = encode_i(12'd10, 5'd0, 3'b000, 5'd3, 7'b0010011);
            instruction_memory[3]  = encode_r(7'b0000000, 5'd3, 5'd2, 3'b000, 5'd4, 7'b0110011);
            instruction_memory[4]  = encode_r(7'b0100000, 5'd2, 5'd3, 3'b000, 5'd5, 7'b0110011);
            instruction_memory[5]  = encode_i(12'd2, 5'd0, 3'b000, 5'd6, 7'b0010011);
            instruction_memory[6]  = encode_r(7'b0000000, 5'd6, 5'd3, 3'b001, 5'd7, 7'b0110011);
            instruction_memory[7]  = encode_r(7'b0000000, 5'd3, 5'd2, 3'b010, 5'd8, 7'b0110011);
            instruction_memory[8]  = encode_r(7'b0000000, 5'd3, 5'd2, 3'b011, 5'd9, 7'b0110011);
            instruction_memory[9]  = encode_r(7'b0000000, 5'd3, 5'd2, 3'b100, 5'd10, 7'b0110011);
            instruction_memory[10] = encode_r(7'b0000000, 5'd3, 5'd2, 3'b110, 5'd11, 7'b0110011);
            instruction_memory[11] = encode_r(7'b0000000, 5'd3, 5'd2, 3'b111, 5'd12, 7'b0110011);
            instruction_memory[12] = encode_r(7'b0000000, 5'd6, 5'd2, 3'b101, 5'd13, 7'b0110011);
            instruction_memory[13] = encode_r(7'b0100000, 5'd6, 5'd2, 3'b101, 5'd14, 7'b0110011);
            instruction_memory[14] = encode_i(12'd0, 5'd2, 3'b010, 5'd15, 7'b0010011);
            instruction_memory[15] = encode_i(12'd10, 5'd2, 3'b011, 5'd16, 7'b0010011);
            instruction_memory[16] = encode_i(12'd15, 5'd3, 3'b100, 5'd17, 7'b0010011);
            instruction_memory[17] = encode_i(12'd5, 5'd3, 3'b110, 5'd18, 7'b0010011);
            instruction_memory[18] = encode_i(12'd15, 5'd2, 3'b111, 5'd19, 7'b0010011);
            instruction_memory[19] = encode_i({7'b0000000, 5'd3}, 5'd3, 3'b001, 5'd20, 7'b0010011);
            instruction_memory[20] = encode_i({7'b0000000, 5'd3}, 5'd2, 3'b101, 5'd21, 7'b0010011);
            instruction_memory[21] = encode_i({7'b0100000, 5'd3}, 5'd2, 3'b101, 5'd22, 7'b0010011);
            instruction_memory[22] = encode_u(20'h00001, 5'd23, 7'b0010111);
            instruction_memory[23] = encode_i(12'd1, 5'd0, 3'b000, 5'd0, 7'b0010011);
            instruction_memory[24] = encode_i(12'd0, 5'd0, 3'b000, 5'd24, 7'b0010011);
            instruction_memory[25] = 32'h0000000f;
            instruction_memory[26] = 32'h00000073;

            apply_reset;
            run_cycles(30);

            expect_register(5'd1,  32'h12345000, "LUI");
            expect_register(5'd4,  32'd5,        "ADD");
            expect_register(5'd5,  32'd15,       "SUB");
            expect_register(5'd7,  32'd40,       "SLL");
            expect_register(5'd8,  32'd1,        "SLT");
            expect_register(5'd9,  32'd0,        "SLTU");
            expect_register(5'd10, 32'hfffffff1, "XOR");
            expect_register(5'd11, 32'hfffffffb, "OR");
            expect_register(5'd12, 32'h0000000a, "AND");
            expect_register(5'd13, 32'h3ffffffe, "SRL");
            expect_register(5'd14, 32'hfffffffe, "SRA");
            expect_register(5'd15, 32'd1,        "SLTI");
            expect_register(5'd16, 32'd0,        "SLTIU");
            expect_register(5'd17, 32'd5,        "XORI");
            expect_register(5'd18, 32'd15,       "ORI");
            expect_register(5'd19, 32'd11,       "ANDI");
            expect_register(5'd20, 32'd80,       "SLLI");
            expect_register(5'd21, 32'h1fffffff, "SRLI");
            expect_register(5'd22, 32'hffffffff, "SRAI");
            expect_register(5'd23, 32'h00001058, "AUIPC");
            expect_register(5'd24, 32'd0,        "x0 hardwired zero");
            expect_trap(32'd11, 32'd104, 32'd0, "ECALL");
        end
    endtask

    task test_control_flow;
        begin
            $display("TEST: branches, JAL and JALR");
            clear_memories;

            instruction_memory[0]  = encode_i(12'd1, 5'd0, 3'b000, 5'd1, 7'b0010011);
            instruction_memory[1]  = encode_i(12'd1, 5'd0, 3'b000, 5'd2, 7'b0010011);
            instruction_memory[2]  = encode_i(12'd0, 5'd0, 3'b000, 5'd5, 7'b0010011);
            instruction_memory[3]  = encode_b(13'd8, 5'd2, 5'd1, 3'b000, 7'b1100011);
            instruction_memory[4]  = encode_i(12'd1, 5'd5, 3'b000, 5'd5, 7'b0010011);
            instruction_memory[5]  = encode_b(13'd8, 5'd2, 5'd1, 3'b001, 7'b1100011);
            instruction_memory[6]  = encode_i(12'd2, 5'd5, 3'b000, 5'd5, 7'b0010011);
            instruction_memory[7]  = encode_i(12'd2, 5'd0, 3'b000, 5'd2, 7'b0010011);
            instruction_memory[8]  = encode_b(13'd8, 5'd2, 5'd1, 3'b100, 7'b1100011);
            instruction_memory[9]  = encode_i(12'd4, 5'd5, 3'b000, 5'd5, 7'b0010011);
            instruction_memory[10] = encode_b(13'd8, 5'd1, 5'd2, 3'b101, 7'b1100011);
            instruction_memory[11] = encode_i(12'd8, 5'd5, 3'b000, 5'd5, 7'b0010011);
            instruction_memory[12] = encode_b(13'd8, 5'd2, 5'd1, 3'b110, 7'b1100011);
            instruction_memory[13] = encode_i(12'd16, 5'd5, 3'b000, 5'd5, 7'b0010011);
            instruction_memory[14] = encode_b(13'd8, 5'd1, 5'd2, 3'b111, 7'b1100011);
            instruction_memory[15] = encode_i(12'd32, 5'd5, 3'b000, 5'd5, 7'b0010011);
            instruction_memory[16] = encode_j(21'd8, 5'd16, 7'b1101111);
            instruction_memory[17] = encode_i(12'd64, 5'd5, 3'b000, 5'd5, 7'b0010011);
            instruction_memory[18] = encode_i(12'd84, 5'd0, 3'b000, 5'd18, 7'b0010011);
            instruction_memory[19] = encode_i(12'd0, 5'd18, 3'b000, 5'd19, 7'b1100111);
            instruction_memory[20] = encode_i(12'd128, 5'd5, 3'b000, 5'd5, 7'b0010011);
            instruction_memory[21] = encode_i(12'd256, 5'd5, 3'b000, 5'd5, 7'b0010011);
            instruction_memory[22] = 32'h00000073;

            apply_reset;
            run_cycles(25);

            expect_register(5'd5,  32'd258, "branch and jump path");
            expect_register(5'd16, 32'd68,  "JAL link");
            expect_register(5'd19, 32'd80,  "JALR link");
            expect_trap(32'd11, 32'd88, 32'd0, "control-flow ECALL");
        end
    endtask

    task test_load_store;
        begin
            $display("TEST: byte, halfword and word loads/stores");
            clear_memories;

            instruction_memory[0]  = encode_u(20'h00001, 5'd1, 7'b0110111);
            instruction_memory[1]  = encode_i(-12'sd128, 5'd0, 3'b000, 5'd2, 7'b0010011);
            instruction_memory[2]  = encode_s(12'd0, 5'd2, 5'd1, 3'b000, 7'b0100011);
            instruction_memory[3]  = encode_i(12'd0, 5'd1, 3'b100, 5'd3, 7'b0000011);
            instruction_memory[4]  = encode_i(12'd0, 5'd1, 3'b000, 5'd4, 7'b0000011);
            instruction_memory[5]  = encode_i(12'd127, 5'd0, 3'b000, 5'd2, 7'b0010011);
            instruction_memory[6]  = encode_s(12'd1, 5'd2, 5'd1, 3'b000, 7'b0100011);
            instruction_memory[7]  = encode_i(-12'sd1, 5'd0, 3'b000, 5'd2, 7'b0010011);
            instruction_memory[8]  = encode_s(12'd2, 5'd2, 5'd1, 3'b001, 7'b0100011);
            instruction_memory[9]  = encode_i(12'd2, 5'd1, 3'b101, 5'd5, 7'b0000011);
            instruction_memory[10] = encode_i(12'd2, 5'd1, 3'b001, 5'd6, 7'b0000011);
            instruction_memory[11] = encode_u(20'h89abd, 5'd2, 7'b0110111);
            instruction_memory[12] = encode_i(12'hdef, 5'd2, 3'b000, 5'd2, 7'b0010011);
            instruction_memory[13] = encode_s(12'd4, 5'd2, 5'd1, 3'b010, 7'b0100011);
            instruction_memory[14] = encode_i(12'd4, 5'd1, 3'b010, 5'd7, 7'b0000011);
            instruction_memory[15] = encode_i(12'd1, 5'd1, 3'b000, 5'd8, 7'b0000011);
            instruction_memory[16] = 32'h00000073;

            apply_reset;
            run_cycles(20);

            expect_register(5'd3, 32'h00000080, "LBU");
            expect_register(5'd4, 32'hffffff80, "LB");
            expect_register(5'd5, 32'h0000ffff, "LHU");
            expect_register(5'd6, 32'hffffffff, "LH");
            expect_register(5'd7, 32'h89abcdef, "LW");
            expect_register(5'd8, 32'h0000007f, "byte lane 1");
            expect_value(data_memory[0], 32'hffff7f80, "SB and SH byte lanes");
            expect_value(data_memory[1], 32'h89abcdef, "SW");
            expect_trap(32'd11, 32'd64, 32'd0, "memory ECALL");
        end
    endtask

    task test_traps;
        begin
            $display("TEST: exception and access-fault traps");

            clear_memories;
            instruction_memory[0] = 32'h00000013;
            instruction_memory[1] = 32'h00100073;
            apply_reset;
            run_cycles(5);
            expect_trap(32'd3, 32'd4, 32'd4, "EBREAK");

            clear_memories;
            instruction_memory[0] = 32'hffffffff;
            apply_reset;
            run_cycles(4);
            expect_trap(32'd2, 32'd0, 32'hffffffff, "illegal instruction");

            clear_memories;
            instruction_memory[0] = encode_j(21'd2, 5'd0, 7'b1101111);
            apply_reset;
            run_cycles(4);
            expect_trap(32'd0, 32'd0, 32'd2, "instruction misaligned");

            clear_memories;
            instruction_memory[0] = encode_u(20'h00001, 5'd1, 7'b0110111);
            instruction_memory[1] = encode_i(12'd1, 5'd1, 3'b000, 5'd1, 7'b0010011);
            instruction_memory[2] = encode_i(12'd0, 5'd1, 3'b010, 5'd2, 7'b0000011);
            apply_reset;
            run_cycles(6);
            expect_trap(32'd4, 32'd8, 32'h00001001, "load misaligned");

            clear_memories;
            instruction_memory[0] = encode_u(20'h00001, 5'd1, 7'b0110111);
            instruction_memory[1] = encode_i(12'd2, 5'd1, 3'b000, 5'd1, 7'b0010011);
            instruction_memory[2] = encode_s(12'd0, 5'd0, 5'd1, 3'b010, 7'b0100011);
            apply_reset;
            run_cycles(6);
            expect_trap(32'd6, 32'd8, 32'h00001002, "store misaligned");

            clear_memories;
            instruction_memory[0] = encode_u(20'h00002, 5'd1, 7'b0110111);
            instruction_memory[1] = encode_i(12'd0, 5'd1, 3'b010, 5'd2, 7'b0000011);
            apply_reset;
            run_cycles(5);
            expect_trap(32'd5, 32'd4, 32'h00002000, "load access fault");

            clear_memories;
            instruction_memory[0] = encode_u(20'h00002, 5'd1, 7'b0110111);
            instruction_memory[1] = encode_s(12'd0, 5'd0, 5'd1, 3'b010, 7'b0100011);
            apply_reset;
            run_cycles(5);
            expect_trap(32'd7, 32'd4, 32'h00002000, "store access fault");

            clear_memories;
            instruction_memory[0] = encode_j(21'd1024, 5'd0, 7'b1101111);
            apply_reset;
            run_cycles(5);
            expect_trap(32'd1, 32'd1024, 32'd1024, "instruction access fault");

            clear_memories;
            instruction_memory[0] = encode_i(12'hf11, 5'd0, 3'b001, 5'd0, 7'b1110011);
            apply_reset;
            run_cycles(4);
            expect_trap(32'd2, 32'd0, instruction_memory[0], "CSRRW to read-only CSR");

            clear_memories;
            instruction_memory[0] = encode_i(12'hf11, 5'd2, 3'b010, 5'd1, 7'b1110011);
            apply_reset;
            run_cycles(4);
            expect_trap(32'd2, 32'd0, instruction_memory[0], "CSRRS rs1!=x0 to read-only");

            clear_memories;
            instruction_memory[0] = encode_i(12'h7c0, 5'd0, 3'b010, 5'd1, 7'b1110011);
            apply_reset;
            run_cycles(4);
            expect_trap(32'd2, 32'd0, instruction_memory[0], "nonexistent CSR");
        end
    endtask

    task test_zicsr_and_mret;
        reg [31:0] illegal_csr_access;
        begin
            $display("TEST: Zicsr, trap handler, MRET and U-mode");
            clear_memories;

            illegal_csr_access = encode_i(12'h340, 5'd0, 3'b010, 5'd16, 7'b1110011);

            instruction_memory[0]  = encode_i(12'd0, 5'd0, 3'b000, 5'd16, 7'b0010011);
            instruction_memory[1]  = encode_i(12'd0, 5'd0, 3'b000, 5'd20, 7'b0010011);
            instruction_memory[2]  = encode_i(12'd0, 5'd0, 3'b000, 5'd21, 7'b0010011);
            instruction_memory[3]  = encode_i(12'd0, 5'd0, 3'b000, 5'd26, 7'b0010011);
            instruction_memory[4]  = encode_i(12'd0, 5'd0, 3'b000, 5'd28, 7'b0010011);
            instruction_memory[5]  = encode_i(12'd0, 5'd0, 3'b000, 5'd29, 7'b0010011);

            // CSR read-modify-write forms on mscratch
            instruction_memory[6]  = encode_i(12'h123, 5'd0, 3'b000, 5'd1, 7'b0010011);
            instruction_memory[7]  = encode_i(12'h340, 5'd1, 3'b001, 5'd2, 7'b1110011);  // csrrw  x2, mscratch, x1
            instruction_memory[8]  = encode_i(12'h340, 5'd4, 3'b110, 5'd3, 7'b1110011);  // csrrsi x3, mscratch, 4
            instruction_memory[9]  = encode_i(12'h340, 5'd3, 3'b111, 5'd4, 7'b1110011);  // csrrci x4, mscratch, 3
            instruction_memory[10] = encode_i(12'h0f0, 5'd0, 3'b000, 5'd5, 7'b0010011);
            instruction_memory[11] = encode_i(12'h340, 5'd5, 3'b010, 5'd6, 7'b1110011);  // csrrs  x6, mscratch, x5
            instruction_memory[12] = encode_i(12'h340, 5'd5, 3'b011, 5'd7, 7'b1110011);  // csrrc  x7, mscratch, x5
            instruction_memory[13] = encode_i(12'h340, 5'd0, 3'b010, 5'd8, 7'b1110011);  // csrr   x8, mscratch
            instruction_memory[14] = encode_i(12'd1, 5'd8, 3'b000, 5'd9, 7'b0010011);    // CSR result forwarding
            instruction_memory[15] = encode_i(12'hf11, 5'd0, 3'b010, 5'd10, 7'b1110011); // read-only CSR, no write

            // Install the handler and take an M-mode ECALL
            instruction_memory[16] = encode_i(12'd192, 5'd0, 3'b000, 5'd12, 7'b0010011);
            instruction_memory[17] = encode_i(12'h305, 5'd12, 3'b001, 5'd0, 7'b1110011); // csrw mtvec, x12
            instruction_memory[18] = 32'h00000073;
            instruction_memory[19] = encode_i(12'd1, 5'd0, 3'b000, 5'd13, 7'b0010011);

            // Drop to U-mode at word 32
            instruction_memory[20] = encode_i(12'd3, 5'd0, 3'b000, 5'd15, 7'b0010011);
            instruction_memory[21] = encode_i({7'b0000000, 5'd11}, 5'd15, 3'b001, 5'd15, 7'b0010011);
            instruction_memory[22] = encode_i(12'h300, 5'd15, 3'b011, 5'd0, 7'b1110011); // clear mstatus.MPP
            open_pmp_for_user(23, 5'd31);
            instruction_memory[26] = encode_i(12'd128, 5'd0, 3'b000, 5'd14, 7'b0010011);
            instruction_memory[27] = encode_i(12'h341, 5'd14, 3'b001, 5'd0, 7'b1110011); // csrw mepc, x14
            instruction_memory[28] = 32'h30200073;                                         // mret
            instruction_memory[29] = encode_i(12'd1, 5'd0, 3'b000, 5'd20, 7'b0010011);   // must be flushed
            instruction_memory[30] = encode_i(12'd1, 5'd0, 3'b000, 5'd21, 7'b0010011);   // must be flushed

            // U-mode code
            instruction_memory[32] = illegal_csr_access;
            instruction_memory[33] = 32'h00000073;
            instruction_memory[34] = encode_i(12'h055, 5'd0, 3'b000, 5'd17, 7'b0010011);
            instruction_memory[35] = 32'h0000006f;

            // Trap handler at word 48: log mcause/mtval/mstatus, skip the trapping instruction
            instruction_memory[48] = encode_i(12'h342, 5'd0, 3'b010, 5'd24, 7'b1110011);
            instruction_memory[49] = encode_i({7'b0000000, 5'd4}, 5'd26, 3'b001, 5'd26, 7'b0010011);
            instruction_memory[50] = encode_r(7'b0000000, 5'd24, 5'd26, 3'b110, 5'd26, 7'b0110011);
            instruction_memory[51] = encode_i(12'h343, 5'd0, 3'b010, 5'd27, 7'b1110011);
            instruction_memory[52] = encode_r(7'b0000000, 5'd27, 5'd28, 3'b000, 5'd28, 7'b0110011);
            instruction_memory[53] = encode_i(12'h300, 5'd0, 3'b010, 5'd30, 7'b1110011);
            instruction_memory[54] = encode_r(7'b0000000, 5'd30, 5'd29, 3'b110, 5'd29, 7'b0110011);
            instruction_memory[55] = encode_i(12'h341, 5'd0, 3'b010, 5'd25, 7'b1110011);
            instruction_memory[56] = encode_i(12'd4, 5'd25, 3'b000, 5'd25, 7'b0010011);
            instruction_memory[57] = encode_i(12'h341, 5'd25, 3'b001, 5'd0, 7'b1110011); // csrw mepc, x25
            instruction_memory[58] = 32'h30200073;                                         // mret

            apply_reset;
            run_cycles(150);

            expect_register(5'd2,  32'h00000000, "CSRRW old value");
            expect_register(5'd3,  32'h00000123, "CSRRSI old value");
            expect_register(5'd4,  32'h00000127, "CSRRCI old value");
            expect_register(5'd6,  32'h00000124, "CSRRS old value");
            expect_register(5'd7,  32'h000001f4, "CSRRC old value");
            expect_register(5'd8,  32'h00000104, "CSRR after CSRRC");
            expect_register(5'd9,  32'h00000105, "CSR read forwarding");
            expect_register(5'd10, 32'h00000000, "read-only CSR read");
            expect_register(5'd13, 32'd1,        "return from M ECALL");
            expect_register(5'd16, 32'd0,        "illegal CSR read no rd write");
            expect_register(5'd17, 32'h00000055, "U-mode after ECALL");
            expect_register(5'd20, 32'd0,        "MRET flush slot 1");
            expect_register(5'd21, 32'd0,        "MRET flush slot 2");
            expect_register(5'd24, 32'd8,        "U-mode ECALL cause");
            expect_register(5'd25, 32'd136,      "handler mepc+4");
            expect_register(5'd26, 32'h00000b28, "mcause sequence");
            expect_register(5'd28, illegal_csr_access, "illegal CSR mtval");
            expect_register(5'd29, 32'h00001880, "mstatus MPP/MPIE on entry");
            expect_value(dut.csr_file.mscratch_reg, 32'h00000104, "mscratch");
            expect_value({30'd0, dut.csr_file.privilege_mode}, 32'd0, "final U-mode");
            expect_trap(32'd11, 32'd72, 32'd0, "first trap is M ECALL");
        end
    endtask

    task test_m_extension;
        begin
            $display("TEST: M extension multiply/divide");
            clear_memories;

            instruction_memory[0]  = encode_i(12'd0, 5'd0, 3'b000, 5'd26, 7'b0010011);
            instruction_memory[1]  = encode_i(-12'sd7, 5'd0, 3'b000, 5'd1, 7'b0010011);
            instruction_memory[2]  = encode_i(12'd3, 5'd0, 3'b000, 5'd2, 7'b0010011);
            instruction_memory[3]  = encode_r(7'b0000001, 5'd2, 5'd1, 3'b000, 5'd3, 7'b0110011);   // mul
            instruction_memory[4]  = encode_r(7'b0000001, 5'd2, 5'd1, 3'b001, 5'd4, 7'b0110011);   // mulh
            instruction_memory[5]  = encode_r(7'b0000001, 5'd2, 5'd1, 3'b011, 5'd5, 7'b0110011);   // mulhu
            instruction_memory[6]  = encode_r(7'b0000001, 5'd2, 5'd1, 3'b010, 5'd6, 7'b0110011);   // mulhsu
            instruction_memory[7]  = encode_r(7'b0000001, 5'd2, 5'd1, 3'b100, 5'd7, 7'b0110011);   // div
            instruction_memory[8]  = encode_r(7'b0000001, 5'd2, 5'd1, 3'b110, 5'd8, 7'b0110011);   // rem
            instruction_memory[9]  = encode_r(7'b0000001, 5'd2, 5'd1, 3'b101, 5'd9, 7'b0110011);   // divu
            instruction_memory[10] = encode_r(7'b0000001, 5'd1, 5'd2, 3'b111, 5'd10, 7'b0110011);  // remu
            instruction_memory[11] = encode_r(7'b0000001, 5'd0, 5'd1, 3'b100, 5'd11, 7'b0110011);  // div by 0
            instruction_memory[12] = encode_r(7'b0000001, 5'd0, 5'd2, 3'b101, 5'd12, 7'b0110011);  // divu by 0
            instruction_memory[13] = encode_r(7'b0000001, 5'd0, 5'd1, 3'b110, 5'd13, 7'b0110011);  // rem by 0
            instruction_memory[14] = encode_r(7'b0000001, 5'd0, 5'd2, 3'b111, 5'd14, 7'b0110011);  // remu by 0
            instruction_memory[15] = encode_u(20'h80000, 5'd15, 7'b0110111);
            instruction_memory[16] = encode_i(-12'sd1, 5'd0, 3'b000, 5'd16, 7'b0010011);
            instruction_memory[17] = encode_r(7'b0000001, 5'd16, 5'd15, 3'b100, 5'd17, 7'b0110011); // div overflow
            instruction_memory[18] = encode_r(7'b0000001, 5'd16, 5'd15, 3'b110, 5'd18, 7'b0110011); // rem overflow
            instruction_memory[19] = encode_r(7'b0000001, 5'd15, 5'd16, 3'b010, 5'd19, 7'b0110011); // mulhsu
            instruction_memory[20] = encode_r(7'b0000001, 5'd16, 5'd16, 3'b011, 5'd20, 7'b0110011); // mulhu
            instruction_memory[21] = encode_r(7'b0000001, 5'd16, 5'd16, 3'b000, 5'd21, 7'b0110011); // mul
            instruction_memory[22] = encode_r(7'b0000001, 5'd15, 5'd15, 3'b001, 5'd22, 7'b0110011); // mulh
            instruction_memory[23] = encode_r(7'b0000001, 5'd2, 5'd2, 3'b000, 5'd23, 7'b0110011);   // mul
            instruction_memory[24] = encode_r(7'b0000001, 5'd2, 5'd23, 3'b100, 5'd24, 7'b0110011);  // div on mul result
            instruction_memory[25] = encode_i(12'd100, 5'd24, 3'b000, 5'd25, 7'b0010011);
            instruction_memory[26] = 32'h00000073;
            instruction_memory[27] = encode_r(7'b0000001, 5'd2, 5'd1, 3'b100, 5'd26, 7'b0110011);  // flushed by ECALL

            apply_reset;
            run_cycles(600);

            expect_register(5'd3,  32'hffffffeb, "MUL");
            expect_register(5'd4,  32'hffffffff, "MULH");
            expect_register(5'd5,  32'h00000002, "MULHU");
            expect_register(5'd6,  32'hffffffff, "MULHSU");
            expect_register(5'd7,  32'hfffffffe, "DIV");
            expect_register(5'd8,  32'hffffffff, "REM");
            expect_register(5'd9,  32'h55555553, "DIVU");
            expect_register(5'd10, 32'h00000003, "REMU");
            expect_register(5'd11, 32'hffffffff, "DIV by zero");
            expect_register(5'd12, 32'hffffffff, "DIVU by zero");
            expect_register(5'd13, 32'hfffffff9, "REM by zero");
            expect_register(5'd14, 32'h00000003, "REMU by zero");
            expect_register(5'd17, 32'h80000000, "DIV overflow");
            expect_register(5'd18, 32'h00000000, "REM overflow");
            expect_register(5'd19, 32'hffffffff, "MULHSU -1 x 2^31");
            expect_register(5'd20, 32'hfffffffe, "MULHU max x max");
            expect_register(5'd21, 32'h00000001, "MUL -1 x -1");
            expect_register(5'd22, 32'h40000000, "MULH min x min");
            expect_register(5'd23, 32'd9,        "MUL back-to-back");
            expect_register(5'd24, 32'd3,        "DIV on MUL result");
            expect_register(5'd25, 32'd103,      "ALU on DIV result");
            expect_register(5'd26, 32'd0,        "DIV after ECALL aborted");
            expect_value({30'd0, dut.idex_stage.mdu.state}, 32'd0, "MDU idle after abort");
            expect_trap(32'd11, 32'd104, 32'd0, "M-extension ECALL");
        end
    endtask

    task test_zicntr;
        reg [31:0] user_hpm_read;
        begin
            $display("TEST: Zicntr counters, mcounteren and mcountinhibit");

            // Counting, time and the M-mode views of the counters
            clear_memories;
            instruction_memory[0]  = encode_i(12'hc00, 5'd0, 3'b010, 5'd1, 7'b1110011);  // rdcycle x1
            instruction_memory[1]  = encode_i(12'hc00, 5'd0, 3'b010, 5'd2, 7'b1110011);  // rdcycle x2
            instruction_memory[5]  = encode_i(12'hc00, 5'd0, 3'b010, 5'd3, 7'b1110011);  // rdcycle x3 after 3 NOPs
            instruction_memory[6]  = encode_i(12'hc02, 5'd0, 3'b010, 5'd4, 7'b1110011);  // rdinstret x4
            instruction_memory[7]  = encode_i(12'hc02, 5'd0, 3'b010, 5'd5, 7'b1110011);  // rdinstret x5
            instruction_memory[8]  = encode_b(13'd8, 5'd0, 5'd0, 3'b000, 7'b1100011);    // beq skips word 9
            instruction_memory[9]  = encode_i(12'd1, 5'd0, 3'b000, 5'd31, 7'b0010011);
            instruction_memory[10] = encode_i(12'hc02, 5'd0, 3'b010, 5'd6, 7'b1110011);  // rdinstret x6
            instruction_memory[11] = encode_i(12'hc01, 5'd0, 3'b010, 5'd7, 7'b1110011);  // rdtime x7
            instruction_memory[12] = encode_i(12'hc81, 5'd0, 3'b010, 5'd8, 7'b1110011);  // rdtimeh x8
            instruction_memory[13] = encode_i(12'hb00, 5'd0, 3'b010, 5'd9, 7'b1110011);  // csrr x9, mcycle
            instruction_memory[14] = encode_i(12'hb02, 5'd0, 3'b010, 5'd10, 7'b1110011); // csrr x10, minstret
            instruction_memory[15] = 32'h00000073;

            apply_reset;
            run_cycles(30);

            expect_difference(5'd2, 5'd1, 32'd1,  "back-to-back rdcycle");
            expect_difference(5'd3, 5'd2, 32'd4,  "rdcycle across NOPs");
            expect_difference(5'd5, 5'd4, 32'd1,  "back-to-back rdinstret");
            expect_difference(5'd6, 5'd5, 32'd2,  "rdinstret skips flushed slot");
            expect_register(5'd7, 32'h9abcdef0,   "rdtime");
            expect_register(5'd8, 32'h12345678,   "rdtimeh");
            expect_difference(5'd9, 5'd1, 32'd13, "mcycle counts bubbles");
            expect_difference(5'd10, 5'd4, 32'd7, "minstret counts retired only");
            expect_trap(32'd11, 32'd60, 32'd0, "counter program ECALL");

            // Counter writes, carry into the high half, mcountinhibit, HPM stubs
            clear_memories;
            instruction_memory[0]  = encode_u(20'h12345, 5'd9, 7'b0110111);
            instruction_memory[1]  = encode_i(12'hb02, 5'd9, 3'b001, 5'd0, 7'b1110011);  // csrw minstret, x9
            instruction_memory[2]  = encode_i(12'hb02, 5'd0, 3'b010, 5'd10, 7'b1110011); // csrr x10, minstret
            instruction_memory[3]  = encode_i(12'hb82, 5'd9, 3'b001, 5'd0, 7'b1110011);  // csrw minstreth, x9
            instruction_memory[4]  = encode_i(12'hb82, 5'd0, 3'b010, 5'd11, 7'b1110011); // csrr x11, minstreth
            instruction_memory[5]  = encode_i(12'hb02, 5'd0, 3'b010, 5'd12, 7'b1110011); // csrr x12, minstret
            instruction_memory[6]  = encode_i(-12'sd16, 5'd0, 3'b000, 5'd13, 7'b0010011);
            instruction_memory[7]  = encode_i(12'hb80, 5'd0, 3'b001, 5'd0, 7'b1110011);  // csrw mcycleh, x0
            instruction_memory[8]  = encode_i(12'hb00, 5'd13, 3'b001, 5'd0, 7'b1110011); // csrw mcycle, x13
            // words 9-24 are NOPs while mcycle crosses 2^32
            instruction_memory[25] = encode_i(12'hb80, 5'd0, 3'b010, 5'd14, 7'b1110011); // csrr x14, mcycleh
            instruction_memory[26] = encode_i(12'hb00, 5'd0, 3'b010, 5'd15, 7'b1110011); // csrr x15, mcycle
            instruction_memory[27] = encode_i(12'h320, 5'd5, 3'b101, 5'd0, 7'b1110011);  // csrwi mcountinhibit, 5
            instruction_memory[28] = encode_i(12'hb00, 5'd0, 3'b010, 5'd16, 7'b1110011);
            instruction_memory[30] = encode_i(12'hb00, 5'd0, 3'b010, 5'd17, 7'b1110011);
            instruction_memory[31] = encode_i(12'hb02, 5'd0, 3'b010, 5'd18, 7'b1110011);
            instruction_memory[32] = encode_i(12'hb02, 5'd0, 3'b010, 5'd19, 7'b1110011);
            instruction_memory[33] = encode_i(12'h320, 5'd0, 3'b010, 5'd20, 7'b1110011);
            instruction_memory[34] = encode_i(12'h320, 5'd2, 3'b101, 5'd0, 7'b1110011);  // csrwi mcountinhibit, 2 (TM)
            instruction_memory[35] = encode_i(12'h320, 5'd0, 3'b010, 5'd21, 7'b1110011);
            instruction_memory[36] = encode_i(12'hb00, 5'd0, 3'b010, 5'd22, 7'b1110011);
            instruction_memory[37] = encode_i(12'hb03, 5'd0, 3'b010, 5'd23, 7'b1110011); // mhpmcounter3
            instruction_memory[38] = encode_i(12'h323, 5'd0, 3'b010, 5'd24, 7'b1110011); // mhpmevent3
            instruction_memory[39] = encode_i(12'hb03, 5'd9, 3'b001, 5'd25, 7'b1110011); // csrrw x25, mhpmcounter3, x9
            instruction_memory[40] = 32'h00000073;

            apply_reset;
            run_cycles(50);

            expect_register(5'd10, 32'h12345000, "minstret write wins");
            expect_register(5'd11, 32'h12345000, "minstreth write");
            expect_register(5'd12, 32'h12345002, "minstret low kept");
            expect_register(5'd14, 32'd1,        "mcycle carry into mcycleh");
            expect_register(5'd15, 32'd1,        "mcycle after wrap");
            expect_difference(5'd17, 5'd16, 32'd0, "mcycle inhibited");
            expect_difference(5'd19, 5'd18, 32'd0, "minstret inhibited");
            expect_register(5'd20, 32'd5,        "mcountinhibit CY|IR");
            expect_register(5'd21, 32'd0,        "mcountinhibit TM is zero");
            expect_difference(5'd22, 5'd17, 32'd1, "mcycle resumes");
            expect_register(5'd23, 32'd0,        "mhpmcounter3 reads zero");
            expect_register(5'd24, 32'd0,        "mhpmevent3 reads zero");
            expect_register(5'd25, 32'd0,        "mhpmcounter3 write ignored");
            expect_trap(32'd11, 32'd160, 32'd0, "counter write ECALL");

            // mcounteren = 0: every user counter read traps; ECALL does not retire
            clear_memories;
            instruction_memory[0]  = encode_i(12'd0, 5'd0, 3'b000, 5'd26, 7'b0010011);
            instruction_memory[1]  = encode_i(12'h055, 5'd0, 3'b000, 5'd1, 7'b0010011);
            instruction_memory[2]  = encode_i(12'h055, 5'd0, 3'b000, 5'd2, 7'b0010011);
            instruction_memory[3]  = encode_i(12'h055, 5'd0, 3'b000, 5'd3, 7'b0010011);
            instruction_memory[4]  = encode_i(12'h055, 5'd0, 3'b000, 5'd4, 7'b0010011);
            instruction_memory[5]  = encode_i(12'd192, 5'd0, 3'b000, 5'd12, 7'b0010011);
            instruction_memory[6]  = encode_i(12'h305, 5'd12, 3'b001, 5'd0, 7'b1110011); // csrw mtvec, x12
            instruction_memory[7]  = encode_i(12'hc00, 5'd0, 3'b001, 5'd0, 7'b1110011);  // csrw cycle, x0 (illegal)
            instruction_memory[8]  = encode_i(12'hc02, 5'd0, 3'b010, 5'd15, 7'b1110011); // rdinstret x15
            instruction_memory[9]  = 32'h00000073;
            instruction_memory[10] = encode_i(12'hc02, 5'd0, 3'b010, 5'd16, 7'b1110011); // rdinstret x16
            instruction_memory[11] = encode_i(12'd3, 5'd0, 3'b000, 5'd20, 7'b0010011);
            instruction_memory[12] = encode_i({7'b0000000, 5'd11}, 5'd20, 3'b001, 5'd20, 7'b0010011);
            instruction_memory[13] = encode_i(12'h300, 5'd20, 3'b011, 5'd0, 7'b1110011); // clear mstatus.MPP
            open_pmp_for_user(14, 5'd31);
            instruction_memory[17] = encode_i(12'd128, 5'd0, 3'b000, 5'd14, 7'b0010011);
            instruction_memory[18] = encode_i(12'h341, 5'd14, 3'b001, 5'd0, 7'b1110011); // csrw mepc, x14
            instruction_memory[19] = 32'h30200073;                                         // mret

            // U-mode code at word 32
            instruction_memory[32] = encode_i(12'hc00, 5'd0, 3'b010, 5'd1, 7'b1110011);  // rdcycle
            instruction_memory[33] = encode_i(12'hc03, 5'd0, 3'b010, 5'd2, 7'b1110011);  // hpmcounter3
            instruction_memory[34] = encode_i(12'hc01, 5'd0, 3'b010, 5'd3, 7'b1110011);  // rdtime
            instruction_memory[35] = encode_i(12'hc82, 5'd0, 3'b010, 5'd4, 7'b1110011);  // rdinstreth
            instruction_memory[36] = 32'h00000073;
            instruction_memory[37] = 32'h0000006f;

            // Trap handler at word 48: log mcause nibbles in x26, skip the trapping instruction
            instruction_memory[48] = encode_i(12'h342, 5'd0, 3'b010, 5'd24, 7'b1110011);
            instruction_memory[49] = encode_i({7'b0000000, 5'd4}, 5'd26, 3'b001, 5'd26, 7'b0010011);
            instruction_memory[50] = encode_r(7'b0000000, 5'd24, 5'd26, 3'b110, 5'd26, 7'b0110011);
            instruction_memory[51] = encode_i(12'h341, 5'd0, 3'b010, 5'd25, 7'b1110011);
            instruction_memory[52] = encode_i(12'd4, 5'd25, 3'b000, 5'd25, 7'b0010011);
            instruction_memory[53] = encode_i(12'h341, 5'd25, 3'b001, 5'd0, 7'b1110011);
            instruction_memory[54] = 32'h30200073;

            apply_reset;
            run_cycles(150);

            expect_register(5'd1,  32'h00000055, "U rdcycle blocked");
            expect_register(5'd2,  32'h00000055, "U hpmcounter3 blocked");
            expect_register(5'd3,  32'h00000055, "U rdtime blocked");
            expect_register(5'd4,  32'h00000055, "U rdinstreth blocked");
            expect_difference(5'd16, 5'd15, 32'd8, "ECALL does not retire");
            expect_register(5'd26, 32'h02b22228, "counter mcause sequence");
            expect_value({30'd0, dut.csr_file.privilege_mode}, 32'd0, "parked in U-mode");
            expect_trap(32'd2, 32'd28, instruction_memory[7], "csrw cycle is illegal");

            // mcounteren = CY|TM|IR: user reads work, hpmcounter3 still traps
            clear_memories;
            user_hpm_read = encode_i(12'hc03, 5'd0, 3'b010, 5'd7, 7'b1110011);
            instruction_memory[0]  = encode_i(12'd7, 5'd0, 3'b000, 5'd12, 7'b0010011);
            instruction_memory[1]  = encode_i(12'h306, 5'd12, 3'b001, 5'd0, 7'b1110011); // csrw mcounteren, x12
            instruction_memory[2]  = encode_i(12'h306, 5'd0, 3'b010, 5'd13, 7'b1110011);
            instruction_memory[3]  = encode_i(-12'sd1, 5'd0, 3'b000, 5'd12, 7'b0010011);
            instruction_memory[4]  = encode_i(12'h306, 5'd12, 3'b001, 5'd0, 7'b1110011); // WARL: only bits 2:0
            instruction_memory[5]  = encode_i(12'h306, 5'd0, 3'b010, 5'd14, 7'b1110011);
            instruction_memory[6]  = encode_i(12'd3, 5'd0, 3'b000, 5'd20, 7'b0010011);
            instruction_memory[7]  = encode_i({7'b0000000, 5'd11}, 5'd20, 3'b001, 5'd20, 7'b0010011);
            instruction_memory[8]  = encode_i(12'h300, 5'd20, 3'b011, 5'd0, 7'b1110011);
            open_pmp_for_user(9, 5'd31);
            instruction_memory[12] = encode_i(12'd128, 5'd0, 3'b000, 5'd11, 7'b0010011);
            instruction_memory[13] = encode_i(12'h341, 5'd11, 3'b001, 5'd0, 7'b1110011);
            instruction_memory[14] = 32'h30200073;

            instruction_memory[32] = encode_i(12'hc00, 5'd0, 3'b010, 5'd1, 7'b1110011);  // rdcycle
            instruction_memory[33] = encode_i(12'hc00, 5'd0, 3'b010, 5'd2, 7'b1110011);  // rdcycle
            instruction_memory[34] = encode_i(12'hc02, 5'd0, 3'b010, 5'd3, 7'b1110011);  // rdinstret
            instruction_memory[35] = encode_i(12'hc81, 5'd0, 3'b010, 5'd4, 7'b1110011);  // rdtimeh
            instruction_memory[36] = encode_i(12'hc80, 5'd0, 3'b010, 5'd5, 7'b1110011);  // rdcycleh
            instruction_memory[37] = encode_i(12'hc82, 5'd0, 3'b010, 5'd6, 7'b1110011);  // rdinstreth
            instruction_memory[38] = user_hpm_read;

            apply_reset;
            run_cycles(40);

            expect_register(5'd13, 32'd7,        "mcounteren write");
            expect_register(5'd14, 32'd7,        "mcounteren WARL");
            expect_difference(5'd2, 5'd1, 32'd1, "U rdcycle allowed");
            expect_register(5'd3,  32'd17,       "U rdinstret value");
            expect_register(5'd4,  32'h12345678, "U rdtimeh allowed");
            expect_register(5'd5,  32'd0,        "U rdcycleh allowed");
            expect_register(5'd6,  32'd0,        "U rdinstreth allowed");
            expect_trap(32'd2, 32'd152, user_hpm_read, "U hpmcounter3 still illegal");
        end
    endtask

    // Handler at word 48: mcause nibbles into x26, sum of mtval into x28,
    // then resume after the trapping instruction.
    task write_logging_handler;
        begin
            instruction_memory[48] = encode_i(12'h342, 5'd0, 3'b010, 5'd24, 7'b1110011);
            instruction_memory[49] = encode_i({7'b0000000, 5'd4}, 5'd26, 3'b001, 5'd26, 7'b0010011);
            instruction_memory[50] = encode_r(7'b0000000, 5'd24, 5'd26, 3'b110, 5'd26, 7'b0110011);
            instruction_memory[51] = encode_i(12'h343, 5'd0, 3'b010, 5'd27, 7'b1110011);
            instruction_memory[52] = encode_r(7'b0000000, 5'd27, 5'd28, 3'b000, 5'd28, 7'b0110011);
            instruction_memory[53] = encode_i(12'h341, 5'd0, 3'b010, 5'd25, 7'b1110011);
            instruction_memory[54] = encode_i(12'd4, 5'd25, 3'b000, 5'd25, 7'b0010011);
            instruction_memory[55] = encode_i(12'h341, 5'd25, 3'b001, 5'd0, 7'b1110011);
            instruction_memory[56] = 32'h30200073;
        end
    endtask

    // Handler at word 48: low mcause nibbles into x26, last mcause in x24.
    // Exceptions resume at mepc+4, interrupts at mepc.
    task write_interrupt_handler;
        begin
            instruction_memory[48] = encode_i(12'h342, 5'd0, 3'b010, 5'd24, 7'b1110011);
            instruction_memory[49] = encode_i({7'b0000000, 5'd4}, 5'd26, 3'b001, 5'd26, 7'b0010011);
            instruction_memory[50] = encode_i(12'd15, 5'd24, 3'b111, 5'd27, 7'b0010011);
            instruction_memory[51] = encode_r(7'b0000000, 5'd27, 5'd26, 3'b110, 5'd26, 7'b0110011);
            instruction_memory[52] = encode_i(12'h341, 5'd0, 3'b010, 5'd25, 7'b1110011);
            instruction_memory[53] = encode_b(13'd8, 5'd0, 5'd24, 3'b100, 7'b1100011);  // blt x24, x0
            instruction_memory[54] = encode_i(12'd4, 5'd25, 3'b000, 5'd25, 7'b0010011);
            instruction_memory[55] = encode_i(12'h341, 5'd25, 3'b001, 5'd0, 7'b1110011);
            instruction_memory[56] = 32'h30200073;
        end
    endtask

    // Words 0-6: clear x26/x9, mtvec = handler, mie = mie_value, and
    // optionally set mstatus.MIE.
    task write_interrupt_setup;
        input [11:0] mie_value;
        input        enable_mie;
        begin
            instruction_memory[0] = encode_i(12'd0, 5'd0, 3'b000, 5'd26, 7'b0010011);
            instruction_memory[1] = encode_i(12'd0, 5'd0, 3'b000, 5'd9, 7'b0010011);
            instruction_memory[2] = encode_i(12'd192, 5'd0, 3'b000, 5'd12, 7'b0010011);
            instruction_memory[3] = encode_i(12'h305, 5'd12, 3'b001, 5'd0, 7'b1110011);
            instruction_memory[4] = encode_i(mie_value, 5'd0, 3'b000, 5'd13, 7'b0010011);
            instruction_memory[5] = encode_i(12'h304, 5'd13, 3'b001, 5'd0, 7'b1110011);  // csrw mie
            instruction_memory[6] = enable_mie
                                  ? encode_i(12'h300, 5'd8, 3'b110, 5'd0, 7'b1110011)  // csrsi mstatus, MIE
                                  : 32'h00000013;
        end
    endtask

    // Words 7-30: 24 x "addi x9, x9, 1"; 31: csrr x28, mip; 32: ecall; 33: loop.
    task write_counting_loop;
        begin
            for (i = 7; i <= 30; i = i + 1)
                instruction_memory[i] = encode_i(12'd1, 5'd9, 3'b000, 5'd9, 7'b0010011);
            instruction_memory[31] = encode_i(12'h344, 5'd0, 3'b010, 5'd28, 7'b1110011);
            instruction_memory[32] = 32'h00000073;
            instruction_memory[33] = 32'h0000006f;
        end
    endtask

    // Raise the interrupt lines right after the instruction at commit_pc
    // retires, so the next instruction in MEM/WB is the one interrupted.
    task raise_irq_after_commit;
        input [31:0] commit_pc;
        input        msi;
        input        mti;
        input        mei;
        integer      timeout;
        begin
            timeout = 0;
            @(negedge clk);
            while (!(trace_valid && (trace_pc == commit_pc)) && (timeout < 500)) begin
                @(negedge clk);
                timeout = timeout + 1;
            end
            if (timeout >= 500) begin
                $display("FAIL: pc %h never committed", commit_pc);
                error_count = error_count + 1;
            end
            @(posedge clk);
            #1;
            software_irq = msi;
            timer_irq    = mti;
            external_irq = mei;
        end
    endtask

    task test_bus_and_interrupts;
        integer stores_before;
        begin
            $display("TEST: bus wait states and machine interrupts");

            // Every data access waits two cycles
            clear_memories;
            data_memory[0] = 32'd100;
            data_memory[1] = 32'd7;
            instruction_memory[0]  = encode_i(12'd0, 5'd0, 3'b000, 5'd5, 7'b0010011);
            instruction_memory[1]  = encode_u(20'h00001, 5'd10, 7'b0110111);
            instruction_memory[2]  = encode_i(12'd7, 5'd0, 3'b000, 5'd2, 7'b0010011);
            instruction_memory[3]  = encode_i(12'hb02, 5'd0, 3'b010, 5'd20, 7'b1110011); // csrr x20, minstret
            instruction_memory[4]  = encode_i(12'd0, 5'd10, 3'b010, 5'd1, 7'b0000011);   // lw x1, 0(x10)
            instruction_memory[5]  = encode_r(7'b0000001, 5'd2, 5'd1, 3'b100, 5'd3, 7'b0110011); // div x3, x1, x2
            instruction_memory[6]  = encode_s(12'd8, 5'd3, 5'd10, 3'b010, 7'b0100011);   // sw x3, 8(x10)
            instruction_memory[7]  = encode_i(12'd8, 5'd10, 3'b010, 5'd4, 7'b0000011);   // lw x4, 8(x10)
            instruction_memory[8]  = encode_b(13'd8, 5'd3, 5'd4, 3'b000, 7'b1100011);    // beq x4, x3, +8
            instruction_memory[9]  = encode_i(12'd1, 5'd0, 3'b000, 5'd5, 7'b0010011);    // skipped
            instruction_memory[10] = encode_i(12'd1, 5'd0, 3'b000, 5'd6, 7'b0010011);
            instruction_memory[11] = encode_i(12'hb02, 5'd0, 3'b010, 5'd21, 7'b1110011); // csrr x21, minstret
            instruction_memory[12] = encode_i(12'd4, 5'd10, 3'b010, 5'd7, 7'b0000011);   // lw x7, 4(x10)
            instruction_memory[13] = encode_r(7'b0000001, 5'd2, 5'd7, 3'b000, 5'd8, 7'b0110011); // mul x8, x7, x2
            instruction_memory[14] = encode_i(12'd0, 5'd10, 3'b010, 5'd11, 7'b0000011);  // lw x11, 0(x10)
            instruction_memory[15] = encode_b(13'd8, 5'd0, 5'd0, 3'b000, 7'b1100011);    // taken while lw waits
            instruction_memory[16] = encode_i(12'd2, 5'd5, 3'b000, 5'd5, 7'b0010011);    // skipped
            instruction_memory[17] = encode_i(12'd1, 5'd0, 3'b000, 5'd13, 7'b0010011);
            instruction_memory[18] = 32'h00000073;

            data_wait_cycles = 2;
            apply_reset;
            stores_before = store_count;
            run_cycles(120);
            data_wait_cycles = 0;

            expect_register(5'd1, 32'd100, "load after wait");
            expect_register(5'd3, 32'd14,  "DIV on waiting load");
            expect_register(5'd4, 32'd14,  "load of waited store");
            expect_register(5'd5, 32'd0,   "branch held across wait");
            expect_register(5'd6, 32'd1,   "branch target");
            expect_register(5'd7, 32'd7,   "second load");
            expect_register(5'd8, 32'd49,  "MUL on waiting load");
            expect_value(data_memory[2], 32'd14, "store after wait");
            expect_value(store_count - stores_before, 32'd1, "store issued once");
            expect_difference(5'd21, 5'd20, 32'd7, "minstret ignores wait cycles");
            expect_register(5'd13, 32'd1,  "branch taken during wait");
            expect_trap(32'd11, 32'd72, 32'd0, "bus wait ECALL");

            // Timer interrupt in M-mode with MIE set replaces word 11
            clear_memories;
            write_interrupt_setup(12'h080, 1'b1);
            write_counting_loop;
            write_interrupt_handler;
            apply_reset;
            raise_irq_after_commit(32'd40, 1'b0, 1'b1, 1'b0);
            run_cycles(120);

            expect_register(5'd9,  32'd24,         "no instruction lost or repeated");
            expect_register(5'd26, 32'h0000007b,   "timer then ECALL");
            expect_register(5'd28, 32'd0,          "mip clear after ack");
            expect_trap(32'h80000007, 32'd44, 32'd0, "timer interrupt mepc");

            // M-mode with MIE clear: the interrupt stays pending
            clear_memories;
            write_interrupt_setup(12'h080, 1'b0);
            write_counting_loop;
            write_interrupt_handler;
            apply_reset;
            raise_irq_after_commit(32'd40, 1'b0, 1'b1, 1'b0);
            run_cycles(120);
            timer_irq = 1'b0;

            expect_register(5'd9,  32'd24,       "M with MIE=0 runs through");
            expect_register(5'd26, 32'h0000000b, "only the ECALL trapped");
            expect_register(5'd28, 32'h00000080, "mip shows MTIP");
            expect_trap(32'd11, 32'd128, 32'd0, "M MIE=0 ECALL");

            // U-mode ignores mstatus.MIE
            clear_memories;
            write_interrupt_setup(12'h080, 1'b0);
            instruction_memory[6]  = encode_i(12'd3, 5'd0, 3'b000, 5'd15, 7'b0010011);
            instruction_memory[7]  = encode_i({7'b0000000, 5'd11}, 5'd15, 3'b001, 5'd15, 7'b0010011);
            instruction_memory[8]  = encode_i(12'h300, 5'd15, 3'b011, 5'd0, 7'b1110011);
            open_pmp_for_user(9, 5'd31);
            instruction_memory[12] = encode_i(12'd256, 5'd0, 3'b000, 5'd14, 7'b0010011);
            instruction_memory[13] = encode_i(12'h341, 5'd14, 3'b001, 5'd0, 7'b1110011);
            instruction_memory[14] = 32'h30200073;
            for (i = 64; i <= 75; i = i + 1)
                instruction_memory[i] = encode_i(12'd1, 5'd9, 3'b000, 5'd9, 7'b0010011);
            instruction_memory[76] = 32'h00000073;
            instruction_memory[77] = 32'h0000006f;
            write_interrupt_handler;
            apply_reset;
            raise_irq_after_commit(32'd264, 1'b0, 1'b1, 1'b0);
            run_cycles(120);

            expect_register(5'd9,  32'd12,       "U count across interrupt");
            expect_register(5'd26, 32'h00000078, "timer then U ECALL");
            expect_value({30'd0, dut.csr_file.privilege_mode}, 32'd0, "back in U-mode");
            expect_trap(32'h80000007, 32'd268, 32'd0, "U interrupt with MIE=0");

            // All three pending: external wins
            clear_memories;
            write_interrupt_setup(12'h888, 1'b1);
            write_counting_loop;
            write_interrupt_handler;
            apply_reset;
            raise_irq_after_commit(32'd40, 1'b1, 1'b1, 1'b1);
            run_cycles(120);

            expect_register(5'd9,  32'd24,       "count with external interrupt");
            expect_register(5'd26, 32'h000000bb, "external then ECALL");
            expect_trap(32'h8000000b, 32'd44, 32'd0, "external has priority");

            // An exception in MEM/WB wins over a pending interrupt
            clear_memories;
            timer_irq = 1'b1;
            instruction_memory[0] = encode_i(12'h080, 5'd0, 3'b000, 5'd13, 7'b0010011);
            instruction_memory[1] = encode_i(12'h304, 5'd13, 3'b001, 5'd0, 7'b1110011);
            instruction_memory[2] = encode_i(12'h300, 5'd8, 3'b110, 5'd0, 7'b1110011);  // csrsi mstatus, MIE
            instruction_memory[3] = 32'h00000073;
            apply_reset;
            run_cycles(20);
            timer_irq = 1'b0;

            expect_trap(32'd11, 32'd12, 32'd0, "ECALL beats pending interrupt");
            expect_value(dut.csr_file.mcause_reg, 32'd11, "no interrupt after ECALL");

            // An interrupt arriving while a load waits lets the load finish
            clear_memories;
            data_memory[0] = 32'h00c0ffee;
            write_interrupt_setup(12'h080, 1'b1);
            instruction_memory[7]  = encode_u(20'h00001, 5'd10, 7'b0110111);
            instruction_memory[8]  = encode_i(12'd0, 5'd10, 3'b010, 5'd1, 7'b0000011);   // lw x1, 0(x10)
            for (i = 9; i <= 12; i = i + 1)
                instruction_memory[i] = encode_i(12'd1, 5'd9, 3'b000, 5'd9, 7'b0010011);
            instruction_memory[13] = 32'h00000073;
            instruction_memory[14] = 32'h0000006f;
            write_interrupt_handler;
            data_wait_cycles = 3;
            apply_reset;
            @(negedge clk);
            while (!dut.data_wait)
                @(negedge clk);
            @(posedge clk);
            #1;
            timer_irq = 1'b1;
            run_cycles(80);
            data_wait_cycles = 0;

            expect_register(5'd1,  32'h00c0ffee, "load completes before interrupt");
            expect_register(5'd9,  32'd4,        "count after in-flight interrupt");
            expect_trap(32'h80000007, 32'd36, 32'd0, "interrupt after waiting load");
        end
    endtask

    task test_pmp;
        begin
            $display("TEST: PMP");

            // Reset state: no entry is active, so U-mode cannot even fetch
            clear_memories;
            instruction_memory[0] = encode_i(12'd3, 5'd0, 3'b000, 5'd15, 7'b0010011);
            instruction_memory[1] = encode_i({7'b0000000, 5'd11}, 5'd15, 3'b001, 5'd15, 7'b0010011);
            instruction_memory[2] = encode_i(12'h300, 5'd15, 3'b011, 5'd0, 7'b1110011);  // clear mstatus.MPP
            instruction_memory[3] = encode_i(12'd128, 5'd0, 3'b000, 5'd14, 7'b0010011);
            instruction_memory[4] = encode_i(12'h341, 5'd14, 3'b001, 5'd0, 7'b1110011);  // csrw mepc, x14
            instruction_memory[5] = 32'h30200073;                                          // mret

            apply_reset;
            run_cycles(15);

            expect_trap(32'd1, 32'd128, 32'd128, "U fetch with no PMP entry");

            // U-mode data checks:
            //   entry0 NA4   0x1000           R
            //   entry1 NAPOT 0x1010-0x101F    X only
            //   entry2 TOR   0x1014-0x103F    R (overlaps entry1, which wins)
            //   entry3 NAPOT everything       RWX
            clear_memories;
            data_memory[0] = 32'haaaa5555;
            data_memory[8] = 32'h12345678;
            instruction_memory[0]  = encode_i(12'd0, 5'd0, 3'b000, 5'd26, 7'b0010011);
            instruction_memory[1]  = encode_i(12'd0, 5'd0, 3'b000, 5'd28, 7'b0010011);
            instruction_memory[2]  = encode_i(12'h055, 5'd0, 3'b000, 5'd5, 7'b0010011);
            instruction_memory[3]  = encode_i(12'd192, 5'd0, 3'b000, 5'd12, 7'b0010011);
            instruction_memory[4]  = encode_i(12'h305, 5'd12, 3'b001, 5'd0, 7'b1110011); // csrw mtvec, x12
            instruction_memory[5]  = encode_i(12'h400, 5'd0, 3'b000, 5'd2, 7'b0010011);
            instruction_memory[6]  = encode_i(12'h3b0, 5'd2, 3'b001, 5'd0, 7'b1110011);  // pmpaddr0
            instruction_memory[7]  = encode_i(12'h405, 5'd0, 3'b000, 5'd2, 7'b0010011);
            instruction_memory[8]  = encode_i(12'h3b1, 5'd2, 3'b001, 5'd0, 7'b1110011);  // pmpaddr1
            instruction_memory[9]  = encode_i(12'h410, 5'd0, 3'b000, 5'd2, 7'b0010011);
            instruction_memory[10] = encode_i(12'h3b2, 5'd2, 3'b001, 5'd0, 7'b1110011);  // pmpaddr2
            instruction_memory[11] = encode_i(-12'sd1, 5'd0, 3'b000, 5'd2, 7'b0010011);
            instruction_memory[12] = encode_i(12'h3b3, 5'd2, 3'b001, 5'd0, 7'b1110011);  // pmpaddr3
            instruction_memory[13] = encode_u(20'h1f092, 5'd1, 7'b0110111);
            instruction_memory[14] = encode_i(12'hc11, 5'd1, 3'b000, 5'd1, 7'b0010011);  // x1 = 0x1f091c11
            instruction_memory[15] = encode_i(12'h3a0, 5'd1, 3'b001, 5'd0, 7'b1110011);  // pmpcfg0
            instruction_memory[16] = encode_i(12'h3a0, 5'd0, 3'b010, 5'd3, 7'b1110011);
            instruction_memory[17] = encode_u(20'h00001, 5'd10, 7'b0110111);
            instruction_memory[18] = encode_i(12'h077, 5'd0, 3'b000, 5'd7, 7'b0010011);
            instruction_memory[19] = encode_i(12'd3, 5'd0, 3'b000, 5'd15, 7'b0010011);
            instruction_memory[20] = encode_i({7'b0000000, 5'd11}, 5'd15, 3'b001, 5'd15, 7'b0010011);
            instruction_memory[21] = encode_i(12'h300, 5'd15, 3'b011, 5'd0, 7'b1110011);
            instruction_memory[22] = encode_i(12'd128, 5'd0, 3'b000, 5'd14, 7'b0010011);
            instruction_memory[23] = encode_i(12'h341, 5'd14, 3'b001, 5'd0, 7'b1110011);
            instruction_memory[24] = 32'h30200073;

            // U-mode code at word 32
            instruction_memory[32] = encode_i(12'h000, 5'd10, 3'b010, 5'd4, 7'b0000011);  // lw 0x1000: R ok
            instruction_memory[33] = encode_s(12'h000, 5'd7, 5'd10, 3'b010, 7'b0100011);  // sw 0x1000: fault
            instruction_memory[34] = encode_i(12'h018, 5'd10, 3'b010, 5'd5, 7'b0000011);  // lw 0x1018: entry1 X only
            instruction_memory[35] = encode_i(12'h020, 5'd10, 3'b010, 5'd6, 7'b0000011);  // lw 0x1020: TOR R ok
            instruction_memory[36] = encode_s(12'h020, 5'd7, 5'd10, 3'b010, 7'b0100011);  // sw 0x1020: fault
            instruction_memory[37] = encode_s(12'h03c, 5'd7, 5'd10, 3'b010, 7'b0100011);  // sw 0x103C: TOR fault
            instruction_memory[38] = encode_s(12'h040, 5'd7, 5'd10, 3'b010, 7'b0100011);  // sw 0x1040: entry3 ok
            instruction_memory[39] = 32'h00000073;
            instruction_memory[40] = 32'h0000006f;
            write_logging_handler;

            apply_reset;
            run_cycles(150);

            expect_register(5'd3,  32'h1f091c11, "pmpcfg0 readback");
            expect_register(5'd4,  32'haaaa5555, "U load NA4 R");
            expect_register(5'd5,  32'h00000055, "U load X-only blocked");
            expect_register(5'd6,  32'h12345678, "U load TOR R");
            expect_value(data_memory[0],  32'haaaa5555, "U store NA4 blocked");
            expect_value(data_memory[8],  32'h12345678, "U store TOR blocked");
            expect_value(data_memory[15], 32'h00000000, "U store TOR top blocked");
            expect_value(data_memory[16], 32'h00000077, "U store NAPOT all ok");
            expect_register(5'd26, 32'h00075778, "PMP mcause sequence");
            expect_register(5'd28, 32'h00004074, "PMP mtval sum");
            expect_value({30'd0, dut.csr_file.privilege_mode}, 32'd0, "parked in U-mode");
            expect_trap(32'd7, 32'd132, 32'h00001000, "first PMP store fault");

            // M-mode: WARL, unimplemented CSRs, unlocked entries ignored,
            // locking with an immediate re-fetch, and lock write protection
            clear_memories;
            instruction_memory[0]  = encode_i(12'd0, 5'd0, 3'b000, 5'd26, 7'b0010011);
            instruction_memory[1]  = encode_i(12'd0, 5'd0, 3'b000, 5'd28, 7'b0010011);
            instruction_memory[2]  = encode_i(12'd0, 5'd0, 3'b000, 5'd9, 7'b0010011);
            instruction_memory[3]  = encode_i(12'd0, 5'd0, 3'b000, 5'd11, 7'b0010011);
            instruction_memory[4]  = encode_i(12'd192, 5'd0, 3'b000, 5'd12, 7'b0010011);
            instruction_memory[5]  = encode_i(12'h305, 5'd12, 3'b001, 5'd0, 7'b1110011);
            instruction_memory[6]  = encode_i(12'h3a0, 5'd22, 3'b101, 5'd0, 7'b1110011); // csrwi pmpcfg0, NA4|X|W
            instruction_memory[7]  = encode_i(12'h3a0, 5'd0, 3'b010, 5'd3, 7'b1110011);
            instruction_memory[8]  = encode_i(12'h3a0, 5'd0, 3'b101, 5'd0, 7'b1110011);  // csrwi pmpcfg0, 0
            instruction_memory[9]  = encode_i(12'h3a1, 5'd0, 3'b010, 5'd4, 7'b1110011);  // pmpcfg1
            instruction_memory[10] = encode_i(-12'sd1, 5'd0, 3'b000, 5'd2, 7'b0010011);
            instruction_memory[11] = encode_i(12'h3b4, 5'd2, 3'b001, 5'd0, 7'b1110011);  // csrw pmpaddr4
            instruction_memory[12] = encode_i(12'h3b4, 5'd0, 3'b010, 5'd5, 7'b1110011);
            instruction_memory[13] = encode_i(12'h3ef, 5'd0, 3'b010, 5'd6, 7'b1110011);  // pmpaddr63
            instruction_memory[14] = encode_i(12'h3a3, 5'd2, 3'b001, 5'd0, 7'b1110011);  // csrw pmpcfg3
            instruction_memory[15] = encode_i(12'h3a3, 5'd0, 3'b010, 5'd8, 7'b1110011);
            instruction_memory[16] = encode_i(12'd45, 5'd0, 3'b000, 5'd2, 7'b0010011);
            instruction_memory[17] = encode_i(12'h3b0, 5'd2, 3'b001, 5'd0, 7'b1110011);  // pmpaddr0 = word 45
            instruction_memory[18] = encode_i(12'h3a0, 5'd17, 3'b101, 5'd0, 7'b1110011); // NA4|R, unlocked
            instruction_memory[19] = encode_j(21'd104, 5'd1, 7'b1101111);                 // call word 45
            instruction_memory[20] = encode_i(12'h091, 5'd0, 3'b000, 5'd2, 7'b0010011);
            instruction_memory[21] = encode_i(12'd24, 5'd0, 3'b000, 5'd13, 7'b0010011);
            instruction_memory[22] = encode_i(12'h3b0, 5'd13, 3'b001, 5'd0, 7'b1110011); // pmpaddr0 = word 24
            instruction_memory[23] = encode_i(12'h3a0, 5'd2, 3'b001, 5'd0, 7'b1110011);  // L|NA4|R
            instruction_memory[24] = encode_i(12'd1, 5'd0, 3'b000, 5'd11, 7'b0010011);   // must fault on re-fetch
            instruction_memory[25] = encode_i(12'h3a0, 5'd0, 3'b010, 5'd16, 7'b1110011);
            instruction_memory[26] = encode_i(12'h3a0, 5'd0, 3'b101, 5'd0, 7'b1110011);  // ignored
            instruction_memory[27] = encode_i(12'h3a0, 5'd0, 3'b010, 5'd17, 7'b1110011);
            instruction_memory[28] = encode_i(12'h100, 5'd0, 3'b000, 5'd2, 7'b0010011);
            instruction_memory[29] = encode_i(12'h3b0, 5'd2, 3'b001, 5'd0, 7'b1110011);  // ignored
            instruction_memory[30] = encode_i(12'h3b0, 5'd0, 3'b010, 5'd18, 7'b1110011);
            instruction_memory[31] = encode_i(12'h7ff, 5'd0, 3'b000, 5'd2, 7'b0010011);
            instruction_memory[32] = encode_i(12'd1, 5'd2, 3'b000, 5'd2, 7'b0010011);
            instruction_memory[33] = encode_i(12'h3b1, 5'd2, 3'b001, 5'd0, 7'b1110011);  // pmpaddr1 = 0x800
            instruction_memory[34] = encode_i(12'd1, 5'd2, 3'b000, 5'd2, 7'b0010011);
            instruction_memory[35] = encode_i(12'h3b2, 5'd2, 3'b001, 5'd0, 7'b1110011);  // pmpaddr2 = 0x801
            instruction_memory[36] = encode_u(20'h008f0, 5'd2, 7'b0110111);
            instruction_memory[37] = encode_i(12'h3a0, 5'd2, 3'b001, 5'd0, 7'b1110011);  // entry2 L|TOR|RWX
            instruction_memory[38] = encode_i(12'h3a0, 5'd0, 3'b010, 5'd19, 7'b1110011);
            instruction_memory[39] = encode_i(12'h3b1, 5'd0, 3'b001, 5'd0, 7'b1110011);  // ignored: TOR lock
            instruction_memory[40] = encode_i(12'h3b1, 5'd0, 3'b010, 5'd20, 7'b1110011);
            instruction_memory[41] = encode_i(12'h3b2, 5'd0, 3'b001, 5'd0, 7'b1110011);  // ignored: own lock
            instruction_memory[42] = encode_i(12'h3b2, 5'd0, 3'b010, 5'd21, 7'b1110011);
            instruction_memory[43] = 32'h00000073;
            instruction_memory[44] = 32'h0000006f;
            instruction_memory[45] = encode_i(12'd1, 5'd0, 3'b000, 5'd9, 7'b0010011);
            instruction_memory[46] = encode_i(12'd0, 5'd1, 3'b000, 5'd0, 7'b1100111);    // ret
            write_logging_handler;

            apply_reset;
            run_cycles(150);

            expect_register(5'd3,  32'h00000014, "pmpcfg WARL drops W without R");
            expect_register(5'd4,  32'd0,        "pmpcfg1 reads zero");
            expect_register(5'd5,  32'd0,        "pmpaddr4 reads zero");
            expect_register(5'd6,  32'd0,        "pmpaddr63 reads zero");
            expect_register(5'd8,  32'd0,        "pmpcfg3 reads zero");
            expect_register(5'd9,  32'd1,        "M ignores unlocked entry");
            expect_register(5'd11, 32'd0,        "locked entry re-fetch faults");
            expect_register(5'd16, 32'h00000091, "pmpcfg0 locked");
            expect_register(5'd17, 32'h00000091, "locked pmpcfg write ignored");
            expect_register(5'd18, 32'd24,       "locked pmpaddr write ignored");
            expect_register(5'd19, 32'h008f0091, "entry2 TOR locked");
            expect_register(5'd20, 32'h00000800, "TOR lock protects pmpaddr1");
            expect_register(5'd21, 32'h00000801, "locked pmpaddr2");
            expect_register(5'd26, 32'h0000001b, "M PMP mcause sequence");
            expect_register(5'd28, 32'h00000060, "M PMP mtval sum");
            expect_trap(32'd1, 32'd96, 32'd96, "M fetch from locked entry");
        end
    endtask

    initial begin
        clk = 1'b0;
        reset = 1'b1;
        error_count = 0;
        time_value = 64'h12345678_9abcdef0;
        software_irq = 1'b0;
        timer_irq = 1'b0;
        external_irq = 1'b0;
        data_wait_cycles = 0;
        data_wait_count = 0;
        store_count = 0;
        clear_memories;

        test_alu_and_upper_immediates;
        test_control_flow;
        test_load_store;
        test_traps;
        test_zicsr_and_mret;
        test_m_extension;
        test_zicntr;
        test_pmp;
        test_bus_and_interrupts;

        if (error_count == 0)
            $display("PASS: all RV32 pipelined tests passed");
        else
            $display("FAIL: %0d checks failed", error_count);

        // Let run.do inspect error_count and return a reliable process code.
        $stop;
    end

endmodule
