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
`define CSR_MCOUNTEREN 12'h306
`define CSR_MSTATUSH   12'h310

// Machine counter setup
`define CSR_MCOUNTINHIBIT 12'h320

// Machine trap handling
`define CSR_MSCRATCH   12'h340
`define CSR_MEPC       12'h341
`define CSR_MCAUSE     12'h342
`define CSR_MTVAL      12'h343
`define CSR_MIP        12'h344

// Physical memory protection; pmpcfg0-15 and pmpaddr0-63 all exist, only
// entries 0-3 are implemented.
`define CSR_PMPCFG0    12'h3A0
`define CSR_PMPADDR0   12'h3B0
`define CSR_PMPADDR1   12'h3B1
`define CSR_PMPADDR2   12'h3B2
`define CSR_PMPADDR3   12'h3B3
`define CSR_PMPADDR63  12'h3EF

// pmpNcfg fields
`define PMP_R          0
`define PMP_W          1
`define PMP_X          2
`define PMP_A_LO       3
`define PMP_A_HI       4
`define PMP_L          7
`define PMP_A_OFF      2'd0
`define PMP_A_TOR      2'd1
`define PMP_A_NA4      2'd2
`define PMP_A_NAPOT    2'd3

// Machine counters
`define CSR_MCYCLE     12'hB00
`define CSR_MINSTRET   12'hB02
`define CSR_MCYCLEH    12'hB80
`define CSR_MINSTRETH  12'hB82

// Unprivileged read-only counter aliases (Zicntr)
`define CSR_CYCLE      12'hC00
`define CSR_TIME       12'hC01
`define CSR_INSTRET    12'hC02
`define CSR_CYCLEH     12'hC80
`define CSR_TIMEH      12'hC81
`define CSR_INSTRETH   12'hC82

// Bit positions shared by mcounteren and mcountinhibit
`define COUNTER_CY     0
`define COUNTER_TM     1
`define COUNTER_IR     2

// mstatus bit positions
`define MSTATUS_MIE    3
`define MSTATUS_MPIE   7
`define MSTATUS_MPP_LO 11
`define MSTATUS_MPP_HI 12

// RV32 (MXL=1), I, M and U extensions
`define MISA_VALUE     32'h40101100

`endif
