module rv32p_lsu (
    input  wire [31:0] instr_i,
    input  wire [31:0] rs1_i,
    input  wire [31:0] rs2_i,
    input  wire [31:0] imm_i_i,
    input  wire [31:0] imm_s_i,
    input  wire [31:0] data_rdata_i,
    output reg         data_req_o,
    output reg         data_we_o,
    output reg  [3:0]  data_wstrb_o,
    output reg  [31:0] data_addr_o,
    output reg  [31:0] data_wdata_o,
    output reg  [31:0] load_result_o
) ;
    wire [6:0] opcode = instr_i[6:0];
    wire [2:0] funct3 = instr_i[14:12];
    always @(*) begin
        data_req_o=1'b0; data_we_o=1'b0; data_wstrb_o=4'b0;
        data_addr_o=32'd0; data_wdata_o=rs2_i; load_result_o=data_rdata_i;
        if (opcode==7'b0000011) begin
            data_req_o=1'b1; data_we_o=1'b0; data_addr_o=rs1_i+imm_i_i;
            case (funct3)
                3'b000: load_result_o={{24{data_rdata_i[7]}},  data_rdata_i[7:0]};
                3'b001: load_result_o={{16{data_rdata_i[15]}}, data_rdata_i[15:0]};
                3'b010: load_result_o=data_rdata_i;
                3'b100: load_result_o={24'd0, data_rdata_i[7:0]};
                3'b101: load_result_o={16'd0, data_rdata_i[15:0]};
                default: load_result_o=data_rdata_i;
            endcase
        end else if (opcode==7'b0100011) begin
            data_req_o=1'b1; data_we_o=1'b1; data_addr_o=rs1_i+imm_s_i;
            case (funct3)
                3'b000: data_wstrb_o=4'b0001;
                3'b001: data_wstrb_o=4'b0011;
                default: data_wstrb_o=4'b1111;
            endcase
        end
    end
endmodule
