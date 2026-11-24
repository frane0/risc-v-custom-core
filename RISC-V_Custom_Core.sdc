create_clock -name CLOCK_50 -period 20.000 [get_ports {CLOCK_50}]

# KEY[0] is an asynchronous board-level reset input. Its deassertion is
# synchronized by two flip-flops before it reaches the core.
set_false_path -from [get_ports {KEY[0]}] -to [get_registers {*reset_synchronizer*}]
