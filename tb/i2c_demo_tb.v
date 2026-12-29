`timescale 1ns/1ps

// Runs programs/i2c_demo.hex against a slave whose register 0 is CHIP_ID 0xA0.
// Success is LEDR[7:0] = A0, LEDR[8] = 1, LEDR[10] = 1, LEDG[0] = 1.
module i2c_demo_tb;

    localparam integer TIMEOUT_CYCLES = 2000000;

    reg         clk;
    reg         reset;
    reg         uart0_rx;
    reg         uart1_rx;
    reg         uart2_rx;
    wire        uart0_tx;
    wire        uart1_tx;
    wire        uart2_tx;
    wire [31:0] gpio_out;
    reg  [31:0] gpio_in;
    reg         enc0_a;
    reg         enc0_b;
    reg         enc1_a;
    reg         enc1_b;
    wire        i2c_scl;
    wire        i2c_sda;
    wire        trap_valid;
    wire [31:0] trap_cause;

    integer     error_count;
    integer     waited;

    pullup(i2c_scl);
    pullup(i2c_sda);

    soc_top #(
        .INIT_FILE("programs/i2c_demo.hex")
    ) dut (
        .clk(clk),
        .reset(reset),
        .uart0_rx(uart0_rx),
        .uart0_tx(uart0_tx),
        .uart1_rx(uart1_rx),
        .uart1_tx(uart1_tx),
        .uart2_rx(uart2_rx),
        .uart2_tx(uart2_tx),
        .gpio_out(gpio_out),
        .gpio_in(gpio_in),
        .enc0_a(enc0_a),
        .enc0_b(enc0_b),
        .enc1_a(enc1_a),
        .enc1_b(enc1_b),
        .i2c_scl(i2c_scl),
        .i2c_sda(i2c_sda),
        .trap_valid(trap_valid),
        .trap_cause(trap_cause)
    );

    i2c_slave_model #(
        .SLAVE_ADDR(7'h28)
    ) slave (
        .clk(clk),
        .scl(i2c_scl),
        .sda(i2c_sda),
        .stretch_enable(1'b1)
    );

    always #20.77 clk = ~clk;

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

    initial begin
        clk         = 1'b0;
        reset       = 1'b1;
        uart0_rx    = 1'b1;
        uart1_rx    = 1'b1;
        uart2_rx    = 1'b1;
        gpio_in     = 32'd1;
        enc0_a      = 1'b0;
        enc0_b      = 1'b0;
        enc1_a      = 1'b1;
        enc1_b      = 1'b1;
        error_count = 0;
        waited      = 0;

        $display("TEST: I2C demo CHIP_ID bring-up");
        slave.memory[0] = 8'ha0;
        repeat (4) @(posedge clk);
        reset = 1'b0;

        while ((gpio_out[18] !== 1'b1) && (waited < TIMEOUT_CYCLES)) begin
            @(posedge clk);
            waited = waited + 1;
        end

        if (gpio_out[18] !== 1'b1) begin
            $display("FAIL: I2C demo did not finish");
            error_count = error_count + 1;
        end else begin
            expect_value({24'd0, gpio_out[7:0]}, 32'ha0, "CHIP_ID on LEDR[7:0]");
            expect_value({31'd0, gpio_out[8]}, 32'd1, "0x28 ACK");
            expect_value({31'd0, gpio_out[9]}, 32'd0, "0x29 NACK");
            expect_value({31'd0, gpio_out[10]}, 32'd1, "CHIP_ID match");
            expect_value({31'd0, gpio_out[11]}, 32'd0, "slave present");
            expect_value({31'd0, gpio_out[12]}, 32'd0, "no I2C timeout");
        end

        expect_value({31'd0, trap_valid}, 32'd0, "no trap");

        if (error_count == 0)
            $display("PASS: I2C demo CHIP_ID bring-up");
        else
            $display("FAIL: %0d I2C demo checks failed", error_count);
        $stop;
    end

endmodule
