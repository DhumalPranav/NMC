// =============================================================================
// nmc_dram.v   (v2 - all bugs fixed)
// -----------------------------------------------------------------------------
// Bug fixes applied:
//   BUG-1 : irq_done was a 1-cycle pulse — TB polling loop could miss it.
//            FIX : irq_done is now a STICKY flag, cleared only when CPU reads
//                  CFG_IRQ register (addr bits [5:2] = 4'h8).
//   BUG-2 : No arbitration — CPU and NMC could conflict on mem[].
//            FIX : CPU DRAM access is stalled while NMC FSM is active (not IDLE).
//   BUG-3 : S_WRITE wrote done_result in same cycle it was updated in S_RUN.
//            FIX : done_result latched in S_RUN; S_WRITE uses the stable value.
//   BUG-4 : Transpose had 5 states with req/wait for a synchronous memory.
//            FIX : Simplified to 3 states (READ -> LATCH -> WRITE).
// =============================================================================

`timescale 1ns/1ps

module nmc_dram #(
    parameter ADDR_WIDTH    = 8,
    parameter DATA_WIDTH    = 32,
    parameter MEM_DEPTH     = 256,
    parameter PARALLEL_MACS = 4
) (
    input  wire        clk,
    input  wire        rst,

    // -----------------------------------------------------------------
    // AXI-Lite Slave Port 0 : CPU DRAM data access
    // -----------------------------------------------------------------
    input  wire [31:0] dram_s_axi_awaddr,
    input  wire        dram_s_axi_awvalid,
    output wire        dram_s_axi_awready,
    input  wire [31:0] dram_s_axi_wdata,
    input  wire [3:0]  dram_s_axi_wstrb,
    input  wire        dram_s_axi_wvalid,
    output wire        dram_s_axi_wready,
    output reg  [1:0]  dram_s_axi_bresp,
    output reg         dram_s_axi_bvalid,
    input  wire        dram_s_axi_bready,
    input  wire [31:0] dram_s_axi_araddr,
    input  wire        dram_s_axi_arvalid,
    output wire        dram_s_axi_arready,
    output wire [31:0] dram_s_axi_rdata,
    output wire [1:0]  dram_s_axi_rresp,
    output wire        dram_s_axi_rvalid,
    input  wire        dram_s_axi_rready,

    // -----------------------------------------------------------------
    // AXI-Lite Slave Port 1 : CPU NMC config access
    // -----------------------------------------------------------------
    input  wire [31:0] nmc_s_axi_awaddr,
    input  wire        nmc_s_axi_awvalid,
    output wire        nmc_s_axi_awready,
    input  wire [31:0] nmc_s_axi_wdata,
    input  wire [3:0]  nmc_s_axi_wstrb,
    input  wire        nmc_s_axi_wvalid,
    output wire        nmc_s_axi_wready,
    output reg  [1:0]  nmc_s_axi_bresp,
    output reg         nmc_s_axi_bvalid,
    input  wire        nmc_s_axi_bready,
    input  wire [31:0] nmc_s_axi_araddr,
    input  wire        nmc_s_axi_arvalid,
    output wire        nmc_s_axi_arready,
    output wire [31:0] nmc_s_axi_rdata,
    output wire [1:0]  nmc_s_axi_rresp,
    output wire        nmc_s_axi_rvalid,
    input  wire        nmc_s_axi_rready,

    // -----------------------------------------------------------------
    // NMC completion interrupt (sticky - cleared by reading CFG_IRQ)
    // -----------------------------------------------------------------
    output reg         irq_done
);

    // =================================================================
    // Unified DRAM array
    // =================================================================
    reg [DATA_WIDTH-1:0] mem [0:MEM_DEPTH-1];
    integer mem_i;

    // =================================================================
    // AXI always-ready handshakes
    // =================================================================
    assign dram_s_axi_awready = 1'b1;
    assign dram_s_axi_wready  = 1'b1;
    assign dram_s_axi_arready = 1'b1;
    assign nmc_s_axi_awready  = 1'b1;
    assign nmc_s_axi_wready   = 1'b1;
    assign nmc_s_axi_arready  = 1'b1;

    // =================================================================
    // Bus decode
    // =================================================================
    wire        bus_req_w = (dram_s_axi_awvalid && dram_s_axi_wvalid)
                             || dram_s_axi_arvalid;
    wire        bus_we_w  = dram_s_axi_awvalid && dram_s_axi_wvalid;
    wire [ADDR_WIDTH-1:0] bus_addr_w =
                  bus_we_w ? dram_s_axi_awaddr[ADDR_WIDTH+1:2]  // word addr
                           : dram_s_axi_araddr[ADDR_WIDTH+1:2]; // word addr

    // Combinational read response: rvalid/rdata same cycle as arvalid
    // This ensures axi_bus (which gates on arvalid) sees the response
    // while arvalid is still asserted — no registered delay needed.
    assign dram_s_axi_rvalid = dram_s_axi_arvalid && !bus_we_w && (nmc_state == S_IDLE);
    assign dram_s_axi_rdata  = mem[dram_s_axi_araddr[ADDR_WIDTH+1:2]]; // word-addressed
    assign dram_s_axi_rresp  = 2'b00;

    wire        cfg_req_w   = (nmc_s_axi_awvalid && nmc_s_axi_wvalid)
                               || nmc_s_axi_arvalid;
    wire        cfg_we_w    = nmc_s_axi_awvalid && nmc_s_axi_wvalid;
    wire [3:0]  cfg_addr_w  = cfg_we_w ? nmc_s_axi_awaddr[5:2]
                                       : nmc_s_axi_araddr[5:2];
    wire [31:0] cfg_wdata_w = nmc_s_axi_wdata;

    // Combinational NMC config read response
    assign nmc_s_axi_rvalid = nmc_s_axi_arvalid && !cfg_we_w;
    assign nmc_s_axi_rdata  = cfg_rdata_comb;
    assign nmc_s_axi_rresp  = 2'b00;

    // =================================================================
    // Config register addresses
    // =================================================================
    localparam CFG_CTRL   = 4'h0;
    localparam CFG_SRC_A  = 4'h1;
    localparam CFG_SRC_B  = 4'h2;
    localparam CFG_DST    = 4'h3;
    localparam CFG_LEN    = 4'h4;
    localparam CFG_STATUS = 4'h5;
    localparam CFG_CYCLES = 4'h6;
    localparam CFG_RESULT = 4'h7;
    localparam CFG_IRQ    = 4'h8;
    localparam CFG_OPCODE = 4'h9;
    localparam CFG_ROWS   = 4'hA;
    localparam CFG_COLS   = 4'hB;

    // =================================================================
    // Opcode encoding
    // =================================================================
    localparam [1:0] OP_FMA    = 2'b00;
    localparam [1:0] OP_MATMUL = 2'b01;
    localparam [1:0] OP_TRANS  = 2'b10;
    localparam [1:0] OP_NOP    = 2'b11;

    // =================================================================
    // FSM state encoding  (BUG-4 FIX: 8 states instead of 10)
    // =================================================================
    localparam [2:0] S_IDLE        = 3'd0;
    localparam [2:0] S_CLEAR       = 3'd1;
    localparam [2:0] S_RUN         = 3'd2;
    localparam [2:0] S_WRITE       = 3'd3;
    localparam [2:0] S_DONE        = 3'd4;
    localparam [2:0] S_TRANS_READ  = 3'd5;
    localparam [2:0] S_TRANS_LATCH = 3'd6;
    localparam [2:0] S_TRANS_WRITE = 3'd7;

    // =================================================================
    // NMC configuration registers
    // =================================================================
    reg [ADDR_WIDTH-1:0] src_a_base;
    reg [ADDR_WIDTH-1:0] src_b_base;
    reg [ADDR_WIDTH-1:0] dst_addr;
    reg [15:0]           length;
    reg [1:0]            opcode_cfg;
    reg [5:0]            rows_cfg;
    reg [5:0]            cols_cfg;
    reg                  start_pulse;

    // =================================================================
    // FSM state variables
    // =================================================================
    reg [2:0]  nmc_state;
    reg [15:0] index;
    reg [15:0] issue_count;
    reg [15:0] retire_count;
    reg [15:0] chunk_count;
    reg [31:0] cycles;
    reg [31:0] done_cycles;
    reg [31:0] done_result;
    reg [5:0]  trans_row_q;
    reg [5:0]  trans_col_q;
    reg [DATA_WIDTH-1:0] trans_data_q;

    wire [15:0]           trans_total_w    = rows_cfg * cols_cfg;
    wire [ADDR_WIDTH-1:0] trans_src_addr_w =
        src_a_base + (trans_row_q * cols_cfg) + trans_col_q;
    wire [ADDR_WIDTH-1:0] trans_dst_addr_w =
        dst_addr   + (trans_col_q * rows_cfg) + trans_row_q;

    // =================================================================
    // Parallel vector read (combinational, internal only)
    // =================================================================
    wire [DATA_WIDTH*PARALLEL_MACS-1:0] vec_a_data_w;
    wire [DATA_WIDTH*PARALLEL_MACS-1:0] vec_b_data_w;

    genvar g;
    generate
        for (g = 0; g < PARALLEL_MACS; g = g + 1) begin : gen_vec_read
            assign vec_a_data_w[(g*DATA_WIDTH) +: DATA_WIDTH] =
                ((src_a_base + index + g) < MEM_DEPTH) ?
                    mem[src_a_base + index + g] : {DATA_WIDTH{1'b0}};
            assign vec_b_data_w[(g*DATA_WIDTH) +: DATA_WIDTH] =
                ((src_b_base + index + g) < MEM_DEPTH) ?
                    mem[src_b_base + index + g] : {DATA_WIDTH{1'b0}};
        end
    endgenerate

    // =================================================================
    // Chunk element count and partial dot-product (combinational)
    // =================================================================
    reg [15:0]                       chunk_elems_q;
    reg signed [(DATA_WIDTH*2)+4:0]  lane_sum_ext;
    reg signed [DATA_WIDTH*2-1:0]    lane_product;
    integer                          lane_idx;

    always @(*) begin
        chunk_elems_q = 16'd0;
        lane_sum_ext  = {((DATA_WIDTH*2)+5){1'b0}};
        if (issue_count < length) begin
            if ((length - issue_count) >= PARALLEL_MACS)
                chunk_elems_q = PARALLEL_MACS;
            else
                chunk_elems_q = (length - issue_count);
        end
        for (lane_idx = 0; lane_idx < PARALLEL_MACS; lane_idx = lane_idx + 1) begin
            if (lane_idx < chunk_elems_q) begin
                lane_product =
                    $signed(vec_a_data_w[(lane_idx*DATA_WIDTH) +: DATA_WIDTH]) *
                    $signed(vec_b_data_w[(lane_idx*DATA_WIDTH) +: DATA_WIDTH]);
                lane_sum_ext = lane_sum_ext + lane_product;
            end
        end
    end

    // =================================================================
    // ai_core interface signals
    // =================================================================
    reg                         compute_valid_in;
    reg                         compute_acc_clear;
    reg signed [DATA_WIDTH-1:0] compute_a;
    reg signed [DATA_WIDTH-1:0] compute_b;
    reg [1:0]                   compute_opcode;

    wire                        compute_valid_out;
    wire [(DATA_WIDTH*4)-1:0]   compute_result_out;
    wire                        mul_overflow_r;
    wire                        acc_overflow_r;

    ai_core #(
        .DATA_W(DATA_WIDTH)
    ) u_ai_compute (
        .clk         (clk),
        .rst_n       (~rst),
        .valid_in    (compute_valid_in),
        .valid_out   (compute_valid_out),
        .opcode      (compute_opcode),
        .acc_clear   (compute_acc_clear),
        .fma_a       (compute_a),
        .fma_b       (compute_b),
        .fma_c       ({DATA_WIDTH{1'b0}}),
        .tensor_in   ({(DATA_WIDTH*4){1'b0}}),
        .result_out  (compute_result_out),
        .mul_overflow(mul_overflow_r),
        .acc_overflow(acc_overflow_r)
    );

    // =================================================================
    // Config read-back mux (combinational)
    // =================================================================
    reg [31:0] cfg_rdata_comb;
    always @(*) begin
        cfg_rdata_comb = 32'd0;
        case (cfg_addr_w)
            CFG_SRC_A:  cfg_rdata_comb = {{(32-ADDR_WIDTH){1'b0}}, src_a_base};
            CFG_SRC_B:  cfg_rdata_comb = {{(32-ADDR_WIDTH){1'b0}}, src_b_base};
            CFG_DST:    cfg_rdata_comb = {{(32-ADDR_WIDTH){1'b0}}, dst_addr};
            CFG_LEN:    cfg_rdata_comb = {16'd0, length};
            CFG_OPCODE: cfg_rdata_comb = {30'd0, opcode_cfg};
            CFG_ROWS:   cfg_rdata_comb = {26'd0, rows_cfg};
            CFG_COLS:   cfg_rdata_comb = {26'd0, cols_cfg};
            CFG_STATUS: cfg_rdata_comb = {28'd0, acc_overflow_r, mul_overflow_r,
                                           (nmc_state != S_IDLE), irq_done};
            CFG_CYCLES: cfg_rdata_comb = done_cycles;
            CFG_RESULT: cfg_rdata_comb = done_result;
            CFG_IRQ:    cfg_rdata_comb = {31'd0, irq_done};
            default:    cfg_rdata_comb = 32'd0;
        endcase
    end

    // =================================================================
    // Main sequential block
    // =================================================================
    always @(posedge clk) begin
        if (rst) begin
            for (mem_i = 0; mem_i < MEM_DEPTH; mem_i = mem_i + 1)
                mem[mem_i]        <= {DATA_WIDTH{1'b0}};
            dram_s_axi_bresp      <= 2'b00;
            dram_s_axi_bvalid     <= 1'b0;
            // dram read response is now combinational (wires)
            nmc_s_axi_bresp       <= 2'b00;
            nmc_s_axi_bvalid      <= 1'b0;
            // nmc read response is now combinational (wires)
            src_a_base            <= {ADDR_WIDTH{1'b0}};
            src_b_base            <= {ADDR_WIDTH{1'b0}};
            dst_addr              <= {ADDR_WIDTH{1'b0}};
            length                <= 16'd0;
            opcode_cfg            <= OP_MATMUL;
            rows_cfg              <= 6'd1;
            cols_cfg              <= 6'd1;
            start_pulse           <= 1'b0;
            nmc_state             <= S_IDLE;
            index                 <= 16'd0;
            issue_count           <= 16'd0;
            retire_count          <= 16'd0;
            chunk_count           <= 16'd0;
            cycles                <= 32'd0;
            done_cycles           <= 32'd0;
            done_result           <= 32'd0;
            trans_row_q           <= 6'd0;
            trans_col_q           <= 6'd0;
            trans_data_q          <= {DATA_WIDTH{1'b0}};
            irq_done              <= 1'b0;
            compute_valid_in      <= 1'b0;
            compute_acc_clear     <= 1'b0;
            compute_a             <= {DATA_WIDTH{1'b0}};
            compute_b             <= {DATA_WIDTH{1'b0}};
            compute_opcode        <= OP_MATMUL;

        end else begin

            // Default pulse signals
            start_pulse           <= 1'b0;
            compute_valid_in      <= 1'b0;
            compute_acc_clear     <= 1'b0;

            // Deassert AXI responses after handshake
            if (dram_s_axi_bvalid && dram_s_axi_bready) dram_s_axi_bvalid <= 1'b0;
            // dram_s_axi_rvalid is combinational - no deassert needed
            if (nmc_s_axi_bvalid  && nmc_s_axi_bready)  nmc_s_axi_bvalid  <= 1'b0;
            // nmc_s_axi_rvalid is combinational - no deassert needed

            // ----------------------------------------------------------
            // CPU DRAM access
            // BUG-2 FIX: CPU blocked while NMC is active
            // ----------------------------------------------------------
            if (bus_req_w && (nmc_state == S_IDLE)) begin
                if (bus_we_w) begin
                    mem[bus_addr_w]       <= dram_s_axi_wdata;
                    dram_s_axi_bresp      <= 2'b00;
                    dram_s_axi_bvalid     <= 1'b1;
                end else begin
                    // Read response is combinational - nothing to register
                end
            end

            // ----------------------------------------------------------
            // CPU NMC config access
            // ----------------------------------------------------------
            if (cfg_req_w) begin
                if (cfg_we_w) begin
                    case (cfg_addr_w)
                        CFG_CTRL:   start_pulse <= cfg_wdata_w[0];
                        CFG_SRC_A:  src_a_base  <= cfg_wdata_w[ADDR_WIDTH-1:0];
                        CFG_SRC_B:  src_b_base  <= cfg_wdata_w[ADDR_WIDTH-1:0];
                        CFG_DST:    dst_addr    <= cfg_wdata_w[ADDR_WIDTH-1:0];
                        CFG_LEN:    length      <= cfg_wdata_w[15:0];
                        CFG_OPCODE: opcode_cfg  <= cfg_wdata_w[1:0];
                        CFG_ROWS:   rows_cfg    <= (cfg_wdata_w[5:0] > 6'd32) ? 6'd32 :
                                                   ((cfg_wdata_w[5:0] == 6'd0) ? 6'd1 :
                                                    cfg_wdata_w[5:0]);
                        CFG_COLS:   cols_cfg    <= (cfg_wdata_w[5:0] > 6'd32) ? 6'd32 :
                                                   ((cfg_wdata_w[5:0] == 6'd0) ? 6'd1 :
                                                    cfg_wdata_w[5:0]);
                        default: ;
                    endcase
                    nmc_s_axi_bresp  <= 2'b00;
                    nmc_s_axi_bvalid <= 1'b1;
                end else begin
                    // Read response is combinational - nothing to register
                    // BUG-1 FIX: reading CFG_IRQ clears sticky irq_done
                    if (cfg_addr_w == CFG_IRQ)
                        irq_done <= 1'b0;
                end
            end

            // ----------------------------------------------------------
            // NMC FSM
            // ----------------------------------------------------------
            case (nmc_state)

                S_IDLE: begin
                    cycles       <= 32'd0;
                    index        <= 16'd0;
                    issue_count  <= 16'd0;
                    retire_count <= 16'd0;
                    chunk_count  <= 16'd0;
                    trans_row_q  <= 6'd0;
                    trans_col_q  <= 6'd0;
                    if (start_pulse) begin
                        done_cycles <= 32'd0;
                        done_result <= 32'd0;
                        if (opcode_cfg == OP_TRANS) begin
                            nmc_state <= S_TRANS_READ;
                        end else if (length == 16'd0) begin
                            // FIX-T09: zero-length → result=0, skip compute entirely
                            chunk_count <= 16'd0;
                            nmc_state   <= S_WRITE;
                        end else begin
                            chunk_count <= (length + PARALLEL_MACS - 1) / PARALLEL_MACS;
                            nmc_state   <= S_CLEAR;
                        end
                    end
                end

                S_CLEAR: begin
                    cycles            <= cycles + 32'd1;
                    compute_acc_clear <= 1'b1;
                    compute_opcode    <= OP_MATMUL;
                    nmc_state         <= S_RUN;
                end

                // BUG-3 FIX: done_result latched here from compute_result_out
                S_RUN: begin
                    cycles <= cycles + 32'd1;
                    if (issue_count < length) begin
                        compute_valid_in <= 1'b1;
                        compute_opcode   <= OP_MATMUL;
                        compute_a        <= {{(DATA_WIDTH-1){1'b0}}, 1'b1};
                        compute_b        <= lane_sum_ext[DATA_WIDTH-1:0];
                        issue_count      <= issue_count + chunk_elems_q;
                        index            <= index + chunk_elems_q;
                    end
                    if (compute_valid_out) begin
                        retire_count <= retire_count + 16'd1;
                        done_result  <= compute_result_out[DATA_WIDTH-1:0];
                        // FIX-T08/T12: also require all chunks issued before exit
                        if ((retire_count + 16'd1) >= chunk_count &&
                            (issue_count >= length))
                            nmc_state <= S_WRITE;
                    end
                end

                // BUG-2 FIX: NMC has exclusive mem[] access here
                // BUG-3 FIX: done_result is stable from previous cycle
                S_WRITE: begin
                    cycles        <= cycles + 32'd1;
                    mem[dst_addr] <= done_result;
                    done_cycles   <= cycles + 32'd1;
                    nmc_state     <= S_DONE;
                end

                // BUG-1 FIX: sticky irq_done set here
                S_DONE: begin
                    irq_done  <= 1'b1;
                    nmc_state <= S_IDLE;
                end

                // BUG-4 FIX: 3-state transpose (was 5-state with req/wait)
                S_TRANS_READ: begin
                    cycles    <= cycles + 32'd1;
                    // mem[] read registered — data ready next cycle
                    nmc_state <= S_TRANS_LATCH;
                end

                S_TRANS_LATCH: begin
                    cycles       <= cycles + 32'd1;
                    trans_data_q <= mem[trans_src_addr_w];
                    nmc_state    <= S_TRANS_WRITE;
                end

                S_TRANS_WRITE: begin
                    cycles                <= cycles + 32'd1;
                    mem[trans_dst_addr_w] <= trans_data_q;
                    if ((trans_row_q == rows_cfg - 1'b1) &&
                        (trans_col_q == cols_cfg - 1'b1)) begin
                        done_cycles <= cycles + 32'd1;
                        done_result <= trans_total_w;
                        nmc_state   <= S_DONE;
                    end else begin
                        if (trans_col_q == cols_cfg - 1'b1) begin
                            trans_col_q <= 6'd0;
                            trans_row_q <= trans_row_q + 6'd1;
                        end else begin
                            trans_col_q <= trans_col_q + 6'd1;
                        end
                        nmc_state <= S_TRANS_READ;
                    end
                end

                default: nmc_state <= S_IDLE;

            endcase
        end
    end

endmodule
