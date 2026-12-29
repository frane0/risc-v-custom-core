`timescale 1ns/1ps

// Unit test for the OpenCores I2C master wrapper: register access, ACK/NACK,
// a register write/read against a slave model, clock stretching, and the
// command-complete interrupt.
module i2c_tb;

    localparam [6:0] SLAVE_ADDR = 7'h28;

    localparam [2:0] REG_PRERlo = 3'd0;
    localparam [2:0] REG_PRERhi = 3'd1;
    localparam [2:0] REG_CTR    = 3'd2;
    localparam [2:0] REG_TXR    = 3'd3;
    localparam [2:0] REG_RXR    = 3'd3;
    localparam [2:0] REG_CR     = 3'd4;
    localparam [2:0] REG_SR     = 3'd4;

    localparam [7:0] CR_STA  = 8'h80;
    localparam [7:0] CR_STO  = 8'h40;
    localparam [7:0] CR_RD   = 8'h20;
    localparam [7:0] CR_WR   = 8'h10;
    localparam [7:0] CR_ACK  = 8'h08;
    localparam [7:0] CR_IACK = 8'h01;

    reg         clk;
    reg         reset;
    reg         select;
    reg  [4:2]  address;
    reg  [31:0] write_data;
    reg  [3:0]  write_strobe;
    wire [31:0] read_data;
    wire        ready;
    wire        irq;
    wire        scl;
    wire        sda;

    reg         stretch_enable;
    integer     error_count;

    pullup(scl);
    pullup(sda);

    soc_i2c dut (
        .clk(clk),
        .reset(reset),
        .select(select),
        .address(address),
        .write_data(write_data),
        .write_strobe(write_strobe),
        .read_data(read_data),
        .ready(ready),
        .irq(irq),
        .scl(scl),
        .sda(sda)
    );

    i2c_slave_model #(
        .SLAVE_ADDR(SLAVE_ADDR)
    ) slave (
        .clk(clk),
        .scl(scl),
        .sda(sda),
        .stretch_enable(stretch_enable)
    );

    always #5 clk = ~clk;

    task expect_value;
        input [31:0] actual_value;
        input [31:0] expected_value;
        input [8*48-1:0] label;
        begin
            if (actual_value !== expected_value) begin
                $display("FAIL: %s expected=%h actual=%h",
                         label, expected_value, actual_value);
                error_count = error_count + 1;
            end
        end
    endtask

    task bus_write;
        input [4:2]  word_address;
        input [31:0] value;
        begin
            @(posedge clk);
            select       = 1'b1;
            address      = word_address;
            write_data   = value;
            write_strobe = 4'b1111;
            @(posedge clk);
            while (!ready) @(posedge clk);
            select       = 1'b0;
            write_strobe = 4'b0000;
        end
    endtask

    task bus_read;
        input  [4:2]  word_address;
        output [31:0] value;
        begin
            @(posedge clk);
            select       = 1'b1;
            address      = word_address;
            write_strobe = 4'b0000;
            @(posedge clk);
            while (!ready) @(posedge clk);
            value        = read_data;
            select       = 1'b0;
        end
    endtask

    // TIP is only set for read/write. STOP-only commands must be waited on
    // through the interrupt flag, which rises for every completed command.
    task wait_irq_flag;
        output [31:0] status;
        integer waited;
        begin
            waited = 0;
            status = 32'h0;
            while (!status[0] && (waited < 20000)) begin
                bus_read(REG_SR, status);
                waited = waited + 1;
            end
            if (!status[0]) begin
                $display("FAIL: command did not complete");
                error_count = error_count + 1;
            end
        end
    endtask

    task i2c_command;
        input  [7:0] command;
        output [31:0] status;
        begin
            bus_write(REG_CR, {24'd0, CR_IACK});
            bus_write(REG_CR, {24'd0, command});
            wait_irq_flag(status);
        end
    endtask

    task read_reg0;
        output [31:0] value;
        begin
            bus_write(REG_TXR, {24'd0, SLAVE_ADDR, 1'b0});
            i2c_command(CR_STA | CR_WR, status);
            expect_value({31'd0, status[7]}, 32'd0, "slave ACK on write address");
            bus_write(REG_TXR, 32'h00);
            i2c_command(CR_WR, status);
            bus_write(REG_TXR, {24'd0, SLAVE_ADDR, 1'b1});
            i2c_command(CR_STA | CR_WR, status);
            expect_value({31'd0, status[7]}, 32'd0, "slave ACK on read address");
            i2c_command(CR_RD | CR_ACK | CR_STO, status);
            bus_read(REG_RXR, value);
        end
    endtask

    reg [31:0] value;
    reg [31:0] status;

    initial begin
        clk            = 1'b0;
        reset          = 1'b1;
        select         = 1'b0;
        address        = 3'd0;
        write_data     = 32'd0;
        write_strobe   = 4'b0000;
        stretch_enable = 1'b0;
        error_count    = 0;

        $display("TEST: I2C master wrapper");
        repeat (4) @(posedge clk);
        reset = 1'b0;
        repeat (4) @(posedge clk);

        bus_read(REG_PRERlo, value);
        expect_value(value, 32'hff, "PRERlo reset");
        bus_read(REG_CTR, value);
        expect_value(value, 32'h00, "CTR reset");

        // Fast prescale so the unit test does not wait out a 100 kHz bit.
        bus_write(REG_PRERlo, 32'd20);
        bus_write(REG_PRERhi, 32'd0);
        bus_write(REG_CTR, 32'hc0); // core enable + interrupt enable
        bus_read(REG_PRERlo, value);
        expect_value(value, 32'd20, "PRERlo written");
        bus_read(REG_CTR, value);
        expect_value(value, 32'hc0, "CTR enable");

        // Address the slave, write register 0x00 = 0xA0, then read it back.
        bus_write(REG_TXR, {24'd0, SLAVE_ADDR, 1'b0});
        i2c_command(CR_STA | CR_WR, status);
        expect_value({31'd0, status[7]}, 32'd0, "slave ACK on write address");
        expect_value({31'd0, irq}, 32'd1, "command complete raises irq");
        bus_write(REG_CR, {24'd0, CR_IACK});
        repeat (4) @(posedge clk);
        expect_value({31'd0, irq}, 32'd0, "IACK clears irq");

        bus_write(REG_TXR, 32'h00);
        i2c_command(CR_WR, status);
        expect_value({31'd0, status[7]}, 32'd0, "slave ACK on register pointer");

        bus_write(REG_TXR, 32'ha0);
        i2c_command(CR_STO | CR_WR, status);
        expect_value({31'd0, status[7]}, 32'd0, "slave ACK on write data");
        expect_value({24'd0, slave.memory[0]}, 32'ha0, "slave stored written byte");

        read_reg0(value);
        expect_value(value, 32'ha0, "read back written byte");

        // Missing slave: NACK, then STOP.
        bus_write(REG_TXR, 32'h55);
        i2c_command(CR_STA | CR_WR, status);
        expect_value({31'd0, status[7]}, 32'd1, "NACK when no slave answers");
        i2c_command(CR_STO, status);

        // Clock stretching: the slave holds SCL after the address ACK.
        stretch_enable = 1'b1;
        read_reg0(value);
        expect_value(value, 32'ha0, "read after clock stretch");
        stretch_enable = 1'b0;

        if (error_count == 0)
            $display("PASS: I2C master wrapper");
        else
            $display("FAIL: %0d I2C checks failed", error_count);
        $stop;
    end

endmodule
