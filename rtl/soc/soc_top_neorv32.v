`include "soc_defs.vh"

// Same 32 KB RAM and MMIO map as soc_top, with NEORV32 as the CPU.
// Instruction fetch uses the data port through the XBUS bridge. The RAM
// fetch port is tied off. Existing soc_top.v is unchanged.
module soc_top_neorv32 #(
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
    inout  wire        i2c_sda
);

    wire [31:0] xbus_adr;
    wire [31:0] xbus_dat_o;
    wire        xbus_we;
    wire [3:0]  xbus_sel;
    wire        xbus_stb;
    wire        xbus_cyc;
    wire [31:0] xbus_dat_i;
    wire        xbus_ack;
    wire        xbus_err;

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
    wire [31:0] unused_fetch_data;
    wire        unused_fetch_ready;

    neorv32_cpu_wrap cpu (
        .clk_i(clk),
        .rstn_i(!reset),
        .irq_msi_i(software_irq),
        .irq_mti_i(timer_irq),
        .irq_mei_i(external_irq),
        .mtime_i(mtime),
        .xbus_adr_o(xbus_adr),
        .xbus_dat_o(xbus_dat_o),
        .xbus_we_o(xbus_we),
        .xbus_sel_o(xbus_sel),
        .xbus_stb_o(xbus_stb),
        .xbus_cyc_o(xbus_cyc),
        .xbus_dat_i(xbus_dat_i),
        .xbus_ack_i(xbus_ack),
        .xbus_err_i(xbus_err)
    );

    neorv32_xbus_bridge bridge (
        .clk(clk),
        .reset(reset),
        .xbus_adr(xbus_adr),
        .xbus_dat_o(xbus_dat_o),
        .xbus_we(xbus_we),
        .xbus_sel(xbus_sel),
        .xbus_stb(xbus_stb),
        .xbus_cyc(xbus_cyc),
        .xbus_dat_i(xbus_dat_i),
        .xbus_ack(xbus_ack),
        .xbus_err(xbus_err),
        .address(data_address),
        .request(data_request),
        .write_data(data_write_data),
        .write_strobe(data_write_strobe),
        .read_data(data_read_data),
        .ready(data_ready),
        .access_fault(data_access_fault)
    );

    soc_ram #(
        .INIT_FILE(INIT_FILE)
    ) ram (
        .clk(clk),
        .reset(reset),
        .fetch_address(32'd0),
        .fetch_next_address(32'd0),
        .fetch_data(unused_fetch_data),
        .fetch_ready(unused_fetch_ready),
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
