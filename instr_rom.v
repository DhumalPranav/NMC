module instr_rom #(
    parameter ADDR_WIDTH = 10,
    parameter DEPTH      = 256
) (
    input  wire [31:0] addr,
    output wire [31:0] rdata
) ;
    reg [31:0] mem [0:DEPTH-1];
    wire [ADDR_WIDTH-1:0] word_addr;
    assign word_addr = addr[ADDR_WIDTH+1:2];
    assign rdata     = mem[word_addr];
endmodule
