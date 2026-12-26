`include "soc_defs.vh"

// Address decoder and read/ready mux for the core's data port. The access
// fault depends on the address only, as the core requires; an unmapped
// address never reaches a slave, so the bus cannot hang.
module soc_bus_interconnect (
    input  wire [31:0] address,
    input  wire        request,

    output wire        access_fault,
    output reg  [31:0] read_data,
    output reg         ready,

    output wire        select_ram,
    output wire        select_irq,
    output wire        select_timer,
    output wire        select_uart0,
    output wire        select_uart1,
    output wire        select_uart2,
    output wire        select_gpio,
    output wire        select_qdec,
    output wire        select_i2c,

    input  wire [31:0] ram_read_data,
    input  wire        ram_ready,
    input  wire [31:0] irq_read_data,
    input  wire        irq_ready,
    input  wire [31:0] timer_read_data,
    input  wire        timer_ready,
    input  wire [31:0] uart0_read_data,
    input  wire        uart0_ready,
    input  wire [31:0] uart1_read_data,
    input  wire        uart1_ready,
    input  wire [31:0] uart2_read_data,
    input  wire        uart2_ready,
    input  wire [31:0] gpio_read_data,
    input  wire        gpio_ready,
    input  wire [31:0] qdec_read_data,
    input  wire        qdec_ready,
    input  wire [31:0] i2c_read_data,
    input  wire        i2c_ready
);

    wire [3:0] page = address[15:12];

    wire in_ram = (address[31:`SOC_RAM_ADDR_BITS+2] == 0);
    wire in_io  = (address[31:16] == `SOC_IO_PREFIX);

    // UARTs, the quadrature decoder and the I2C master have 8 register slots
    // at a 4-byte stride; IRQ, timer and GPIO have 4.
    wire hit_ram   = in_ram;
    wire hit_irq   = in_io && (page == `SOC_PAGE_SYSTEM) && (address[11:4] == 8'h00);
    wire hit_timer = in_io && (page == `SOC_PAGE_SYSTEM) && (address[11:4] == 8'h01);
    wire hit_uart0 = in_io && (page == `SOC_PAGE_UART0)  && (address[11:5] == 7'h00);
    wire hit_uart1 = in_io && (page == `SOC_PAGE_UART1)  && (address[11:5] == 7'h00);
    wire hit_uart2 = in_io && (page == `SOC_PAGE_UART2)  && (address[11:5] == 7'h00);
    wire hit_gpio  = in_io && (page == `SOC_PAGE_GPIO)   && (address[11:4] == 8'h00);
    wire hit_qdec  = in_io && (page == `SOC_PAGE_QDEC)   && (address[11:5] == 7'h00);
    wire hit_i2c   = in_io && (page == `SOC_PAGE_I2C)    && (address[11:5] == 7'h00);

    assign access_fault = !(hit_ram || hit_irq || hit_timer || hit_uart0 || hit_uart1 ||
                            hit_uart2 || hit_gpio || hit_qdec || hit_i2c);

    assign select_ram   = request && hit_ram;
    assign select_irq   = request && hit_irq;
    assign select_timer = request && hit_timer;
    assign select_uart0 = request && hit_uart0;
    assign select_uart1 = request && hit_uart1;
    assign select_uart2 = request && hit_uart2;
    assign select_gpio  = request && hit_gpio;
    assign select_qdec  = request && hit_qdec;
    assign select_i2c   = request && hit_i2c;

    always @(*) begin
        read_data = 32'd0;
        ready     = 1'b1;
        if (hit_ram) begin
            read_data = ram_read_data;
            ready     = ram_ready;
        end else if (hit_irq) begin
            read_data = irq_read_data;
            ready     = irq_ready;
        end else if (hit_timer) begin
            read_data = timer_read_data;
            ready     = timer_ready;
        end else if (hit_uart0) begin
            read_data = uart0_read_data;
            ready     = uart0_ready;
        end else if (hit_uart1) begin
            read_data = uart1_read_data;
            ready     = uart1_ready;
        end else if (hit_uart2) begin
            read_data = uart2_read_data;
            ready     = uart2_ready;
        end else if (hit_gpio) begin
            read_data = gpio_read_data;
            ready     = gpio_ready;
        end else if (hit_qdec) begin
            read_data = qdec_read_data;
            ready     = qdec_ready;
        end else if (hit_i2c) begin
            read_data = i2c_read_data;
            ready     = i2c_ready;
        end
    end

endmodule
