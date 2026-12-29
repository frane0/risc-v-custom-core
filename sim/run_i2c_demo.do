onerror {quit -code 2}

if {[file exists work]} {
    vdel -lib work -all
}
vlib work
vmap work work

vlog -work work -timescale 1ns/1ps \
    +incdir+rtl/include +incdir+rtl/soc/third_party/uart16550 \
    +incdir+rtl/soc/third_party/i2c \
    rtl/soc/third_party/uart16550/raminfr.v \
    rtl/soc/third_party/uart16550/uart_sync_flops.v \
    rtl/soc/third_party/uart16550/uart_tfifo.v \
    rtl/soc/third_party/uart16550/uart_rfifo.v \
    rtl/soc/third_party/uart16550/uart_transmitter.v \
    rtl/soc/third_party/uart16550/uart_receiver.v \
    rtl/soc/third_party/uart16550/uart_regs.v \
    rtl/soc/third_party/uart16550/uart_wb.v \
    rtl/soc/third_party/uart16550/uart_top.v \
    rtl/core/idex/rv32_alu.v \
    rtl/core/idex/rv32_regfile.v \
    rtl/core/idex/rv32_imm_gen.v \
    rtl/core/idex/rv32_decoder.v \
    rtl/core/idex/rv32_mdu.v \
    rtl/core/idex/rv32_idex_stage.v \
    rtl/core/if/rv32_if_stage.v \
    rtl/core/memwb/rv32_lsu.v \
    rtl/core/memwb/rv32_memwb_stage.v \
    rtl/core/memwb/rv32_csr_file.v \
    rtl/mem_if/rv32_pmp.v \
    rtl/core/rv32_pipe_if_idex.v \
    rtl/core/rv32_pipe_idex_memwb.v \
    rtl/core/rv32_hazard_unit.v \
    rtl/core/rv32_trap_unit.v \
    rtl/core/rv32_core.v \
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
    rtl/soc/soc_top.v \
    tb/i2c_slave_model.v \
    tb/i2c_demo_tb.v

vsim -c work.i2c_demo_tb
onbreak {resume}
run -all

set errors [examine -radix decimal /i2c_demo_tb/error_count]
if {$errors != 0} {
    echo "I2C demo simulation failed with $errors errors"
    quit -code 1
}

echo "I2C demo simulation passed"
quit -code 0
