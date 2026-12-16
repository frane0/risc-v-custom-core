`include "rv32_defs.vh"

module rv32_memwb_stage (
    // From the ID/EX -> MEM/WB pipeline register
    input  wire        memwb_valid,
    input  wire [31:0] memwb_instruction,
    input  wire [31:0] memwb_pc,
    input  wire        memwb_exc_valid,
    input  wire [31:0] memwb_exc_cause,
    input  wire [31:0] memwb_exc_tval,
    input  wire [4:0]  memwb_rd,
    input  wire        memwb_reg_write,
    input  wire [31:0] memwb_result,
    input  wire        memwb_mem_read,
    input  wire        memwb_mem_write,
    input  wire [1:0]  memwb_mem_size,
    input  wire        memwb_mem_unsigned,
    input  wire [31:0] memwb_store_data,
    input  wire        memwb_csr_enable,
    input  wire [1:0]  memwb_csr_op,
    input  wire        memwb_csr_write_intent,
    input  wire        memwb_mret,

    // Data memory. data_access_fault must depend on the address only, never
    // on data_request; a write lands on the edge where data_ready is high.
    output wire [31:0] data_address,
    output wire        data_request,
    output wire [31:0] data_write_data,
    output wire [3:0]  data_write_strobe,
    input  wire [31:0] data_read_data,
    input  wire        data_ready,
    input  wire        data_access_fault,
    output wire        data_wait,

    // CSR file
    output wire [11:0] csr_address,
    output wire        csr_write_intent,
    input  wire [31:0] csr_read_data,
    input  wire        csr_illegal_access,
    output wire        csr_write_enable,
    output reg  [31:0] csr_write_data,
    input  wire [1:0]  privilege_mode,

    // Register file write port and forwarding source
    output wire        wb_write_enable,
    output wire [4:0]  wb_write_address,
    output wire [31:0] wb_write_data,

    // Synchronous exception of the instruction in MEM/WB; the trap unit
    // decides between it and an interrupt.
    output reg         exception_event,
    output reg  [31:0] exception_cause,
    output reg  [31:0] exception_value,
    input  wire        interrupt_take,
    input  wire        trap_event,
    output wire [31:0] trap_event_pc,
    output wire        mret_commit,

    output wire        trace_valid,
    output wire [31:0] trace_pc,
    output wire [31:0] trace_instruction,
    output wire        trace_rd_write,
    output wire [4:0]  trace_rd_address,
    output wire [31:0] trace_rd_data
);

    wire [31:0] lsu_write_data;
    wire [3:0]  lsu_write_strobe;
    wire [31:0] load_data;
    wire        memory_access;
    wire        instruction_commits;
    wire [31:0] csr_operand;

    assign data_address  = memwb_result;
    assign memory_access = memwb_mem_read || memwb_mem_write;

    rv32_lsu lsu (
        .address(data_address),
        .mem_size(memwb_mem_size),
        .mem_unsigned(memwb_mem_unsigned),
        .store_data(memwb_store_data),
        .write_data(lsu_write_data),
        .write_strobe(lsu_write_strobe),
        .read_data(data_read_data),
        .load_data(load_data)
    );

    assign csr_address      = memwb_instruction[31:20];
    assign csr_write_intent = memwb_csr_write_intent;
    assign csr_operand      = memwb_result;

    always @(*) begin
        case (memwb_csr_op)
            `CSR_OP_W: csr_write_data = csr_operand;
            `CSR_OP_S: csr_write_data = csr_read_data | csr_operand;
            `CSR_OP_C: csr_write_data = csr_read_data & ~csr_operand;
            default:   csr_write_data = csr_read_data;
        endcase
    end

    always @(*) begin
        exception_event = 1'b0;
        exception_cause = 32'd0;
        exception_value = 32'd0;

        if (memwb_valid) begin
            if (memwb_exc_valid) begin
                exception_event = 1'b1;
                exception_cause = memwb_exc_cause;
                exception_value = memwb_exc_tval;
            end else if ((memwb_csr_enable && csr_illegal_access) ||
                         (memwb_mret && (privilege_mode != `PRIV_M))) begin
                exception_event = 1'b1;
                exception_cause = `CAUSE_ILLEGAL_INSTR;
                exception_value = memwb_instruction;
            end else if (memory_access && data_access_fault) begin
                exception_event = 1'b1;
                exception_cause = memwb_mem_read ? `CAUSE_LOAD_ACCESS
                                                 : `CAUSE_STORE_ACCESS;
                exception_value = data_address;
            end
        end
    end

    assign trap_event_pc = memwb_pc;

    // Only accesses that will complete reach the bus, so a read never pops a
    // device FIFO for an instruction that then traps.
    assign data_request = memwb_valid && memory_access &&
                          !exception_event && !interrupt_take;
    assign data_wait    = data_request && !data_ready;

    assign instruction_commits = memwb_valid && !trap_event && !data_wait;

    assign mret_commit      = instruction_commits && memwb_mret;
    assign csr_write_enable = instruction_commits && memwb_csr_enable &&
                              memwb_csr_write_intent;

    assign data_write_data   = lsu_write_data;
    assign data_write_strobe = (data_request && memwb_mem_write)
                             ? lsu_write_strobe : 4'b0000;

    assign wb_write_enable  = instruction_commits && memwb_reg_write;
    assign wb_write_address = memwb_rd;
    assign wb_write_data    = memwb_mem_read   ? load_data     :
                              memwb_csr_enable ? csr_read_data :
                                                 memwb_result;

    assign trace_valid       = instruction_commits;
    assign trace_pc          = memwb_pc;
    assign trace_instruction = memwb_instruction;
    assign trace_rd_write    = wb_write_enable && (memwb_rd != 5'd0);
    assign trace_rd_address  = memwb_rd;
    assign trace_rd_data     = wb_write_data;

endmodule
