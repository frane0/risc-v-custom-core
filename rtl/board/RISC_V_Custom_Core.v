module RISC_V_Custom_Core (
    input  wire        CLOCK_50,
    input  wire        KEY0,
    output wire [17:0] LEDR,
    output wire [8:0]  LEDG
);

    localparam [31:0] HOST_ADDRESS = 32'h00001000;

    reg [1:0] reset_synchronizer;
    reg       pass_latched;
    reg       fail_latched;
    // Stand-in for the SoC timer's mtime until the SoC stage exists.
    reg [63:0] time_counter;

    wire core_clock;
    wire pll_locked;
    wire reset;
    wire [31:0] instruction_address;
    wire [31:0] instruction_read_data;
    wire        instruction_access_fault;
    wire [31:0] data_address;
    wire [31:0] data_write_data;
    wire [3:0]  data_write_strobe;
    wire [31:0] data_read_data;
    wire        data_access_fault;
    wire        trap_valid;
    wire [31:0] trap_cause;
    wire [31:0] trap_pc;
    wire [31:0] trap_value;
    wire        trace_valid;
    wire [31:0] trace_pc;
    wire [31:0] trace_instruction;
    wire        trace_rd_write;
    wire [4:0]  trace_rd_address;
    wire [31:0] trace_rd_data;

    core_pll clock_generator (
        .inclk0(CLOCK_50),
        .areset(!KEY0),
        .c0(core_clock),
        .locked(pll_locked)
    );

    // Assert reset asynchronously from the push button. Deassert it only
    // after PLL lock has been sampled on two consecutive core clock edges.
    always @(posedge core_clock or negedge KEY0) begin
        if (!KEY0)
            reset_synchronizer <= 2'b00;
        else
            reset_synchronizer <= {reset_synchronizer[0], pll_locked};
    end

    assign reset = !reset_synchronizer[1];

    simple_imem #(
        .WORDS(256),
        .BASE_ADDRESS(32'h00000000),
        .INIT_FILE("programs/smoke.hex"),
        .INIT_WORDS(4)
    ) instruction_memory (
        .address(instruction_address),
        .read_data(instruction_read_data),
        .access_fault(instruction_access_fault)
    );

    simple_dmem #(
        .WORDS(256),
        .BASE_ADDRESS(32'h00001000),
        .INIT_FILE("")
    ) data_memory (
        .clk(core_clock),
        .address(data_address),
        .write_data(data_write_data),
        .write_strobe(data_write_strobe),
        .read_data(data_read_data),
        .access_fault(data_access_fault)
    );

    rv32_core #(
        .RESET_PC(32'h00000000)
    ) core (
        .clk(core_clock),
        .reset(reset),
        .instruction_address(instruction_address),
        .instruction_read_data(instruction_read_data),
        .instruction_access_fault(instruction_access_fault),
        .data_address(data_address),
        .data_write_data(data_write_data),
        .data_write_strobe(data_write_strobe),
        .data_read_data(data_read_data),
        .data_access_fault(data_access_fault),
        .time_value(time_counter),
        .trap_valid(trap_valid),
        .trap_cause(trap_cause),
        .trap_pc(trap_pc),
        .trap_value(trap_value),
        .trace_valid(trace_valid),
        .trace_pc(trace_pc),
        .trace_instruction(trace_instruction),
        .trace_rd_write(trace_rd_write),
        .trace_rd_address(trace_rd_address),
        .trace_rd_data(trace_rd_data)
    );

    always @(posedge core_clock) begin
        if (reset)
            time_counter <= 64'd0;
        else
            time_counter <= time_counter + 64'd1;
    end

    always @(posedge core_clock) begin
        if (reset) begin
            pass_latched <= 1'b0;
            fail_latched <= 1'b0;
        end else if ((data_write_strobe != 4'b0000) &&
                     (data_address == HOST_ADDRESS)) begin
            if (data_write_data == 32'd1)
                pass_latched <= 1'b1;
            else
                fail_latched <= 1'b1;
        end
    end

    assign LEDR = {instruction_address[16:2],
                   fail_latched, trap_valid, pass_latched};
    assign LEDG = {trap_cause[6:0], !reset, trap_valid};

endmodule
