`include "soc_defs.vh"

// Collects level-sensitive device interrupts into mip.MEIP and provides
// mip.MSIP.
//   +0x0 pending (read-only, raw source levels)
//   +0x4 enable
//   +0x8 software interrupt, bit 0 drives MSIP
// Sources: UART0/1/2 (bits 0-2), encoder 0/1 (bits 3-4), I2C master (bit 5).
// A source is cleared at the device itself (for the 16550, by servicing the
// condition reported in IIR; for the quadrature decoder, by writing
// irq_status; for the I2C master, by writing IACK in the command register).
// Reads take one wait cycle.
module soc_irq_ctrl (
    input  wire        clk,
    input  wire        reset,

    input  wire        select,
    input  wire [3:2]  address,
    input  wire [31:0] write_data,
    input  wire [3:0]  write_strobe,
    output reg  [31:0] read_data,
    output wire        ready,

    input  wire [`SOC_IRQ_SOURCES-1:0] sources,
    output reg         external_irq,
    output wire        software_irq
);

    reg [`SOC_IRQ_SOURCES-1:0] enable;
    reg        msip;
    reg        read_done;

    wire write = select && (write_strobe != 4'b0000);

    assign ready        = write || read_done;
    assign software_irq = msip;

    always @(posedge clk) begin
        if (reset) begin
            enable       <= {`SOC_IRQ_SOURCES{1'b0}};
            msip         <= 1'b0;
            external_irq <= 1'b0;
            read_done    <= 1'b0;
        end else begin
            if (write && (address == 2'd1))
                enable <= write_data[`SOC_IRQ_SOURCES-1:0];
            if (write && (address == 2'd2))
                msip <= write_data[0];
            external_irq <= |(sources & enable);
            read_done    <= select && !write && !read_done;
        end

        case (address)
            2'd0:    read_data <= {{(32-`SOC_IRQ_SOURCES){1'b0}}, sources};
            2'd1:    read_data <= {{(32-`SOC_IRQ_SOURCES){1'b0}}, enable};
            2'd2:    read_data <= {31'd0, msip};
            default: read_data <= 32'd0;
        endcase
    end

endmodule
