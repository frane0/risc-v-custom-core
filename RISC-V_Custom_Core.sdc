create_clock -name CLOCK_50 -period 20.000 [get_ports {CLOCK_50}]
derive_pll_clocks
derive_clock_uncertainty

# KEY[0] is an asynchronous board-level reset input. Its release is
# synchronized after the PLL has locked. The other keys and the switches are
# sampled through GPIO synchronizers.
set_false_path -from [get_ports {KEY[*]}]
set_false_path -from [get_ports {SW[*]}]

# UART and encoder inputs are asynchronous and synchronized inside the
# 16550 and the quadrature decoder.
set_false_path -from [get_ports {UART_RXD IMU_RX TELEM_RX ENC0_A ENC0_B ENC1_A ENC1_B}]

# Serial outputs, the IMU reset and LEDs are far slower than the clock.
set_false_path -to [get_ports {UART_TXD IMU_TX TELEM_TX IMU_RESET_N}]
set_false_path -to [get_ports {LEDR[*]}]
set_false_path -to [get_ports {LEDG[*]}]
