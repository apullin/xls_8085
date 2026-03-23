// n8085_alu.v - 8-bit ALU with flag generation for n8085 pipeline
//
// Combinational: result and flags valid same cycle as inputs.
// Supports all 8085 ALU operations including rotate, DAA, complement.
//
// Flag bits: [6]=V, [5]=X5, [4]=S, [3]=Z, [2]=AC, [1]=P, [0]=CY

`timescale 1ns / 1ps

module n8085_alu (
    input  wire [3:0]  alu_op,
    input  wire [7:0]  operand_a,     // Usually accumulator
    input  wire [7:0]  operand_b,     // Source register or immediate
    input  wire [6:0]  flags_in,      // Current flags [V,X5,S,Z,AC,P,CY]

    output reg  [7:0]  result,
    output reg  [6:0]  flags_out      // New flags [V,X5,S,Z,AC,P,CY]
);

    // ALU operation codes
    localparam ALU_ADD  = 4'd0;   // A + B
    localparam ALU_ADC  = 4'd1;   // A + B + CY
    localparam ALU_SUB  = 4'd2;   // A - B
    localparam ALU_SBB  = 4'd3;   // A - B - CY
    localparam ALU_ANA  = 4'd4;   // A & B
    localparam ALU_XRA  = 4'd5;   // A ^ B
    localparam ALU_ORA  = 4'd6;   // A | B
    localparam ALU_CMP  = 4'd7;   // A - B (result discarded, flags only)
    localparam ALU_INC  = 4'd8;   // B + 1 (CY unchanged)
    localparam ALU_DEC  = 4'd9;   // B - 1 (CY unchanged)
    localparam ALU_RLC  = 4'd10;  // Rotate A left (bit 7 → CY and bit 0)
    localparam ALU_RRC  = 4'd11;  // Rotate A right (bit 0 → CY and bit 7)
    localparam ALU_RAL  = 4'd12;  // Rotate A left through carry
    localparam ALU_RAR  = 4'd13;  // Rotate A right through carry
    localparam ALU_DAA  = 4'd14;  // Decimal adjust accumulator
    localparam ALU_PASS = 4'd15;  // Pass B through (for MOV, MVI, etc.)

    // Flag bit positions: {V,X5,S,Z,AC,P,CY}
    localparam F_V  = 6;
    localparam F_X5 = 5;
    localparam F_S  = 4;
    localparam F_Z  = 3;
    localparam F_AC = 2;
    localparam F_P  = 1;
    localparam F_CY = 0;

    function automatic parity_even;
        input [7:0] value;
        begin
            parity_even = ~^value;
        end
    endfunction

    wire [8:0] add_sum9 = {1'b0, operand_a} + {1'b0, operand_b};
    wire [4:0] add_half = {1'b0, operand_a[3:0]} + {1'b0, operand_b[3:0]};
    wire [7:0] add_result = add_sum9[7:0];
    wire [6:0] add_flags = {~(operand_a[7] ^ operand_b[7]) & (operand_a[7] ^ add_result[7]),
                            flags_in[F_X5],
                            add_result[7], add_result == 8'd0, add_half[4],
                            parity_even(add_result), add_sum9[8]};

    wire [8:0] adc_sum9 = {1'b0, operand_a} + {1'b0, operand_b} + {8'd0, flags_in[F_CY]};
    wire [4:0] adc_half = {1'b0, operand_a[3:0]} + {1'b0, operand_b[3:0]} + {4'd0, flags_in[F_CY]};
    wire [7:0] adc_result = adc_sum9[7:0];
    wire [6:0] adc_flags = {~(operand_a[7] ^ operand_b[7]) & (operand_a[7] ^ adc_result[7]),
                            flags_in[F_X5],
                            adc_result[7], adc_result == 8'd0, adc_half[4],
                            parity_even(adc_result), adc_sum9[8]};

    wire [8:0] sub_sum9 = {1'b0, operand_a} - {1'b0, operand_b};
    wire [4:0] sub_half = {1'b0, operand_a[3:0]} - {1'b0, operand_b[3:0]};
    wire [7:0] sub_result = sub_sum9[7:0];
    wire [6:0] sub_flags = {(operand_a[7] ^ operand_b[7]) & (operand_a[7] ^ sub_result[7]),
                            flags_in[F_X5],
                            sub_result[7], sub_result == 8'd0, sub_half[4],
                            parity_even(sub_result), sub_sum9[8]};

    wire [8:0] sbb_sum9 = {1'b0, operand_a} - {1'b0, operand_b} - {8'd0, flags_in[F_CY]};
    wire [4:0] sbb_half = {1'b0, operand_a[3:0]} - {1'b0, operand_b[3:0]} - {4'd0, flags_in[F_CY]};
    wire [7:0] sbb_result = sbb_sum9[7:0];
    wire [6:0] sbb_flags = {(operand_a[7] ^ operand_b[7]) & (operand_a[7] ^ sbb_result[7]),
                            flags_in[F_X5],
                            sbb_result[7], sbb_result == 8'd0, sbb_half[4],
                            parity_even(sbb_result), sbb_sum9[8]};

    wire [7:0] ana_result = operand_a & operand_b;
    wire [6:0] ana_flags = {1'b0, flags_in[F_X5],
                            ana_result[7], ana_result == 8'd0,
                            operand_a[3] | operand_b[3],
                            parity_even(ana_result), 1'b0};

    wire [7:0] xra_result = operand_a ^ operand_b;
    wire [6:0] xra_flags = {1'b0, flags_in[F_X5],
                            xra_result[7], xra_result == 8'd0,
                            1'b0, parity_even(xra_result), 1'b0};

    wire [7:0] ora_result = operand_a | operand_b;
    wire [6:0] ora_flags = {1'b0, flags_in[F_X5],
                            ora_result[7], ora_result == 8'd0,
                            1'b0, parity_even(ora_result), 1'b0};

    wire [8:0] inc_sum9 = {1'b0, operand_b} + 9'd1;
    wire [4:0] inc_half = {1'b0, operand_b[3:0]} + 5'd1;
    wire [7:0] inc_result = inc_sum9[7:0];
    wire [6:0] inc_flags = {~operand_b[7] & inc_result[7], flags_in[F_X5],
                            inc_result[7], inc_result == 8'd0, inc_half[4],
                            parity_even(inc_result), flags_in[F_CY]};

    wire [8:0] dec_sum9 = {1'b0, operand_b} - 9'd1;
    wire [4:0] dec_half = {1'b0, operand_b[3:0]} - 5'd1;
    wire [7:0] dec_result = dec_sum9[7:0];
    wire [6:0] dec_flags = {operand_b[7] & ~dec_result[7], flags_in[F_X5],
                            dec_result[7], dec_result == 8'd0, dec_half[4],
                            parity_even(dec_result), flags_in[F_CY]};

    wire [7:0] rlc_result = {operand_a[6:0], operand_a[7]};
    wire [6:0] rlc_flags = {flags_in[F_V], flags_in[F_X5],
                            flags_in[F_S], flags_in[F_Z], flags_in[F_AC],
                            flags_in[F_P], operand_a[7]};

    wire [7:0] rrc_result = {operand_a[0], operand_a[7:1]};
    wire [6:0] rrc_flags = {flags_in[F_V], flags_in[F_X5],
                            flags_in[F_S], flags_in[F_Z], flags_in[F_AC],
                            flags_in[F_P], operand_a[0]};

    wire [7:0] ral_result = {operand_a[6:0], flags_in[F_CY]};
    wire [6:0] ral_flags = {flags_in[F_V], flags_in[F_X5],
                            flags_in[F_S], flags_in[F_Z], flags_in[F_AC],
                            flags_in[F_P], operand_a[7]};

    wire [7:0] rar_result = {flags_in[F_CY], operand_a[7:1]};
    wire [6:0] rar_flags = {flags_in[F_V], flags_in[F_X5],
                            flags_in[F_S], flags_in[F_Z], flags_in[F_AC],
                            flags_in[F_P], operand_a[0]};

    wire        daa_low_adjust = (operand_a[3:0] > 4'd9) || flags_in[F_AC];
    wire [4:0]  daa_low = {1'b0, operand_a[3:0]} + (daa_low_adjust ? 5'd6 : 5'd0);
    wire [4:0]  daa_high_base = {1'b0, operand_a[7:4]} + {4'd0, daa_low[4]};
    wire        daa_high_adjust = (daa_high_base > 5'd9) || flags_in[F_CY];
    wire [4:0]  daa_high = daa_high_base + (daa_high_adjust ? 5'd6 : 5'd0);
    wire [7:0]  daa_result = {daa_high[3:0], daa_low[3:0]};
    wire        daa_cy = daa_high_adjust ? 1'b1 : flags_in[F_CY];
    wire [6:0]  daa_flags = {flags_in[F_V], flags_in[F_X5],
                             daa_result[7], daa_result == 8'd0, daa_low[4],
                             parity_even(daa_result), daa_cy};

    always @(*) begin
        result = 8'h00;
        flags_out = flags_in;

        case (alu_op)
            ALU_ADD: begin
                result = add_result;
                flags_out = add_flags;
            end

            ALU_ADC: begin
                result = adc_result;
                flags_out = adc_flags;
            end

            ALU_SUB, ALU_CMP: begin
                result = sub_result;
                flags_out = sub_flags;
            end

            ALU_SBB: begin
                result = sbb_result;
                flags_out = sbb_flags;
            end

            ALU_ANA: begin
                result = ana_result;
                flags_out = ana_flags;
            end

            ALU_XRA: begin
                result = xra_result;
                flags_out = xra_flags;
            end

            ALU_ORA: begin
                result = ora_result;
                flags_out = ora_flags;
            end

            ALU_INC: begin
                result = inc_result;
                flags_out = inc_flags;
            end

            ALU_DEC: begin
                result = dec_result;
                flags_out = dec_flags;
            end

            ALU_RLC: begin
                result = rlc_result;
                flags_out = rlc_flags;
            end

            ALU_RRC: begin
                result = rrc_result;
                flags_out = rrc_flags;
            end

            ALU_RAL: begin
                result = ral_result;
                flags_out = ral_flags;
            end

            ALU_RAR: begin
                result = rar_result;
                flags_out = rar_flags;
            end

            ALU_DAA: begin
                result = daa_result;
                flags_out = daa_flags;
            end

            ALU_PASS: begin
                result = operand_b;
                flags_out = flags_in;
            end

            default: begin
                result = 8'h00;
                flags_out = flags_in;
            end
        endcase
    end

endmodule
