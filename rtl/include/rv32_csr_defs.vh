`ifndef RV32_CSR_DEFS_VH
`define RV32_CSR_DEFS_VH

// Machine information registers (read-only)
`define CSR_MVENDORID  12'hF11
`define CSR_MARCHID    12'hF12
`define CSR_MIMPID     12'hF13
`define CSR_MHARTID    12'hF14

// Machine trap setup
`define CSR_MSTATUS    12'h300
`define CSR_MISA       12'h301
`define CSR_MIE        12'h304
`define CSR_MTVEC      12'h305
`define CSR_MSTATUSH   12'h310

// Machine trap handling
`define CSR_MSCRATCH   12'h340
`define CSR_MEPC       12'h341
`define CSR_MCAUSE     12'h342
`define CSR_MTVAL      12'h343
`define CSR_MIP        12'h344

// mstatus bit positions
`define MSTATUS_MIE    3
`define MSTATUS_MPIE   7
`define MSTATUS_MPP_LO 11
`define MSTATUS_MPP_HI 12

// RV32 (MXL=1), I, M and U extensions
`define MISA_VALUE     32'h40101100

`endif
