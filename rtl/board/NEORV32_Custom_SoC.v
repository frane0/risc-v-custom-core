// DE2 top level for the NEORV32 CPU on the existing custom SoC map.
// Pinout matches RISC_V_Custom_Core so the same board wiring can be reused.
module NEORV32_Custom_SoC (
    input  wire        CLOCK_50,
    input  wire [3:0]  KEY,
    input  wire [17:0] SW,
    output wire [17:0] LEDR,
    output wire [8:0]  LEDG,

    input  wire        UART_RXD,
    output wire        UART_TXD,

    output wire        IMU_TX,
    input  wire        IMU_RX,
    output wire        IMU_RESET_N,
    output wire        TELEM_TX,
    input  wire        TELEM_RX,

    input  wire        ENC0_A,
    input  wire        ENC0_B,
    input  wire        ENC1_A,
    input  wire        ENC1_B,

    inout  wire        IMU_SDA,
    inout  wire        IMU_SCL
);

    reg  [1:0]  reset_synchronizer;
    wire        core_clock;
    wire        pll_locked;
    wire        reset;
    wire [31:0] gpio_out;

    core_pll clock_generator (
        .inclk0(CLOCK_50),
        .areset(!KEY[0]),
        .c0(core_clock),
        .locked(pll_locked)
    );

    always @(posedge core_clock or negedge KEY[0]) begin
        if (!KEY[0])
            reset_synchronizer <= 2'b00;
        else
            reset_synchronizer <= {reset_synchronizer[0], pll_locked};
    end

    assign reset = !reset_synchronizer[1];

    soc_top_neorv32 #(
        .INIT_FILE("programs/neorv32_kernel.hex")
    ) soc (
        .clk(core_clock),
        .reset(reset),
        .uart0_rx(IMU_RX),
        .uart0_tx(IMU_TX),
        .uart1_rx(TELEM_RX),
        .uart1_tx(TELEM_TX),
        .uart2_rx(UART_RXD),
        .uart2_tx(UART_TXD),
        .gpio_out(gpio_out),
        .gpio_in({11'd0, ~KEY[3:1], SW}),
        .enc0_a(ENC0_A),
        .enc0_b(ENC0_B),
        .enc1_a(ENC1_A),
        .enc1_b(ENC1_B),
        .i2c_scl(IMU_SCL),
        .i2c_sda(IMU_SDA)
    );

    assign LEDR        = gpio_out[17:0];
    assign LEDG        = gpio_out[26:18];
    assign IMU_RESET_N = !gpio_out[31];

endmodule
