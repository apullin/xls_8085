// Asynchronous FIFO for Clock Domain Crossing
// Uses Gray-code pointers for safe metastability handling
// For crossing between 48MHz system clock and ~100MHz DDR clock

module async_fifo #(
    parameter DATA_WIDTH = 64,
    parameter ADDR_WIDTH = 4      // 16 entries
)(
    // Write side (system clock domain)
    input  wire                    wr_clk,
    input  wire                    wr_reset_n,
    input  wire [DATA_WIDTH-1:0]   wr_data,
    input  wire                    wr_en,
    output wire                    wr_full,

    // Read side (DDR clock domain)
    input  wire                    rd_clk,
    input  wire                    rd_reset_n,
    output wire [DATA_WIDTH-1:0]   rd_data,
    input  wire                    rd_en,
    output wire                    rd_empty
);

    // =========================================================================
    // Memory
    // =========================================================================

    localparam DEPTH = 1 << ADDR_WIDTH;

    reg [DATA_WIDTH-1:0] mem [0:DEPTH-1];

    // =========================================================================
    // Write Pointer (wr_clk domain)
    // =========================================================================

    reg [ADDR_WIDTH:0] wr_ptr_bin;      // Binary write pointer
    reg [ADDR_WIDTH:0] wr_ptr_gray;     // Gray-coded write pointer

    // Binary to Gray conversion
    function [ADDR_WIDTH:0] bin2gray;
        input [ADDR_WIDTH:0] bin;
        bin2gray = bin ^ (bin >> 1);
    endfunction

    // Gray to Binary conversion
    function [ADDR_WIDTH:0] gray2bin;
        input [ADDR_WIDTH:0] gray;
        integer i;
        begin
            gray2bin[ADDR_WIDTH] = gray[ADDR_WIDTH];
            for (i = ADDR_WIDTH - 1; i >= 0; i = i - 1)
                gray2bin[i] = gray2bin[i + 1] ^ gray[i];
        end
    endfunction

    // =========================================================================
    // Read Pointer (rd_clk domain)
    // =========================================================================

    reg [ADDR_WIDTH:0] rd_ptr_bin;
    reg [ADDR_WIDTH:0] rd_ptr_gray;

    // =========================================================================
    // Synchronizers
    // =========================================================================

    // Sync read pointer to write domain (for full detection)
    reg [ADDR_WIDTH:0] rd_ptr_gray_sync1, rd_ptr_gray_sync2;

    always @(posedge wr_clk or negedge wr_reset_n) begin
        if (!wr_reset_n) begin
            rd_ptr_gray_sync1 <= {(ADDR_WIDTH+1){1'b0}};
            rd_ptr_gray_sync2 <= {(ADDR_WIDTH+1){1'b0}};
        end else begin
            rd_ptr_gray_sync1 <= rd_ptr_gray;
            rd_ptr_gray_sync2 <= rd_ptr_gray_sync1;
        end
    end

    // Sync write pointer to read domain (for empty detection)
    reg [ADDR_WIDTH:0] wr_ptr_gray_sync1, wr_ptr_gray_sync2;

    always @(posedge rd_clk or negedge rd_reset_n) begin
        if (!rd_reset_n) begin
            wr_ptr_gray_sync1 <= {(ADDR_WIDTH+1){1'b0}};
            wr_ptr_gray_sync2 <= {(ADDR_WIDTH+1){1'b0}};
        end else begin
            wr_ptr_gray_sync1 <= wr_ptr_gray;
            wr_ptr_gray_sync2 <= wr_ptr_gray_sync1;
        end
    end

    // =========================================================================
    // Full and Empty Detection
    // =========================================================================

    // Full: write pointer catches up to read pointer (wrapped)
    // In Gray code: MSB different, rest same
    wire [ADDR_WIDTH:0] rd_ptr_gray_wr = rd_ptr_gray_sync2;
    assign wr_full = (wr_ptr_gray[ADDR_WIDTH] != rd_ptr_gray_wr[ADDR_WIDTH]) &&
                     (wr_ptr_gray[ADDR_WIDTH-1] != rd_ptr_gray_wr[ADDR_WIDTH-1]) &&
                     (wr_ptr_gray[ADDR_WIDTH-2:0] == rd_ptr_gray_wr[ADDR_WIDTH-2:0]);

    // Empty: read pointer equals write pointer
    wire [ADDR_WIDTH:0] wr_ptr_gray_rd = wr_ptr_gray_sync2;
    assign rd_empty = (rd_ptr_gray == wr_ptr_gray_rd);

    // =========================================================================
    // Write Logic
    // =========================================================================

    wire [ADDR_WIDTH-1:0] wr_addr = wr_ptr_bin[ADDR_WIDTH-1:0];

    always @(posedge wr_clk or negedge wr_reset_n) begin
        if (!wr_reset_n) begin
            wr_ptr_bin <= {(ADDR_WIDTH+1){1'b0}};
            wr_ptr_gray <= {(ADDR_WIDTH+1){1'b0}};
        end else begin
            if (wr_en && !wr_full) begin
                mem[wr_addr] <= wr_data;
                wr_ptr_bin <= wr_ptr_bin + 1'b1;
                wr_ptr_gray <= bin2gray(wr_ptr_bin + 1'b1);
            end
        end
    end

    // =========================================================================
    // Read Logic
    // =========================================================================

    wire [ADDR_WIDTH-1:0] rd_addr = rd_ptr_bin[ADDR_WIDTH-1:0];

    assign rd_data = mem[rd_addr];

    always @(posedge rd_clk or negedge rd_reset_n) begin
        if (!rd_reset_n) begin
            rd_ptr_bin <= {(ADDR_WIDTH+1){1'b0}};
            rd_ptr_gray <= {(ADDR_WIDTH+1){1'b0}};
        end else begin
            if (rd_en && !rd_empty) begin
                rd_ptr_bin <= rd_ptr_bin + 1'b1;
                rd_ptr_gray <= bin2gray(rd_ptr_bin + 1'b1);
            end
        end
    end

endmodule
