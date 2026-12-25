`timescale 1ns/1ps

// Unit test for quadrature counting and the encoder interrupt handshake.
module qdec_tb;

    reg         clk;
    reg         reset;
    reg         select;
    reg  [4:2]  address;
    reg  [31:0] write_data;
    reg  [3:0]  write_strobe;
    wire [31:0] read_data;
    wire        ready;
    reg         enc0_a;
    reg         enc0_b;
    reg         enc1_a;
    reg         enc1_b;
    wire        irq0;
    wire        irq1;

    integer     error_count;

    soc_qdec dut (
        .clk(clk),
        .reset(reset),
        .select(select),
        .address(address),
        .write_data(write_data),
        .write_strobe(write_strobe),
        .read_data(read_data),
        .ready(ready),
        .enc0_a(enc0_a),
        .enc0_b(enc0_b),
        .enc1_a(enc1_a),
        .enc1_b(enc1_b),
        .irq0(irq0),
        .irq1(irq1)
    );

    always #5 clk = ~clk;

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

    task run_cycles;
        input integer count;
        begin
            repeat (count) @(posedge clk);
        end
    endtask

    task bus_write;
        input [4:2]  word_address;
        input [31:0] value;
        begin
            @(posedge clk);
            select       = 1'b1;
            address      = word_address;
            write_data   = value;
            write_strobe = 4'b1111;
            @(posedge clk);
            while (!ready) @(posedge clk);
            select       = 1'b0;
            write_strobe = 4'b0000;
        end
    endtask

    task bus_read;
        input  [4:2]  word_address;
        output [31:0] value;
        begin
            @(posedge clk);
            select       = 1'b1;
            address      = word_address;
            write_strobe = 4'b0000;
            @(posedge clk);
            while (!ready) @(posedge clk);
            value        = read_data;
            select       = 1'b0;
        end
    endtask

    task enc0_step;
        input forward;
        begin
            case ({enc0_a, enc0_b})
                2'b00: if (forward) enc0_a = 1'b1; else enc0_b = 1'b1;
                2'b10: if (forward) enc0_b = 1'b1; else enc0_a = 1'b0;
                2'b11: if (forward) enc0_a = 1'b0; else enc0_b = 1'b0;
                2'b01: if (forward) enc0_b = 1'b0; else enc0_a = 1'b1;
            endcase
            run_cycles(20);
        end
    endtask

    reg [31:0] value;

    initial begin
        clk          = 1'b0;
        reset        = 1'b1;
        select       = 1'b0;
        address      = 3'd0;
        write_data   = 32'd0;
        write_strobe = 4'b0000;
        enc0_a       = 1'b0;
        enc0_b       = 1'b0;
        enc1_a       = 1'b1;
        enc1_b       = 1'b1;
        error_count  = 0;

        $display("TEST: quadrature interrupt handshake");
        run_cycles(4);
        reset = 1'b0;
        run_cycles(20);

        expect_value({31'd0, irq0}, 32'd0, "irq0 idle after reset");
        expect_value({31'd0, irq1}, 32'd0, "irq1 idle after reset");
        bus_read(3'd4, value);
        expect_value(value, 32'd0, "irq_status idle after reset");

        enc0_step(1'b1);
        bus_read(3'd0, value);
        expect_value(value, 32'd1, "enc0 count after one forward step");
        bus_read(3'd4, value);
        expect_value(value, 32'h1, "step sets enc0 pending");
        expect_value({31'd0, irq0}, 32'd1, "irq0 follows enc0 pending");
        expect_value({31'd0, irq1}, 32'd0, "irq1 stays low");

        enc0_step(1'b1);
        bus_read(3'd0, value);
        expect_value(value, 32'd2, "count accumulates while pending");
        bus_read(3'd4, value);
        expect_value(value, 32'h1, "pending stays set across more steps");

        bus_write(3'd4, 32'h1);
        bus_read(3'd4, value);
        expect_value(value, 32'd0, "W1C clears enc0 step pending");
        expect_value({31'd0, irq0}, 32'd0, "irq0 drops after W1C");

        enc0_a = ~enc0_a;
        run_cycles(3);
        enc0_a = ~enc0_a;
        run_cycles(20);
        bus_read(3'd4, value);
        expect_value(value, 32'd0, "short glitch does not pend");
        bus_read(3'd0, value);
        expect_value(value, 32'd2, "short glitch does not count");

        enc1_a = 1'b0;
        enc1_b = 1'b0;
        run_cycles(20);
        bus_read(3'd4, value);
        expect_value(value, 32'h8, "invalid step sets enc1 error pending");
        expect_value({31'd0, irq1}, 32'd1, "irq1 follows enc1 error");
        bus_read(3'd3, value);
        expect_value(value, 32'd1, "enc1 error counter");

        bus_write(3'd4, 32'h8);
        bus_read(3'd4, value);
        expect_value(value, 32'd0, "W1C clears enc1 error pending");
        expect_value({31'd0, irq1}, 32'd0, "irq1 drops after W1C");
        bus_read(3'd3, value);
        expect_value(value, 32'd1, "clearing pending leaves error count");

        if (error_count == 0)
            $display("PASS: quadrature interrupt handshake");
        else
            $display("FAIL: %0d quadrature checks failed", error_count);
        $stop;
    end

endmodule
