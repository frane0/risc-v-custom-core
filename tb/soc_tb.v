`timescale 1ns/1ps

// Runs programs/soc_demo.hex on the full SoC:
//   - UART1 prints 'R' after reset and echoes every byte it receives (RX IRQ)
//   - every timer interrupt writes enc0's count to gpio_out[17:0] and
//     gpio_in[7:0] to gpio_out[25:18]
module soc_tb;

    // 115200 baud at the 24.074 MHz core clock: 16 x divisor 13 cycles per bit
    localparam integer BIT_CYCLES   = 16 * 13;
    localparam integer TIMER_PERIOD = 4096;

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

    pullup(i2c_scl);
    pullup(i2c_sda);

    integer     error_count;
    reg  [7:0]  received;

    soc_top #(
        .INIT_FILE("programs/soc_demo.hex")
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

    always #20.77 clk = ~clk;

    // The demo program never raises a synchronous exception.
    always @(posedge clk) begin
        if (!reset && dut.core.trap_event && !dut.core.trap_event_cause[31]) begin
            $display("FAIL: unexpected exception cause=%0d pc=%h",
                     dut.core.trap_event_cause, dut.core.trap_event_pc);
            error_count = error_count + 1;
        end
    end

`ifdef SOC_TB_TRACE
    always @(posedge clk)
        if (dut.core.trace_valid && (dut.core.trace_pc >= 32'h100))
            $display("%t pc=%h insn=%h rd=x%0d data=%h", $time, dut.core.trace_pc,
                     dut.core.trace_instruction, dut.core.trace_rd_address,
                     dut.core.trace_rd_data);
`endif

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

    task uart_send;
        input [7:0] value;
        integer bit_index;
        begin
            uart1_rx = 1'b0;
            run_cycles(BIT_CYCLES);
            for (bit_index = 0; bit_index < 8; bit_index = bit_index + 1) begin
                uart1_rx = value[bit_index];
                run_cycles(BIT_CYCLES);
            end
            uart1_rx = 1'b1;
            run_cycles(BIT_CYCLES);
        end
    endtask

    task uart_receive;
        output [7:0] value;
        input integer timeout_cycles;
        integer bit_index;
        integer waited;
        begin
            value  = 8'hxx;
            waited = 0;
            while ((uart1_tx !== 1'b0) && (waited < timeout_cycles)) begin
                @(posedge clk);
                waited = waited + 1;
            end
            if (waited >= timeout_cycles) begin
                $display("FAIL: no UART1 start bit");
                error_count = error_count + 1;
            end else begin
                run_cycles(BIT_CYCLES / 2);
                if (uart1_tx !== 1'b0) begin
                    $display("FAIL: UART1 start bit glitch");
                    error_count = error_count + 1;
                end
                for (bit_index = 0; bit_index < 8; bit_index = bit_index + 1) begin
                    run_cycles(BIT_CYCLES);
                    value[bit_index] = uart1_tx;
                end
                run_cycles(BIT_CYCLES);
                if (uart1_tx !== 1'b1) begin
                    $display("FAIL: UART1 stop bit missing");
                    error_count = error_count + 1;
                end
            end
        end
    endtask

    // One x4 step on encoder 0; forward means A leads B.
    task enc0_step;
        input forward;
        begin
            case ({enc0_a, enc0_b})
                2'b00: if (forward) enc0_a = 1'b1; else enc0_b = 1'b1;
                2'b10: if (forward) enc0_b = 1'b1; else enc0_a = 1'b0;
                2'b11: if (forward) enc0_a = 1'b0; else enc0_b = 1'b0;
                2'b01: if (forward) enc0_b = 1'b0; else enc0_a = 1'b1;
            endcase
            run_cycles(40);
        end
    endtask

    integer i;

    initial begin
        clk         = 1'b0;
        reset       = 1'b1;
        uart0_rx    = 1'b1;
        uart1_rx    = 1'b1;
        uart2_rx    = 1'b1;
        gpio_in     = 32'h000000a5;
        enc0_a      = 1'b0;
        enc0_b      = 1'b0;
        enc1_a      = 1'b1;
        enc1_b      = 1'b1;
        error_count = 0;

        $display("TEST: SoC demo program");
        run_cycles(4);
        reset = 1'b0;

        uart_receive(received, 20 * BIT_CYCLES);
        expect_value({24'd0, received}, 32'h52, "boot banner 'R'");

        fork
            uart_send(8'h5a);
            uart_receive(received, 40 * BIT_CYCLES);
        join
        expect_value({24'd0, received}, 32'h5a, "UART1 RX interrupt echo");

        fork
            uart_send(8'hc3);
            uart_receive(received, 40 * BIT_CYCLES);
        join
        expect_value({24'd0, received}, 32'hc3, "second echo");

        for (i = 0; i < 10; i = i + 1)
            enc0_step(1'b1);
        run_cycles(2 * TIMER_PERIOD);
        expect_value({14'd0, gpio_out[17:0]}, 32'd10, "enc0 forward count on LEDs");
        expect_value({24'd0, gpio_out[25:18]}, 32'ha5, "switches on green LEDs");

        for (i = 0; i < 3; i = i + 1)
            enc0_step(1'b0);
        gpio_in = 32'h0000003c;
        run_cycles(2 * TIMER_PERIOD);
        expect_value({14'd0, gpio_out[17:0]}, 32'd7, "enc0 after reverse steps");
        expect_value({24'd0, gpio_out[25:18]}, 32'h3c, "switches updated");

        // A glitch shorter than the filter is ignored; A and B moving
        // together cannot be decoded and counts as an error.
        enc0_a = ~enc0_a;
        run_cycles(3);
        enc0_a = ~enc0_a;
        enc1_a = 1'b0;
        enc1_b = 1'b0;
        run_cycles(2 * TIMER_PERIOD);
        expect_value({14'd0, gpio_out[17:0]}, 32'd7, "filter rejects short glitch");
        expect_value(dut.qdec.count1, 32'd0, "enc1 count unchanged");
        expect_value(dut.qdec.errors1, 32'd1, "enc1 invalid step counted");
        expect_value(dut.qdec.errors0, 32'd0, "enc0 no errors");
        expect_value({28'd0, dut.qdec.irq_status}, 32'h9, "encoder events stay pending");
        expect_value({31'd0, dut.qdec.irq0}, 32'd1, "enc0 irq follows pending");
        expect_value({31'd0, dut.qdec.irq1}, 32'd1, "enc1 irq follows pending");
        expect_value({26'd0, dut.irq_ctrl.sources}, 32'h18, "IRQ pending shows enc0 and enc1");

        expect_value({31'd0, trap_valid}, 32'd1, "interrupts were taken");
        expect_value(trap_cause, 32'h8000000b, "first trap is the UART1 interrupt");

        if (error_count == 0)
            $display("PASS: SoC demo program");
        else
            $display("FAIL: %0d SoC checks failed", error_count);
        $stop;
    end

endmodule
