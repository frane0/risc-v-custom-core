onerror {quit -code 2}

if {[file exists work]} {
    vdel -lib work -all
}
vlib work
vmap work work

vlog -work work +incdir+rtl \
    rtl/rv32_alu.v \
    rtl/rv32_regfile.v \
    rtl/rv32_imm_gen.v \
    rtl/rv32_decoder.v \
    rtl/rv32_core.v \
    tb/rv32_core_tb.v

vsim -c work.rv32_core_tb
onbreak {resume}
run -all

set errors [examine -radix decimal /rv32_core_tb/error_count]
if {$errors != 0} {
    echo "Regression failed with $errors errors"
    quit -code 1
}

echo "Regression passed"
quit -code 0
