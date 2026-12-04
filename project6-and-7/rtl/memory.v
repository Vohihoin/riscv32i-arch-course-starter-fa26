`default_nettype none

module mem (

    // Base signals
    input wire i_clk,
    input wire i_rst,
    
    
    // Inputs from EX/MEM Pipeline Register
    input  wire [31:0] EX_MEM_pc,
    input  wire [31:0] EX_MEM_pc_lui,
    input  wire [31:0] EX_MEM_alu_result,
    input  wire [31:0] EX_MEM_rf_read_2,
    input  wire [2:0]  EX_MEM_funct3,
    input  wire        EX_MEM_MemRead,
    input  wire [1:0]  EX_MEM_DataSel,
    input  wire        EX_MEM_MemWrite,
    input  wire        EX_MEM_LoadStoreActive,
    input  wire        EX_MEM_RegWrite,
    input  wire [4:0]  EX_MEM_rd,
    
    // Input from Data Memory (Read Data)
    input  wire        i_dmem_ready,
    input  wire        i_dmem_valid,
    input  wire [31:0] i_dmem_rdata,


    // Data Memory Bus Outputs
    output wire [31:0] o_dmem_addr,
    output wire        o_dmem_ren,
    output wire        o_dmem_wen,
    output wire [31:0] o_dmem_wdata,
    output wire [3:0]  o_dmem_mask,

    // Aligned Read Output to MEM/WB Pipeline Register
    output wire [1:0]  MEM_WB_DataSel,
    output wire        MEM_WB_RegWrite,
    output wire [31:0] MEM_WB_pc,
    output wire [31:0] MEM_WB_pc_lui,
    output wire [31:0] MEM_WB_read_align_data,
    output wire [31:0] MEM_WB_alu_result,
    output wire [4:0]  MEM_WB_rd,
    output wire [31:0] MEM_WB_pc_next,

    // Trap Signals
    output wire        retire_trap_unaligned_address,

    // Data Memory Traffic Controller Stall Signal
    output wire dmtc_stall,

    // Retire Signals
    output wire [31:0] o_retire_addr,
    output wire [3:0]  o_retire_mask,
    output wire [31:0] o_retire_wdata,
    output wire [31:0] o_retire_rdata
);

    wire [1:0] shift_amt;
    wire [31:0] cache_addr;
    wire [3:0]  cache_byte_mask;
    wire [31:0] cache_wdata;
    wire [31:0] cache_rdata;


    

    // Align the address and data for the cache based on the funct3
    align u_align (
        .addr                          (EX_MEM_alu_result),
        .data_in                       (EX_MEM_rf_read_2),
        .funct3                        (EX_MEM_funct3),
        .load_store_active             (EX_MEM_LoadStoreActive),
        .masked_addr                   (cache_addr),
        .byte_mask                     (cache_byte_mask),
        .data_out                      (cache_wdata),
        .shift_amt_byte                (shift_amt),
        .retire_trap_unaligned_address (retire_trap_unaligned_address)
    );

    // Align the read data from the cache based on the address and funct3
    read_align u_read_align (
        .shift_amt_byte (shift_amt),
        .data_in        (cache_rdata),
        .funct3         (EX_MEM_funct3),
        .data_out       (MEM_WB_read_align_data)
    );
    


    // Outputs to MEM/WB Pipeline Register
    assign MEM_WB_DataSel     = EX_MEM_DataSel;
    assign MEM_WB_RegWrite    = EX_MEM_RegWrite;
    assign MEM_WB_pc          = EX_MEM_pc;
    assign MEM_WB_pc_lui      = EX_MEM_pc_lui;
    assign MEM_WB_alu_result  = EX_MEM_alu_result;
    assign MEM_WB_rd          = EX_MEM_rd;
    assign MEM_WB_pc_next     = EX_MEM_pc + 32'd4;
   
    // Instantiate the cache module
    cache_d dmem_cache (
        .i_clk(i_clk),
        .i_rst(i_rst),
        
        // External Memory Interface
        .i_mem_ready(i_dmem_ready),
        .i_mem_valid(i_dmem_valid),
        .i_mem_rdata(i_dmem_rdata),

        .o_mem_addr(o_dmem_addr),
        .o_mem_ren(o_dmem_ren),
        .o_mem_wen(o_dmem_wen),
        .o_mem_wdata(o_dmem_wdata),

        // Input Cache Signals
        .i_req_addr(cache_addr),
        .i_req_ren(EX_MEM_MemRead),
        .i_req_wen(EX_MEM_MemWrite),
        .i_req_wdata(cache_wdata),
        .i_req_mask(cache_byte_mask),


        // Output Cache Signals
        .o_busy(dmtc_stall),
        .o_res_rdata(cache_rdata)
    );

    // Always read/write all 4 bytes of the word, since we are using a write-through cache
    assign o_dmem_mask = 4'b1111;

    // Retire signals
    assign o_retire_addr  = cache_addr;
    assign o_retire_mask  = cache_byte_mask;
    assign o_retire_wdata = cache_wdata;
    assign o_retire_rdata = cache_rdata;

endmodule

`default_nettype wire