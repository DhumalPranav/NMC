// =============================================================================
// rv32p_core.v  (v3 - correct load stall)
// -----------------------------------------------------------------------------
// BUG FIX v2: Previous fix injected NOP into EX during stall, which caused
//   data_req to drop to 0, releasing the stall immediately (1 cycle only).
//
// CORRECT FIX: FREEZE ALL pipeline stages when LW is in EX and not ready.
//   - load_in_ex_w  = EX stage holds a LOAD opcode (7'b0000011)
//   - load_stall_w  = load_in_ex_w && !data_ready
//   - On stall: Fetch stalled, ID frozen, EX FROZEN (holds LW, data_req stays 1)
//   - Stall holds until data_ready=1, then WB writes correctly
//   - Branch flush still takes priority over stall
// =============================================================================

module cpu_pipe (
    input  wire        clk,
    input  wire        rst,
    output wire [31:0] instr_addr,
    input  wire [31:0] instr_rdata,
    output wire        data_req,
    output wire        data_we,
    output wire [3:0]  data_wstrb,
    output wire [31:0] data_addr,
    output wire [31:0] data_wdata,
    input  wire [31:0] data_rdata,
    input  wire        data_ready,
    input  wire        timer_irq,
    output wire [31:0] dbg_pc,
    output wire [31:0] dbg_instr
);

    localparam [31:0] NOP_INSTR = 32'h0000_0013;

    wire [31:0] fetch_pc_w;
    wire [31:0] fetch_instr_w;

    reg  [31:0] id_pc_q;
    reg  [31:0] id_instr_q;

    wire [6:0]  id_opcode_w;
    wire [2:0]  id_funct3_w;
    wire [6:0]  id_funct7_w;
    wire [4:0]  id_rs1_w;
    wire [4:0]  id_rs2_w;
    wire [4:0]  id_rd_w;
    wire [31:0] id_imm_i_w;
    wire [31:0] id_imm_s_w;
    wire [31:0] id_imm_b_w;
    wire [31:0] id_imm_u_w;
    wire [31:0] id_imm_j_w;

    wire [31:0] rs1_data_w;
    wire [31:0] rs2_data_w;
    wire [31:0] id_rs1_fwd_w;
    wire [31:0] id_rs2_fwd_w;

    reg  [31:0] ex_pc_q;
    reg  [31:0] ex_instr_q;
    reg  [31:0] ex_rs1_q;
    reg  [31:0] ex_rs2_q;
    reg  [31:0] ex_imm_i_q;
    reg  [31:0] ex_imm_s_q;
    reg  [31:0] ex_imm_b_q;
    reg  [31:0] ex_imm_u_q;
    reg  [31:0] ex_imm_j_q;

    wire [31:0] exec_result_w;
    wire        branch_taken_w;
    wire [31:0] branch_target_w;
    wire [31:0] load_result_w;
    wire [31:0] muldiv_result_w;
    wire        muldiv_valid_w;
    wire [31:0] mtvec_w;

    wire [6:0]  ex_opcode_w;
    wire [4:0]  ex_rd_w;
    wire        ex_forward_we_w;
    wire [31:0] ex_forward_data_w;

    reg         wb_we_q;
    reg  [4:0]  wb_rd_q;
    reg  [31:0] wb_data_q;

    // -----------------------------------------------------------------
    // Load stall: EX holds a LOAD and data is not yet ready
    // load_in_ex_w uses ex_opcode (not data_req) so it stays HIGH
    // while the LW is frozen in EX — data_req stays asserted too
    // because LSU is combinational from ex_instr_q
    // -----------------------------------------------------------------
    wire load_in_ex_w  = (ex_opcode_w == 7'b0000011);
    wire load_stall_w  = load_in_ex_w && !data_ready;

    // -----------------------------------------------------------------
    // Sub-modules
    // -----------------------------------------------------------------
    rv32p_fetch u_fetch (
        .clk          (clk),
        .rst          (rst),
        .stall_i      (load_stall_w),
        .branch_i     (branch_taken_w),
        .branch_pc_i  (branch_target_w),
        .instr_rdata_i(instr_rdata),
        .instr_addr_o (instr_addr),
        .fetch_pc_o   (fetch_pc_w),
        .fetch_instr_o(fetch_instr_w)
    );

    rv32p_decode u_decode (
        .instr_i (id_instr_q),
        .opcode_o(id_opcode_w),
        .funct3_o(id_funct3_w),
        .funct7_o(id_funct7_w),
        .rs1_o   (id_rs1_w),
        .rs2_o   (id_rs2_w),
        .rd_o    (id_rd_w),
        .imm_i_o (id_imm_i_w),
        .imm_s_o (id_imm_s_w),
        .imm_b_o (id_imm_b_w),
        .imm_u_o (id_imm_u_w),
        .imm_j_o (id_imm_j_w)
    );

    rv32p_regfile u_regfile (
        .clk     (clk),
        .rst     (rst),
        .rs1_addr(id_rs1_w),
        .rs2_addr(id_rs2_w),
        .rs1_data(rs1_data_w),
        .rs2_data(rs2_data_w),
        .rd_we   (wb_we_q),
        .rd_addr (wb_rd_q),
        .rd_data (wb_data_q)
    );

    rv32p_exec u_exec (
        .instr_i        (ex_instr_q),
        .pc_i           (ex_pc_q),
        .rs1_i          (ex_rs1_q),
        .rs2_i          (ex_rs2_q),
        .imm_i_i        (ex_imm_i_q),
        .imm_b_i        (ex_imm_b_q),
        .imm_u_i        (ex_imm_u_q),
        .imm_j_i        (ex_imm_j_q),
        .result_o       (exec_result_w),
        .branch_taken_o (branch_taken_w),
        .branch_target_o(branch_target_w)
    );

    rv32p_lsu u_lsu (
        .instr_i     (ex_instr_q),
        .rs1_i       (ex_rs1_q),
        .rs2_i       (ex_rs2_q),
        .imm_i_i     (ex_imm_i_q),
        .imm_s_i     (ex_imm_s_q),
        .data_rdata_i(data_rdata),
        .data_req_o  (data_req),
        .data_we_o   (data_we),
        .data_wstrb_o(data_wstrb),
        .data_addr_o (data_addr),
        .data_wdata_o(data_wdata),
        .load_result_o(load_result_w)
    );

    rv32p_muldiv u_muldiv (
        .instr_i (ex_instr_q),
        .rs1_i   (ex_rs1_q),
        .rs2_i   (ex_rs2_q),
        .result_o(muldiv_result_w),
        .valid_o (muldiv_valid_w)
    );

    rv32p_csr u_csr (
        .clk      (clk),
        .rst      (rst),
        .timer_irq(timer_irq),
        .pc_i     (ex_pc_q),
        .mtvec_o  (mtvec_w)
    );

    // -----------------------------------------------------------------
    // Forwarding
    // -----------------------------------------------------------------
    assign ex_opcode_w = ex_instr_q[6:0];
    assign ex_rd_w     = ex_instr_q[11:7];

    // FIX: Include LOAD in forwarding when data_ready=1
    // At stall-release edge: load data is valid → forward directly to ID
    assign ex_forward_we_w =
        (ex_rd_w != 5'd0) &&
        (muldiv_valid_w ||
         (ex_opcode_w == 7'b0000011 && data_ready) ||  // LOAD forward
         (ex_opcode_w == 7'b0110111) ||
         (ex_opcode_w == 7'b0010111) ||
         (ex_opcode_w == 7'b0010011) ||
         (ex_opcode_w == 7'b0110011) ||
         (ex_opcode_w == 7'b1101111) ||
         (ex_opcode_w == 7'b1100111));

    assign ex_forward_data_w =
        muldiv_valid_w         ? muldiv_result_w :
        (ex_opcode_w == 7'b0000011) ? load_result_w :  // LOAD forward data
        exec_result_w;

    assign id_rs1_fwd_w =
        (ex_forward_we_w && (ex_rd_w == id_rs1_w)) ? ex_forward_data_w :
        (wb_we_q && (wb_rd_q != 5'd0) && (wb_rd_q == id_rs1_w)) ? wb_data_q :
        rs1_data_w;
    assign id_rs2_fwd_w =
        (ex_forward_we_w && (ex_rd_w == id_rs2_w)) ? ex_forward_data_w :
        (wb_we_q && (wb_rd_q != 5'd0) && (wb_rd_q == id_rs2_w)) ? wb_data_q :
        rs2_data_w;

    // -----------------------------------------------------------------
    // Pipeline registers
    // -----------------------------------------------------------------
    always @(posedge clk) begin
        if (rst) begin
            id_pc_q    <= 32'd0;    id_instr_q <= NOP_INSTR;
            ex_pc_q    <= 32'd0;    ex_instr_q <= NOP_INSTR;
            ex_rs1_q   <= 32'd0;    ex_rs2_q   <= 32'd0;
            ex_imm_i_q <= 32'd0;    ex_imm_s_q <= 32'd0;
            ex_imm_b_q <= 32'd0;    ex_imm_u_q <= 32'd0;
            ex_imm_j_q <= 32'd0;
            wb_we_q    <= 1'b0;     wb_rd_q    <= 5'd0;
            wb_data_q  <= 32'd0;
        end else begin

            // ----------------------------------------------------------
            // WB — fires when data_ready=1 for loads, else combinational
            // On stall cycles: load_stall_w=1 so data_ready=0 → wb_we=0
            // When data_ready=1: load_stall_w=0, WB fires, stall releases
            // ----------------------------------------------------------
            wb_we_q   <= 1'b0;
            wb_rd_q   <= ex_rd_w;
            wb_data_q <= 32'd0;

            if (muldiv_valid_w) begin
                wb_we_q   <= (ex_rd_w != 5'd0);
                wb_data_q <= muldiv_result_w;
            end else begin
                case (ex_opcode_w)
                    7'b0000011: begin
                        // Load WB: only write when data_ready=1
                        // At that cycle load_stall_w=0, pipeline advances
                        wb_we_q   <= data_ready && (ex_rd_w != 5'd0);
                        wb_data_q <= load_result_w;
                    end
                    7'b0110111, 7'b0010111, 7'b0010011, 7'b0110011,
                    7'b1101111, 7'b1100111: begin
                        // Non-load: only write when not stalled
                        wb_we_q   <= (ex_rd_w != 5'd0) && !load_stall_w;
                        wb_data_q <= exec_result_w;
                    end
                    default: begin
                        wb_we_q   <= 1'b0;
                        wb_data_q <= 32'd0;
                    end
                endcase
            end

            // ----------------------------------------------------------
            // Branch flush — highest priority
            // ----------------------------------------------------------
            if (branch_taken_w) begin
                id_pc_q    <= 32'd0;    id_instr_q <= NOP_INSTR;
                ex_pc_q    <= 32'd0;    ex_instr_q <= NOP_INSTR;
                ex_rs1_q   <= 32'd0;    ex_rs2_q   <= 32'd0;
                ex_imm_i_q <= 32'd0;    ex_imm_s_q <= 32'd0;
                ex_imm_b_q <= 32'd0;    ex_imm_u_q <= 32'd0;
                ex_imm_j_q <= 32'd0;

            // ----------------------------------------------------------
            // Load stall — FREEZE ALL stages (EX holds LW, data_req stays 1)
            // Do NOT update ex_* registers — they hold the LW instruction
            // id_* also frozen — they will advance when stall clears
            // ----------------------------------------------------------
            end else if (load_stall_w) begin
                // EX frozen: ex_instr_q, ex_rs1_q etc. unchanged (no assignment)
                // ID frozen: id_pc_q, id_instr_q unchanged (no assignment)
                // Fetch stalled via stall_i=1
                // Just suppress WB for non-load instructions that might
                // have been in EX before the load (handled above already)
                // Nothing to do here — all regs hold by not assigning

            // ----------------------------------------------------------
            // Normal advance
            // ----------------------------------------------------------
            end else begin
                ex_pc_q    <= id_pc_q;
                ex_instr_q <= id_instr_q;
                ex_rs1_q   <= id_rs1_fwd_w;
                ex_rs2_q   <= id_rs2_fwd_w;
                ex_imm_i_q <= id_imm_i_w;
                ex_imm_s_q <= id_imm_s_w;
                ex_imm_b_q <= id_imm_b_w;
                ex_imm_u_q <= id_imm_u_w;
                ex_imm_j_q <= id_imm_j_w;

                id_pc_q    <= fetch_pc_w;
                id_instr_q <= fetch_instr_w;
            end
        end
    end

    assign dbg_pc    = ex_pc_q;
    assign dbg_instr = ex_instr_q;

endmodule
