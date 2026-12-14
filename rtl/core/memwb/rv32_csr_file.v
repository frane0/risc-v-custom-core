`include "rv32_defs.vh"
`include "rv32_csr_defs.vh"

module rv32_csr_file #(
    parameter [31:0] MTVEC_RESET = 32'h00000000
) (
    input  wire        clk,
    input  wire        reset,

    // Combinational read and legality check for the instruction in MEM/WB
    input  wire [11:0] read_address,
    input  wire        write_intent,
    output reg  [31:0] read_data,
    output wire        illegal_access,

    // CSR instruction write, only on commit
    input  wire        write_enable,
    input  wire [11:0] write_address,
    input  wire [31:0] write_data,

    input  wire        trap_enter,
    input  wire [31:0] trap_cause,
    input  wire [31:0] trap_pc,
    input  wire [31:0] trap_value,

    input  wire        mret,

    // Zicntr inputs: one retired instruction this cycle, and the platform mtime
    input  wire        instret_increment,
    input  wire [63:0] time_value,

    output reg  [1:0]  privilege_mode,
    output wire [31:0] mtvec,
    output wire [31:0] mepc
);

    reg        mstatus_mie;
    reg        mstatus_mpie;
    reg [1:0]  mstatus_mpp;
    reg [31:0] mie_reg;
    reg [31:0] mtvec_reg;
    reg [31:0] mscratch_reg;
    reg [31:0] mepc_reg;
    reg [31:0] mcause_reg;
    reg [31:0] mtval_reg;
    reg [63:0] mcycle_reg;
    reg [63:0] minstret_reg;
    reg [2:0]  mcounteren_reg;
    reg        inhibit_cy;
    reg        inhibit_ir;

    reg        address_exists;
    wire [31:0] mstatus_value;
    wire [31:0] mcounteren_value;
    wire [31:0] mcountinhibit_value;
    wire        hpm_csr;
    wire        user_counter;

    // Only Machine-level software, timer and external interrupt enables exist.
    localparam [31:0] MIE_MASK = 32'h00000888;

    assign mstatus_value = {19'd0, mstatus_mpp, 3'd0, mstatus_mpie,
                            3'd0, mstatus_mie, 3'd0};
    assign mcounteren_value    = {29'd0, mcounteren_reg};
    assign mcountinhibit_value = {29'd0, inhibit_ir, 1'b0, inhibit_cy};

    // mhpmcounter3..31(h), hpmcounter3..31(h) and mhpmevent3..31 read as zero.
    assign hpm_csr = (((read_address[11:8] == 4'hB) || (read_address[11:8] == 4'hC)) &&
                      (read_address[6:5] == 2'b00) && (read_address[4:0] >= 5'd3)) ||
                     ((read_address[11:5] == 7'b0011_001) && (read_address[4:0] >= 5'd3));

    // 0xC00-0xC1F and 0xC80-0xC9F; bit index in mcounteren is address[4:0].
    assign user_counter = (read_address[11:8] == 4'hC) && (read_address[6:5] == 2'b00);

    assign mtvec = mtvec_reg;
    assign mepc  = mepc_reg;

    always @(*) begin
        address_exists = 1'b1;
        case (read_address)
            `CSR_MVENDORID: read_data = 32'd0;
            `CSR_MARCHID:   read_data = 32'd0;
            `CSR_MIMPID:    read_data = 32'd0;
            `CSR_MHARTID:   read_data = 32'd0;
            `CSR_MSTATUS:   read_data = mstatus_value;
            `CSR_MISA:      read_data = `MISA_VALUE;
            `CSR_MIE:       read_data = mie_reg;
            `CSR_MTVEC:     read_data = mtvec_reg;
            `CSR_MSTATUSH:  read_data = 32'd0;
            `CSR_MSCRATCH:  read_data = mscratch_reg;
            `CSR_MEPC:      read_data = mepc_reg;
            `CSR_MCAUSE:    read_data = mcause_reg;
            `CSR_MTVAL:     read_data = mtval_reg;
            `CSR_MIP:       read_data = 32'd0;
            `CSR_MCOUNTEREN:    read_data = mcounteren_value;
            `CSR_MCOUNTINHIBIT: read_data = mcountinhibit_value;
            `CSR_MCYCLE,    `CSR_CYCLE:    read_data = mcycle_reg[31:0];
            `CSR_MCYCLEH,   `CSR_CYCLEH:   read_data = mcycle_reg[63:32];
            `CSR_MINSTRET,  `CSR_INSTRET:  read_data = minstret_reg[31:0];
            `CSR_MINSTRETH, `CSR_INSTRETH: read_data = minstret_reg[63:32];
            `CSR_TIME:      read_data = time_value[31:0];
            `CSR_TIMEH:     read_data = time_value[63:32];
            default: begin
                read_data      = 32'd0;
                address_exists = hpm_csr;
            end
        endcase
    end

    assign illegal_access = !address_exists ||
                            (write_intent && (read_address[11:10] == 2'b11)) ||
                            (read_address[9:8] > privilege_mode) ||
                            (user_counter && (privilege_mode == `PRIV_U) &&
                             !(read_address[4:0] < 5'd3 &&
                               mcounteren_reg[read_address[1:0]]));

    always @(posedge clk) begin
        if (reset) begin
            privilege_mode <= `PRIV_M;
            mstatus_mie    <= 1'b0;
            mstatus_mpie   <= 1'b0;
            mstatus_mpp    <= `PRIV_M;
            mie_reg        <= 32'd0;
            mtvec_reg      <= {MTVEC_RESET[31:2], 2'b00};
            mscratch_reg   <= 32'd0;
            mepc_reg       <= 32'd0;
            mcause_reg     <= 32'd0;
            mtval_reg      <= 32'd0;
            mcounteren_reg <= 3'd0;
            inhibit_cy     <= 1'b0;
            inhibit_ir     <= 1'b0;
        end else if (trap_enter) begin
            privilege_mode <= `PRIV_M;
            mstatus_mpie   <= mstatus_mie;
            mstatus_mie    <= 1'b0;
            mstatus_mpp    <= privilege_mode;
            mepc_reg       <= {trap_pc[31:2], 2'b00};
            mcause_reg     <= trap_cause;
            mtval_reg      <= trap_value;
        end else if (mret) begin
            privilege_mode <= mstatus_mpp;
            mstatus_mie    <= mstatus_mpie;
            mstatus_mpie   <= 1'b1;
            mstatus_mpp    <= `PRIV_U;
        end else if (write_enable) begin
            case (write_address)
                `CSR_MSTATUS: begin
                    mstatus_mie  <= write_data[`MSTATUS_MIE];
                    mstatus_mpie <= write_data[`MSTATUS_MPIE];
                    // WARL: unsupported encodings fall back to U
                    mstatus_mpp  <= (write_data[`MSTATUS_MPP_HI:`MSTATUS_MPP_LO] == `PRIV_M)
                                  ? `PRIV_M : `PRIV_U;
                end
                `CSR_MIE:      mie_reg      <= write_data & MIE_MASK;
                // Direct mode only
                `CSR_MTVEC:    mtvec_reg    <= {write_data[31:2], 2'b00};
                `CSR_MSCRATCH: mscratch_reg <= write_data;
                `CSR_MEPC:     mepc_reg     <= {write_data[31:2], 2'b00};
                `CSR_MCAUSE:   mcause_reg   <= write_data;
                `CSR_MTVAL:    mtval_reg    <= write_data;
                `CSR_MCOUNTEREN: mcounteren_reg <= write_data[2:0];
                `CSR_MCOUNTINHIBIT: begin
                    inhibit_cy <= write_data[`COUNTER_CY];
                    inhibit_ir <= write_data[`COUNTER_IR];
                end
                default: ;
            endcase
        end
    end

    // Counters advance even in trap cycles; an explicit CSR write to a half wins
    // over that cycle's increment.
    always @(posedge clk) begin
        if (reset) begin
            mcycle_reg   <= 64'd0;
            minstret_reg <= 64'd0;
        end else begin
            if (write_enable && (write_address == `CSR_MCYCLE))
                mcycle_reg[31:0] <= write_data;
            else if (write_enable && (write_address == `CSR_MCYCLEH))
                mcycle_reg[63:32] <= write_data;
            else if (!inhibit_cy)
                mcycle_reg <= mcycle_reg + 64'd1;

            if (write_enable && (write_address == `CSR_MINSTRET))
                minstret_reg[31:0] <= write_data;
            else if (write_enable && (write_address == `CSR_MINSTRETH))
                minstret_reg[63:32] <= write_data;
            else if (instret_increment && !inhibit_ir)
                minstret_reg <= minstret_reg + 64'd1;
        end
    end

endmodule
