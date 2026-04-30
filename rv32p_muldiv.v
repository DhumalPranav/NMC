module rv32p_muldiv (
    input  wire [31:0] instr_i,
    input  wire [31:0] rs1_i,
    input  wire [31:0] rs2_i,
    output reg  [31:0] result_o,
    output reg         valid_o
) ;
    wire [6:0] opcode = instr_i[6:0];
    wire [2:0] funct3 = instr_i[14:12];
    wire [6:0] funct7 = instr_i[31:25];
    always @(*) begin
        result_o=32'd0; valid_o=1'b0;
        if ((opcode==7'b0110011)&&(funct7==7'b0000001)) begin
            valid_o=1'b1;
            case (funct3)
                3'b000: result_o=rs1_i*rs2_i;
                3'b100: result_o=($signed(rs2_i)!=0)?($signed(rs1_i)/$signed(rs2_i)):32'hFFFFFFFF;
                3'b101: result_o=(rs2_i!=0)?(rs1_i/rs2_i):32'hFFFFFFFF;
                3'b110: result_o=($signed(rs2_i)!=0)?($signed(rs1_i)%$signed(rs2_i)):rs1_i;
                3'b111: result_o=(rs2_i!=0)?(rs1_i%rs2_i):rs1_i;
                default: result_o=32'd0;
            endcase
        end
    end
endmodule
