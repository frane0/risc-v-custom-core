`timescale 1ns/1ps

module rv32_core_tb;

    localparam [31:0] DATA_BASE = 32'h00001000;

    reg clk;
    reg reset;

    wire [31:0] instruction_address;
    reg  [31:0] instruction_read_data;
    reg         instruction_access_fault;
    wire [31:0] data_address;
    wire [31:0] data_write_data;
    wire [3:0]  data_write_strobe;
    reg  [31:0] data_read_data;
    reg         data_access_fault;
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

    rv32_core dut (
        .clk(clk),
        .reset(reset),
        .instruction_address(instruction_address),
        .instruction_read_data(instruction_read_data),
        .instruction_access_fault(instruction_access_fault),
        .data_address(data_address),
        .data_write_data(data_write_data),
        .data_write_strobe(data_write_strobe),
        .data_read_data(data_read_data),
        .data_access_fault(data_access_fault),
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

    always @(posedge clk) begin
        if ((data_write_strobe != 4'b0000) &&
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
            expect_trap(32'd8, 32'd104, 32'd0, "ECALL");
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
            expect_trap(32'd8, 32'd88, 32'd0, "control-flow ECALL");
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
            expect_trap(32'd8, 32'd64, 32'd0, "memory ECALL");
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
        end
    endtask

    initial begin
        clk = 1'b0;
        reset = 1'b1;
        error_count = 0;
        clear_memories;

        test_alu_and_upper_immediates;
        test_control_flow;
        test_load_store;
        test_traps;

        if (error_count == 0)
            $display("PASS: all RV32 pipelined tests passed");
        else
            $display("FAIL: %0d checks failed", error_count);

        // Let run.do inspect error_count and return a reliable process code.
        $stop;
    end

endmodule
