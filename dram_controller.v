// =============================================================================
// dram_controller.v
// Normal DRAM Controller — AXI-Lite Slave
// Technology : TSMC N65
// Frequency  : 500 MHz target
// -----------------------------------------------------------------------------
// This is the STANDARD dram controller with NO compute logic.
// It acts as a simple AXI-Lite slave backed by a synchronous SRAM.
// The CPU must perform all computation (dot product, matmul etc.) itself.
//
// Memory map (AXI slave port):
//   Base address : 0x2000_0000  (set by SoC interconnect)
//   Size         : MEM_DEPTH * 4 bytes  (default 1 KB)
//
// AXI-Lite read : combinational rdata/rvalid (1-cycle latency from arvalid)
// AXI-Lite write: single-cycle, awvalid+wvalid → bvalid next cycle
// =============================================================================

`timescale 1ns/1ps

module dram_controller #(
    parameter ADDR_WIDTH = 8,      // word address bits → MEM_DEPTH = 2^ADDR_WIDTH
    parameter DATA_WIDTH = 32,     // fixed at 32 for AXI-Lite
    parameter MEM_DEPTH  = 256     // number of 32-bit words = 1 KB
) (
    input  wire        clk,
    input  wire        rst,

    // -----------------------------------------------------------------
    // AXI-Lite Slave port  (single port — CPU data access only)
    // -----------------------------------------------------------------
    // Write address channel
    input  wire [31:0] s_axi_awaddr,
    input  wire        s_axi_awvalid,
    output wire        s_axi_awready,
    // Write data channel
    input  wire [31:0] s_axi_wdata,
    input  wire [3:0]  s_axi_wstrb,
    input  wire        s_axi_wvalid,
    output wire        s_axi_wready,
    // Write response channel
    output reg  [1:0]  s_axi_bresp,
    output reg         s_axi_bvalid,
    input  wire        s_axi_bready,
    // Read address channel
    input  wire [31:0] s_axi_araddr,
    input  wire        s_axi_arvalid,
    output wire        s_axi_arready,
    // Read data channel
    output wire [31:0] s_axi_rdata,
    output wire [1:0]  s_axi_rresp,
    output wire        s_axi_rvalid,
    input  wire        s_axi_rready
);

    // =========================================================================
    // Internal SRAM array
    // Replace with TSMC N65 SRAM macro tcbn65lp_256x32 for tape-out
    // =========================================================================
    (* ram_style = "block" *)
    reg [DATA_WIDTH-1:0] mem [0:MEM_DEPTH-1];
    integer mem_i;

    // =========================================================================
    // Address decode — byte to word
    // =========================================================================
    wire [ADDR_WIDTH-1:0] wr_word_addr = s_axi_awaddr[ADDR_WIDTH+1:2];
    wire [ADDR_WIDTH-1:0] rd_word_addr = s_axi_araddr[ADDR_WIDTH+1:2];

    // =========================================================================
    // AXI-Lite handshake — always ready (single-cycle SRAM, no back-pressure)
    // =========================================================================
    assign s_axi_awready = 1'b1;
    assign s_axi_wready  = 1'b1;
    assign s_axi_arready = 1'b1;

    // =========================================================================
    // Write path — byte-enable aware
    // =========================================================================
    always @(posedge clk) begin
        if (rst) begin
            s_axi_bvalid <= 1'b0;
            s_axi_bresp  <= 2'b00;
            for (mem_i = 0; mem_i < MEM_DEPTH; mem_i = mem_i + 1)
                mem[mem_i] <= {DATA_WIDTH{1'b0}};
        end else begin
            // Default: deassert bvalid after handshake
            if (s_axi_bvalid && s_axi_bready)
                s_axi_bvalid <= 1'b0;

            // Write when both address and data are valid
            if (s_axi_awvalid && s_axi_wvalid) begin
                if (s_axi_wstrb[0]) mem[wr_word_addr][ 7: 0] <= s_axi_wdata[ 7: 0];
                if (s_axi_wstrb[1]) mem[wr_word_addr][15: 8] <= s_axi_wdata[15: 8];
                if (s_axi_wstrb[2]) mem[wr_word_addr][23:16] <= s_axi_wdata[23:16];
                if (s_axi_wstrb[3]) mem[wr_word_addr][31:24] <= s_axi_wdata[31:24];
                s_axi_bvalid <= 1'b1;
                s_axi_bresp  <= 2'b00; // OKAY
            end
        end
    end

    // =========================================================================
    // Read path — fully combinational (zero-latency for AXI master)
    // rdata/rvalid appear in the same cycle as arvalid — no stall needed
    // =========================================================================
    assign s_axi_rvalid = s_axi_arvalid;
    assign s_axi_rdata  = mem[rd_word_addr];
    assign s_axi_rresp  = 2'b00;

endmodule

// =============================================================================
// Notes for TSMC N65 synthesis:
//
// 1. SRAM macro substitution:
//    The (* ram_style = "block" *) attribute hints the synthesiser to infer
//    a memory macro.  For actual tape-out, replace the mem[] array with the
//    TSMC-provided SRAM macro:
//      tcbn65lp_256x32_tt_1p2v_25c  (TT corner, 1.2V, 25C)
//    Instantiate as:
//      TS6N65LP256X32M4F u_sram (
//          .CLK(clk), .CEB(~wr_en), .WEB(~wr_en),
//          .A(word_addr), .D(wdata), .Q(rdata), ...);
//
// 2. Byte-enable write merging:
//    If byte enables are not needed, simplify write to full-word:
//      mem[wr_word_addr] <= s_axi_wdata;
//    This reduces mux logic by ~30%.
//
// 3. Read latency:
//    This implementation uses combinational (async) read for lowest latency.
//    The TSMC SRAM macro is synchronous (1 cycle read latency).
//    If using the macro, register rdata and rvalid:
//      always @(posedge clk) rdata_q <= mem[rd_word_addr];
//      always @(posedge clk) rvalid_q <= arvalid;
//    and change the assigns accordingly.
// =============================================================================
