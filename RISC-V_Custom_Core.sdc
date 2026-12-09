create_clock -name CLOCK_50 -period 20.000 [get_ports {CLOCK_50}]
derive_pll_clocks
derive_clock_uncertainty

# KEY0 is an asynchronous board-level reset input. Its release is synchronized
# after the PLL has locked.
set_false_path -from [get_ports {KEY0}]

# LEDs are human-visible status outputs, not synchronous interfaces.
set_false_path -to [get_ports {LEDR[*]}]
set_false_path -to [get_ports {LEDG[*]}]
