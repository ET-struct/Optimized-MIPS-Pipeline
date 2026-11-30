`timescale 1ns / 1ps

module OptimizedMIPSPipelineTB();
    reg clk;
    reg rst;

    OptimizedMIPSPipeline uut (
        .clk(clk),
        .rst(rst)
    );

    initial begin
        clk = 0;
        forever #5 clk = ~clk; // 10ns clock period
    end

    initial begin
        rst = 1;
        #10 rst = 0;

        #1000 $finish;
    end
    integer cycle = 0;
    always @(posedge clk) begin
        if (rst)
            cycle <= 0;
        else begin
            cycle <= cycle + 1;
            $display("Cycle %2d | FwdA=%b FwdB=%b | $1=%h $2=%h $3=%h",
                     cycle,
                     uut.e1.fwd0.forward_a,
                     uut.e1.fwd0.forward_b,
                     uut.d1.rf0.REG[1],
                     uut.d1.rf0.REG[2],
                     uut.d1.rf0.REG[3]);
        end
    end
endmodule

