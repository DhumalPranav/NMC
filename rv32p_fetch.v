// =============================================================================
// rv32p_fetch.v  (v3 - correct branch PC logic)
// -----------------------------------------------------------------------------
// Fix: Previous version set pc_q <= branch_pc_i + 4 on branch.
//      This caused the fetch unit to skip the instruction at branch_target+4
//      and fetch from branch_target+8 on the next cycle.
//      For jal x0,0 this meant the CPU never halted — it ran past 0x4C.
//
// Correct behavior:
//   Normal: instr_addr_o <= pc_q        (fetch current)
//           fetch_pc_o   <= pc_q - 4    (PC of instruction being decoded)
//           pc_q         <= pc_q + 4    (advance for next fetch)
//
//   Branch: instr_addr_o <= branch_pc_i (fetch from target immediately)
//           fetch_pc_o   <= branch_pc_i (target PC for decode stage)
//           pc_q         <= branch_pc_i (next cycle will fetch target+4)
// =============================================================================

module rv32p_fetch (
    input  wire        clk,
    input  wire        rst,
    input  wire        stall_i,
    input  wire        branch_i,
    input  wire [31:0] branch_pc_i,
    input  wire [31:0] instr_rdata_i,
    output reg  [31:0] instr_addr_o,
    output reg  [31:0] fetch_pc_o,
    output reg  [31:0] fetch_instr_o
);

    reg [31:0] pc_q;

    always @(posedge clk) begin
        if (rst) begin
            pc_q          <= 32'h0000_0000;
            instr_addr_o  <= 32'h0000_0000;
            fetch_pc_o    <= 32'h0000_0000;
            fetch_instr_o <= 32'h0000_0013; // NOP
        end else if (!stall_i) begin
            if (branch_i) begin
                // Redirect fetch to branch target
                // pc_q = branch_pc so NEXT cycle fetches branch_pc+4
                instr_addr_o  <= branch_pc_i;
                fetch_pc_o    <= branch_pc_i;
                pc_q          <= branch_pc_i;  // FIX: was branch_pc_i + 4
            end else begin
                instr_addr_o  <= pc_q + 32'd4;
                fetch_pc_o    <= pc_q;
                pc_q          <= pc_q + 32'd4;
            end
            fetch_instr_o <= instr_rdata_i;
        end
    end

endmodule
