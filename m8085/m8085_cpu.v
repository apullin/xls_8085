// m8085_cpu.v - Clean-sheet 8085-compatible core with buffered frontend
//
// This revision keeps the m8085 fetch/retire structure but reuses the
// XLS-derived i8085 execute semantics so the full ISA, including the
// undocumented 8085 instructions already covered there, is available.

`timescale 1ns / 1ps

module m8085_cpu (
    input  wire        clk,
    input  wire        reset_n,

    output reg  [15:0] bus_addr,
    output reg  [7:0]  bus_data_out,
    output reg         bus_rd,
    output reg         bus_wr,
    input  wire [7:0]  bus_data_in,
    input  wire        bus_ready,

    output wire [15:0] stack_wr_addr,
    output wire [7:0]  stack_wr_data_lo,
    output wire [7:0]  stack_wr_data_hi,
    output wire        stack_wr,

    output wire [7:0]  io_port,
    output wire [7:0]  io_data_out,
    input  wire [7:0]  io_data_in,
    output wire        io_rd,
    output wire        io_wr,

    output reg  [7:0]  rom_bank,
    output reg  [2:0]  ram_bank,

    input  wire        int_req,
    input  wire [15:0] int_vector,
    input  wire        int_is_trap,
    output reg         int_ack,

    input  wire        sid,
    input  wire        rst55_level,
    input  wire        rst65_level,

    output wire [15:0] pc,
    output wire [15:0] sp,
    output wire [7:0]  reg_a,
    output wire [7:0]  reg_b,
    output wire [7:0]  reg_c,
    output wire [7:0]  reg_d,
    output wire [7:0]  reg_e,
    output wire [7:0]  reg_h,
    output wire [7:0]  reg_l,
    output wire        halted,
    output wire        inte,
    output wire        flag_z,
    output wire        flag_c,
    output wire        mask_55,
    output wire        mask_65,
    output wire        mask_75,
    output wire        rst75_pending,
    output wire        sod
);

    localparam [7:0] PORT_ROM_BANK = 8'hF0;
    localparam [7:0] PORT_RAM_BANK = 8'hF1;

    localparam EX_START          = 4'd0;
    localparam EX_READ1_ASSERT   = 4'd1;
    localparam EX_READ1_WAIT     = 4'd2;
    localparam EX_READ2_ASSERT   = 4'd3;
    localparam EX_READ2_WAIT     = 4'd4;
    localparam EX_EXECUTE        = 4'd5;
    localparam EX_MEM_WR1_HOLD   = 4'd6;
    localparam EX_MEM_WR2_HOLD   = 4'd7;
    localparam EX_STACK_WR_HOLD  = 4'd8;

    reg [7:0]  r_a, r_b, r_c, r_d, r_e, r_h, r_l;
    reg [15:0] r_sp, r_pc;
    reg [6:0]  r_flags;  // {V, X5, S, Z, AC, P, CY}
    reg        r_halted;
    reg        r_inte;
    reg        r_mask_55, r_mask_65, r_mask_75;
    reg        r_rst75_pending;
    reg        r_sod_latch;

    reg [7:0] illegal_opcode;

    reg [7:0]  if_buf0, if_buf1, if_buf2, if_buf3, if_buf4, if_buf5;
    reg [2:0]  if_count;
    reg [15:0] if_consume_pc;
    reg [15:0] if_fetch_addr;
    reg        fetch_req_active;
    reg        fetch_pending;

    // Tiny loop target buffers: cache the first few bytes at hot
    // backward branch targets so the frontend can restart without
    // paying the full refetch bubble every iteration.
    reg        loop_buf_capture;
    reg        loop_buf_capture_way;
    reg        loop_buf_victim_way;
    reg [15:0] loop_tag0, loop_tag1;
    reg [2:0]  loop_count0, loop_count1;
    reg [7:0]  loop0_buf0, loop0_buf1, loop0_buf2, loop0_buf3, loop0_buf4, loop0_buf5;
    reg [7:0]  loop1_buf0, loop1_buf1, loop1_buf2, loop1_buf3, loop1_buf4, loop1_buf5;

    reg        ex_valid;
    reg [15:0] ex_pc;
    reg [15:0] ex_next_pc;
    reg [7:0]  ex_opcode;
    reg [7:0]  ex_imm1;
    reg [7:0]  ex_imm2;
    reg [3:0]  ex_phase;

    reg [7:0]  mem_rd_buf;
    reg [7:0]  stk_lo_buf;
    reg [7:0]  stk_hi_buf;
    reg [7:0]  io_rd_buf;
    reg        pending_second_mem_wr;
    reg [7:0]  pending_second_mem_data;

    reg [15:0] r_stack_wr_addr;
    reg [7:0]  r_stack_wr_data_lo;
    reg [7:0]  r_stack_wr_data_hi;
    reg        r_stack_wr;

    reg [7:0]  r_io_port;
    reg [7:0]  r_io_data_out;
    reg        r_io_rd;
    reg        r_io_wr;

    wire [15:0] hl = {r_h, r_l};
    wire [15:0] bc = {r_b, r_c};
    wire [15:0] de = {r_d, r_e};
    wire [15:0] direct_addr = {ex_imm2, ex_imm1};

    wire [1:0] if_inst_len;
    wire       if_needs_hl_read;
    wire       if_needs_bc_read;
    wire       if_needs_de_read;
    wire       if_needs_direct_read;
    wire       if_needs_stack_read;
    wire       if_needs_io_read;

    wire [1:0] ex_inst_len_unused;
    wire       ex_needs_hl_read;
    wire       ex_needs_bc_read;
    wire       ex_needs_de_read;
    wire       ex_needs_direct_read;
    wire       ex_needs_stack_read;
    wire       ex_needs_io_read;

    wire [101:0] core_state = {
        r_b, r_c, r_d, r_e, r_h, r_l, r_a,
        r_sp,
        r_pc,
        r_flags,
        r_halted,
        r_inte,
        r_mask_55, r_mask_65, r_mask_75,
        r_rst75_pending,
        r_sod_latch
    };

    wire [7:0]  core_byte2 = (ex_opcode == 8'h30) ? r_a : ex_imm1;
    wire [177:0] core_out;

    wire [7:0]  next_b      = core_out[177:170];
    wire [7:0]  next_c      = core_out[169:162];
    wire [7:0]  next_d      = core_out[161:154];
    wire [7:0]  next_e      = core_out[153:146];
    wire [7:0]  next_h      = core_out[145:138];
    wire [7:0]  next_l      = core_out[137:130];
    wire [7:0]  next_a      = core_out[129:122];
    wire [15:0] next_sp     = core_out[121:106];
    wire [15:0] next_pc     = core_out[105:90];
    wire [6:0]  next_flags  = core_out[89:83];
    wire        next_halted = core_out[82];
    wire        next_inte   = core_out[81];
    wire        next_mask_55 = core_out[80];
    wire        next_mask_65 = core_out[79];
    wire        next_mask_75 = core_out[78];
    wire        next_rst75_pending = core_out[77];
    wire        next_sod_latch = core_out[76];

    wire [15:0] core_mem_addr   = core_out[75:60];
    wire [7:0]  core_mem_data   = core_out[59:52];
    wire        core_mem_wr     = core_out[51];
    wire [15:0] core_stack_addr = core_out[50:35];
    wire [7:0]  core_stack_lo   = core_out[34:27];
    wire [7:0]  core_stack_hi   = core_out[26:19];
    wire        core_stack_wr   = core_out[18];
    wire [7:0]  core_io_port    = core_out[17:10];
    wire [7:0]  core_io_data    = core_out[9:2];
    wire        core_io_rd      = core_out[1];
    wire        core_io_wr      = core_out[0];

    wire if_have_full_inst = (if_count != 0) && (if_count >= {1'b0, if_inst_len});
    wire issue_now = !r_halted && !ex_valid && !fetch_req_active && !fetch_pending &&
                     !bus_ready && if_have_full_inst;
    wire [2:0] if_count_after_issue =
        (if_inst_len == 2'd1) ? (if_count - 3'd1) :
        (if_inst_len == 2'd2) ? (if_count - 3'd2) :
                                (if_count - 3'd3);
    wire if_has_fetch_room = issue_now ? (if_count_after_issue < 3'd6) :
                                         (if_count < 3'd6);

    wire ex_needs_first_read = ex_needs_hl_read | ex_needs_bc_read | ex_needs_de_read |
                               ex_needs_direct_read | ex_needs_stack_read;
    wire ex_needs_second_read = ex_needs_stack_read | (ex_opcode == 8'h2A) | (ex_opcode == 8'hED);

    wire [15:0] ex_first_read_addr =
        ex_needs_hl_read     ? hl :
        ex_needs_bc_read     ? bc :
        ex_needs_de_read     ? de :
        ex_needs_direct_read ? direct_addr :
        ex_needs_stack_read  ? r_sp :
                               16'h0000;

    wire [15:0] ex_second_read_addr =
        ex_needs_stack_read  ? (r_sp + 16'd1) :
        (ex_opcode == 8'h2A) ? (direct_addr + 16'd1) :
        (ex_opcode == 8'hED) ? (de + 16'd1) :
                               16'h0000;

    wire ex_is_double_mem_write = (ex_opcode == 8'h22) || (ex_opcode == 8'hD9);
    wire ex_pc_redirect = (next_pc != ex_next_pc);
    wire ex_backward_redirect = ex_pc_redirect && (next_pc < ex_pc);
    wire loop_buf_hit0 = (loop_count0 != 3'd0) && (loop_tag0 == next_pc);
    wire loop_buf_hit1 = (loop_count1 != 3'd0) && (loop_tag1 == next_pc);
    wire loop_buf_hit = loop_buf_hit0 || loop_buf_hit1;
    wire loop_buf_hit_way = !loop_buf_hit0 && loop_buf_hit1;
    wire [2:0] loop_buf_hit_count = loop_buf_hit0 ? loop_count0 : loop_count1;
    wire unused_inputs = int_req ^ int_vector[0] ^ int_is_trap;

    assign stack_wr_addr = r_stack_wr_addr;
    assign stack_wr_data_lo = r_stack_wr_data_lo;
    assign stack_wr_data_hi = r_stack_wr_data_hi;
    assign stack_wr = r_stack_wr;

    assign io_port = r_io_port;
    assign io_data_out = r_io_data_out;
    assign io_rd = r_io_rd;
    assign io_wr = r_io_wr;

    assign pc = r_pc;
    assign sp = r_sp;
    assign reg_a = r_a;
    assign reg_b = r_b;
    assign reg_c = r_c;
    assign reg_d = r_d;
    assign reg_e = r_e;
    assign reg_h = r_h;
    assign reg_l = r_l;
    assign halted = r_halted;
    assign inte = r_inte;
    assign flag_z = r_flags[3];
    assign flag_c = r_flags[0];
    assign mask_55 = r_mask_55;
    assign mask_65 = r_mask_65;
    assign mask_75 = r_mask_75;
    assign rst75_pending = r_rst75_pending;
    assign sod = r_sod_latch;

    i8085_decode if_decode (
        .opcode(if_buf0),
        .inst_len(if_inst_len),
        .needs_hl_read(if_needs_hl_read),
        .needs_bc_read(if_needs_bc_read),
        .needs_de_read(if_needs_de_read),
        .needs_direct_read(if_needs_direct_read),
        .needs_stack_read(if_needs_stack_read),
        .needs_io_read(if_needs_io_read)
    );

    i8085_decode ex_decode (
        .opcode(ex_opcode),
        .inst_len(ex_inst_len_unused),
        .needs_hl_read(ex_needs_hl_read),
        .needs_bc_read(ex_needs_bc_read),
        .needs_de_read(ex_needs_de_read),
        .needs_direct_read(ex_needs_direct_read),
        .needs_stack_read(ex_needs_stack_read),
        .needs_io_read(ex_needs_io_read)
    );

    __i8085_core__execute_parity_opt core (
        .state(core_state),
        .opcode(ex_opcode),
        .byte2(core_byte2),
        .byte3(ex_imm2),
        .mem_read_data(mem_rd_buf),
        .stack_read_lo(stk_lo_buf),
        .stack_read_hi(stk_hi_buf),
        .io_read_data(io_rd_buf),
        .sid(sid),
        .rst55_level(rst55_level),
        .rst65_level(rst65_level),
        .out(core_out)
    );

    always @(posedge clk or negedge reset_n) begin
        if (!reset_n) begin
            bus_addr <= 16'h0000;
            bus_data_out <= 8'h00;
            bus_rd <= 1'b0;
            bus_wr <= 1'b0;
            rom_bank <= 8'h00;
            ram_bank <= 3'b000;
            int_ack <= 1'b0;

            r_a <= 8'h00;
            r_b <= 8'h00;
            r_c <= 8'h00;
            r_d <= 8'h00;
            r_e <= 8'h00;
            r_h <= 8'h00;
            r_l <= 8'h00;
            r_sp <= 16'hFFFF;
            r_pc <= 16'h0000;
            r_flags <= 7'b0000000;
            r_halted <= 1'b0;
            r_inte <= 1'b0;
            r_mask_55 <= 1'b1;
            r_mask_65 <= 1'b1;
            r_mask_75 <= 1'b1;
            r_rst75_pending <= 1'b0;
            r_sod_latch <= 1'b0;
            illegal_opcode <= 8'h00;

            if_buf0 <= 8'h00;
            if_buf1 <= 8'h00;
            if_buf2 <= 8'h00;
            if_buf3 <= 8'h00;
            if_buf4 <= 8'h00;
            if_buf5 <= 8'h00;
            if_count <= 3'd0;
            if_consume_pc <= 16'h0000;
            if_fetch_addr <= 16'h0000;
            fetch_req_active <= 1'b0;
            fetch_pending <= 1'b0;
            loop_buf_capture <= 1'b0;
            loop_buf_capture_way <= 1'b0;
            loop_buf_victim_way <= 1'b0;
            loop_tag0 <= 16'h0000;
            loop_tag1 <= 16'h0000;
            loop_count0 <= 3'd0;
            loop_count1 <= 3'd0;
            loop0_buf0 <= 8'h00;
            loop0_buf1 <= 8'h00;
            loop0_buf2 <= 8'h00;
            loop0_buf3 <= 8'h00;
            loop0_buf4 <= 8'h00;
            loop0_buf5 <= 8'h00;
            loop1_buf0 <= 8'h00;
            loop1_buf1 <= 8'h00;
            loop1_buf2 <= 8'h00;
            loop1_buf3 <= 8'h00;
            loop1_buf4 <= 8'h00;
            loop1_buf5 <= 8'h00;

            ex_valid <= 1'b0;
            ex_pc <= 16'h0000;
            ex_next_pc <= 16'h0000;
            ex_opcode <= 8'h00;
            ex_imm1 <= 8'h00;
            ex_imm2 <= 8'h00;
            ex_phase <= EX_START;

            mem_rd_buf <= 8'h00;
            stk_lo_buf <= 8'h00;
            stk_hi_buf <= 8'h00;
            io_rd_buf <= 8'h00;
            pending_second_mem_wr <= 1'b0;
            pending_second_mem_data <= 8'h00;

            r_stack_wr_addr <= 16'h0000;
            r_stack_wr_data_lo <= 8'h00;
            r_stack_wr_data_hi <= 8'h00;
            r_stack_wr <= 1'b0;

            r_io_port <= 8'h00;
            r_io_data_out <= 8'h00;
            r_io_rd <= 1'b0;
            r_io_wr <= 1'b0;
        end else begin
            int_ack <= 1'b0;
            r_stack_wr <= 1'b0;
            r_io_rd <= 1'b0;
            r_io_wr <= 1'b0;

            if (fetch_req_active) begin
                bus_rd <= 1'b0;
                fetch_req_active <= 1'b0;
                fetch_pending <= 1'b1;
            end

            if (bus_ready && fetch_pending) begin
                case (if_count)
                    3'd0: if_buf0 <= bus_data_in;
                    3'd1: if_buf1 <= bus_data_in;
                    3'd2: if_buf2 <= bus_data_in;
                    3'd3: if_buf3 <= bus_data_in;
                    3'd4: if_buf4 <= bus_data_in;
                    default: if_buf5 <= bus_data_in;
                endcase
                if (if_count != 3'd6)
                    if_count <= if_count + 3'd1;
                if (loop_buf_capture) begin
                    if (!loop_buf_capture_way) begin
                        if (if_fetch_addr == (loop_tag0 + {14'h0000, loop_count0})) begin
                            case (loop_count0)
                                3'd0: loop0_buf0 <= bus_data_in;
                                3'd1: loop0_buf1 <= bus_data_in;
                                3'd2: loop0_buf2 <= bus_data_in;
                                3'd3: loop0_buf3 <= bus_data_in;
                                3'd4: loop0_buf4 <= bus_data_in;
                                default: loop0_buf5 <= bus_data_in;
                            endcase
                            if (loop_count0 == 3'd5) begin
                                loop_count0 <= 3'd6;
                                loop_buf_capture <= 1'b0;
                            end else begin
                                loop_count0 <= loop_count0 + 3'd1;
                            end
                        end else begin
                            loop_buf_capture <= 1'b0;
                        end
                    end else begin
                        if (if_fetch_addr == (loop_tag1 + {14'h0000, loop_count1})) begin
                            case (loop_count1)
                                3'd0: loop1_buf0 <= bus_data_in;
                                3'd1: loop1_buf1 <= bus_data_in;
                                3'd2: loop1_buf2 <= bus_data_in;
                                3'd3: loop1_buf3 <= bus_data_in;
                                3'd4: loop1_buf4 <= bus_data_in;
                                default: loop1_buf5 <= bus_data_in;
                            endcase
                            if (loop_count1 == 3'd5) begin
                                loop_count1 <= 3'd6;
                                loop_buf_capture <= 1'b0;
                            end else begin
                                loop_count1 <= loop_count1 + 3'd1;
                            end
                        end else begin
                            loop_buf_capture <= 1'b0;
                        end
                    end
                end
                if_fetch_addr <= if_fetch_addr + 16'd1;
                fetch_pending <= 1'b0;
            end

            if (ex_valid) begin
                case (ex_phase)
                    EX_START: begin
                        if (ex_needs_io_read) begin
                            r_io_port <= core_io_port;
                            r_io_rd <= core_io_rd;
                            io_rd_buf <= io_data_in;
                            ex_phase <= EX_EXECUTE;
                        end else if (ex_needs_first_read) begin
                            bus_addr <= ex_first_read_addr;
                            bus_rd <= 1'b1;
                            ex_phase <= EX_READ1_ASSERT;
                        end else begin
                            ex_phase <= EX_EXECUTE;
                        end
                    end

                    EX_READ1_ASSERT: begin
                        bus_rd <= 1'b0;
                        ex_phase <= EX_READ1_WAIT;
                    end

                    EX_READ1_WAIT: begin
                        if (bus_ready) begin
                            if (ex_needs_stack_read)
                                stk_lo_buf <= bus_data_in;
                            else
                                mem_rd_buf <= bus_data_in;

                            if (ex_needs_second_read) begin
                                bus_addr <= ex_second_read_addr;
                                bus_rd <= 1'b1;
                                ex_phase <= EX_READ2_ASSERT;
                            end else begin
                                ex_phase <= EX_EXECUTE;
                            end
                        end
                    end

                    EX_READ2_ASSERT: begin
                        bus_rd <= 1'b0;
                        ex_phase <= EX_READ2_WAIT;
                    end

                    EX_READ2_WAIT: begin
                        if (bus_ready) begin
                            if (ex_needs_stack_read)
                                stk_hi_buf <= bus_data_in;
                            else
                                stk_lo_buf <= bus_data_in;
                            ex_phase <= EX_EXECUTE;
                        end
                    end

                    EX_EXECUTE: begin
                        r_b <= next_b;
                        r_c <= next_c;
                        r_d <= next_d;
                        r_e <= next_e;
                        r_h <= next_h;
                        r_l <= next_l;
                        r_a <= next_a;
                        r_sp <= next_sp;
                        r_pc <= next_pc;
                        r_flags <= next_flags;
                        r_halted <= next_halted;
                        r_inte <= next_inte;
                        r_mask_55 <= next_mask_55;
                        r_mask_65 <= next_mask_65;
                        r_mask_75 <= next_mask_75;
                        r_rst75_pending <= next_rst75_pending;
                        r_sod_latch <= next_sod_latch;

                        if (core_io_wr) begin
                            r_io_port <= core_io_port;
                            r_io_data_out <= core_io_data;
                            r_io_wr <= 1'b1;
                            if (core_io_port == PORT_ROM_BANK)
                                rom_bank <= core_io_data;
                            else if (core_io_port == PORT_RAM_BANK)
                                ram_bank <= core_io_data[2:0];
                        end

                        if (ex_pc_redirect) begin
                            if_buf0 <= 8'h00;
                            if_buf1 <= 8'h00;
                            if_buf2 <= 8'h00;
                            if_buf3 <= 8'h00;
                            if_buf4 <= 8'h00;
                            if_buf5 <= 8'h00;
                            if_consume_pc <= next_pc;
                            fetch_req_active <= 1'b0;
                            fetch_pending <= 1'b0;
                            bus_rd <= 1'b0;
                            if (ex_backward_redirect && loop_buf_hit) begin
                                if_buf0 <= loop_buf_hit0 ? loop0_buf0 : loop1_buf0;
                                if_buf1 <= loop_buf_hit0 ? loop0_buf1 : loop1_buf1;
                                if_buf2 <= loop_buf_hit0 ? loop0_buf2 : loop1_buf2;
                                if_buf3 <= loop_buf_hit0 ? loop0_buf3 : loop1_buf3;
                                if_buf4 <= loop_buf_hit0 ? loop0_buf4 : loop1_buf4;
                                if_buf5 <= loop_buf_hit0 ? loop0_buf5 : loop1_buf5;
                                if_count <= loop_buf_hit_count;
                                if_fetch_addr <= next_pc + {14'h0000, loop_buf_hit_count};
                                loop_buf_capture <= (loop_buf_hit_count != 3'd6);
                                loop_buf_capture_way <= loop_buf_hit_way;
                            end else begin
                                if_count <= 3'd0;
                                if_fetch_addr <= next_pc;
                                loop_buf_capture <= ex_backward_redirect;
                                if (ex_backward_redirect) begin
                                    loop_buf_capture_way <= loop_buf_victim_way;
                                    loop_buf_victim_way <= ~loop_buf_victim_way;
                                    if (!loop_buf_victim_way) begin
                                        loop_tag0 <= next_pc;
                                        loop_count0 <= 3'd0;
                                    end else begin
                                        loop_tag1 <= next_pc;
                                        loop_count1 <= 3'd0;
                                    end
                                end
                            end
                        end

                        if (core_stack_wr) begin
                            r_stack_wr_addr <= core_stack_addr;
                            r_stack_wr_data_lo <= core_stack_lo;
                            r_stack_wr_data_hi <= core_stack_hi;
                            r_stack_wr <= 1'b1;
                            ex_phase <= EX_STACK_WR_HOLD;
                        end else if (core_mem_wr) begin
                            bus_addr <= core_mem_addr;
                            bus_data_out <= core_mem_data;
                            bus_wr <= 1'b1;
                            pending_second_mem_wr <= ex_is_double_mem_write;
                            pending_second_mem_data <= next_h;
                            ex_phase <= EX_MEM_WR1_HOLD;
                        end else begin
                            ex_valid <= 1'b0;
                            ex_phase <= EX_START;
                        end
                    end

                    EX_MEM_WR1_HOLD: begin
                        if (pending_second_mem_wr) begin
                            bus_addr <= bus_addr + 16'd1;
                            bus_data_out <= pending_second_mem_data;
                            bus_wr <= 1'b1;
                            pending_second_mem_wr <= 1'b0;
                            ex_phase <= EX_MEM_WR2_HOLD;
                        end else begin
                            bus_wr <= 1'b0;
                            ex_valid <= 1'b0;
                            ex_phase <= EX_START;
                        end
                    end

                    EX_MEM_WR2_HOLD: begin
                        bus_wr <= 1'b0;
                        ex_valid <= 1'b0;
                        ex_phase <= EX_START;
                    end

                    EX_STACK_WR_HOLD: begin
                        ex_valid <= 1'b0;
                        ex_phase <= EX_START;
                    end

                    default: begin
                        illegal_opcode <= ex_opcode;
                        r_halted <= 1'b1;
                        ex_valid <= 1'b0;
                        ex_phase <= EX_START;
                    end
                endcase
            end

            if (issue_now) begin
                ex_valid <= 1'b1;
                ex_pc <= if_consume_pc;
                ex_next_pc <= if_consume_pc + {14'h0000, if_inst_len};
                ex_opcode <= if_buf0;
                ex_imm1 <= if_buf1;
                ex_imm2 <= if_buf2;
                ex_phase <= EX_START;
                mem_rd_buf <= 8'h00;
                stk_lo_buf <= 8'h00;
                stk_hi_buf <= 8'h00;
                io_rd_buf <= 8'h00;
                pending_second_mem_wr <= 1'b0;

                case (if_inst_len)
                    2'd1: begin
                        if_buf0 <= if_buf1;
                        if_buf1 <= if_buf2;
                        if_buf2 <= if_buf3;
                        if_buf3 <= if_buf4;
                        if_buf4 <= if_buf5;
                        if_buf5 <= 8'h00;
                        if_count <= if_count - 3'd1;
                    end
                    2'd2: begin
                        if_buf0 <= if_buf2;
                        if_buf1 <= if_buf3;
                        if_buf2 <= if_buf4;
                        if_buf3 <= if_buf5;
                        if_buf4 <= 8'h00;
                        if_buf5 <= 8'h00;
                        if_count <= if_count - 3'd2;
                    end
                    default: begin
                        if_buf0 <= if_buf3;
                        if_buf1 <= if_buf4;
                        if_buf2 <= if_buf5;
                        if_buf3 <= 8'h00;
                        if_buf4 <= 8'h00;
                        if_buf5 <= 8'h00;
                        if_count <= if_count - 3'd3;
                    end
                endcase
                if_consume_pc <= if_consume_pc + {14'h0000, if_inst_len};
            end

            if (!r_halted && !ex_valid && !fetch_req_active && !fetch_pending &&
                !bus_ready && if_has_fetch_room) begin
                bus_addr <= if_fetch_addr;
                bus_rd <= 1'b1;
                fetch_req_active <= 1'b1;
            end

            if (unused_inputs) begin
                rom_bank <= rom_bank;
                ram_bank <= ram_bank;
            end
        end
    end

endmodule
