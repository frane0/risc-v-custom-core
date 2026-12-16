`ifndef RV32_DEFS_VH
`define RV32_DEFS_VH

// ALU operations
`define ALU_ADD    4'd0
`define ALU_SUB    4'd1
`define ALU_SLL    4'd2
`define ALU_SLT    4'd3
`define ALU_SLTU   4'd4
`define ALU_XOR    4'd5
`define ALU_SRL    4'd6
`define ALU_SRA    4'd7
`define ALU_OR     4'd8
`define ALU_AND    4'd9

// Immediate formats
`define IMM_I      3'd0
`define IMM_S      3'd1
`define IMM_B      3'd2
`define IMM_U      3'd3
`define IMM_J      3'd4
`define IMM_CSR    3'd5

// ALU operand A selection
`define OPA_RS1    2'd0
`define OPA_PC     2'd1
`define OPA_ZERO   2'd2

// Register write-back selection
`define WB_ALU     2'd0
`define WB_MEM     2'd1
`define WB_PC4     2'd2

// Standard synchronous exception cause codes
`define CAUSE_INSTR_MISALIGNED  32'd0
`define CAUSE_INSTR_ACCESS      32'd1
`define CAUSE_ILLEGAL_INSTR     32'd2
`define CAUSE_BREAKPOINT        32'd3
`define CAUSE_LOAD_MISALIGNED   32'd4
`define CAUSE_LOAD_ACCESS       32'd5
`define CAUSE_STORE_MISALIGNED  32'd6
`define CAUSE_STORE_ACCESS      32'd7
`define CAUSE_ECALL_U           32'd8
`define CAUSE_ECALL_M           32'd11

// Machine interrupts: mip/mie bit numbers, also the mcause exception code
`define CAUSE_INTERRUPT         32'h80000000
`define IRQ_MSI                 3
`define IRQ_MTI                 7
`define IRQ_MEI                 11

// CSR operations, equal to funct3[1:0] of the CSR instructions
`define CSR_OP_W   2'b01
`define CSR_OP_S   2'b10
`define CSR_OP_C   2'b11

// Privilege modes
`define PRIV_U     2'b00
`define PRIV_M     2'b11

`endif
