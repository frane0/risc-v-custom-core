onerror {quit -code 2}

if {[file exists work]} {
    vdel -lib work -all
}
vlib work
vmap work work

vlog -work work +incdir+rtl/include \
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
