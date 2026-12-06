module hart_wrap (
    input  wire i_clk,
    input  wire i_rst,
    input  wire i_ser,
    output reg  o_obs
);
    // Shift register to drive wide inputs so Yosys doesn't optimize logic away
    reg [127:0] sr;
    always @(posedge i_clk) sr <= {sr[126:0], i_ser};

    wire [31:0] o_imem_raddr, o_dmem_addr, o_dmem_wdata;
    wire        o_imem_ren, o_dmem_ren, o_dmem_wen;
    wire [3:0]  o_dmem_mask;
    wire        o_retire_valid, o_retire_trap, o_retire_halt;
    wire [31:0] o_retire_inst, o_retire_rs1_rdata, o_retire_rs2_rdata;
    wire [31:0] o_retire_rd_wdata, o_retire_pc, o_retire_next_pc;
    wire [4:0]  o_retire_rs1_raddr, o_retire_rs2_raddr, o_retire_rd_waddr;
    wire [31:0] o_retire_dmem_addr, o_retire_dmem_rdata, o_retire_dmem_wdata;
    wire [3:0]  o_retire_dmem_mask;
    wire        o_retire_dmem_ren, o_retire_dmem_wen;

    hart u_hart (
        .i_clk              (i_clk),
        .i_rst              (i_rst),
        .i_imem_ready       (sr[0]),
        .o_imem_raddr       (o_imem_raddr),
        .o_imem_ren         (o_imem_ren),
        .i_imem_valid       (sr[1]),
        .i_imem_rdata       (sr[33:2]),
        .i_dmem_ready       (sr[34]),
        .o_dmem_addr        (o_dmem_addr),
        .o_dmem_ren         (o_dmem_ren),
        .o_dmem_wen         (o_dmem_wen),
        .o_dmem_wdata       (o_dmem_wdata),
        .o_dmem_mask        (o_dmem_mask),
        .i_dmem_valid       (sr[35]),
        .i_dmem_rdata       (sr[67:36]),
        .o_retire_valid     (o_retire_valid),
        .o_retire_inst      (o_retire_inst),
        .o_retire_trap      (o_retire_trap),
        .o_retire_halt      (o_retire_halt),
        .o_retire_rs1_raddr (o_retire_rs1_raddr),
        .o_retire_rs2_raddr (o_retire_rs2_raddr),
        .o_retire_rs1_rdata (o_retire_rs1_rdata),
        .o_retire_rs2_rdata (o_retire_rs2_rdata),
        .o_retire_rd_waddr  (o_retire_rd_waddr),
        .o_retire_rd_wdata  (o_retire_rd_wdata),
        .o_retire_pc        (o_retire_pc),
        .o_retire_next_pc   (o_retire_next_pc),
        .o_retire_dmem_mask (o_retire_dmem_mask),
        .o_retire_dmem_ren  (o_retire_dmem_ren),
        .o_retire_dmem_wen  (o_retire_dmem_wen),
        .o_retire_dmem_rdata(o_retire_dmem_rdata),
        .o_retire_dmem_wdata(o_retire_dmem_wdata),
        .o_retire_dmem_addr(o_retire_dmem_addr)
    );

    // XOR-reduce outputs into 1 registered pin so nothing is pruned
    always @(posedge i_clk) begin
        o_obs <= ^{o_imem_raddr, o_imem_ren, o_dmem_addr, o_dmem_ren, o_dmem_wen,
                   o_dmem_wdata, o_dmem_mask, o_retire_valid, o_retire_inst,
                   o_retire_trap, o_retire_halt, o_retire_rs1_raddr, o_retire_rs2_raddr,
                   o_retire_rs1_rdata, o_retire_rs2_rdata, o_retire_rd_waddr,
                   o_retire_rd_wdata, o_retire_pc, o_retire_next_pc, o_retire_dmem_mask,
                   o_retire_dmem_ren, o_retire_dmem_wen, o_retire_dmem_rdata, o_dmem_addr, o_retire_dmem_wdata};
    end
endmodule