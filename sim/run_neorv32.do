onerror {quit -code 2}

if {[file exists work]} {
    vdel -lib work -all
}
vlib work
vmap work work

# ModelSim ASE cannot mix VHDL and Verilog. The CPU is the GHDL-generated
# Verilog netlist of the pinned NEORV32 configuration.
vlog -work work -timescale 1ns/1ps \
    +incdir+rtl/include +incdir+rtl/soc/third_party/uart16550 \
    +incdir+rtl/soc/third_party/i2c \
    rtl/soc/neorv32_cpu.v \
    rtl/soc/third_party/uart16550/raminfr.v \
    rtl/soc/third_party/uart16550/uart_sync_flops.v \
    rtl/soc/third_party/uart16550/uart_tfifo.v \
    rtl/soc/third_party/uart16550/uart_rfifo.v \
    rtl/soc/third_party/uart16550/uart_transmitter.v \
    rtl/soc/third_party/uart16550/uart_receiver.v \
    rtl/soc/third_party/uart16550/uart_regs.v \
    rtl/soc/third_party/uart16550/uart_wb.v \
    rtl/soc/third_party/uart16550/uart_top.v \
    rtl/soc/soc_ram.v \
    rtl/soc/soc_bus_interconnect.v \
    rtl/soc/soc_irq_ctrl.v \
    rtl/soc/soc_timer.v \
    rtl/soc/soc_gpio.v \
    rtl/soc/soc_qdec.v \
    rtl/soc/soc_uart.v \
    rtl/soc/third_party/i2c/i2c_master_bit_ctrl.v \
    rtl/soc/third_party/i2c/i2c_master_byte_ctrl.v \
    rtl/soc/third_party/i2c/i2c_master_top.v \
    rtl/soc/soc_i2c.v \
    rtl/soc/neorv32_xbus_bridge.v \
    rtl/soc/soc_top_neorv32.v \
    tb/neorv32_soc_tb.v

vsim -c work.neorv32_soc_tb
onbreak {resume}
run -all

set errors [examine -radix decimal /neorv32_soc_tb/error_count]
if {$errors != 0} {
    echo "NEORV32 SoC smoke failed with $errors errors"
    quit -code 1
}

echo "NEORV32 SoC smoke passed"
quit -code 0
