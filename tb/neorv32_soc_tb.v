`timescale 1ns/1ps

// Boots programs/neorv32_kernel.hex and waits for UART1 to leave idle.
// A start bit on TELEM_TX is enough to prove reset fetch and console TX.
module neorv32_soc_tb;

    localparam integer BIT_CYCLES = 16 * 13;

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
    wire        i2c_scl;
    wire        i2c_sda;

    pullup(i2c_scl);
    pullup(i2c_sda);

    integer error_count;
    integer cycles;

    soc_top_neorv32 #(
        .INIT_FILE("programs/neorv32_kernel.hex")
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
        .enc0_a(1'b0),
        .enc0_b(1'b0),
        .enc1_a(1'b0),
        .enc1_b(1'b0),
        .i2c_scl(i2c_scl),
        .i2c_sda(i2c_sda)
    );

    always #20.77 clk = ~clk;

    initial begin
        clk = 1'b0;
        reset = 1'b1;
        uart0_rx = 1'b1;
        uart1_rx = 1'b1;
        uart2_rx = 1'b1;
        gpio_in = 32'd0;
        error_count = 0;
        repeat (8) @(posedge clk);
        reset = 1'b0;

        cycles = 0;
        while (uart1_tx === 1'b1 && cycles < 200000) begin
            @(posedge clk);
            cycles = cycles + 1;
        end

        if (uart1_tx !== 1'b0) begin
            $display("FAIL: UART1 did not send a start bit");
            error_count = error_count + 1;
        end else begin
            $display("UART1 start bit seen after %0d cycles", cycles);
        end

        if (error_count == 0)
            $display("NEORV32 SoC smoke passed");
        else
            $display("NEORV32 SoC smoke failed");
        $finish;
    end

endmodule
