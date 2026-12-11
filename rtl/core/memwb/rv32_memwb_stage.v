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

    // Data memory
    output wire [31:0] data_address,
    output wire [31:0] data_write_data,
    output wire [3:0]  data_write_strobe,
    input  wire [31:0] data_read_data,
    input  wire        data_access_fault,

    // Register file write port and forwarding source
    output wire        wb_write_enable,
    output wire [4:0]  wb_write_address,
    output wire [31:0] wb_write_data,

    // Precise trap, taken at the commit point
    output reg         trap_event,
    output reg  [31:0] trap_event_cause,
    output wire [31:0] trap_event_pc,
    output reg  [31:0] trap_event_value,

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

    always @(*) begin
        trap_event       = 1'b0;
        trap_event_cause = 32'd0;
        trap_event_value = 32'd0;

        if (memwb_valid) begin
            if (memwb_exc_valid) begin
                trap_event       = 1'b1;
                trap_event_cause = memwb_exc_cause;
                trap_event_value = memwb_exc_tval;
            end else if (memory_access && data_access_fault) begin
                trap_event       = 1'b1;
                trap_event_cause = memwb_mem_read ? `CAUSE_LOAD_ACCESS
                                                  : `CAUSE_STORE_ACCESS;
                trap_event_value = data_address;
            end
        end
    end

    assign trap_event_pc = memwb_pc;

    assign instruction_commits = memwb_valid && !trap_event;

    assign data_write_data   = lsu_write_data;
    assign data_write_strobe = (instruction_commits && memwb_mem_write)
                             ? lsu_write_strobe : 4'b0000;

    assign wb_write_enable  = instruction_commits && memwb_reg_write;
    assign wb_write_address = memwb_rd;
    assign wb_write_data    = memwb_mem_read ? load_data : memwb_result;

    assign trace_valid       = instruction_commits;
    assign trace_pc          = memwb_pc;
    assign trace_instruction = memwb_instruction;
    assign trace_rd_write    = wb_write_enable && (memwb_rd != 5'd0);
    assign trace_rd_address  = memwb_rd;
    assign trace_rd_data     = wb_write_data;

endmodule
