`timescale 1ns / 1ps

module execute(
    input  wire        clk,
    input  wire [1:0]  ctlwb_in,
    input  wire [2:0]  ctlm_in,
    input  wire [31:0] npc, rdata1, rdata2, s_extend,
    input  wire [4:0]  instr_2521, instr_2016, instr_1511,
    input  wire [1:0]  alu_op,
    input  wire [5:0]  funct,
    input  wire        alusrc, regdst,
    // Forwarding inputs from MEM/WB
    input  wire [31:0] mem_wb_write_data,
    input  wire [4:0]  mem_wb_write_reg,
    input  wire        mem_wb_regwrite,
    // Outputs to MEM & IF
    output wire [1:0]  ctlwb_out,
    output wire [2:0]  ctlm_out,
    output wire [31:0] adder_out, alu_result_out, rdata2_out,
    output wire        zero,
    output wire [4:0]  muxout_out
);

    wire [31:0] adder_internal, mux_internal, alu_internal;
    wire [4:0]  muxout_internal;
    wire [2:0]  control_internal;
    wire        zero_internal;

    // Forwarding wires
    wire [1:0]  forward_a, forward_b;
    reg  [31:0] alu_in_a, forward_b_data;

    forwarding_unit fwd0(
        .id_ex_rs(instr_2521),
        .id_ex_rt(instr_2016),
        .ex_mem_rd(muxout_out),         // Destination reg currently in EX/MEM
        .ex_mem_regwrite(ctlwb_out[1]), // RegWrite currently in EX/MEM
        .mem_wb_rd(mem_wb_write_reg),
        .mem_wb_regwrite(mem_wb_regwrite),
        .forward_a(forward_a),
        .forward_b(forward_b)
    );

    // 3-to-1 Forwarding Mux for ALU Operand A
    always @(*) begin
        case (forward_a)
            2'b10:   alu_in_a = alu_result_out;     // EX/MEM forward
            2'b01:   alu_in_a = mem_wb_write_data;  // MEM/WB forward
            default: alu_in_a = rdata1;             // No forward
        endcase
    end

    // 3-to-1 Forwarding Mux for Operand B (before ALUSrc mux)
    always @(*) begin
        case (forward_b)
            2'b10:   forward_b_data = alu_result_out;     // EX/MEM forward
            2'b01:   forward_b_data = mem_wb_write_data;  // MEM/WB forward
            default: forward_b_data = rdata2;             // No forward
        endcase
    end

    adder adder3(
        .add_in1(npc),
        .add_in2(s_extend),
        .add_out(adder_internal)
    );

    bottom_mux bottom_mux3(
        .y(muxout_internal),
        .a(instr_1511),
        .b(instr_2016),
        .sel(regdst)
    );

    alu_control alu_control3(
        .funct(funct),
        .aluop(alu_op),
        .select(control_internal)
    );

    top_mux top_mux3(
        .y(mux_internal),
        .a(s_extend),
        .b(forward_b_data),
        .sel(alusrc)
    );

    alu alu3(
        .a(alu_in_a),
        .b(mux_internal),
        .control(control_internal),
        .result(alu_internal),
        .zero(zero_internal)
    );

    // Note: Ensure ex_mem.v uses always @(posedge clk)
    ex_mem ex_mem3(
        .clk(clk),
        .ctlwb_out(ctlwb_in),
        .ctlm_out(ctlm_in),
        .adder_out(adder_internal),
        .aluzero(zero_internal),
        .aluout(alu_internal),
        .readdat2(forward_b_data),
        .muxout(muxout_internal),
        .wb_ctlout(ctlwb_out),
        .branch(ctlm_out[2]),
        .memread(ctlm_out[1]),
        .memwrite(ctlm_out[0]),
        .add_result(adder_out),
        .zero(zero),
        .alu_result(alu_result_out),
        .rdata2out(rdata2_out),
        .five_bit_muxout(muxout_out)
    );

endmodule
