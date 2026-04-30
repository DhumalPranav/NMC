module rv32p_decode (
    input  wire [31:0] instr_i,
    output wire [6:0]  opcode_o,
    output wire [2:0]  funct3_o,
    output wire [6:0]  funct7_o,
    output wire [4:0]  rs1_o,
    output wire [4:0]  rs2_o,
    output wire [4:0]  rd_o,
    output wire [31:0] imm_i_o,
    output wire [31:0] imm_s_o,
    output wire [31:0] imm_b_o,
    output wire [31:0] imm_u_o,
    output wire [31:0] imm_j_o
) ;
    assign opcode_o = instr_i[6:0];
    assign rd_o     = instr_i[11:7];
    assign funct3_o = instr_i[14:12];
    assign rs1_o    = instr_i[19:15];
    assign rs2_o    = instr_i[24:20];
    assign funct7_o = instr_i[31:25];
    assign imm_i_o = {{20{instr_i[31]}}, instr_i[31:20]};
    assign imm_s_o = {{20{instr_i[31]}}, instr_i[31:25], instr_i[11:7]};
    assign imm_b_o = {{19{instr_i[31]}}, instr_i[31], instr_i[7], instr_i[30:25], instr_i[11:8], 1'b0};
    assign imm_u_o = {instr_i[31:12], 12'd0};
    assign imm_j_o = {{11{instr_i[31]}}, instr_i[31], instr_i[19:12], instr_i[20], instr_i[30:21], 1'b0};
endmodule
