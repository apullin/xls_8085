// m8085_alu.v - Rev 0 ALU for the clean-sheet m8085 core

`timescale 1ns / 1ps

module m8085_alu (
    input  wire [3:0] op,
    input  wire [7:0] a,
    input  wire [7:0] b,
    input  wire [6:0] flags_in,
    output reg  [7:0] result,
    output reg  [6:0] flags_out
);

    localparam ALU_ADD  = 4'd0;
    localparam ALU_ADC  = 4'd1;
    localparam ALU_SUB  = 4'd2;
    localparam ALU_SBB  = 4'd3;
    localparam ALU_ANA  = 4'd4;
    localparam ALU_XRA  = 4'd5;
    localparam ALU_ORA  = 4'd6;
    localparam ALU_CMP  = 4'd7;
    localparam ALU_INC  = 4'd8;
    localparam ALU_DEC  = 4'd9;
    localparam ALU_PASS = 4'd15;

    function automatic parity_even;
        input [7:0] value;
        begin
            parity_even = ~^value;
        end
    endfunction

    reg [8:0] sum9;
    reg [8:0] diff9;
    reg [7:0] calc_result;
    reg       calc_carry;
    reg       calc_aux;
    reg       calc_overflow;

    always @(*) begin
        result = a;
        flags_out = flags_in;
        sum9 = 9'h000;
        diff9 = 9'h000;
        calc_result = a;
        calc_carry = flags_in[0];
        calc_aux = flags_in[2];
        calc_overflow = flags_in[6];

        case (op)
            ALU_ADD: begin
                sum9 = {1'b0, a} + {1'b0, b};
                calc_result = sum9[7:0];
                calc_carry = sum9[8];
                calc_aux = ({1'b0, a[3:0]} + {1'b0, b[3:0]}) > 5'h0F;
                calc_overflow = (~(a[7] ^ b[7])) & (a[7] ^ calc_result[7]);
                result = calc_result;
                flags_out = {
                    calc_overflow, 1'b0, calc_result[7], (calc_result == 8'h00),
                    calc_aux, parity_even(calc_result), calc_carry
                };
            end

            ALU_ADC: begin
                sum9 = {1'b0, a} + {1'b0, b} + {8'h00, flags_in[0]};
                calc_result = sum9[7:0];
                calc_carry = sum9[8];
                calc_aux = ({1'b0, a[3:0]} + {1'b0, b[3:0]} + {4'h0, flags_in[0]}) > 5'h0F;
                calc_overflow = (~(a[7] ^ b[7])) & (a[7] ^ calc_result[7]);
                result = calc_result;
                flags_out = {
                    calc_overflow, 1'b0, calc_result[7], (calc_result == 8'h00),
                    calc_aux, parity_even(calc_result), calc_carry
                };
            end

            ALU_SUB: begin
                diff9 = {1'b0, a} - {1'b0, b};
                calc_result = diff9[7:0];
                calc_carry = diff9[8];
                calc_aux = a[3:0] < b[3:0];
                calc_overflow = (a[7] ^ b[7]) & (a[7] ^ calc_result[7]);
                result = calc_result;
                flags_out = {
                    calc_overflow, 1'b0, calc_result[7], (calc_result == 8'h00),
                    calc_aux, parity_even(calc_result), calc_carry
                };
            end

            ALU_SBB: begin
                diff9 = {1'b0, a} - {1'b0, b} - {8'h00, flags_in[0]};
                calc_result = diff9[7:0];
                calc_carry = diff9[8];
                calc_aux = {1'b0, a[3:0]} < ({1'b0, b[3:0]} + {4'h0, flags_in[0]});
                calc_overflow = (a[7] ^ b[7]) & (a[7] ^ calc_result[7]);
                result = calc_result;
                flags_out = {
                    calc_overflow, 1'b0, calc_result[7], (calc_result == 8'h00),
                    calc_aux, parity_even(calc_result), calc_carry
                };
            end

            ALU_ANA: begin
                calc_result = a & b;
                result = calc_result;
                flags_out = {
                    1'b0, 1'b0, calc_result[7], (calc_result == 8'h00),
                    1'b1, parity_even(calc_result), 1'b0
                };
            end

            ALU_XRA: begin
                calc_result = a ^ b;
                result = calc_result;
                flags_out = {
                    1'b0, 1'b0, calc_result[7], (calc_result == 8'h00),
                    1'b0, parity_even(calc_result), 1'b0
                };
            end

            ALU_ORA: begin
                calc_result = a | b;
                result = calc_result;
                flags_out = {
                    1'b0, 1'b0, calc_result[7], (calc_result == 8'h00),
                    1'b0, parity_even(calc_result), 1'b0
                };
            end

            ALU_CMP: begin
                diff9 = {1'b0, a} - {1'b0, b};
                calc_result = diff9[7:0];
                calc_carry = diff9[8];
                calc_aux = a[3:0] < b[3:0];
                calc_overflow = (a[7] ^ b[7]) & (a[7] ^ calc_result[7]);
                result = a;
                flags_out = {
                    calc_overflow, 1'b0, calc_result[7], (calc_result == 8'h00),
                    calc_aux, parity_even(calc_result), calc_carry
                };
            end

            ALU_INC: begin
                sum9 = {1'b0, a} + 9'h001;
                calc_result = sum9[7:0];
                calc_aux = ({1'b0, a[3:0]} + 5'h01) > 5'h0F;
                calc_overflow = (a == 8'h7F);
                result = calc_result;
                flags_out = {
                    calc_overflow, 1'b0, calc_result[7], (calc_result == 8'h00),
                    calc_aux, parity_even(calc_result), flags_in[0]
                };
            end

            ALU_DEC: begin
                diff9 = {1'b0, a} - 9'h001;
                calc_result = diff9[7:0];
                calc_aux = (a[3:0] == 4'h0);
                calc_overflow = (a == 8'h80);
                result = calc_result;
                flags_out = {
                    calc_overflow, 1'b0, calc_result[7], (calc_result == 8'h00),
                    calc_aux, parity_even(calc_result), flags_in[0]
                };
            end

            default: begin
                result = b;
                flags_out = flags_in;
            end
        endcase
    end

endmodule
