onerror {quit -code 2}

set script_dir [file dirname [file normalize [info script]]]
set project_root [file normalize [file join $script_dir ..]]
cd $project_root

if {[file exists work]} {
    vdel -lib work -all
}
vlib work
vmap work work

vlog -work work +incdir+rtl \
    rtl/rv32i_alu.v \
    rtl/rv32i_regfile.v \
    rtl/rv32i_imm_gen.v \
    rtl/rv32i_decoder.v \
    rtl/rv32i_core.v \
    tb/rv32i_core_tb.v

vsim -c work.rv32i_core_tb
run -all

set errors [examine -radix decimal /rv32i_core_tb/error_count]
if {$errors != 0} {
    echo "Regression failed with $errors errors"
    quit -code 1
}

echo "Regression passed"
quit -code 0
