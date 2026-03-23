// i8085_synth_top.v - Low-IO synthesis wrapper for i8085_cpu
//
// Exposes only the memory handshake inputs plus a compact debug bus so
// the measured critical path stays focused on the core instead of on
// wrapper-generated stimulus logic.

module i8085_synth_top (
    input  wire       clk,
    input  wire       reset_n,
    input  wire [7:0] stim_bus_data_in,
    input  wire       stim_bus_ready,
    output wire [7:0] debug
);

    (* keep = "true" *) wire [15:0] bus_addr;
    (* keep = "true" *) wire [7:0]  bus_data_out;
    (* keep = "true" *) wire        bus_rd;
    (* keep = "true" *) wire        bus_wr;
    (* keep = "true" *) wire [15:0] stack_wr_addr;
    (* keep = "true" *) wire [7:0]  stack_wr_data_lo;
    (* keep = "true" *) wire [7:0]  stack_wr_data_hi;
    (* keep = "true" *) wire        stack_wr;
    (* keep = "true" *) wire [7:0]  io_port;
    (* keep = "true" *) wire [7:0]  io_data_out;
    (* keep = "true" *) wire        io_rd;
    (* keep = "true" *) wire        io_wr;
    (* keep = "true" *) wire [7:0]  rom_bank;
    (* keep = "true" *) wire [2:0]  ram_bank;
    (* keep = "true" *) wire        int_ack;
    (* keep = "true" *) wire [15:0] pc;
    (* keep = "true" *) wire [15:0] sp;
    (* keep = "true" *) wire [7:0]  reg_a;
    (* keep = "true" *) wire [7:0]  reg_b;
    (* keep = "true" *) wire [7:0]  reg_c;
    (* keep = "true" *) wire [7:0]  reg_d;
    (* keep = "true" *) wire [7:0]  reg_e;
    (* keep = "true" *) wire [7:0]  reg_h;
    (* keep = "true" *) wire [7:0]  reg_l;
    (* keep = "true" *) wire        halted;
    (* keep = "true" *) wire        inte;
    (* keep = "true" *) wire        flag_z;
    (* keep = "true" *) wire        flag_c;
    (* keep = "true" *) wire        mask_55;
    (* keep = "true" *) wire        mask_65;
    (* keep = "true" *) wire        mask_75;
    (* keep = "true" *) wire        rst75_pending;
    (* keep = "true" *) wire        sod;

    (* keep_hierarchy = "yes" *)
    i8085_cpu cpu (
        .clk(clk),
        .reset_n(reset_n),
        .bus_addr(bus_addr),
        .bus_data_out(bus_data_out),
        .bus_rd(bus_rd),
        .bus_wr(bus_wr),
        .bus_data_in(stim_bus_data_in),
        .bus_ready(stim_bus_ready),
        .stack_wr_addr(stack_wr_addr),
        .stack_wr_data_lo(stack_wr_data_lo),
        .stack_wr_data_hi(stack_wr_data_hi),
        .stack_wr(stack_wr),
        .io_port(io_port),
        .io_data_out(io_data_out),
        .io_data_in(stim_bus_data_in),
        .io_rd(io_rd),
        .io_wr(io_wr),
        .rom_bank(rom_bank),
        .ram_bank(ram_bank),
        .int_req(1'b0),
        .int_vector(16'h0000),
        .int_is_trap(1'b0),
        .int_ack(int_ack),
        .sid(1'b0),
        .rst55_level(1'b0),
        .rst65_level(1'b0),
        .pc(pc),
        .sp(sp),
        .reg_a(reg_a),
        .reg_b(reg_b),
        .reg_c(reg_c),
        .reg_d(reg_d),
        .reg_e(reg_e),
        .reg_h(reg_h),
        .reg_l(reg_l),
        .halted(halted),
        .inte(inte),
        .flag_z(flag_z),
        .flag_c(flag_c),
        .mask_55(mask_55),
        .mask_65(mask_65),
        .mask_75(mask_75),
        .rst75_pending(rst75_pending),
        .sod(sod)
    );

    assign debug = stim_bus_data_in ^ bus_addr[7:0] ^ bus_data_out ^ pc[7:0] ^ sp[7:0] ^
                   reg_a ^ reg_b ^ reg_c ^ reg_d ^ reg_e ^ reg_h ^ reg_l ^
                   io_port ^ io_data_out ^ rom_bank ^ {5'b0, ram_bank} ^
                   stack_wr_data_lo ^ stack_wr_data_hi ^
                   {bus_rd, bus_wr, stack_wr, io_rd, io_wr, int_ack, halted, inte};
endmodule
