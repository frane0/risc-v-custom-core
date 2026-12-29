`timescale 1ns/1ps

// Open-drain I2C slave with a 256-byte register file. A write sets the
// pointer then stores bytes; a read returns bytes from the pointer.
// stretch_enable holds SCL low for 40 clocks after the address ACK.
module i2c_slave_model #(
    parameter [6:0] SLAVE_ADDR = 7'h28
) (
    input  wire clk,
    inout  wire scl,
    inout  wire sda,
    input  wire stretch_enable
);

    localparam [2:0] ST_IDLE  = 3'd0;
    localparam [2:0] ST_ADDR  = 3'd1;
    localparam [2:0] ST_ACK   = 3'd2;
    localparam [2:0] ST_WRITE = 3'd3;
    localparam [2:0] ST_READ  = 3'd4;
    localparam [2:0] ST_MACK  = 3'd5;

    reg [7:0] memory [0:255];
    reg [7:0] pointer;
    reg [7:0] shift;
    reg [3:0] bit_count;
    reg [2:0] state;
    reg       rw_bit;
    reg       got_pointer;
    reg       sda_drive_low;
    reg       scl_drive_low;
    reg       stretch_pending;
    integer   i;

    assign sda = sda_drive_low ? 1'b0 : 1'bz;
    assign scl = scl_drive_low ? 1'b0 : 1'bz;

    initial begin
        for (i = 0; i < 256; i = i + 1)
            memory[i] = 8'h00;
        pointer         = 8'h00;
        shift           = 8'h00;
        bit_count       = 4'd0;
        state           = ST_IDLE;
        rw_bit          = 1'b0;
        got_pointer     = 1'b0;
        sda_drive_low   = 1'b0;
        scl_drive_low   = 1'b0;
        stretch_pending = 1'b0;
    end

    // START: SDA falls while SCL is high. STOP: SDA rises while SCL is high.
    always @(negedge sda) begin
        if (scl === 1'b1) begin
            state           = ST_ADDR;
            bit_count       = 4'd0;
            shift           = 8'h00;
            sda_drive_low   = 1'b0;
            stretch_pending = 1'b0;
            got_pointer     = 1'b0;
        end
    end

    always @(posedge sda) begin
        if (scl === 1'b1) begin
            state         = ST_IDLE;
            sda_drive_low = 1'b0;
            scl_drive_low = 1'b0;
        end
    end

    always @(posedge scl) begin
        case (state)
            ST_ADDR, ST_WRITE: begin
                shift     = {shift[6:0], sda};
                bit_count = bit_count + 4'd1;
            end
            ST_MACK: begin
                if (sda === 1'b1)
                    state = ST_IDLE;
            end
            default: ;
        endcase
    end

    always @(negedge scl) begin
        case (state)
            ST_ADDR: begin
                if (bit_count == 4'd8) begin
                    rw_bit = shift[0];
                    if (shift[7:1] == SLAVE_ADDR) begin
                        sda_drive_low = 1'b1;
                        state         = ST_ACK;
                        if (!rw_bit)
                            got_pointer = 1'b0;
                        if (stretch_enable)
                            stretch_pending = 1'b1;
                    end else begin
                        sda_drive_low = 1'b0;
                        state         = ST_IDLE;
                    end
                end
            end
            ST_ACK: begin
                sda_drive_low = 1'b0;
                bit_count     = 4'd0;
                if (rw_bit) begin
                    shift         = memory[pointer];
                    sda_drive_low = ~memory[pointer][7];
                    state         = ST_READ;
                end else begin
                    state = ST_WRITE;
                end
                if (stretch_pending) begin
                    scl_drive_low   = 1'b1;
                    stretch_pending = 1'b0;
                end
            end
            ST_WRITE: begin
                if (bit_count == 4'd8) begin
                    if (!got_pointer) begin
                        pointer     = shift;
                        got_pointer = 1'b1;
                    end else begin
                        memory[pointer] = shift;
                        pointer         = pointer + 8'd1;
                    end
                    sda_drive_low = 1'b1;
                    state         = ST_ACK;
                    rw_bit        = 1'b0;
                end
            end
            ST_READ: begin
                if (bit_count == 4'd7) begin
                    sda_drive_low = 1'b0;
                    state         = ST_MACK;
                    pointer       = pointer + 8'd1;
                    bit_count     = 4'd0;
                end else begin
                    bit_count     = bit_count + 4'd1;
                    sda_drive_low = ~shift[7 - bit_count];
                end
            end
            default: sda_drive_low = 1'b0;
        endcase
    end

    always @(posedge scl_drive_low) begin
        repeat (40) @(posedge clk);
        scl_drive_low = 1'b0;
    end

endmodule
