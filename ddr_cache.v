// DDR3 Cache Controller for i8085 Bigmem Configuration
// 4KB write-through cache with async clock domain crossing to LiteDRAM
//
// Organization:
//   64 lines × 64 bytes = 4KB data cache
//   Direct-mapped with 9-bit tags
//   Write-through: writes go to both cache and DDR
//
// Address breakdown (23 bits = 8MB addressable):
//   [22:15] = bank (8 bits) - selects one of 252 DDR banks (4-255)
//   [14:6]  = line index (9 bits, but only 6 used for 64 lines)
//   [5:0]   = byte offset (6 bits)
//
// Tag = {bank[7:0], addr[14:12]} = 11 bits (uniquely identify cache line)

module ddr_cache (
    // System clock domain (48MHz)
    input  wire        clk,
    input  wire        reset_n,

    // CPU Interface
    input  wire [22:0] addr,          // {bank[7:0], addr[14:0]}
    input  wire        rd,            // Read request
    input  wire        wr,            // Write request
    input  wire [7:0]  wdata,         // Write data
    output wire [7:0]  rdata,         // Read data
    output wire        ready,         // Operation complete

    // DDR3 Interface (directly from LiteDRAM - directly exposed)
    output wire        ddr_clk,
    output wire        ddr_clk_n,
    output wire        ddr_cs_n,
    output wire        ddr_ras_n,
    output wire        ddr_cas_n,
    output wire        ddr_we_n,
    output wire [13:0] ddr_a,
    output wire [2:0]  ddr_ba,
    inout  wire [15:0] ddr_dq,
    inout  wire [1:0]  ddr_dqs,
    inout  wire [1:0]  ddr_dqs_n,
    output wire [1:0]  ddr_dm,
    output wire        ddr_odt,
    output wire        ddr_cke,
    output wire        ddr_reset_n
);

    // =========================================================================
    // Address Breakdown
    // =========================================================================

    wire [7:0]  req_bank   = addr[22:15];
    wire [14:0] req_addr   = addr[14:0];
    wire [5:0]  line_index = addr[11:6];    // 64 lines
    wire [5:0]  byte_offset = addr[5:0];    // 64 bytes per line

    // Tag includes bank and upper address bits
    wire [10:0] req_tag = {req_bank, req_addr[14:12]};

    // =========================================================================
    // FSM States
    // =========================================================================

    localparam S_IDLE       = 4'd0;
    localparam S_TAG_READ   = 4'd1;
    localparam S_TAG_CHECK  = 4'd2;
    localparam S_HIT_READ   = 4'd3;
    localparam S_HIT_WRITE  = 4'd4;
    localparam S_MISS_START = 4'd5;
    localparam S_MISS_FILL  = 4'd6;
    localparam S_MISS_DONE  = 4'd7;
    localparam S_WRITE_DDR  = 4'd8;
    localparam S_WRITE_WAIT = 4'd9;

    reg [3:0] state;

    // =========================================================================
    // Latched Request
    // =========================================================================

    reg [22:0] addr_latch;
    reg [7:0]  wdata_latch;
    reg        is_write_latch;
    reg [5:0]  target_offset;
    reg        target_valid;

    // =========================================================================
    // Tag RAM (64 entries × 12 bits: 1 valid + 11 tag)
    // =========================================================================

    reg [11:0] tag_ram [0:63];
    reg [11:0] tag_read_data;
    wire       tag_valid = tag_read_data[11];
    wire [10:0] tag_stored = tag_read_data[10:0];

    always @(posedge clk) begin
        tag_read_data <= tag_ram[line_index];
    end

    // Hit detection
    wire cache_hit = tag_valid && (tag_stored == req_tag);

    // =========================================================================
    // Data RAM (4KB = 64 lines × 64 bytes)
    // Organized as 512 × 64-bit words (8 bytes per word)
    // Address = {line_index[5:0], word_index[2:0]} = 9 bits
    // =========================================================================

    reg [63:0] data_ram [0:511];
    reg [63:0] data_read_word;
    reg [8:0]  data_ram_addr;
    reg [63:0] data_write_word;
    reg        data_we;

    always @(posedge clk) begin
        if (data_we) begin
            data_ram[data_ram_addr] <= data_write_word;
        end
        data_read_word <= data_ram[data_ram_addr];
    end

    // =========================================================================
    // Byte Selection from 64-bit Word
    // =========================================================================

    reg [7:0] selected_byte;
    always @(*) begin
        case (target_offset[2:0])
            3'd0: selected_byte = data_read_word[7:0];
            3'd1: selected_byte = data_read_word[15:8];
            3'd2: selected_byte = data_read_word[23:16];
            3'd3: selected_byte = data_read_word[31:24];
            3'd4: selected_byte = data_read_word[39:32];
            3'd5: selected_byte = data_read_word[47:40];
            3'd6: selected_byte = data_read_word[55:48];
            3'd7: selected_byte = data_read_word[63:56];
        endcase
    end

    // =========================================================================
    // Output Mux
    // =========================================================================

    reg [7:0] captured_byte;
    reg       use_captured;

    assign rdata = use_captured ? captured_byte : selected_byte;
    assign ready = (state == S_HIT_READ) || (state == S_HIT_WRITE) || target_valid;

    // =========================================================================
    // LiteDRAM Wishbone Interface
    // =========================================================================

    // Wishbone signals for LiteDRAM adapter
    reg         wb_cyc;
    reg         wb_stb;
    reg         wb_we;
    reg [25:0]  wb_addr;    // 64MB address space
    reg [31:0]  wb_dat_w;
    reg [3:0]   wb_sel;
    wire [31:0] wb_dat_r;
    wire        wb_ack;

    // Note: Actual LiteDRAM integration requires:
    // 1. litedram_adapter.v for Wishbone interface
    // 2. async_fifo.v for clock domain crossing
    // For now, we instantiate a placeholder adapter

    litedram_adapter litedram_inst (
        // System side (48MHz)
        .sys_clk(clk),
        .sys_reset_n(reset_n),
        .wb_cyc(wb_cyc),
        .wb_stb(wb_stb),
        .wb_we(wb_we),
        .wb_addr(wb_addr),
        .wb_dat_w(wb_dat_w),
        .wb_sel(wb_sel),
        .wb_dat_r(wb_dat_r),
        .wb_ack(wb_ack),
        // DDR3 pins
        .ddr_clk(ddr_clk),
        .ddr_clk_n(ddr_clk_n),
        .ddr_cs_n(ddr_cs_n),
        .ddr_ras_n(ddr_ras_n),
        .ddr_cas_n(ddr_cas_n),
        .ddr_we_n(ddr_we_n),
        .ddr_a(ddr_a),
        .ddr_ba(ddr_ba),
        .ddr_dq(ddr_dq),
        .ddr_dqs(ddr_dqs),
        .ddr_dqs_n(ddr_dqs_n),
        .ddr_dm(ddr_dm),
        .ddr_odt(ddr_odt),
        .ddr_cke(ddr_cke),
        .ddr_reset_n(ddr_reset_n)
    );

    // =========================================================================
    // Fill Buffer for Cache Line Fetch
    // =========================================================================

    reg [63:0] fill_buffer;
    reg [2:0]  fill_byte_idx;
    reg [2:0]  fill_word_idx;
    reg [5:0]  fill_count;

    // =========================================================================
    // DDR Address Calculation
    // For banks 4-255: DDR address = (bank - 4) * 32KB + addr[14:0]
    // =========================================================================

    wire [22:0] ddr_byte_addr = {(req_bank - 8'd4), req_addr};
    wire [22:0] ddr_line_addr = {ddr_byte_addr[22:6], 6'b0};  // Line-aligned

    // =========================================================================
    // Main FSM
    // =========================================================================

    integer i;

    always @(posedge clk or negedge reset_n) begin
        if (!reset_n) begin
            state <= S_IDLE;
            addr_latch <= 23'd0;
            wdata_latch <= 8'd0;
            is_write_latch <= 1'b0;
            target_offset <= 6'd0;
            target_valid <= 1'b0;
            use_captured <= 1'b0;
            captured_byte <= 8'd0;
            data_ram_addr <= 9'd0;
            data_write_word <= 64'd0;
            data_we <= 1'b0;
            fill_buffer <= 64'd0;
            fill_byte_idx <= 3'd0;
            fill_word_idx <= 3'd0;
            fill_count <= 6'd0;
            wb_cyc <= 1'b0;
            wb_stb <= 1'b0;
            wb_we <= 1'b0;
            wb_addr <= 26'd0;
            wb_dat_w <= 32'd0;
            wb_sel <= 4'b0000;

            // Initialize tag RAM to invalid
            for (i = 0; i < 64; i = i + 1) begin
                tag_ram[i] <= 12'd0;
            end
        end else begin
            // Defaults
            data_we <= 1'b0;

            case (state)
                S_IDLE: begin
                    target_valid <= 1'b0;
                    use_captured <= 1'b0;
                    wb_cyc <= 1'b0;
                    wb_stb <= 1'b0;

                    if (rd || wr) begin
                        addr_latch <= addr;
                        wdata_latch <= wdata;
                        is_write_latch <= wr;
                        target_offset <= addr[5:0];
                        state <= S_TAG_READ;
                    end
                end

                S_TAG_READ: begin
                    // Tag RAM read happens this cycle
                    data_ram_addr <= {addr_latch[11:6], addr_latch[5:3]};
                    state <= S_TAG_CHECK;
                end

                S_TAG_CHECK: begin
                    if (cache_hit) begin
                        if (is_write_latch) begin
                            state <= S_HIT_WRITE;
                        end else begin
                            state <= S_HIT_READ;
                        end
                    end else begin
                        // Cache miss - need to fetch from DDR
                        fill_byte_idx <= 3'd0;
                        fill_word_idx <= 3'd0;
                        fill_count <= 6'd0;
                        fill_buffer <= 64'd0;
                        state <= S_MISS_START;
                    end
                end

                S_HIT_READ: begin
                    // Data ready from cache
                    state <= S_IDLE;
                end

                S_HIT_WRITE: begin
                    // Write-through: update cache and DDR
                    // Update cache byte
                    data_ram_addr <= {addr_latch[11:6], addr_latch[5:3]};

                    // Modify the specific byte in the word
                    case (target_offset[2:0])
                        3'd0: data_write_word <= {data_read_word[63:8],  wdata_latch};
                        3'd1: data_write_word <= {data_read_word[63:16], wdata_latch, data_read_word[7:0]};
                        3'd2: data_write_word <= {data_read_word[63:24], wdata_latch, data_read_word[15:0]};
                        3'd3: data_write_word <= {data_read_word[63:32], wdata_latch, data_read_word[23:0]};
                        3'd4: data_write_word <= {data_read_word[63:40], wdata_latch, data_read_word[31:0]};
                        3'd5: data_write_word <= {data_read_word[63:48], wdata_latch, data_read_word[39:0]};
                        3'd6: data_write_word <= {data_read_word[63:56], wdata_latch, data_read_word[47:0]};
                        3'd7: data_write_word <= {wdata_latch, data_read_word[55:0]};
                    endcase
                    data_we <= 1'b1;

                    // Now write to DDR
                    state <= S_WRITE_DDR;
                end

                S_MISS_START: begin
                    // Start Wishbone read burst from DDR
                    // Read 64 bytes = 16 x 32-bit words
                    wb_cyc <= 1'b1;
                    wb_stb <= 1'b1;
                    wb_we <= 1'b0;
                    wb_addr <= {3'b0, ddr_line_addr};  // Line-aligned address
                    wb_sel <= 4'b1111;
                    state <= S_MISS_FILL;
                end

                S_MISS_FILL: begin
                    if (wb_ack) begin
                        // Got 32-bit word from DDR
                        // Accumulate into 64-bit buffer, then write to cache
                        if (fill_count[0] == 1'b0) begin
                            // Low 32 bits
                            fill_buffer[31:0] <= wb_dat_r;
                        end else begin
                            // High 32 bits - write complete 64-bit word
                            fill_buffer[63:32] <= wb_dat_r;
                            data_ram_addr <= {addr_latch[11:6], fill_word_idx};
                            data_write_word <= {wb_dat_r, fill_buffer[31:0]};
                            data_we <= 1'b1;

                            // Check for critical word first
                            if (fill_word_idx == target_offset[5:3] && !target_valid) begin
                                // Extract the byte we need
                                case (target_offset[2:0])
                                    3'd0: captured_byte <= fill_buffer[7:0];
                                    3'd1: captured_byte <= fill_buffer[15:8];
                                    3'd2: captured_byte <= fill_buffer[23:16];
                                    3'd3: captured_byte <= fill_buffer[31:24];
                                    3'd4: captured_byte <= wb_dat_r[7:0];
                                    3'd5: captured_byte <= wb_dat_r[15:8];
                                    3'd6: captured_byte <= wb_dat_r[23:16];
                                    3'd7: captured_byte <= wb_dat_r[31:24];
                                endcase
                                target_valid <= 1'b1;
                                use_captured <= 1'b1;
                            end

                            fill_word_idx <= fill_word_idx + 3'd1;
                        end

                        fill_count <= fill_count + 6'd1;

                        // Update address for next read
                        wb_addr <= wb_addr + 26'd4;

                        // Check if done (16 x 32-bit reads = 64 bytes)
                        if (fill_count == 6'd15) begin
                            wb_cyc <= 1'b0;
                            wb_stb <= 1'b0;
                            state <= S_MISS_DONE;
                        end
                    end
                end

                S_MISS_DONE: begin
                    // Update tag
                    tag_ram[addr_latch[11:6]] <= {1'b1, req_tag};

                    // If this was a write, need to write to DDR now
                    if (is_write_latch) begin
                        // Update cache with write data
                        data_ram_addr <= {addr_latch[11:6], addr_latch[5:3]};
                        case (target_offset[2:0])
                            3'd0: data_write_word <= {data_read_word[63:8],  wdata_latch};
                            3'd1: data_write_word <= {data_read_word[63:16], wdata_latch, data_read_word[7:0]};
                            3'd2: data_write_word <= {data_read_word[63:24], wdata_latch, data_read_word[15:0]};
                            3'd3: data_write_word <= {data_read_word[63:32], wdata_latch, data_read_word[23:0]};
                            3'd4: data_write_word <= {data_read_word[63:40], wdata_latch, data_read_word[31:0]};
                            3'd5: data_write_word <= {data_read_word[63:48], wdata_latch, data_read_word[39:0]};
                            3'd6: data_write_word <= {data_read_word[63:56], wdata_latch, data_read_word[47:0]};
                            3'd7: data_write_word <= {wdata_latch, data_read_word[55:0]};
                        endcase
                        data_we <= 1'b1;
                        state <= S_WRITE_DDR;
                    end else begin
                        state <= S_IDLE;
                    end
                end

                S_WRITE_DDR: begin
                    // Single byte write to DDR (write-through)
                    wb_cyc <= 1'b1;
                    wb_stb <= 1'b1;
                    wb_we <= 1'b1;
                    wb_addr <= {3'b0, ddr_byte_addr[22:2], 2'b0};  // Word-aligned

                    // Prepare write data with byte enable
                    case (target_offset[1:0])
                        2'd0: begin
                            wb_dat_w <= {24'b0, wdata_latch};
                            wb_sel <= 4'b0001;
                        end
                        2'd1: begin
                            wb_dat_w <= {16'b0, wdata_latch, 8'b0};
                            wb_sel <= 4'b0010;
                        end
                        2'd2: begin
                            wb_dat_w <= {8'b0, wdata_latch, 16'b0};
                            wb_sel <= 4'b0100;
                        end
                        2'd3: begin
                            wb_dat_w <= {wdata_latch, 24'b0};
                            wb_sel <= 4'b1000;
                        end
                    endcase
                    state <= S_WRITE_WAIT;
                end

                S_WRITE_WAIT: begin
                    if (wb_ack) begin
                        wb_cyc <= 1'b0;
                        wb_stb <= 1'b0;
                        wb_we <= 1'b0;
                        target_valid <= 1'b1;  // Signal write complete
                        state <= S_IDLE;
                    end
                end

                default: state <= S_IDLE;
            endcase
        end
    end

endmodule
