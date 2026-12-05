module fhu (
    input  wire [4:0] i_decode_rs1,
    input  wire [4:0] i_decode_rs2,
    input  wire ID_EX_MemRead,
    input  wire [4:0] ID_EX_rd,
    input  wire [4:0] EX_MEM_rd,
    input  wire EX_MEM_RegWrite,
    input wire [1:0] reg_read,

    // Flush Signals
    input  wire branch_flush,
    input  wire flush_invalid,

    // Stall and Flush Signals
    input  wire dmtc_stall,

    output wire IF_ID_stall,
    output wire IF_ID_flush,
    output wire ID_EX_stall,
    output wire ID_EX_flush,
    output wire EX_MEM_stall,
    output wire MEM_WB_stall,

    input wire [4:0] ID_EX_rs1,
    input wire [4:0] ID_EX_rs2,
    input wire MEM_WB_RegWrite,
    input wire [4:0] MEM_WB_rd,

    // 2'b00: no forwarding, 2'b01: MEM to EX forwarding, 2'b10: EX to EX forwarding
    output wire [1:0] Fwd_a,
    output wire [1:0] Fwd_b,

    // Need to add these signals
    input  wire EX_MEM_MemRead, 
    output wire E2ID_Fwd_a,
    output wire E2ID_Fwd_b,
    input  wire i_decode_branch_jalr,
    input  wire ID_EX_RegWrite
);

    // Hazard Detection Unit
    // Checks EX stage with the current decode stage for data hazards (Assuming forwarding)
    wire [4:0] rs1;
    wire [4:0] rs2;

    assign rs1 = i_decode_rs1;
    assign rs2 = i_decode_rs2;

    // New Stall
    wire branch_load_stall;
    assign branch_load_stall = i_decode_branch_jalr 
                               && EX_MEM_MemRead && (EX_MEM_rd != 5'b0) 
                               && ((reg_read[0] && (EX_MEM_rd == i_decode_rs1)) 
                               || (reg_read[1] && (EX_MEM_rd == i_decode_rs2)));
    
    wire branch_execute_stall;
    assign branch_execute_stall = i_decode_branch_jalr
                                  && ID_EX_RegWrite && (ID_EX_rd != 5'b0)
                                  && ((reg_read[0] && (ID_EX_rd == i_decode_rs1)) 
                                  || (reg_read[1] && (ID_EX_rd == i_decode_rs2)));


    assign IF_ID_stall = branch_load_stall || (ID_EX_MemRead && (ID_EX_rd != 5'd0) &&
               (((ID_EX_rd == rs1) && reg_read[0]) || ((ID_EX_rd == rs2) && reg_read[1]))) || dmtc_stall ||
                branch_execute_stall;
    assign IF_ID_flush = branch_flush || flush_invalid;

    assign ID_EX_stall = dmtc_stall;
    assign ID_EX_flush = IF_ID_stall;

    assign EX_MEM_stall = dmtc_stall;

    assign MEM_WB_stall = dmtc_stall;

    
    // EX TO ID Forwarding Logic
    assign E2ID_Fwd_a = EX_MEM_RegWrite && (EX_MEM_rd != 5'd0) && (EX_MEM_rd == i_decode_rs1);
    assign E2ID_Fwd_b = EX_MEM_RegWrite && (EX_MEM_rd != 5'd0) && (EX_MEM_rd == i_decode_rs2);

    // Forwarding logic
    assign Fwd_a = {
        EX_MEM_RegWrite && (EX_MEM_rd != 5'd0) && (EX_MEM_rd == ID_EX_rs1),        // EX to EX forwarding for rs1
        MEM_WB_RegWrite && (MEM_WB_rd != 5'd0) && (MEM_WB_rd == ID_EX_rs1)         // MEM to EX forwarding for rs1
    };

    assign Fwd_b = {
        EX_MEM_RegWrite && (EX_MEM_rd != 5'd0) && (EX_MEM_rd == ID_EX_rs2),        // EX to EX forwarding for rs2
        MEM_WB_RegWrite && (MEM_WB_rd != 5'd0) && (MEM_WB_rd == ID_EX_rs2)         // MEM to EX forwarding for rs2
    };

endmodule