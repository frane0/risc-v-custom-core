// DE2 top level: PLL, reset synchronizer and the SoC.
//   gpio_out[17:0]  -> LEDR          gpio_in[17:0]  <- SW
//   gpio_out[26:18] -> LEDG          gpio_in[20:18] <- KEY[3:1], pressed = 1
//   gpio_out[31]    -> BNO055 reset (1 holds the sensor in reset)
//   IMU_SDA/IMU_SCL -> BNO055 I2C, open-drain on GPIO_0[9]/[10]
module RISC_V_Custom_Core (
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

    // Assert reset asynchronously from the push button. Deassert it only
    // after PLL lock has been sampled on two consecutive core clock edges.
    always @(posedge core_clock or negedge KEY[0]) begin
        if (!KEY[0])
            reset_synchronizer <= 2'b00;
        else
            reset_synchronizer <= {reset_synchronizer[0], pll_locked};
    end

    assign reset = !reset_synchronizer[1];

    soc_top #(
        .INIT_FILE("programs/kernel.hex")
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
        .i2c_sda(IMU_SDA),
        .trap_valid(),
        .trap_cause()
    );

    assign LEDR        = gpio_out[17:0];
    assign LEDG        = gpio_out[26:18];
    assign IMU_RESET_N = !gpio_out[31];

endmodule
