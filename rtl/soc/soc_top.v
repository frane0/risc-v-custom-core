`include "soc_defs.vh"

// Core, 32 KB on-chip RAM and MMIO peripherals. Everything runs on one clock.
module soc_top #(
    parameter INIT_FILE = "",
    parameter integer QDEC_FILTER_CYCLES = 8
) (
    input  wire        clk,
    input  wire        reset,

    input  wire        uart0_rx,
    output wire        uart0_tx,
    input  wire        uart1_rx,
    output wire        uart1_tx,
    input  wire        uart2_rx,
    output wire        uart2_tx,

    output wire [31:0] gpio_out,
    input  wire [31:0] gpio_in,

    input  wire        enc0_a,
    input  wire        enc0_b,
    input  wire        enc1_a,
    input  wire        enc1_b,

    inout  wire        i2c_scl,
    inout  wire        i2c_sda,

    output wire        trap_valid,
    output wire [31:0] trap_cause
);

    // Core ports
    wire [31:0] instruction_address;
    wire [31:0] instruction_next_address;
    wire [31:0] instruction_read_data;
    wire        instruction_ready;
    wire        instruction_access_fault;
    wire [31:0] data_address;
    wire        data_request;
    wire [31:0] data_write_data;
    wire [3:0]  data_write_strobe;
    wire [31:0] data_read_data;
    wire        data_ready;
    wire        data_access_fault;
    wire [63:0] mtime;
    wire        software_irq;
    wire        timer_irq;
    wire        external_irq;

    // Slave selects and responses
    wire        select_ram,   select_irq,   select_timer, select_uart0;
    wire        select_uart1, select_uart2, select_gpio,  select_qdec;
    wire        select_i2c;
    wire [31:0] ram_read_data,   irq_read_data,   timer_read_data, uart0_read_data;
    wire [31:0] uart1_read_data, uart2_read_data, gpio_read_data,  qdec_read_data;
    wire [31:0] i2c_read_data;
    wire        ram_ready,   irq_ready,   timer_ready, uart0_ready;
    wire        uart1_ready, uart2_ready, gpio_ready,  qdec_ready;
    wire        i2c_ready;
    wire [`SOC_IRQ_SOURCES-1:0] irq_sources;

    rv32_core #(
        .RESET_PC(32'h00000000),
        .MTVEC_RESET(32'h00000000)
    ) core (
        .clk(clk),
        .reset(reset),
        .instruction_address(instruction_address),
        .instruction_next_address(instruction_next_address),
        .instruction_read_data(instruction_read_data),
        .instruction_ready(instruction_ready),
        .instruction_access_fault(instruction_access_fault),
        .data_address(data_address),
        .data_request(data_request),
        .data_write_data(data_write_data),
        .data_write_strobe(data_write_strobe),
        .data_read_data(data_read_data),
        .data_ready(data_ready),
        .data_access_fault(data_access_fault),
        .time_value(mtime),
        .software_irq(software_irq),
        .timer_irq(timer_irq),
        .external_irq(external_irq),
        .trap_valid(trap_valid),
        .trap_cause(trap_cause),
        .trap_pc(),
        .trap_value(),
        .trace_valid(),
        .trace_pc(),
        .trace_instruction(),
        .trace_rd_write(),
        .trace_rd_address(),
        .trace_rd_data()
    );

    // Code executes from RAM only.
    assign instruction_access_fault = (instruction_address[31:`SOC_RAM_ADDR_BITS+2] != 0);

    soc_ram #(
        .INIT_FILE(INIT_FILE)
    ) ram (
        .clk(clk),
        .reset(reset),
        .fetch_address(instruction_address),
        .fetch_next_address(instruction_next_address),
        .fetch_data(instruction_read_data),
        .fetch_ready(instruction_ready),
        .data_select(select_ram),
        .data_address(data_address),
        .write_data(data_write_data),
        .write_strobe(data_write_strobe),
        .read_data(ram_read_data),
        .data_ready(ram_ready)
    );

    soc_bus_interconnect bus (
        .address(data_address),
        .request(data_request),
        .access_fault(data_access_fault),
        .read_data(data_read_data),
        .ready(data_ready),
        .select_ram(select_ram),
        .select_irq(select_irq),
        .select_timer(select_timer),
        .select_uart0(select_uart0),
        .select_uart1(select_uart1),
        .select_uart2(select_uart2),
        .select_gpio(select_gpio),
        .select_qdec(select_qdec),
        .select_i2c(select_i2c),
        .ram_read_data(ram_read_data),
        .ram_ready(ram_ready),
        .irq_read_data(irq_read_data),
        .irq_ready(irq_ready),
        .timer_read_data(timer_read_data),
        .timer_ready(timer_ready),
        .uart0_read_data(uart0_read_data),
        .uart0_ready(uart0_ready),
        .uart1_read_data(uart1_read_data),
        .uart1_ready(uart1_ready),
        .uart2_read_data(uart2_read_data),
        .uart2_ready(uart2_ready),
        .gpio_read_data(gpio_read_data),
        .gpio_ready(gpio_ready),
        .qdec_read_data(qdec_read_data),
        .qdec_ready(qdec_ready),
        .i2c_read_data(i2c_read_data),
        .i2c_ready(i2c_ready)
    );

    soc_irq_ctrl irq_ctrl (
        .clk(clk),
        .reset(reset),
        .select(select_irq),
        .address(data_address[3:2]),
        .write_data(data_write_data),
        .write_strobe(data_write_strobe),
        .read_data(irq_read_data),
        .ready(irq_ready),
        .sources(irq_sources),
        .external_irq(external_irq),
        .software_irq(software_irq)
    );

    soc_timer timer (
        .clk(clk),
        .reset(reset),
        .select(select_timer),
        .address(data_address[3:2]),
        .write_data(data_write_data),
        .write_strobe(data_write_strobe),
        .read_data(timer_read_data),
        .ready(timer_ready),
        .mtime(mtime),
        .timer_irq(timer_irq)
    );

    soc_uart uart0 (
        .clk(clk),
        .reset(reset),
        .select(select_uart0),
        .address(data_address[4:2]),
        .write_data(data_write_data),
        .write_strobe(data_write_strobe),
        .read_data(uart0_read_data),
        .ready(uart0_ready),
        .irq(irq_sources[`SOC_IRQ_UART0]),
        .rx(uart0_rx),
        .tx(uart0_tx)
    );

    soc_uart uart1 (
        .clk(clk),
        .reset(reset),
        .select(select_uart1),
        .address(data_address[4:2]),
        .write_data(data_write_data),
        .write_strobe(data_write_strobe),
        .read_data(uart1_read_data),
        .ready(uart1_ready),
        .irq(irq_sources[`SOC_IRQ_UART1]),
        .rx(uart1_rx),
        .tx(uart1_tx)
    );

    soc_uart uart2 (
        .clk(clk),
        .reset(reset),
        .select(select_uart2),
        .address(data_address[4:2]),
        .write_data(data_write_data),
        .write_strobe(data_write_strobe),
        .read_data(uart2_read_data),
        .ready(uart2_ready),
        .irq(irq_sources[`SOC_IRQ_UART2]),
        .rx(uart2_rx),
        .tx(uart2_tx)
    );

    soc_gpio gpio (
        .clk(clk),
        .reset(reset),
        .select(select_gpio),
        .address(data_address[3:2]),
        .write_data(data_write_data),
        .write_strobe(data_write_strobe),
        .read_data(gpio_read_data),
        .ready(gpio_ready),
        .gpio_out(gpio_out),
        .gpio_in(gpio_in)
    );

    soc_qdec #(
        .FILTER_CYCLES(QDEC_FILTER_CYCLES)
    ) qdec (
        .clk(clk),
        .reset(reset),
        .select(select_qdec),
        .address(data_address[4:2]),
        .write_data(data_write_data),
        .write_strobe(data_write_strobe),
        .read_data(qdec_read_data),
        .ready(qdec_ready),
        .enc0_a(enc0_a),
        .enc0_b(enc0_b),
        .enc1_a(enc1_a),
        .enc1_b(enc1_b),
        .irq0(irq_sources[`SOC_IRQ_ENC0]),
        .irq1(irq_sources[`SOC_IRQ_ENC1])
    );

    soc_i2c i2c (
        .clk(clk),
        .reset(reset),
        .select(select_i2c),
        .address(data_address[4:2]),
        .write_data(data_write_data),
        .write_strobe(data_write_strobe),
        .read_data(i2c_read_data),
        .ready(i2c_ready),
        .irq(irq_sources[`SOC_IRQ_I2C]),
        .scl(i2c_scl),
        .sda(i2c_sda)
    );

endmodule
