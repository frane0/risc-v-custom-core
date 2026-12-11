module rv32_hazard_unit (
    // From the ID/EX stage
    input  wire [4:0]  rs1_address,
    input  wire [4:0]  rs2_address,
    input  wire        branch_redirect_valid,

    // From the MEM/WB stage
    input  wire        wb_write_enable,
    input  wire [4:0]  wb_write_address,
    input  wire        trap_event,

    // Latched trap; the core halts until reset
    input  wire        halted,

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

    // Stalling IF on trap_event also blocks a younger branch redirect
    // issued in the same cycle from moving the PC.
    assign stall_if         = halted || trap_event;
    assign stall_if_idex    = halted;
    assign stall_idex_memwb = halted;

    assign flush_if_idex    = trap_event || branch_redirect_valid;
    assign flush_idex_memwb = trap_event;

endmodule
