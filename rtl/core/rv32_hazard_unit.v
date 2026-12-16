module rv32_hazard_unit (
    // From the ID/EX stage
    input  wire [4:0]  rs1_address,
    input  wire [4:0]  rs2_address,
    input  wire        branch_redirect_valid,
    input  wire        mdu_stall,

    // From the MEM/WB stage
    input  wire        wb_write_enable,
    input  wire [4:0]  wb_write_address,
    input  wire        data_wait,

    // Trap entry or MRET at the commit point
    input  wire        trap_redirect_valid,

    output wire        forward_rs1,
    output wire        forward_rs2,

    output wire        stall_if,
    output wire        stall_if_idex,
    output wire        stall_idex_memwb,

    output wire        flush_if_idex,
    output wire        flush_idex_memwb
);

    wire wb_writes_register;

    assign wb_writes_register = wb_write_enable && (wb_write_address != 5'd0);

    assign forward_rs1 = wb_writes_register && (wb_write_address == rs1_address);
    assign forward_rs2 = wb_writes_register && (wb_write_address == rs2_address);

    // A multi-cycle MDU operation holds its instruction in ID/EX and sends
    // bubbles into MEM/WB until the result is ready. A bus wait freezes the
    // whole pipeline, including a taken branch sitting in ID/EX. No trap can
    // be raised while MEM/WB waits.
    assign stall_if         = mdu_stall || data_wait;
    assign stall_if_idex    = mdu_stall || data_wait;
    assign stall_idex_memwb = data_wait;

    assign flush_if_idex    = trap_redirect_valid || (branch_redirect_valid && !data_wait);
    assign flush_idex_memwb = trap_redirect_valid || (mdu_stall && !data_wait);

endmodule
