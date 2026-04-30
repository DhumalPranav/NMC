// =============================================================================
// cpu_axi_lite_master.v  (fixed)
// -----------------------------------------------------------------------------
// FIX: cpu_ready and cpu_rdata were registered outputs, causing a 1-cycle
//      delay after m_axi_rvalid. The pipeline stall logic uses cpu_ready
//      combinationally to decide whether to freeze EX stage. With registered
//      cpu_ready, the stall released one cycle TOO LATE — EX had already
//      advanced past the LW before WB could fire.
//
// FIX: cpu_ready and cpu_rdata are now COMBINATIONAL:
//      cpu_ready = (state==S_READ && m_axi_rvalid) ||
//                  (state==S_WRITE && m_axi_bvalid)
//      cpu_rdata = m_axi_rdata (when rvalid, else hold registered value)
//
//      The registered state machine still controls arvalid/awvalid etc.
//      but cpu_ready is directly derived from the AXI response signals.
// =============================================================================

module cpu_axi_master (
    input  wire        clk,
    input  wire        rst,
    input  wire        cpu_req,
    input  wire        cpu_we,
    input  wire [3:0]  cpu_wstrb,
    input  wire [31:0] cpu_addr,
    input  wire [31:0] cpu_wdata,
    output wire [31:0] cpu_rdata,   // FIX: wire (combinational)
    output wire        cpu_ready,   // FIX: wire (combinational)
    output reg         cpu_err,
    output reg  [31:0] m_axi_awaddr,
    output reg         m_axi_awvalid,
    input  wire        m_axi_awready,
    output reg  [31:0] m_axi_wdata,
    output reg  [3:0]  m_axi_wstrb,
    output reg         m_axi_wvalid,
    input  wire        m_axi_wready,
    input  wire [1:0]  m_axi_bresp,
    input  wire        m_axi_bvalid,
    output reg         m_axi_bready,
    output reg  [31:0] m_axi_araddr,
    output reg         m_axi_arvalid,
    input  wire        m_axi_arready,
    input  wire [31:0] m_axi_rdata,
    input  wire [1:0]  m_axi_rresp,
    input  wire        m_axi_rvalid,
    output reg         m_axi_rready
);

    localparam [1:0] S_IDLE  = 2'd0;
    localparam [1:0] S_WRITE = 2'd1;
    localparam [1:0] S_READ  = 2'd2;

    reg [1:0]  state_q;
    reg [31:0] cpu_rdata_q;  // registered hold of last read data

    // -----------------------------------------------------------------
    // FIX: Combinational cpu_ready and cpu_rdata
    // cpu_ready fires the SAME cycle rvalid/bvalid arrives
    // so the pipeline stall sees it immediately
    // -----------------------------------------------------------------
    assign cpu_ready = ((state_q == S_READ)  && m_axi_rvalid) ||
                       ((state_q == S_WRITE) && m_axi_bvalid);

    assign cpu_rdata = m_axi_rvalid ? m_axi_rdata : cpu_rdata_q;

    // -----------------------------------------------------------------
    // Registered state machine (controls AXI handshake signals)
    // -----------------------------------------------------------------
    always @(posedge clk) begin
        if (rst) begin
            state_q       <= S_IDLE;
            cpu_rdata_q   <= 32'd0;
            cpu_err       <= 1'b0;
            m_axi_awaddr  <= 32'd0;
            m_axi_awvalid <= 1'b0;
            m_axi_wdata   <= 32'd0;
            m_axi_wstrb   <= 4'd0;
            m_axi_wvalid  <= 1'b0;
            m_axi_bready  <= 1'b0;
            m_axi_araddr  <= 32'd0;
            m_axi_arvalid <= 1'b0;
            m_axi_rready  <= 1'b0;
        end else begin
            cpu_err <= 1'b0;

            case (state_q)
                S_IDLE: begin
                    m_axi_awvalid <= 1'b0;
                    m_axi_wvalid  <= 1'b0;
                    m_axi_bready  <= 1'b0;
                    m_axi_arvalid <= 1'b0;
                    m_axi_rready  <= 1'b0;

                    if (cpu_req) begin
                        if (cpu_we) begin
                            m_axi_awaddr  <= cpu_addr;
                            m_axi_awvalid <= 1'b1;
                            m_axi_wdata   <= cpu_wdata;
                            m_axi_wstrb   <= cpu_wstrb;
                            m_axi_wvalid  <= 1'b1;
                            m_axi_bready  <= 1'b1;
                            state_q       <= S_WRITE;
                        end else begin
                            m_axi_araddr  <= cpu_addr;
                            m_axi_arvalid <= 1'b1;
                            m_axi_rready  <= 1'b1;
                            state_q       <= S_READ;
                        end
                    end
                end

                S_WRITE: begin
                    if (m_axi_awready) m_axi_awvalid <= 1'b0;
                    if (m_axi_wready)  m_axi_wvalid  <= 1'b0;
                    if (m_axi_bvalid) begin
                        cpu_err      <= (m_axi_bresp != 2'b00);
                        m_axi_bready <= 1'b0;
                        state_q      <= S_IDLE;
                    end
                end

                S_READ: begin
                    if (m_axi_arready) m_axi_arvalid <= 1'b0;
                    if (m_axi_rvalid) begin
                        cpu_rdata_q  <= m_axi_rdata;  // latch for forwarding
                        cpu_err      <= (m_axi_rresp != 2'b00);
                        m_axi_rready <= 1'b0;
                        state_q      <= S_IDLE;
                    end
                end
            endcase
        end
    end

endmodule
