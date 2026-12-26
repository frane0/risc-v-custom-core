`ifndef SOC_DEFS_VH
`define SOC_DEFS_VH

// On-chip RAM: code and data, 0x0000_0000 - 0x0000_7FFF
`define SOC_RAM_WORDS       8192
`define SOC_RAM_ADDR_BITS   13

// MMIO: 0x1000_xxxx, one 4 KB page per peripheral
`define SOC_IO_PREFIX       16'h1000
`define SOC_PAGE_SYSTEM     4'h0    // IRQ controller at +0x00, timer at +0x10
`define SOC_PAGE_UART0      4'h1    // unused by the IMU; pins stay on GPIO_0[1:0]
`define SOC_PAGE_UART1      4'h2    // telemetry
`define SOC_PAGE_UART2      4'h3    // RS-232 debug console
`define SOC_PAGE_GPIO       4'h4
`define SOC_PAGE_QDEC       4'h5
`define SOC_PAGE_I2C        4'h6    // BNO055

// IRQ controller source bits
`define SOC_IRQ_UART0       0
`define SOC_IRQ_UART1       1
`define SOC_IRQ_UART2       2
`define SOC_IRQ_ENC0        3
`define SOC_IRQ_ENC1        4
`define SOC_IRQ_I2C         5
`define SOC_IRQ_SOURCES     6

`endif
