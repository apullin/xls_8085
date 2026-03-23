// m8085_decode.v - Minimal decoder for the clean-sheet m8085 core
//
// Rev 0 intentionally supports only a conservative subset. Unsupported
// instructions are flagged and handled as illegal by the CPU.

`timescale 1ns / 1ps

module m8085_decode (
    input  wire [7:0] opcode,

    output reg        supported,
    output reg  [1:0] inst_len,

    output reg  [3:0] alu_op,
    output reg        alu_use_imm,
    output reg  [2:0] src_sel,
    output reg  [2:0] dst_sel,
    output reg  [1:0] rp_sel,

    output reg         writes_reg,
    output reg         writes_flags,
    output reg  [6:0]  flag_mask,

    output reg         is_nop,
    output reg         is_hlt,
    output reg         is_mov,
    output reg         is_mvi,
    output reg         is_alu_reg,
    output reg         is_alu_imm,
    output reg         is_inr,
    output reg         is_dcr,
    output reg         is_lxi,
    output reg         is_inx,
    output reg         is_dcx,
    output reg         is_jmp,
    output reg         is_jcc,
    output reg  [2:0]  branch_cond,
    output reg         is_ldax,
    output reg         is_stax,
    output reg         is_xchg,
    output reg         is_cma,
    output reg         is_stc,
    output reg         is_cmc,
    output reg         is_rrc,
    output reg         is_rar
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

    localparam FLAGS_ALL  = 7'b1011111;  // {V, X5, S, Z, AC, P, CY}
    localparam FLAGS_NOCY = 7'b1011110;
    localparam FLAGS_NONE = 7'b0000000;

    always @(*) begin
        supported     = 1'b0;
        inst_len      = 2'd1;
        alu_op        = ALU_PASS;
        alu_use_imm   = 1'b0;
        src_sel       = opcode[2:0];
        dst_sel       = opcode[5:3];
        rp_sel        = opcode[5:4];
        writes_reg    = 1'b0;
        writes_flags  = 1'b0;
        flag_mask     = FLAGS_NONE;
        is_nop        = 1'b0;
        is_hlt        = 1'b0;
        is_mov        = 1'b0;
        is_mvi        = 1'b0;
        is_alu_reg    = 1'b0;
        is_alu_imm    = 1'b0;
        is_inr        = 1'b0;
        is_dcr        = 1'b0;
        is_lxi        = 1'b0;
        is_inx        = 1'b0;
        is_dcx        = 1'b0;
        is_jmp        = 1'b0;
        is_jcc        = 1'b0;
        branch_cond   = opcode[5:3];
        is_ldax       = 1'b0;
        is_stax       = 1'b0;
        is_xchg       = 1'b0;
        is_cma        = 1'b0;
        is_stc        = 1'b0;
        is_cmc        = 1'b0;
        is_rrc        = 1'b0;
        is_rar        = 1'b0;

        casez (opcode)
            8'h00: begin
                supported = 1'b1;
                is_nop = 1'b1;
            end

            8'h76: begin
                supported = 1'b1;
                is_hlt = 1'b1;
            end

            8'b01??????: begin
                supported = 1'b1;
                is_mov = 1'b1;
                writes_reg = 1'b1;
            end

            8'h36: begin
                supported = 1'b0;  // MVI M, d8 not yet supported
                inst_len = 2'd2;
            end

            8'b00???110: begin
                supported = 1'b1;
                inst_len = 2'd2;
                is_mvi = 1'b1;
                writes_reg = 1'b1;
            end

            8'b10000???: begin
                supported = 1'b1;
                is_alu_reg = 1'b1;
                alu_op = ALU_ADD;
                writes_reg = 1'b1;
                writes_flags = 1'b1;
                flag_mask = FLAGS_ALL;
            end

            8'b10001???: begin
                supported = 1'b1;
                is_alu_reg = 1'b1;
                alu_op = ALU_ADC;
                writes_reg = 1'b1;
                writes_flags = 1'b1;
                flag_mask = FLAGS_ALL;
            end

            8'b10010???: begin
                supported = 1'b1;
                is_alu_reg = 1'b1;
                alu_op = ALU_SUB;
                writes_reg = 1'b1;
                writes_flags = 1'b1;
                flag_mask = FLAGS_ALL;
            end

            8'b10011???: begin
                supported = 1'b1;
                is_alu_reg = 1'b1;
                alu_op = ALU_SBB;
                writes_reg = 1'b1;
                writes_flags = 1'b1;
                flag_mask = FLAGS_ALL;
            end

            8'b10100???: begin
                supported = 1'b1;
                is_alu_reg = 1'b1;
                alu_op = ALU_ANA;
                writes_reg = 1'b1;
                writes_flags = 1'b1;
                flag_mask = FLAGS_ALL;
            end

            8'b10101???: begin
                supported = 1'b1;
                is_alu_reg = 1'b1;
                alu_op = ALU_XRA;
                writes_reg = 1'b1;
                writes_flags = 1'b1;
                flag_mask = FLAGS_ALL;
            end

            8'b10110???: begin
                supported = 1'b1;
                is_alu_reg = 1'b1;
                alu_op = ALU_ORA;
                writes_reg = 1'b1;
                writes_flags = 1'b1;
                flag_mask = FLAGS_ALL;
            end

            8'b10111???: begin
                supported = 1'b1;
                is_alu_reg = 1'b1;
                alu_op = ALU_CMP;
                writes_flags = 1'b1;
                flag_mask = FLAGS_ALL;
            end

            8'hC6, 8'hCE, 8'hD6, 8'hDE,
            8'hE6, 8'hEE, 8'hF6, 8'hFE: begin
                supported = 1'b1;
                inst_len = 2'd2;
                is_alu_imm = 1'b1;
                alu_use_imm = 1'b1;
                alu_op = opcode[5:3];
                writes_reg = (opcode != 8'hFE);
                writes_flags = 1'b1;
                flag_mask = FLAGS_ALL;
            end

            8'b00???100: begin
                supported = opcode[5:3] != 3'b110;
                is_inr = supported;
                alu_op = ALU_INC;
                writes_reg = supported;
                writes_flags = supported;
                flag_mask = FLAGS_NOCY;
            end

            8'b00???101: begin
                supported = opcode[5:3] != 3'b110;
                is_dcr = supported;
                alu_op = ALU_DEC;
                writes_reg = supported;
                writes_flags = supported;
                flag_mask = FLAGS_NOCY;
            end

            8'b00??0001: begin
                supported = 1'b1;
                inst_len = 2'd3;
                is_lxi = 1'b1;
            end

            8'b00??0011: begin
                supported = 1'b1;
                is_inx = 1'b1;
            end

            8'b00??1011: begin
                supported = 1'b1;
                is_dcx = 1'b1;
            end

            8'hC3: begin
                supported = 1'b1;
                inst_len = 2'd3;
                is_jmp = 1'b1;
            end

            8'b11???010: begin
                supported = 1'b1;
                inst_len = 2'd3;
                is_jcc = 1'b1;
            end

            8'b000?1010: begin
                supported = 1'b1;
                is_ldax = 1'b1;
            end

            8'b000?0010: begin
                supported = 1'b1;
                is_stax = 1'b1;
            end

            8'hEB: begin
                supported = 1'b1;
                is_xchg = 1'b1;
            end

            8'h2F: begin
                supported = 1'b1;
                is_cma = 1'b1;
                writes_reg = 1'b1;
            end

            8'h37: begin
                supported = 1'b1;
                is_stc = 1'b1;
                writes_flags = 1'b1;
                flag_mask = 7'b0000001;
            end

            8'h3F: begin
                supported = 1'b1;
                is_cmc = 1'b1;
                writes_flags = 1'b1;
                flag_mask = 7'b0000001;
            end

            8'h0F: begin
                supported = 1'b1;
                is_rrc = 1'b1;
                writes_reg = 1'b1;
                writes_flags = 1'b1;
                flag_mask = 7'b0000001;
            end

            8'h1F: begin
                supported = 1'b1;
                is_rar = 1'b1;
                writes_reg = 1'b1;
                writes_flags = 1'b1;
                flag_mask = 7'b0000001;
            end

            default: begin
                supported = 1'b0;
            end
        endcase
    end

endmodule
