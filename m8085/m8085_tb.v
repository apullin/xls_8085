// m8085_tb.v - Smoke regression for the clean-sheet m8085 core

`timescale 1ns / 1ps

module m8085_tb;

    parameter CLK_PERIOD = 20;

    reg         clk;
    reg         reset_n;

    wire [15:0] bus_addr;
    wire [7:0]  bus_data_out;
    wire        bus_rd;
    wire        bus_wr;
    wire [7:0]  bus_data_in;
    wire        bus_ready;

    wire [15:0] stack_wr_addr;
    wire [7:0]  stack_wr_data_lo;
    wire [7:0]  stack_wr_data_hi;
    wire        stack_wr;

    wire [7:0]  io_port, io_data_out;
    wire        io_rd, io_wr;

    wire [15:0] cpu_pc, cpu_sp;
    wire [7:0]  cpu_a, cpu_b, cpu_c, cpu_d, cpu_e, cpu_h, cpu_l;
    wire        cpu_halted, cpu_inte, cpu_flag_z, cpu_flag_c;

    integer cycle;
    integer pass_count;
    integer fail_count;
    reg     test_passed;

    m8085_cpu cpu (
        .clk(clk), .reset_n(reset_n),
        .bus_addr(bus_addr), .bus_data_out(bus_data_out),
        .bus_rd(bus_rd), .bus_wr(bus_wr),
        .bus_data_in(bus_data_in), .bus_ready(bus_ready),
        .stack_wr_addr(stack_wr_addr),
        .stack_wr_data_lo(stack_wr_data_lo),
        .stack_wr_data_hi(stack_wr_data_hi),
        .stack_wr(stack_wr),
        .io_port(io_port), .io_data_out(io_data_out),
        .io_data_in(8'h00), .io_rd(io_rd), .io_wr(io_wr),
        .rom_bank(), .ram_bank(),
        .int_req(1'b0), .int_vector(16'h0000), .int_is_trap(1'b0), .int_ack(),
        .sid(1'b0), .rst55_level(1'b0), .rst65_level(1'b0),
        .pc(cpu_pc), .sp(cpu_sp),
        .reg_a(cpu_a), .reg_b(cpu_b), .reg_c(cpu_c),
        .reg_d(cpu_d), .reg_e(cpu_e), .reg_h(cpu_h), .reg_l(cpu_l),
        .halted(cpu_halted), .inte(cpu_inte),
        .flag_z(cpu_flag_z), .flag_c(cpu_flag_c),
        .mask_55(), .mask_65(), .mask_75(),
        .rst75_pending(), .sod()
    );

    n8085_mem_sim mem (
        .clk(clk), .reset_n(reset_n),
        .cpu_addr(bus_addr), .cpu_data_out(bus_data_out),
        .cpu_rd(bus_rd), .cpu_wr(bus_wr),
        .cpu_data_in(bus_data_in), .cpu_ready(bus_ready),
        .stack_wr_addr(stack_wr_addr),
        .stack_wr_data_lo(stack_wr_data_lo),
        .stack_wr_data_hi(stack_wr_data_hi),
        .stack_wr(stack_wr)
    );

    initial begin
        clk = 1'b0;
        forever #(CLK_PERIOD/2) clk = ~clk;
    end

    task clear_mem;
        integer i;
        begin
            for (i = 0; i < 256; i = i + 1)
                mem.ram[i] = 16'h0000;
        end
    endtask

    task put_byte;
        input [15:0] addr;
        input [7:0] value;
        begin
            if (addr[0])
                mem.ram[addr[15:1]][15:8] = value;
            else
                mem.ram[addr[15:1]][7:0] = value;
        end
    endtask

    task reset_cpu;
        begin
            reset_n = 1'b0;
            repeat (5) @(posedge clk);
            reset_n = 1'b1;
            @(posedge clk);
        end
    endtask

    task wait_halt_or_timeout;
        input integer max_cycles;
        begin
            cycle = 0;
            test_passed = 1'b0;
            while (cycle < max_cycles && !cpu_halted) begin
                @(posedge clk);
                cycle = cycle + 1;
            end
            if (cpu_halted)
                test_passed = 1'b1;
        end
    endtask

    task check_reg8;
        input [8*8-1:0] label;
        input [7:0] actual;
        input [7:0] expected;
        begin
            if (actual !== expected) begin
                $display("  FAIL: %0s = %02x, expected %02x", label, actual, expected);
                test_passed = 1'b0;
            end
        end
    endtask

    task check_reg16;
        input [8*8-1:0] label;
        input [15:0] actual;
        input [15:0] expected;
        begin
            if (actual !== expected) begin
                $display("  FAIL: %0s = %04x, expected %04x", label, actual, expected);
                test_passed = 1'b0;
            end
        end
    endtask

    task check_bit;
        input [8*8-1:0] label;
        input actual;
        input expected;
        begin
            if (actual !== expected) begin
                $display("  FAIL: %0s = %0d, expected %0d", label, actual, expected);
                test_passed = 1'b0;
            end
        end
    endtask

    task report;
        input integer test_num;
        begin
            if (test_passed) begin
                $display("  TEST %0d: PASS (%0d cycles)\n", test_num, cycle);
                pass_count = pass_count + 1;
            end else begin
                $display("  TEST %0d: FAIL\n", test_num);
                fail_count = fail_count + 1;
            end
        end
    endtask

    initial begin
        $display("=== m8085 Smoke Testbench ===\n");
        pass_count = 0;
        fail_count = 0;

        // Test 1: NOP; HLT
        $display("--- Test 1: NOP -> HLT ---");
        clear_mem;
        put_byte(16'h0000, 8'h00);
        put_byte(16'h0001, 8'h76);
        reset_cpu;
        wait_halt_or_timeout(80);
        report(1);

        // Test 2: MVI A,55h
        $display("--- Test 2: MVI A,55h ---");
        clear_mem;
        put_byte(16'h0000, 8'h3E);
        put_byte(16'h0001, 8'h55);
        put_byte(16'h0002, 8'h76);
        reset_cpu;
        wait_halt_or_timeout(100);
        check_reg8("A", cpu_a, 8'h55);
        report(2);

        // Test 3: MVI A,10h; MVI B,20h; ADD B
        $display("--- Test 3: MVI A; MVI B; ADD B ---");
        clear_mem;
        put_byte(16'h0000, 8'h3E);
        put_byte(16'h0001, 8'h10);
        put_byte(16'h0002, 8'h06);
        put_byte(16'h0003, 8'h20);
        put_byte(16'h0004, 8'h80);
        put_byte(16'h0005, 8'h76);
        reset_cpu;
        wait_halt_or_timeout(160);
        check_reg8("A", cpu_a, 8'h30);
        report(3);

        // Test 4: MOV B,A
        $display("--- Test 4: MOV B,A ---");
        clear_mem;
        put_byte(16'h0000, 8'h3E);
        put_byte(16'h0001, 8'hAA);
        put_byte(16'h0002, 8'h47);
        put_byte(16'h0003, 8'h76);
        reset_cpu;
        wait_halt_or_timeout(120);
        check_reg8("B", cpu_b, 8'hAA);
        report(4);

        // Test 5: XRA A
        $display("--- Test 5: XRA A ---");
        clear_mem;
        put_byte(16'h0000, 8'h3E);
        put_byte(16'h0001, 8'hFF);
        put_byte(16'h0002, 8'hAF);
        put_byte(16'h0003, 8'h76);
        reset_cpu;
        wait_halt_or_timeout(120);
        check_reg8("A", cpu_a, 8'h00);
        check_bit("Z", cpu_flag_z, 1'b1);
        report(5);

        // Test 6: JMP skips MVI
        $display("--- Test 6: JMP ---");
        clear_mem;
        put_byte(16'h0000, 8'hC3);
        put_byte(16'h0001, 8'h05);
        put_byte(16'h0002, 8'h00);
        put_byte(16'h0003, 8'h3E);
        put_byte(16'h0004, 8'h11);
        put_byte(16'h0005, 8'h76);
        reset_cpu;
        wait_halt_or_timeout(120);
        check_reg8("A", cpu_a, 8'h00);
        report(6);

        // Test 7: DCR/JNZ loop
        $display("--- Test 7: DCR B; JNZ loop ---");
        clear_mem;
        put_byte(16'h0000, 8'h06);
        put_byte(16'h0001, 8'h03);
        put_byte(16'h0002, 8'h05);
        put_byte(16'h0003, 8'hC2);
        put_byte(16'h0004, 8'h02);
        put_byte(16'h0005, 8'h00);
        put_byte(16'h0006, 8'h76);
        reset_cpu;
        wait_halt_or_timeout(220);
        check_reg8("B", cpu_b, 8'h00);
        check_bit("Z", cpu_flag_z, 1'b1);
        report(7);

        // Test 8: LXI/INX/DCX on HL
        $display("--- Test 8: LXI/INX/DCX ---");
        clear_mem;
        put_byte(16'h0000, 8'h21);
        put_byte(16'h0001, 8'h34);
        put_byte(16'h0002, 8'h12);
        put_byte(16'h0003, 8'h23);
        put_byte(16'h0004, 8'h2B);
        put_byte(16'h0005, 8'h76);
        reset_cpu;
        wait_halt_or_timeout(180);
        check_reg16("HL", {cpu_h, cpu_l}, 16'h1234);
        report(8);

        // Test 9: STC/CMC
        $display("--- Test 9: STC; CMC ---");
        clear_mem;
        put_byte(16'h0000, 8'h37);
        put_byte(16'h0001, 8'h3F);
        put_byte(16'h0002, 8'h76);
        reset_cpu;
        wait_halt_or_timeout(100);
        check_bit("CY", cpu_flag_c, 1'b0);
        report(9);

        // Test 10: ADI immediate
        $display("--- Test 10: ADI ---");
        clear_mem;
        put_byte(16'h0000, 8'h3E);
        put_byte(16'h0001, 8'h7F);
        put_byte(16'h0002, 8'hC6);
        put_byte(16'h0003, 8'h01);
        put_byte(16'h0004, 8'h76);
        reset_cpu;
        wait_halt_or_timeout(140);
        check_reg8("A", cpu_a, 8'h80);
        report(10);

        // Test 11: CPI equal
        $display("--- Test 11: CPI ---");
        clear_mem;
        put_byte(16'h0000, 8'h3E);
        put_byte(16'h0001, 8'h20);
        put_byte(16'h0002, 8'hFE);
        put_byte(16'h0003, 8'h20);
        put_byte(16'h0004, 8'h76);
        reset_cpu;
        wait_halt_or_timeout(140);
        check_reg8("A", cpu_a, 8'h20);
        check_bit("Z", cpu_flag_z, 1'b1);
        report(11);

        // Test 12: XCHG
        $display("--- Test 12: XCHG ---");
        clear_mem;
        put_byte(16'h0000, 8'h11);
        put_byte(16'h0001, 8'h78);
        put_byte(16'h0002, 8'h56);
        put_byte(16'h0003, 8'h21);
        put_byte(16'h0004, 8'h34);
        put_byte(16'h0005, 8'h12);
        put_byte(16'h0006, 8'hEB);
        put_byte(16'h0007, 8'h76);
        reset_cpu;
        wait_halt_or_timeout(220);
        check_reg16("DE", {cpu_d, cpu_e}, 16'h1234);
        check_reg16("HL", {cpu_h, cpu_l}, 16'h5678);
        report(12);

        // Test 13: MOV M,A and MOV B,M
        $display("--- Test 13: MOV M,A; MOV B,M ---");
        clear_mem;
        put_byte(16'h0000, 8'h21);
        put_byte(16'h0001, 8'h00);
        put_byte(16'h0002, 8'h01);
        put_byte(16'h0003, 8'h3E);
        put_byte(16'h0004, 8'h5A);
        put_byte(16'h0005, 8'h77);
        put_byte(16'h0006, 8'h46);
        put_byte(16'h0007, 8'h76);
        reset_cpu;
        wait_halt_or_timeout(260);
        check_reg8("B", cpu_b, 8'h5A);
        check_reg8("MEM", mem.ram[16'h80][7:0], 8'h5A);
        report(13);

        // Test 14: CMP M with equality
        $display("--- Test 14: CMP M ---");
        clear_mem;
        mem.ram[16'h80] = 16'h0033;
        put_byte(16'h0000, 8'h21);
        put_byte(16'h0001, 8'h00);
        put_byte(16'h0002, 8'h01);
        put_byte(16'h0003, 8'h3E);
        put_byte(16'h0004, 8'h33);
        put_byte(16'h0005, 8'hBE);
        put_byte(16'h0006, 8'h76);
        reset_cpu;
        wait_halt_or_timeout(260);
        check_bit("Z", cpu_flag_z, 1'b1);
        report(14);

        // Test 15: STAX D
        $display("--- Test 15: STAX D ---");
        clear_mem;
        put_byte(16'h0000, 8'h11);
        put_byte(16'h0001, 8'h02);
        put_byte(16'h0002, 8'h01);
        put_byte(16'h0003, 8'h3E);
        put_byte(16'h0004, 8'hA5);
        put_byte(16'h0005, 8'h12);
        put_byte(16'h0006, 8'h76);
        reset_cpu;
        wait_halt_or_timeout(240);
        check_reg8("MEM", mem.ram[16'h81][7:0], 8'hA5);
        report(15);

        // Test 16: RRC
        $display("--- Test 16: RRC ---");
        clear_mem;
        put_byte(16'h0000, 8'h3E);
        put_byte(16'h0001, 8'h01);
        put_byte(16'h0002, 8'h0F);
        put_byte(16'h0003, 8'h76);
        reset_cpu;
        wait_halt_or_timeout(160);
        check_reg8("A", cpu_a, 8'h80);
        check_bit("CY", cpu_flag_c, 1'b1);
        report(16);

        $display("=== SUMMARY ===");
        $display("  %0d PASS, %0d FAIL", pass_count, fail_count);
        $finish;
    end

endmodule
