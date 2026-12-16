`include "rv32_defs.vh"

module rv32_core #(
    parameter [31:0] RESET_PC    = 32'h00000000,
    parameter [31:0] MTVEC_RESET = 32'h00000000
) (
    input  wire        clk,
    input  wire        reset,

    // Instruction port. instruction_next_address is the PC of the next cycle,
    // so a synchronous memory can return the word without a bubble.
    output wire [31:0] instruction_address,
    output wire [31:0] instruction_next_address,
    input  wire [31:0] instruction_read_data,
    input  wire        instruction_ready,
    input  wire        instruction_access_fault,

    // Data port. data_access_fault must depend on the address only. A write
    // takes effect on the edge where data_request, data_write_strobe and
    // data_ready are all high; read data is sampled when data_ready is high.
    output wire [31:0] data_address,
    output wire        data_request,
    output wire [31:0] data_write_data,
    output wire [3:0]  data_write_strobe,
    input  wire [31:0] data_read_data,
    input  wire        data_ready,
    input  wire        data_access_fault,

    // Platform real-time counter (mtime), read through time/timeh
    input  wire [63:0] time_value,

    // Level-sensitive machine interrupt lines (mip.MSIP/MTIP/MEIP)
    input  wire        software_irq,
    input  wire        timer_irq,
    input  wire        external_irq,

    output reg         trap_valid,
    output reg  [31:0] trap_cause,
    output reg  [31:0] trap_pc,
    output reg  [31:0] trap_value,

    output wire        trace_valid,
    output wire [31:0] trace_pc,
    output wire [31:0] trace_instruction,
    output wire        trace_rd_write,
    output wire [4:0]  trace_rd_address,
    output wire [31:0] trace_rd_data
);

    // IF stage outputs
    wire        if_valid;
    wire [31:0] if_instruction;
    wire [31:0] if_pc;
    wire        if_exc_valid;
    wire [31:0] if_exc_cause;

    // IF -> ID/EX pipeline register outputs
    wire        idex_valid;
    wire [31:0] idex_instruction;
    wire [31:0] idex_pc;
    wire        idex_exc_valid;
    wire [31:0] idex_exc_cause;

    // ID/EX stage outputs
    wire [4:0]  rs1_address;
    wire [4:0]  rs2_address;
    wire        mdu_stall;
    wire        branch_redirect_valid;
    wire [31:0] branch_redirect_target;
    wire        ex_exc_valid;
    wire [31:0] ex_exc_cause;
    wire [31:0] ex_exc_tval;
    wire [4:0]  ex_rd;
    wire        ex_reg_write;
    wire [31:0] ex_result;
    wire        ex_mem_read;
    wire        ex_mem_write;
    wire [1:0]  ex_mem_size;
    wire        ex_mem_unsigned;
    wire [31:0] ex_store_data;
    wire        ex_csr_enable;
    wire [1:0]  ex_csr_op;
    wire        ex_csr_write_intent;
    wire        ex_mret;

    // ID/EX -> MEM/WB pipeline register outputs
    wire        memwb_valid;
    wire [31:0] memwb_instruction;
    wire [31:0] memwb_pc;
    wire        memwb_exc_valid;
    wire [31:0] memwb_exc_cause;
    wire [31:0] memwb_exc_tval;
    wire [4:0]  memwb_rd;
    wire        memwb_reg_write;
    wire [31:0] memwb_result;
    wire        memwb_mem_read;
    wire        memwb_mem_write;
    wire [1:0]  memwb_mem_size;
    wire        memwb_mem_unsigned;
    wire [31:0] memwb_store_data;
    wire        memwb_csr_enable;
    wire [1:0]  memwb_csr_op;
    wire        memwb_csr_write_intent;
    wire        memwb_mret;

    // MEM/WB stage outputs
    wire        wb_write_enable;
    wire [4:0]  wb_write_address;
    wire [31:0] wb_write_data;
    wire        data_wait;
    wire        exception_event;
    wire [31:0] exception_cause;
    wire [31:0] exception_value;
    wire [31:0] trap_event_pc;
    wire        mret_commit;

    // Trap unit outputs
    wire        interrupt_take;
    wire        trap_event;
    wire [31:0] trap_event_cause;
    wire [31:0] trap_event_value;
    reg         data_wait_q;
    wire [31:0] mip_value;
    wire [11:0] csr_address;
    wire        csr_write_intent;
    wire        csr_write_enable;
    wire [31:0] csr_write_data;

    // CSR file outputs
    wire [31:0] csr_read_data;
    wire        csr_illegal_access;
    wire [1:0]  privilege_mode;
    wire [31:0] mtvec;
    wire [31:0] mepc;
    wire [31:0] mie;
    wire        mstatus_mie;
    wire [31:0]  pmp_cfg;
    wire [127:0] pmp_addr;
    wire         pmp_csr_write;

    // PMP checker outputs
    wire        pmp_fetch_fault;
    wire        pmp_data_fault;

    wire        trap_redirect_valid;
    wire [31:0] trap_redirect_target;

    // Hazard unit outputs
    wire        forward_rs1;
    wire        forward_rs2;
    wire        stall_if;
    wire        stall_if_idex;
    wire        stall_idex_memwb;
    wire        flush_if_idex;
    wire        flush_idex_memwb;

    rv32_if_stage #(
        .RESET_PC(RESET_PC)
    ) if_stage (
        .clk(clk),
        .reset(reset),
        .stall(stall_if),
        .trap_redirect_valid(trap_redirect_valid),
        .trap_redirect_target(trap_redirect_target),
        .branch_redirect_valid(branch_redirect_valid),
        .branch_redirect_target(branch_redirect_target),
        .instruction_address(instruction_address),
        .instruction_next_address(instruction_next_address),
        .instruction_read_data(instruction_read_data),
        .instruction_ready(instruction_ready),
        .instruction_access_fault(instruction_access_fault || pmp_fetch_fault),
        .if_valid(if_valid),
        .if_instruction(if_instruction),
        .if_pc(if_pc),
        .if_exc_valid(if_exc_valid),
        .if_exc_cause(if_exc_cause)
    );

    rv32_pipe_if_idex pipe_if_idex (
        .clk(clk),
        .reset(reset),
        .stall(stall_if_idex),
        .flush(flush_if_idex),
        .if_valid(if_valid),
        .if_instruction(if_instruction),
        .if_pc(if_pc),
        .if_exc_valid(if_exc_valid),
        .if_exc_cause(if_exc_cause),
        .idex_valid(idex_valid),
        .idex_instruction(idex_instruction),
        .idex_pc(idex_pc),
        .idex_exc_valid(idex_exc_valid),
        .idex_exc_cause(idex_exc_cause)
    );

    rv32_idex_stage idex_stage (
        .clk(clk),
        .reset(reset),
        .mdu_abort(trap_redirect_valid),
        .pipeline_hold(data_wait),
        .mdu_stall(mdu_stall),
        .idex_valid(idex_valid),
        .idex_instruction(idex_instruction),
        .idex_pc(idex_pc),
        .idex_exc_valid(idex_exc_valid),
        .idex_exc_cause(idex_exc_cause),
        .wb_write_enable(wb_write_enable),
        .wb_write_address(wb_write_address),
        .wb_write_data(wb_write_data),
        .forward_rs1(forward_rs1),
        .forward_rs2(forward_rs2),
        .privilege_mode(privilege_mode),
        .rs1_address(rs1_address),
        .rs2_address(rs2_address),
        .branch_redirect_valid(branch_redirect_valid),
        .branch_redirect_target(branch_redirect_target),
        .ex_exc_valid(ex_exc_valid),
        .ex_exc_cause(ex_exc_cause),
        .ex_exc_tval(ex_exc_tval),
        .ex_rd(ex_rd),
        .ex_reg_write(ex_reg_write),
        .ex_result(ex_result),
        .ex_mem_read(ex_mem_read),
        .ex_mem_write(ex_mem_write),
        .ex_mem_size(ex_mem_size),
        .ex_mem_unsigned(ex_mem_unsigned),
        .ex_store_data(ex_store_data),
        .ex_csr_enable(ex_csr_enable),
        .ex_csr_op(ex_csr_op),
        .ex_csr_write_intent(ex_csr_write_intent),
        .ex_mret(ex_mret)
    );

    rv32_pipe_idex_memwb pipe_idex_memwb (
        .clk(clk),
        .reset(reset),
        .stall(stall_idex_memwb),
        .flush(flush_idex_memwb),
        .idex_valid(idex_valid),
        .idex_instruction(idex_instruction),
        .idex_pc(idex_pc),
        .idex_exc_valid(ex_exc_valid),
        .idex_exc_cause(ex_exc_cause),
        .idex_exc_tval(ex_exc_tval),
        .idex_rd(ex_rd),
        .idex_reg_write(ex_reg_write),
        .idex_result(ex_result),
        .idex_mem_read(ex_mem_read),
        .idex_mem_write(ex_mem_write),
        .idex_mem_size(ex_mem_size),
        .idex_mem_unsigned(ex_mem_unsigned),
        .idex_store_data(ex_store_data),
        .idex_csr_enable(ex_csr_enable),
        .idex_csr_op(ex_csr_op),
        .idex_csr_write_intent(ex_csr_write_intent),
        .idex_mret(ex_mret),
        .memwb_valid(memwb_valid),
        .memwb_instruction(memwb_instruction),
        .memwb_pc(memwb_pc),
        .memwb_exc_valid(memwb_exc_valid),
        .memwb_exc_cause(memwb_exc_cause),
        .memwb_exc_tval(memwb_exc_tval),
        .memwb_rd(memwb_rd),
        .memwb_reg_write(memwb_reg_write),
        .memwb_result(memwb_result),
        .memwb_mem_read(memwb_mem_read),
        .memwb_mem_write(memwb_mem_write),
        .memwb_mem_size(memwb_mem_size),
        .memwb_mem_unsigned(memwb_mem_unsigned),
        .memwb_store_data(memwb_store_data),
        .memwb_csr_enable(memwb_csr_enable),
        .memwb_csr_op(memwb_csr_op),
        .memwb_csr_write_intent(memwb_csr_write_intent),
        .memwb_mret(memwb_mret)
    );

    rv32_memwb_stage memwb_stage (
        .memwb_valid(memwb_valid),
        .memwb_instruction(memwb_instruction),
        .memwb_pc(memwb_pc),
        .memwb_exc_valid(memwb_exc_valid),
        .memwb_exc_cause(memwb_exc_cause),
        .memwb_exc_tval(memwb_exc_tval),
        .memwb_rd(memwb_rd),
        .memwb_reg_write(memwb_reg_write),
        .memwb_result(memwb_result),
        .memwb_mem_read(memwb_mem_read),
        .memwb_mem_write(memwb_mem_write),
        .memwb_mem_size(memwb_mem_size),
        .memwb_mem_unsigned(memwb_mem_unsigned),
        .memwb_store_data(memwb_store_data),
        .memwb_csr_enable(memwb_csr_enable),
        .memwb_csr_op(memwb_csr_op),
        .memwb_csr_write_intent(memwb_csr_write_intent),
        .memwb_mret(memwb_mret),
        .data_address(data_address),
        .data_request(data_request),
        .data_write_data(data_write_data),
        .data_write_strobe(data_write_strobe),
        .data_read_data(data_read_data),
        .data_ready(data_ready),
        .data_access_fault(data_access_fault || pmp_data_fault),
        .data_wait(data_wait),
        .csr_address(csr_address),
        .csr_write_intent(csr_write_intent),
        .csr_read_data(csr_read_data),
        .csr_illegal_access(csr_illegal_access),
        .csr_write_enable(csr_write_enable),
        .csr_write_data(csr_write_data),
        .privilege_mode(privilege_mode),
        .wb_write_enable(wb_write_enable),
        .wb_write_address(wb_write_address),
        .wb_write_data(wb_write_data),
        .exception_event(exception_event),
        .exception_cause(exception_cause),
        .exception_value(exception_value),
        .interrupt_take(interrupt_take),
        .trap_event(trap_event),
        .trap_event_pc(trap_event_pc),
        .mret_commit(mret_commit),
        .trace_valid(trace_valid),
        .trace_pc(trace_pc),
        .trace_instruction(trace_instruction),
        .trace_rd_write(trace_rd_write),
        .trace_rd_address(trace_rd_address),
        .trace_rd_data(trace_rd_data)
    );

    rv32_csr_file #(
        .MTVEC_RESET(MTVEC_RESET)
    ) csr_file (
        .clk(clk),
        .reset(reset),
        .read_address(csr_address),
        .write_intent(csr_write_intent),
        .read_data(csr_read_data),
        .illegal_access(csr_illegal_access),
        .write_enable(csr_write_enable),
        .write_address(csr_address),
        .write_data(csr_write_data),
        .trap_enter(trap_event),
        .trap_cause(trap_event_cause),
        .trap_pc(trap_event_pc),
        .trap_value(trap_event_value),
        .mret(mret_commit),
        .instret_increment(trace_valid),
        .time_value(time_value),
        .mip_value(mip_value),
        .mie(mie),
        .mstatus_mie_out(mstatus_mie),
        .privilege_mode(privilege_mode),
        .mtvec(mtvec),
        .mepc(mepc),
        .pmp_cfg(pmp_cfg),
        .pmp_addr(pmp_addr),
        .pmp_csr_write(pmp_csr_write)
    );

    rv32_pmp #(
        .ENTRIES(4)
    ) pmp_fetch (
        .pmp_cfg(pmp_cfg),
        .pmp_addr(pmp_addr),
        .privilege_mode(privilege_mode),
        .address(instruction_address),
        .check_read(1'b0),
        .check_write(1'b0),
        .check_execute(1'b1),
        .fault(pmp_fetch_fault)
    );

    rv32_pmp #(
        .ENTRIES(4)
    ) pmp_data (
        .pmp_cfg(pmp_cfg),
        .pmp_addr(pmp_addr),
        .privilege_mode(privilege_mode),
        .address(data_address),
        .check_read(memwb_mem_read),
        .check_write(memwb_mem_write),
        .check_execute(1'b0),
        .fault(pmp_data_fault)
    );

    assign mip_value = ({31'd0, software_irq} << `IRQ_MSI) |
                       ({31'd0, timer_irq}    << `IRQ_MTI) |
                       ({31'd0, external_irq} << `IRQ_MEI);

    // Set while MEM/WB waits on the bus, so an interrupt cannot cancel an
    // access the device has already seen.
    always @(posedge clk) begin
        if (reset)
            data_wait_q <= 1'b0;
        else
            data_wait_q <= data_wait;
    end

    rv32_trap_unit trap_unit (
        .memwb_valid(memwb_valid),
        .access_in_flight(data_wait_q),
        .exception_event(exception_event),
        .exception_cause(exception_cause),
        .exception_value(exception_value),
        .mip(mip_value),
        .mie(mie),
        .mstatus_mie(mstatus_mie),
        .privilege_mode(privilege_mode),
        .interrupt_take(interrupt_take),
        .trap_event(trap_event),
        .trap_cause(trap_event_cause),
        .trap_value(trap_event_value)
    );

    // A committed PMP CSR write also redirects to pc+4, so the two younger
    // instructions are re-fetched under the new permissions.
    assign trap_redirect_valid  = trap_event || mret_commit || pmp_csr_write;
    assign trap_redirect_target = trap_event  ? mtvec :
                                  mret_commit ? mepc  :
                                                memwb_pc + 32'd4;

    rv32_hazard_unit hazard_unit (
        .rs1_address(rs1_address),
        .rs2_address(rs2_address),
        .branch_redirect_valid(branch_redirect_valid),
        .mdu_stall(mdu_stall),
        .wb_write_enable(wb_write_enable),
        .wb_write_address(wb_write_address),
        .data_wait(data_wait),
        .trap_redirect_valid(trap_redirect_valid),
        .forward_rs1(forward_rs1),
        .forward_rs2(forward_rs2),
        .stall_if(stall_if),
        .stall_if_idex(stall_if_idex),
        .stall_idex_memwb(stall_idex_memwb),
        .flush_if_idex(flush_if_idex),
        .flush_idex_memwb(flush_idex_memwb)
    );

    // Debug view of the first trap since reset; execution continues at mtvec.
    always @(posedge clk) begin
        if (reset) begin
            trap_valid <= 1'b0;
            trap_cause <= 32'd0;
            trap_pc    <= 32'd0;
            trap_value <= 32'd0;
        end else if (!trap_valid && trap_event) begin
            trap_valid <= 1'b1;
            trap_cause <= trap_event_cause;
            trap_pc    <= trap_event_pc;
            trap_value <= trap_event_value;
        end
    end

endmodule
