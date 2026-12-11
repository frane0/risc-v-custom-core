module rv32_lsu (
    input  wire [31:0] address,
    input  wire [1:0]  mem_size,
    input  wire        mem_unsigned,

    input  wire [31:0] store_data,
    output reg  [31:0] write_data,
    output reg  [3:0]  write_strobe,

    input  wire [31:0] read_data,
    output reg  [31:0] load_data
);

    reg [31:0] shifted_read_data;

    always @(*) begin
        case (address[1:0])
            2'b00: shifted_read_data = read_data;
            2'b01: shifted_read_data = read_data >> 8;
            2'b10: shifted_read_data = read_data >> 16;
            2'b11: shifted_read_data = read_data >> 24;
            default: shifted_read_data = read_data;
        endcase

        case (mem_size)
            2'b00: begin
                load_data = mem_unsigned
                          ? {24'd0, shifted_read_data[7:0]}
                          : {{24{shifted_read_data[7]}}, shifted_read_data[7:0]};
            end
            2'b01: begin
                load_data = mem_unsigned
                          ? {16'd0, shifted_read_data[15:0]}
                          : {{16{shifted_read_data[15]}}, shifted_read_data[15:0]};
            end
            default: load_data = shifted_read_data;
        endcase
    end

    always @(*) begin
        write_data   = 32'd0;
        write_strobe = 4'b0000;

        case (mem_size)
            2'b00: begin
                case (address[1:0])
                    2'b00: begin
                        write_data   = {24'd0, store_data[7:0]};
                        write_strobe = 4'b0001;
                    end
                    2'b01: begin
                        write_data   = {16'd0, store_data[7:0], 8'd0};
                        write_strobe = 4'b0010;
                    end
                    2'b10: begin
                        write_data   = {8'd0, store_data[7:0], 16'd0};
                        write_strobe = 4'b0100;
                    end
                    2'b11: begin
                        write_data   = {store_data[7:0], 24'd0};
                        write_strobe = 4'b1000;
                    end
                    default: begin
                        write_data   = 32'd0;
                        write_strobe = 4'b0000;
                    end
                endcase
            end
            2'b01: begin
                if (address[1] == 1'b0) begin
                    write_data   = {16'd0, store_data[15:0]};
                    write_strobe = 4'b0011;
                end else begin
                    write_data   = {store_data[15:0], 16'd0};
                    write_strobe = 4'b1100;
                end
            end
            2'b10: begin
                write_data   = store_data;
                write_strobe = 4'b1111;
            end
            default: begin
                write_data   = 32'd0;
                write_strobe = 4'b0000;
            end
        endcase
    end

endmodule
