`default_nettype none

// The arithmetic logic unit (ALU) is responsible for performing the core
// calculations of the processor. It takes two 32-bit operands and outputs
// a 32 bit result based on the selection operation - addition, comparison,
// shift, or logical operation. This ALU is a purely combinational block, so
// you should not attempt to add any registers or pipeline it.
module alu (
    // NOTE: Both 3'b010 and 3'b011 are used for set less than operations and
    // your implementation should output the same result for both codes. The
    // reason for this will become clear in project 3.
    //
    // Major operation selection.
    // 3'b000: addition/subtraction if `i_sub` asserted
    // 3'b001: shift left logical
    // 3'b010,
    // 3'b011: set less than/unsigned if `i_unsigned` asserted
    // 3'b100: exclusive or
    // 3'b101: shift right logical/arithmetic if `i_arith` asserted
    // 3'b110: or
    // 3'b111: and
    input  wire [ 2:0] i_opsel,
    // When asserted, addition operations should subtract instead.
    // This is only used for `i_opsel == 3'b000` (addition/subtraction).
    input  wire        i_sub,
    // When asserted, comparison operations should be treated as unsigned.
    // This is used for branch comparisons and set less than unsigned. For
    // b ranch operations, the ALU result is not used, only the comparison
    // results.
    input  wire        i_unsigned,
    // When asserted, right shifts should be treated as arithmetic instead of
    // logical. This is only used for `i_opsel == 3'b101` (shift right).
    input  wire        i_arith,
    // First 32-bit input operand.
    input  wire [31:0] i_op1,
    // Second 32-bit input operand.
    input  wire [31:0] i_op2,
    // 32-bit output result. Any carry out should be ignored.
    output wire [31:0] o_result,
    // Equality result. This is used externally to determine if a branch
    // should be taken.
    output wire        o_eq,
    // Set less than result. This is used externally to determine if a branch
    // should be taken.
    output wire        o_slt
);

    // Comparison results. These are always driven, independent of i_opsel,
    // since branches use them while the ALU may be doing something else.
    wire w_ult = (i_op1 < i_op2);
    // Same sign: unsigned compare is correct. Different signs: op1 is less
    // exactly when it is the negative one.
    wire w_slt_signed = (i_op1[31] == i_op2[31]) ? w_ult : i_op1[31];
    wire w_lt = i_unsigned ? w_ult : w_slt_signed;

    // Addition/subtraction
    wire [31:0] w_sum = i_sub ? (i_op1 - i_op2) : (i_op1 + i_op2);

    // Shift left logical, 5 stage barrel shifter
    wire [31:0] sll_1 = i_op2[0] ? {i_op1[30:0], 1'b0}  : i_op1;
    wire [31:0] sll_2 = i_op2[1] ? {sll_1[29:0], 2'b0}  : sll_1;
    wire [31:0] sll_3 = i_op2[2] ? {sll_2[27:0], 4'b0}  : sll_2;
    wire [31:0] sll_4 = i_op2[3] ? {sll_3[23:0], 8'b0}  : sll_3;
    wire [31:0] sll_5 = i_op2[4] ? {sll_4[15:0], 16'b0} : sll_4;

    // Shift right logical/arithmetic, 5 stage barrel shifter. The fill bit
    // is the sign bit for arithmetic shifts and zero for logical shifts.
    wire        fill  = i_arith & i_op1[31];
    wire [31:0] srl_1 = i_op2[0] ? {{1{fill}},  i_op1[31:1]}  : i_op1;
    wire [31:0] srl_2 = i_op2[1] ? {{2{fill}},  srl_1[31:2]}  : srl_1;
    wire [31:0] srl_3 = i_op2[2] ? {{4{fill}},  srl_2[31:4]}  : srl_2;
    wire [31:0] srl_4 = i_op2[3] ? {{8{fill}},  srl_3[31:8]}  : srl_3;
    wire [31:0] srl_5 = i_op2[4] ? {{16{fill}}, srl_4[31:16]} : srl_4;

    // Select the result for the requested operation
    reg [31:0] r_result;

    always @(*) begin
        case (i_opsel)
            3'b000:         r_result = w_sum;
            3'b001:         r_result = sll_5;
            3'b010,3'b011:  r_result = {31'b0, w_lt};
            3'b100:         r_result = i_op1 ^ i_op2;
            3'b101:         r_result = srl_5;
            3'b110:         r_result = i_op1 | i_op2;
            3'b111:         r_result = i_op1 & i_op2;
            default:        r_result = 32'h0;
        endcase
    end

    assign o_result = r_result;
    assign o_eq     = (i_op1 == i_op2);
    assign o_slt    = w_lt;
endmodule

`default_nettype wire
