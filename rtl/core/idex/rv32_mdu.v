module rv32_mdu (
    input  wire        clk,
    input  wire        reset,

    // Held high while the MDU instruction sits in ID/EX
    input  wire        request,
    // Drops the operation when the requesting instruction is flushed
    input  wire        abort,
    // Keeps a finished result while the pipeline is stalled on a bus access
    input  wire        hold,
    input  wire [2:0]  operation,   // funct3 of the M instruction
    input  wire [31:0] operand_a,
    input  wire [31:0] operand_b,

    output wire        ready,
    output reg  [31:0] result
);

    localparam [1:0] STATE_IDLE     = 2'd0;
    localparam [1:0] STATE_MULTIPLY = 2'd1;
    localparam [1:0] STATE_DIVIDE   = 2'd2;
    localparam [1:0] STATE_DONE     = 2'd3;

    reg [1:0]  state;
    reg [2:0]  operation_reg;
    reg [32:0] multiplicand;
    reg [32:0] multiplier;
    reg [63:0] product;

    reg [31:0] divisor;
    reg [31:0] quotient;
    reg [31:0] remainder;
    reg [4:0]  divide_count;
    reg        quotient_negative;
    reg        remainder_negative;
    reg        divide_by_zero;

    wire        is_divide;
    wire        a_signed;
    wire        b_signed;
    wire        a_negative;
    wire        b_negative;
    wire [31:0] a_magnitude;
    wire [31:0] b_magnitude;
    wire [65:0] full_product;
    wire [32:0] shifted_remainder;
    wire [32:0] trial_difference;

    assign is_divide = operation[2];

    // rs1 is signed for MULH/MULHSU/DIV/REM, rs2 for MULH/DIV/REM.
    // MUL's low word is the same either way.
    assign a_signed = (operation == 3'b001) || (operation == 3'b010) ||
                      (operation == 3'b100) || (operation == 3'b110);
    assign b_signed = (operation == 3'b001) ||
                      (operation == 3'b100) || (operation == 3'b110);

    assign a_negative  = a_signed && operand_a[31];
    assign b_negative  = b_signed && operand_b[31];
    assign a_magnitude = a_negative ? -operand_a : operand_a;
    assign b_magnitude = b_negative ? -operand_b : operand_b;

    assign full_product = $signed(multiplicand) * $signed(multiplier);

    assign shifted_remainder = {remainder, quotient[31]};
    assign trial_difference  = shifted_remainder - {1'b0, divisor};

    assign ready = (state == STATE_DONE);

    always @(posedge clk) begin
        if (reset || abort) begin
            state <= STATE_IDLE;
        end else begin
            case (state)
                STATE_IDLE: begin
                    if (request) begin
                        operation_reg <= operation;
                        if (is_divide) begin
                            divisor            <= b_magnitude;
                            quotient           <= a_magnitude;
                            remainder          <= 32'd0;
                            divide_count       <= 5'd0;
                            quotient_negative  <= a_negative ^ b_negative;
                            remainder_negative <= a_negative;
                            divide_by_zero     <= (operand_b == 32'd0);
                            state              <= STATE_DIVIDE;
                        end else begin
                            multiplicand <= {a_signed && operand_a[31], operand_a};
                            multiplier   <= {b_signed && operand_b[31], operand_b};
                            state        <= STATE_MULTIPLY;
                        end
                    end
                end

                STATE_MULTIPLY: begin
                    product <= full_product[63:0];
                    state   <= STATE_DONE;
                end

                STATE_DIVIDE: begin
                    if (!trial_difference[32]) begin
                        remainder <= trial_difference[31:0];
                        quotient  <= {quotient[30:0], 1'b1};
                    end else begin
                        remainder <= shifted_remainder[31:0];
                        quotient  <= {quotient[30:0], 1'b0};
                    end
                    divide_count <= divide_count + 5'd1;
                    if (divide_count == 5'd31)
                        state <= STATE_DONE;
                end

                STATE_DONE: begin
                    if (!hold)
                        state <= STATE_IDLE;
                end
            endcase
        end
    end

    always @(*) begin
        case (operation_reg)
            3'b000: result = product[31:0];                         // MUL
            3'b001,                                                 // MULH
            3'b010,                                                 // MULHSU
            3'b011: result = product[63:32];                        // MULHU
            3'b100,                                                 // DIV
            3'b101: result = divide_by_zero    ? 32'hffffffff :     // DIVU
                             quotient_negative ? -quotient : quotient;
            default: result = remainder_negative ? -remainder       // REM, REMU
                                                 : remainder;
        endcase
    end

endmodule
