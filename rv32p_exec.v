module rv32p_exec (
    input  wire [31:0] instr_i,
    input  wire [31:0] pc_i,
    input  wire [31:0] rs1_i,
    input  wire [31:0] rs2_i,
    input  wire [31:0] imm_i_i,
    input  wire [31:0] imm_b_i,
    input  wire [31:0] imm_u_i,
    input  wire [31:0] imm_j_i,
    output reg  [31:0] result_o,
    output reg         branch_taken_o,
    output reg  [31:0] branch_target_o
) ;
    wire [6:0] opcode = instr_i[6:0];
    wire [2:0] funct3 = instr_i[14:12];
    wire [6:0] funct7 = instr_i[31:25];
    always @(*) begin
        result_o = 32'd0; branch_taken_o = 1'b0; branch_target_o = 32'd0;
        case (opcode)
            7'b0110111: result_o = imm_u_i;
            7'b0010111: result_o = pc_i + imm_u_i;
            7'b0010011: case (funct3)
                3'b000: result_o = rs1_i + imm_i_i;
                3'b010: result_o = ($signed(rs1_i) < $signed(imm_i_i));
                3'b011: result_o = (rs1_i < imm_i_i);
                3'b100: result_o = rs1_i ^ imm_i_i;
                3'b110: result_o = rs1_i | imm_i_i;
                3'b111: result_o = rs1_i & imm_i_i;
                3'b001: result_o = rs1_i << imm_i_i[4:0];
                3'b101: result_o = funct7[5] ? ($signed(rs1_i) >>> imm_i_i[4:0]) : (rs1_i >> imm_i_i[4:0]);
                default: result_o = 32'd0;
            endcase
            7'b0110011: case (funct3)
                3'b000: result_o = funct7[5] ? (rs1_i - rs2_i) : (rs1_i + rs2_i);
                3'b001: result_o = rs1_i << rs2_i[4:0];
                3'b010: result_o = ($signed(rs1_i) < $signed(rs2_i));
                3'b011: result_o = (rs1_i < rs2_i);
                3'b100: result_o = rs1_i ^ rs2_i;
                3'b101: result_o = funct7[5] ? ($signed(rs1_i) >>> rs2_i[4:0]) : (rs1_i >> rs2_i[4:0]);
                3'b110: result_o = rs1_i | rs2_i;
                3'b111: result_o = rs1_i & rs2_i;
                default: result_o = 32'd0;
            endcase
            7'b1101111: begin result_o = pc_i+32'd4; branch_taken_o=1'b1; branch_target_o=pc_i+imm_j_i; end
            7'b1100111: begin result_o = pc_i+32'd4; branch_taken_o=1'b1; branch_target_o=(rs1_i+imm_i_i)&32'hFFFFFFFE; end
            7'b1100011: begin
                case (funct3)
                    3'b000: branch_taken_o=(rs1_i==rs2_i);
                    3'b001: branch_taken_o=(rs1_i!=rs2_i);
                    3'b100: branch_taken_o=($signed(rs1_i)<$signed(rs2_i));
                    3'b101: branch_taken_o=!($signed(rs1_i)<$signed(rs2_i));
                    3'b110: branch_taken_o=(rs1_i<rs2_i);
                    3'b111: branch_taken_o=!(rs1_i<rs2_i);
                    default: branch_taken_o=1'b0;
                endcase
                branch_target_o = pc_i + imm_b_i;
            end
            default: result_o = 32'd0;
        endcase
    end
endmodule
