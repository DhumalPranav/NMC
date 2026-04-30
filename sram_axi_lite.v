module sram_axi (
    input  wire        clk, rst,
    input  wire [31:0] s_axi_awaddr,  input  wire s_axi_awvalid, output wire s_axi_awready,
    input  wire [31:0] s_axi_wdata,   input  wire [3:0] s_axi_wstrb,
    input  wire        s_axi_wvalid,  output wire s_axi_wready,
    output reg  [1:0]  s_axi_bresp,   output reg  s_axi_bvalid,  input  wire s_axi_bready,
    input  wire [31:0] s_axi_araddr,  input  wire s_axi_arvalid, output wire s_axi_arready,
    output reg  [31:0] s_axi_rdata,   output reg  [1:0] s_axi_rresp,
    output reg         s_axi_rvalid,  input  wire s_axi_rready
) ;
    wire req_w=(s_axi_awvalid&&s_axi_wvalid)||s_axi_arvalid;
    wire we_w=s_axi_awvalid&&s_axi_wvalid;
    wire [31:0] rdata_w; wire ready_w;
    assign s_axi_awready=1'b1; assign s_axi_wready=1'b1; assign s_axi_arready=1'b1;
    sram #(.ADDR_WIDTH(16),.DATA_WIDTH(32),.MEM_DEPTH(1024)) u_sram (
        .clk(clk),.rst(rst),.req(req_w),.we(we_w),.wstrb(s_axi_wstrb),
        .addr(we_w?s_axi_awaddr[15:0]:s_axi_araddr[15:0]),
        .wdata(s_axi_wdata),.rdata(rdata_w),.ready(ready_w));
    always @(posedge clk) begin
        if (rst) begin s_axi_bresp<=2'b0;s_axi_bvalid<=0;s_axi_rdata<=0;s_axi_rresp<=2'b0;s_axi_rvalid<=0; end
        else begin
            if(s_axi_bvalid&&s_axi_bready) s_axi_bvalid<=0;
            if(s_axi_rvalid&&s_axi_rready) s_axi_rvalid<=0;
            if(ready_w) begin
                if(we_w) begin s_axi_bresp<=2'b0;s_axi_bvalid<=1; end
                else     begin s_axi_rdata<=rdata_w;s_axi_rresp<=2'b0;s_axi_rvalid<=1; end
            end
        end
    end
endmodule
