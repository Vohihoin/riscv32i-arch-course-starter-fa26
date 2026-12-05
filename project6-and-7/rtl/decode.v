module decode(
    input i_clk,
    input i_rst, 

    // Data Signals
    input [31:0] instruction,
    input [31:0] input_PC,
    output [31:0] output_PC,
    input i_flush,
    output o_flush,
    
    output [4:0] IF_ID_rs1_addr,
    output [4:0] IF_ID_rs2_addr,
    output [4:0] IF_ID_rd,
    output [2:0] funct3,
    output [6:0] funct7,
    output [31:0] read_data_1,
    output [31:0] read_data_2,
    output [31:0] o_immediate,

    // Branch Prediction Stuff
    input prediction,
    output mispredicted,
    output waspredicted,

    // From Writeback
    input reg_writeback,
    input [31:0] write_data,
    input [4:0] write_register,

    // Control Signals Output from our decode module
    output JALRsel,
    output LUIsel,
    output JALsel,
    output Branch,
    output MemRead,
    output [1:0] DataSel,
    output [1:0] ALUop,
    output MemWrite,
    output ALUSrc,
    output RegWrite,
    output retire_trap_illegal_instruction,
    output load_store_active,
    output [1:0] reg_read,
    output [4:0] ID_EX_rs1,
    output [4:0] ID_EX_rs2

);


    control iCTRL(
        .instruction(instruction),
        .JALRsel(JALRsel),
        .LUIsel(LUIsel),
        .JALsel(JALsel),
        .Branch(Branch),
        .MemRead(MemRead),
        .DataSel(DataSel),
        .ALUop(ALUop),
        .MemWrite(MemWrite),
        .ALUSrc(ALUSrc),
        .RegWrite(RegWrite),
        .retire_trap_illegal_instruction(retire_trap_illegal_instruction),
        .load_store_active(load_store_active),
        .reg_read(reg_read)
    );

    rf #(.BYPASS_EN(1)) register_file (
        .i_clk(i_clk),
        .i_rst(i_rst),
        .i_rs1_raddr(IF_ID_rs1_addr),
        .i_rs2_raddr(IF_ID_rs2_addr),
        .o_rs1_rdata(read_data_1),
        .o_rs2_rdata(read_data_2),
        .i_rd_wdata(write_data),
        .i_rd_waddr(write_register),
        .i_rd_wen(reg_writeback)
    );
    
    // funct3 and funct7 to pass on to the next stage
    assign funct3 = instruction[14:12];
    assign funct7 = instruction[31:25];

    wire [5:0] format;

    format_gen iFMT(
        .opcode(instruction[6:0]),
        .format(format)
    );

    imm iIMM(
        .i_inst(instruction),
        .i_format(format),
        .o_immediate(o_immediate)
    );

    // Output Signals
    assign output_PC = input_PC;
    assign o_flush = i_flush;

    // Output for the Hazard Detection Unit
    assign IF_ID_rd = instruction[11:7];
    assign IF_ID_rs1_addr = instruction[19:15];
    assign IF_ID_rs2_addr = instruction[24:20];
    assign ID_EX_rs1 = instruction[19:15];
    assign ID_EX_rs2 = instruction[24:20];

    // ID-RESOLVE STUFF
    wire lt, eq;

    wire neg, lt_or_eq, unsigned_or_signed;
    assign neg = funct3[0]; // eq vs neq, lt vs ge, ltu vs geu
    assign lt_or_eq = funct3[2]; // eq (if 0) vs (one of the lt) (if 1)
    assign unsigned_or_signed = funct3[1]; // unsigned (if 1) vs signed (if 0)

    // Forwarding stuff
    wire [31:0] branch_data_1;
    wire [31:0] branch_data_2;

    assign branch_data_1 = read_data_1;
    assign branch_data_2 = read_data_2;

    wire data1_less_than_data2;
    assign data1_less_than_data2 = (branch_data_1 < branch_data_2);

    assign lt = (unsigned_or_signed) ? data1_less_than_data2 :
                (branch_data_1[31] != branch_data_2[31]) ? branch_data_1[31] : 
                data1_less_than_data2;
    assign eq = (branch_data_1 == branch_data_2);

    wire taken;
    assign taken = JALsel | 
                   JALRsel | 
                   (Branch & (neg ^ ((lt_or_eq) ? lt : eq)) );


    assign mispredicted  = (JALRsel || JALsel || Branch) && (prediction != taken);
    assign waspredicted = Branch;

    // NEED EX TO ID forwarding

    // Also need to stall if there is an instruction using the register in ID
    // And Stall If there is a Load in Memory Stage and a Branch in ID using that load

    // Stall has to stall everybody

endmodule