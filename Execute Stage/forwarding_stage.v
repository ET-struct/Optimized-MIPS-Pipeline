`timescale 1ns / 1ps

module forwarding_unit(
    input  wire [4:0] id_ex_rs,
    input  wire [4:0] id_ex_rt,
    input  wire [4:0] ex_mem_rd,
    input  wire       ex_mem_regwrite,
    input  wire [4:0] mem_wb_rd,
    input  wire       mem_wb_regwrite,
    output reg  [1:0] forward_a,
    output reg  [1:0] forward_b
);

    always @(*) begin
        // Default: no forwarding (use ID/EX register values)
        forward_a = 2'b00;
        forward_b = 2'b00;

        // ForwardA (ALU Input A / Rs)
        if (ex_mem_regwrite && (ex_mem_rd != 5'd0) && (ex_mem_rd == id_ex_rs))
            forward_a = 2'b10; // Forward from EX/MEM
        else if (mem_wb_regwrite && (mem_wb_rd != 5'd0) && (mem_wb_rd == id_ex_rs))
            forward_a = 2'b01; // Forward from MEM/WB

        // ForwardB (ALU Input B / Rt)
        if (ex_mem_regwrite && (ex_mem_rd != 5'd0) && (ex_mem_rd == id_ex_rt))
            forward_b = 2'b10; // Forward from EX/MEM
        else if (mem_wb_regwrite && (mem_wb_rd != 5'd0) && (mem_wb_rd == id_ex_rt))
            forward_b = 2'b01; // Forward from MEM/WB
    end

endmodule
