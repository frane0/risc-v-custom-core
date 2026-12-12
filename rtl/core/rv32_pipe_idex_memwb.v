module rv32_pipe_idex_memwb(
    input  wire        clk,
    input  wire        reset,
    input  wire        stall,
    input  wire        flush,

    input  wire        idex_valid,
    input  wire [31:0] idex_instruction,
    input  wire [31:0] idex_pc,
    input  wire        idex_exc_valid,
    input  wire [31:0] idex_exc_cause,
    input  wire [31:0] idex_exc_tval,
    input  wire [4:0]  idex_rd,
    input  wire        idex_reg_write,
    input  wire [31:0] idex_result,
    input  wire        idex_mem_read,
    input  wire        idex_mem_write,
    input  wire [1:0]  idex_mem_size,
    input  wire        idex_mem_unsigned,
    input  wire [31:0] idex_store_data,
    input  wire        idex_csr_enable,
    input  wire [1:0]  idex_csr_op,
    input  wire        idex_csr_write_intent,
    input  wire        idex_mret,

    output  reg        memwb_valid,
    output  reg [31:0] memwb_instruction,
    output  reg [31:0] memwb_pc,
    output  reg        memwb_exc_valid,
    output  reg [31:0] memwb_exc_cause,
    output  reg [31:0] memwb_exc_tval,
    output  reg [4:0]  memwb_rd,
    output  reg        memwb_reg_write,
    output  reg [31:0] memwb_result,
    output  reg        memwb_mem_read,
    output  reg        memwb_mem_write,
    output  reg [1:0]  memwb_mem_size,
    output  reg        memwb_mem_unsigned,
    output  reg [31:0] memwb_store_data,
    output  reg        memwb_csr_enable,
    output  reg [1:0]  memwb_csr_op,
    output  reg        memwb_csr_write_intent,
    output  reg        memwb_mret
);
    always @(posedge clk) begin
        if(reset || flush) begin
            memwb_valid          <= 1'b0;
            memwb_exc_valid      <= 1'b0;
        end else if(!stall) begin
            memwb_valid          <= idex_valid;
            memwb_instruction    <= idex_instruction;
            memwb_pc             <= idex_pc;
            memwb_exc_valid      <= idex_exc_valid;
            memwb_exc_cause      <= idex_exc_cause;
            memwb_exc_tval       <= idex_exc_tval;
            memwb_rd             <= idex_rd;
            memwb_reg_write      <= idex_reg_write;
            memwb_result         <= idex_result;
            memwb_mem_read       <= idex_mem_read;
            memwb_mem_write      <= idex_mem_write;
            memwb_mem_size       <= idex_mem_size;
            memwb_mem_unsigned   <= idex_mem_unsigned;
            memwb_store_data     <= idex_store_data;
            memwb_csr_enable     <= idex_csr_enable;
            memwb_csr_op         <= idex_csr_op;
            memwb_csr_write_intent <= idex_csr_write_intent;
            memwb_mret           <= idex_mret;
        end
    end
endmodule