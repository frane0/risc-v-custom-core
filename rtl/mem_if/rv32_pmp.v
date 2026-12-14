`include "rv32_defs.vh"
`include "rv32_csr_defs.vh"

// Combinational PMP check with 4-byte granularity. Accesses are naturally
// aligned by the time they get here, so checking the base address is enough.
module rv32_pmp #(
    parameter ENTRIES = 4
) (
    input  wire [8*ENTRIES-1:0]  pmp_cfg,
    input  wire [32*ENTRIES-1:0] pmp_addr,
    input  wire [1:0]            privilege_mode,

    input  wire [31:0]           address,
    input  wire                  check_read,
    input  wire                  check_write,
    input  wire                  check_execute,

    output reg                   fault
);

    // pmpaddr holds physical address bits [33:2]
    wire [31:0]        word_address = {2'b00, address[31:2]};
    wire [ENTRIES-1:0] entry_match;
    wire [ENTRIES-1:0] entry_allow;

    genvar g;
    generate
        for (g = 0; g < ENTRIES; g = g + 1) begin : entry
            wire [7:0]  cfg        = pmp_cfg[8*g +: 8];
            wire [31:0] top        = pmp_addr[32*g +: 32];
            // Trailing ones plus the first zero select the NAPOT size; all ones
            // wraps to a full mask and matches the whole address space.
            wire [31:0] napot_mask = top ^ (top + 32'd1);
            wire [31:0] bottom;
            reg         match;

            if (g == 0) begin : first
                assign bottom = 32'd0;
            end else begin : rest
                assign bottom = pmp_addr[32*(g-1) +: 32];
            end

            always @(*) begin
                case (cfg[`PMP_A_HI:`PMP_A_LO])
                    `PMP_A_TOR:   match = (word_address >= bottom) && (word_address < top);
                    `PMP_A_NA4:   match = (word_address == top);
                    `PMP_A_NAPOT: match = (((word_address ^ top) & ~napot_mask) == 32'd0);
                    default:      match = 1'b0;
                endcase
            end

            assign entry_match[g] = match;
            // Unlocked entries do not restrict M-mode.
            assign entry_allow[g] = ((privilege_mode == `PRIV_M) && !cfg[`PMP_L]) ||
                                    ((!check_read    || cfg[`PMP_R]) &&
                                     (!check_write   || cfg[`PMP_W]) &&
                                     (!check_execute || cfg[`PMP_X]));
        end
    endgenerate

    integer i;
    reg     allowed;

    // The lowest-numbered matching entry decides; with no match only M-mode
    // may access.
    always @(*) begin
        allowed = (privilege_mode == `PRIV_M);
        for (i = ENTRIES - 1; i >= 0; i = i - 1)
            if (entry_match[i])
                allowed = entry_allow[i];
        fault = (check_read || check_write || check_execute) && !allowed;
    end

endmodule
