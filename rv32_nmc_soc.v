// =============================================================================
// rv32_nmc_soc.v  (updated)
// -----------------------------------------------------------------------------
// Changes from original:
//   - Replaced dram_axi + nmc_regs_axi + nmc_core with single nmc_dram module
//   - Removed all inter-module NMC-DRAM wires (nmc_dram_*, nmc_vec_*, nmc_cfg_*)
//   - Removed nmc_axi_* wires (NMC config port now exposed directly by nmc_dram)
//   - dram_axi_* wires retained and connected to nmc_dram DRAM AXI port
//   - irq_done is now driven directly by nmc_dram
// =============================================================================

module soc_top #(
    parameter DRAM_ADDR_WIDTH = 8,
    parameter DRAM_DATA_WIDTH = 32,
    parameter DRAM_MEM_DEPTH  = 256,
    parameter PARALLEL_MACS   = 4
) (
    input  wire clk,
    input  wire rst,
    input  wire timer_irq,
    output wire [31:0] dbg_pc,
    output wire [31:0] dbg_instr,
    output wire        nmc_irq_done
);

    // -----------------------------------------------------------------
    // Instruction fetch bus
    // -----------------------------------------------------------------
    wire [31:0] instr_addr;
    wire [31:0] instr_rdata;

    // -----------------------------------------------------------------
    // CPU simple bus
    // -----------------------------------------------------------------
    wire        cpu_req;
    wire        cpu_we;
    wire [3:0]  cpu_wstrb;
    wire [31:0] cpu_addr;
    wire [31:0] cpu_wdata;
    wire [31:0] cpu_rdata;
    wire        cpu_ready;
    wire        cpu_err;

    // -----------------------------------------------------------------
    // AXI-Lite master → interconnect
    // -----------------------------------------------------------------
    wire [31:0] axi_awaddr;
    wire        axi_awvalid;
    wire        axi_awready;
    wire [31:0] axi_wdata;
    wire [3:0]  axi_wstrb;
    wire        axi_wvalid;
    wire        axi_wready;
    wire [1:0]  axi_bresp;
    wire        axi_bvalid;
    wire        axi_bready;
    wire [31:0] axi_araddr;
    wire        axi_arvalid;
    wire        axi_arready;
    wire [31:0] axi_rdata;
    wire [1:0]  axi_rresp;
    wire        axi_rvalid;
    wire        axi_rready;

    // -----------------------------------------------------------------
    // SRAM AXI port
    // -----------------------------------------------------------------
    wire [31:0] sram_axi_awaddr;
    wire        sram_axi_awvalid;
    wire        sram_axi_awready;
    wire [31:0] sram_axi_wdata;
    wire [3:0]  sram_axi_wstrb;
    wire        sram_axi_wvalid;
    wire        sram_axi_wready;
    wire [1:0]  sram_axi_bresp;
    wire        sram_axi_bvalid;
    wire        sram_axi_bready;
    wire [31:0] sram_axi_araddr;
    wire        sram_axi_arvalid;
    wire        sram_axi_arready;
    wire [31:0] sram_axi_rdata;
    wire [1:0]  sram_axi_rresp;
    wire        sram_axi_rvalid;
    wire        sram_axi_rready;

    // -----------------------------------------------------------------
    // DRAM AXI port  (CPU data access side of nmc_dram)
    // -----------------------------------------------------------------
    wire [31:0] dram_axi_awaddr;
    wire        dram_axi_awvalid;
    wire        dram_axi_awready;
    wire [31:0] dram_axi_wdata;
    wire [3:0]  dram_axi_wstrb;
    wire        dram_axi_wvalid;
    wire        dram_axi_wready;
    wire [1:0]  dram_axi_bresp;
    wire        dram_axi_bvalid;
    wire        dram_axi_bready;
    wire [31:0] dram_axi_araddr;
    wire        dram_axi_arvalid;
    wire        dram_axi_arready;
    wire [31:0] dram_axi_rdata;
    wire [1:0]  dram_axi_rresp;
    wire        dram_axi_rvalid;
    wire        dram_axi_rready;

    // -----------------------------------------------------------------
    // NMC config AXI port  (CPU config access side of nmc_dram)
    // -----------------------------------------------------------------
    wire [31:0] nmc_axi_awaddr;
    wire        nmc_axi_awvalid;
    wire        nmc_axi_awready;
    wire [31:0] nmc_axi_wdata;
    wire [3:0]  nmc_axi_wstrb;
    wire        nmc_axi_wvalid;
    wire        nmc_axi_wready;
    wire [1:0]  nmc_axi_bresp;
    wire        nmc_axi_bvalid;
    wire        nmc_axi_bready;
    wire [31:0] nmc_axi_araddr;
    wire        nmc_axi_arvalid;
    wire        nmc_axi_arready;
    wire [31:0] nmc_axi_rdata;
    wire [1:0]  nmc_axi_rresp;
    wire        nmc_axi_rvalid;
    wire        nmc_axi_rready;

    // =================================================================
    // CPU pipeline
    // =================================================================
    cpu_pipe u_cpu (
        .clk        (clk),
        .rst        (rst),
        .instr_addr (instr_addr),
        .instr_rdata(instr_rdata),
        .data_req   (cpu_req),
        .data_we    (cpu_we),
        .data_wstrb (cpu_wstrb),
        .data_addr  (cpu_addr),
        .data_wdata (cpu_wdata),
        .data_rdata (cpu_rdata),
        .data_ready (cpu_ready),
        .timer_irq  (timer_irq),
        .dbg_pc     (dbg_pc),
        .dbg_instr  (dbg_instr)
    );

    // =================================================================
    // Instruction ROM
    // =================================================================
    instr_rom #(
        .ADDR_WIDTH(8),
        .DEPTH     (256)
    ) u_instr_rom (
        .addr  (instr_addr),
        .rdata (instr_rdata)
    );

    // =================================================================
    // CPU AXI-Lite master bridge
    // =================================================================
    cpu_axi_master u_cpu_axi (
        .clk          (clk),
        .rst          (rst),
        .cpu_req      (cpu_req),
        .cpu_we       (cpu_we),
        .cpu_wstrb    (cpu_wstrb),
        .cpu_addr     (cpu_addr),
        .cpu_wdata    (cpu_wdata),
        .cpu_rdata    (cpu_rdata),
        .cpu_ready    (cpu_ready),
        .cpu_err      (cpu_err),
        .m_axi_awaddr (axi_awaddr),
        .m_axi_awvalid(axi_awvalid),
        .m_axi_awready(axi_awready),
        .m_axi_wdata  (axi_wdata),
        .m_axi_wstrb  (axi_wstrb),
        .m_axi_wvalid (axi_wvalid),
        .m_axi_wready (axi_wready),
        .m_axi_bresp  (axi_bresp),
        .m_axi_bvalid (axi_bvalid),
        .m_axi_bready (axi_bready),
        .m_axi_araddr (axi_araddr),
        .m_axi_arvalid(axi_arvalid),
        .m_axi_arready(axi_arready),
        .m_axi_rdata  (axi_rdata),
        .m_axi_rresp  (axi_rresp),
        .m_axi_rvalid (axi_rvalid),
        .m_axi_rready (axi_rready)
    );

    // =================================================================
    // AXI-Lite interconnect  (1 master → 3 slaves)
    // =================================================================
    axi_bus u_bus (
        .s_axi_awaddr  (axi_awaddr),
        .s_axi_awvalid (axi_awvalid),
        .s_axi_awready (axi_awready),
        .s_axi_wdata   (axi_wdata),
        .s_axi_wstrb   (axi_wstrb),
        .s_axi_wvalid  (axi_wvalid),
        .s_axi_wready  (axi_wready),
        .s_axi_bresp   (axi_bresp),
        .s_axi_bvalid  (axi_bvalid),
        .s_axi_bready  (axi_bready),
        .s_axi_araddr  (axi_araddr),
        .s_axi_arvalid (axi_arvalid),
        .s_axi_arready (axi_arready),
        .s_axi_rdata   (axi_rdata),
        .s_axi_rresp   (axi_rresp),
        .s_axi_rvalid  (axi_rvalid),
        .s_axi_rready  (axi_rready),
        // SRAM slave
        .m_sram_awaddr (sram_axi_awaddr),
        .m_sram_awvalid(sram_axi_awvalid),
        .m_sram_awready(sram_axi_awready),
        .m_sram_wdata  (sram_axi_wdata),
        .m_sram_wstrb  (sram_axi_wstrb),
        .m_sram_wvalid (sram_axi_wvalid),
        .m_sram_wready (sram_axi_wready),
        .m_sram_bresp  (sram_axi_bresp),
        .m_sram_bvalid (sram_axi_bvalid),
        .m_sram_bready (sram_axi_bready),
        .m_sram_araddr (sram_axi_araddr),
        .m_sram_arvalid(sram_axi_arvalid),
        .m_sram_arready(sram_axi_arready),
        .m_sram_rdata  (sram_axi_rdata),
        .m_sram_rresp  (sram_axi_rresp),
        .m_sram_rvalid (sram_axi_rvalid),
        .m_sram_rready (sram_axi_rready),
        // DRAM slave  → nmc_dram port 0
        .m_dram_awaddr (dram_axi_awaddr),
        .m_dram_awvalid(dram_axi_awvalid),
        .m_dram_awready(dram_axi_awready),
        .m_dram_wdata  (dram_axi_wdata),
        .m_dram_wstrb  (dram_axi_wstrb),
        .m_dram_wvalid (dram_axi_wvalid),
        .m_dram_wready (dram_axi_wready),
        .m_dram_bresp  (dram_axi_bresp),
        .m_dram_bvalid (dram_axi_bvalid),
        .m_dram_bready (dram_axi_bready),
        .m_dram_araddr (dram_axi_araddr),
        .m_dram_arvalid(dram_axi_arvalid),
        .m_dram_arready(dram_axi_arready),
        .m_dram_rdata  (dram_axi_rdata),
        .m_dram_rresp  (dram_axi_rresp),
        .m_dram_rvalid (dram_axi_rvalid),
        .m_dram_rready (dram_axi_rready),
        // NMC config slave → nmc_dram port 1
        .m_nmc_awaddr  (nmc_axi_awaddr),
        .m_nmc_awvalid (nmc_axi_awvalid),
        .m_nmc_awready (nmc_axi_awready),
        .m_nmc_wdata   (nmc_axi_wdata),
        .m_nmc_wstrb   (nmc_axi_wstrb),
        .m_nmc_wvalid  (nmc_axi_wvalid),
        .m_nmc_wready  (nmc_axi_wready),
        .m_nmc_bresp   (nmc_axi_bresp),
        .m_nmc_bvalid  (nmc_axi_bvalid),
        .m_nmc_bready  (nmc_axi_bready),
        .m_nmc_araddr  (nmc_axi_araddr),
        .m_nmc_arvalid (nmc_axi_arvalid),
        .m_nmc_arready (nmc_axi_arready),
        .m_nmc_rdata   (nmc_axi_rdata),
        .m_nmc_rresp   (nmc_axi_rresp),
        .m_nmc_rvalid  (nmc_axi_rvalid),
        .m_nmc_rready  (nmc_axi_rready)
    );

    // =================================================================
    // SRAM  (scratchpad at 0x1000_0000)
    // =================================================================
    sram_axi u_sram (
        .clk          (clk),
        .rst          (rst),
        .s_axi_awaddr (sram_axi_awaddr),
        .s_axi_awvalid(sram_axi_awvalid),
        .s_axi_awready(sram_axi_awready),
        .s_axi_wdata  (sram_axi_wdata),
        .s_axi_wstrb  (sram_axi_wstrb),
        .s_axi_wvalid (sram_axi_wvalid),
        .s_axi_wready (sram_axi_wready),
        .s_axi_bresp  (sram_axi_bresp),
        .s_axi_bvalid (sram_axi_bvalid),
        .s_axi_bready (sram_axi_bready),
        .s_axi_araddr (sram_axi_araddr),
        .s_axi_arvalid(sram_axi_arvalid),
        .s_axi_arready(sram_axi_arready),
        .s_axi_rdata  (sram_axi_rdata),
        .s_axi_rresp  (sram_axi_rresp),
        .s_axi_rvalid (sram_axi_rvalid),
        .s_axi_rready (sram_axi_rready)
    );

    // =================================================================
    // NMC-DRAM  (combined NMC accelerator + DRAM at 0x2000_0000 / 0x3000_0000)
    // =================================================================
    nmc_dram #(
        .ADDR_WIDTH   (DRAM_ADDR_WIDTH),
        .DATA_WIDTH   (DRAM_DATA_WIDTH),
        .MEM_DEPTH    (DRAM_MEM_DEPTH),
        .PARALLEL_MACS(PARALLEL_MACS)
    ) u_nmc_dram (
        .clk               (clk),
        .rst               (rst),
        // DRAM data port (CPU)
        .dram_s_axi_awaddr (dram_axi_awaddr),
        .dram_s_axi_awvalid(dram_axi_awvalid),
        .dram_s_axi_awready(dram_axi_awready),
        .dram_s_axi_wdata  (dram_axi_wdata),
        .dram_s_axi_wstrb  (dram_axi_wstrb),
        .dram_s_axi_wvalid (dram_axi_wvalid),
        .dram_s_axi_wready (dram_axi_wready),
        .dram_s_axi_bresp  (dram_axi_bresp),
        .dram_s_axi_bvalid (dram_axi_bvalid),
        .dram_s_axi_bready (dram_axi_bready),
        .dram_s_axi_araddr (dram_axi_araddr),
        .dram_s_axi_arvalid(dram_axi_arvalid),
        .dram_s_axi_arready(dram_axi_arready),
        .dram_s_axi_rdata  (dram_axi_rdata),
        .dram_s_axi_rresp  (dram_axi_rresp),
        .dram_s_axi_rvalid (dram_axi_rvalid),
        .dram_s_axi_rready (dram_axi_rready),
        // NMC config port (CPU)
        .nmc_s_axi_awaddr  (nmc_axi_awaddr),
        .nmc_s_axi_awvalid (nmc_axi_awvalid),
        .nmc_s_axi_awready (nmc_axi_awready),
        .nmc_s_axi_wdata   (nmc_axi_wdata),
        .nmc_s_axi_wstrb   (nmc_axi_wstrb),
        .nmc_s_axi_wvalid  (nmc_axi_wvalid),
        .nmc_s_axi_wready  (nmc_axi_wready),
        .nmc_s_axi_bresp   (nmc_axi_bresp),
        .nmc_s_axi_bvalid  (nmc_axi_bvalid),
        .nmc_s_axi_bready  (nmc_axi_bready),
        .nmc_s_axi_araddr  (nmc_axi_araddr),
        .nmc_s_axi_arvalid (nmc_axi_arvalid),
        .nmc_s_axi_arready (nmc_axi_arready),
        .nmc_s_axi_rdata   (nmc_axi_rdata),
        .nmc_s_axi_rresp   (nmc_axi_rresp),
        .nmc_s_axi_rvalid  (nmc_axi_rvalid),
        .nmc_s_axi_rready  (nmc_axi_rready),
        // Interrupt
        .irq_done          (nmc_irq_done)
    );

endmodule
