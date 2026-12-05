`default_nettype none

module fetch #(
    parameter RESET_ADDR = 32'h00000000
) (
    input  wire        i_clk,
    input  wire        i_rst,

    // Inputs
    input  wire [31:0] i_pc_target,
    input  wire        i_pc_sel,
    input  wire        stall,
    input  wire [31:0] id_pc,
    input  wire        mispredict,
    input  wire        was_predicted,

    // Instruction Memory Interface
    output wire [31:0] o_pc,
    output wire        o_imem_ren,
    input  wire [31:0] i_instruction,
    input  wire        i_imem_ready,
    input  wire        i_imem_valid,

    // Outputs
    output wire [31:0] o_instruction,
    output wire        o_branch_flush,
    output wire        o_flush_invalid,
    output wire [31:0] imem_raddr,
    output wire        bht_prediction,

    // Trap Signals
    output wire        o_trap_unaligned_instruction_address
);

    reg [31:0] pc;
    wire [31:0] o_next_pc;

    wire ebreak;
    wire pc_increment, imem_output_pc_en;

    reg [31:0] saved_branch_target;
    reg take_predicted_pc;
    wire save_target, select_saved_branch_target, select_branch_target;

    always @(posedge i_clk) begin
        if (i_rst)
            saved_branch_target <= 32'b0;
        else if (save_target)
            saved_branch_target <= i_pc_target;
    end

    wire [31:0] pc_predicted;
    // PC register
    always @(posedge i_clk) begin
        if (i_rst) begin
            pc <= RESET_ADDR;
        end else if (select_saved_branch_target) begin
            pc <= saved_branch_target;
        end else if (select_branch_target) begin
            pc <= i_pc_target;
        end else if (stall | !pc_increment) begin
            pc <= pc;
        end else if (take_predicted_pc) begin
            pc <= pc_predicted;
        end else begin
            pc <= pc + 4;
        end
    end

    wire branch_prediction;

    // Branch History Table
    bht u_bht (
        .i_clk(i_clk),
        .i_rst(i_rst),
        .if_pc(pc),
        .id_pc(id_pc),
        .mispredict(mispredict),
        .was_predicted(was_predicted),
        .prediction(branch_prediction)
    );

    reg branch, jal, jalr;
    assign bht_prediction = take_predicted_pc;

    always @(*) begin
        branch = 1'b0;
        jal = 1'b0;
        jalr = 1'b0;
        take_predicted_pc = 1'b0;

        case (1'b1)
            (o_instruction[6:0] == 7'b1100111): begin // JALR
                take_predicted_pc = 1'b0;
                jalr = 1'b1;
            end

            (o_instruction[6:0] == 7'b1101111): begin // JAL
                take_predicted_pc = 1'b1;
                jal = 1'b1;
            end
            
            (o_instruction[6:0] == 7'b1100011): begin // Branch
                take_predicted_pc = branch_prediction;
                branch = 1'b1;
            end

            default: begin
                take_predicted_pc = 1'b0;
            end
        endcase
    end

    assign pc_predicted = (jal)     ? pc + {{12{o_instruction[31]}}, o_instruction[19:12],  o_instruction[20], o_instruction[30:21], 1'b0} :
                          (branch)  ? pc + ({{20{o_instruction[31]}}, o_instruction[7], o_instruction[30:25], o_instruction[11:8], 1'b0}) : 
                                      pc;

    assign ebreak = (o_instruction[6:0] == 7'b1110011);

    wire req_ren, busy;

    cfc iCFC(
        .i_clk(i_clk),
        .i_rst(i_rst), 

        //input signals
        .ebreak(ebreak),
        .busy(busy),
        .branch(i_pc_sel),

        //output signals
        .req_ren(req_ren),
        .pc_increment(pc_increment),
        .select_branch_target(select_branch_target),
        .save_target(save_target),
        .select_saved_branch_target(select_saved_branch_target),
        .branch_flush(o_branch_flush),
        .flush_invalid(o_flush_invalid)

    );

    wire imem_wen; // unused signal, always 0
    wire [31:0] imem_wdata; // unused signal since we don't write to mem

    // Instantiate the cache module
    cache_i imem_cache (
        .i_clk(i_clk),
        .i_rst(i_rst),
        
        // External Memory Interface
        .i_mem_ready(i_imem_ready),
        .i_mem_valid(i_imem_valid),
        .i_mem_rdata(i_instruction),

        .o_mem_addr(imem_raddr),
        .o_mem_ren(o_imem_ren),
        .o_mem_wen(imem_wen),
        .o_mem_wdata(imem_wdata),

        // Input Cache Signals
        .i_req_addr(pc),
        .i_req_ren(req_ren),
        .i_req_wen(1'b0),
        .i_req_wdata(32'bx),
        .i_req_mask(4'b1111),

        // Output Cache Signals
        .o_busy(busy),
        .o_res_rdata(o_instruction)
    );

    // Output assignment (driving o_instruction because)
    assign o_pc = pc;

    // Trap if the lowest bit of address is a 1 (unaligned instruction address - assuming 16-bit alignment)
    assign o_trap_unaligned_instruction_address = o_next_pc[0]; 

endmodule

`default_nettype wire