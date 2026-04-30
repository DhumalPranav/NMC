module rv32p_csr (
    input  wire        clk,
    input  wire        rst,
    input  wire        timer_irq,
    input  wire [31:0] pc_i,
    output reg  [31:0] mtvec_o
) ;
    always @(posedge clk) begin
        if (rst) mtvec_o <= 32'h0000_0080;
        else if (timer_irq) mtvec_o <= 32'h0000_0080;
    end
endmodule
