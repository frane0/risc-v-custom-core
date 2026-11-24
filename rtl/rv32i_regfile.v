module rv32i_regfile (
    input  wire        clk,
    input  wire        write_enable,
    input  wire [4:0]  read_addr_1,
    input  wire [4:0]  read_addr_2,
    input  wire [4:0]  write_addr,
    input  wire [31:0] write_data,
    output wire [31:0] read_data_1,
    output wire [31:0] read_data_2
);

    reg [31:0] registers [0:31];

    assign read_data_1 = (read_addr_1 == 5'd0) ? 32'd0
                                               : registers[read_addr_1];
    assign read_data_2 = (read_addr_2 == 5'd0) ? 32'd0
                                               : registers[read_addr_2];

    always @(posedge clk) begin
        if (write_enable && (write_addr != 5'd0))
            registers[write_addr] <= write_data;
    end

endmodule
