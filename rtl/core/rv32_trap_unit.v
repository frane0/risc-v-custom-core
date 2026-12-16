`include "rv32_defs.vh"
`include "rv32_csr_defs.vh"

// Chooses between the synchronous exception of the instruction in MEM/WB and
// a pending machine interrupt. The interrupt replaces that instruction: it
// does not commit and mepc points at it.
module rv32_trap_unit (
    input  wire        memwb_valid,
    // MEM/WB already has a bus access in flight; it must be allowed to finish
    input  wire        access_in_flight,

    input  wire        exception_event,
    input  wire [31:0] exception_cause,
    input  wire [31:0] exception_value,

    input  wire [31:0] mip,
    input  wire [31:0] mie,
    input  wire        mstatus_mie,
    input  wire [1:0]  privilege_mode,

    output wire        interrupt_take,
    output wire        trap_event,
    output wire [31:0] trap_cause,
    output wire [31:0] trap_value
);

    wire [31:0] pending = mip & mie;
    // M-mode interrupts are always enabled while running in U-mode.
    wire        globally_enabled = (privilege_mode == `PRIV_U) || mstatus_mie;
    reg  [31:0] interrupt_cause;

    // Standard priority: external, then software, then timer.
    always @(*) begin
        if (pending[`IRQ_MEI])
            interrupt_cause = `CAUSE_INTERRUPT | `IRQ_MEI;
        else if (pending[`IRQ_MSI])
            interrupt_cause = `CAUSE_INTERRUPT | `IRQ_MSI;
        else
            interrupt_cause = `CAUSE_INTERRUPT | `IRQ_MTI;
    end

    assign interrupt_take = memwb_valid && !exception_event && !access_in_flight &&
                            globally_enabled && (pending != 32'd0);

    assign trap_event = exception_event || interrupt_take;
    assign trap_cause = exception_event ? exception_cause : interrupt_cause;
    assign trap_value = exception_event ? exception_value : 32'd0;

endmodule
