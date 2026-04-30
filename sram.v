module sram #(
    parameter ADDR_WIDTH = 16,
    parameter DATA_WIDTH = 32,
    parameter MEM_DEPTH  = 1024
) (
    input  wire                  clk,
    input  wire                  rst,
    input  wire                  req,
    input  wire                  we,
    input  wire [3:0]            wstrb,
    input  wire [ADDR_WIDTH-1:0] addr,
    input  wire [DATA_WIDTH-1:0] wdata,
    output reg  [DATA_WIDTH-1:0] rdata,
    output reg                   ready
) ;
    reg [7:0] mem [0:(MEM_DEPTH*4)-1];
    integer i;
    wire [ADDR_WIDTH-1:0] word_addr;
    assign word_addr = {addr[ADDR_WIDTH-1:2], 2'b00};
    always @(posedge clk) begin
        if (rst) begin
            ready<=1'b0; rdata<={DATA_WIDTH{1'b0}};
            for (i=0;i<MEM_DEPTH*4;i=i+1) mem[i]<=8'd0;
        end else begin
            ready<=1'b0;
            if (req) begin
                if (we) begin
                    if (wstrb[0]) mem[word_addr+0]<=wdata[7:0];
                    if (wstrb[1]) mem[word_addr+1]<=wdata[15:8];
                    if (wstrb[2]) mem[word_addr+2]<=wdata[23:16];
                    if (wstrb[3]) mem[word_addr+3]<=wdata[31:24];
                end else
                    rdata<={mem[word_addr+3],mem[word_addr+2],mem[word_addr+1],mem[word_addr+0]};
                ready<=1'b1;
            end
        end
    end
endmodule
