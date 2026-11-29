// Cache flight controller
`default_nettype none

module cfc(
    input wire i_clk,
    input wire i_rst, 

    //input signals
    input wire ebreak,
    input wire busy,
    input wire branch,

    //output signals
    output wire req_ren,
    output reg pc_increment,
    output reg select_branch_target,
    output reg save_target,
    output reg select_saved_branch_target,
    output reg branch_flush,
    output wire flush_invalid

);

    assign flush_invalid = busy;

    localparam REQ = 2'b00;
    localparam WAIT = 2'b01;
    localparam WAIT_BRANCH = 2'b10;

    reg [1:0] state, next_state;

    always @(posedge i_clk)
        if (i_rst)
            state <= REQ;
        else
            state <= next_state;

    assign req_ren = (state == REQ) && !branch;

    always @(*) begin

        pc_increment = 1'b0;
        select_branch_target = 1'b0;
        save_target = 1'b0;
        select_saved_branch_target = 1'b0;
        branch_flush = 1'b0;
        next_state = state;

        case (state)
            REQ: begin
                case(1'b1)
                    (branch): begin
                        select_branch_target = 1'b1;
                    end

                    (ebreak && ~busy /* && !branch */): begin
                        // Do nothing but req_ren gets asserted
                        // if you get an e-break, you recycle the pc, but NOT asserting
                        // pc_increment, and you just remain in this same state, outputting this same
                        // instruction word
                    end

                    (~busy && ~branch): begin // If you get a cache hit that is not a branch or e-break
                        // Req ren is asserted
                        pc_increment = 1'b1;
                        next_state = REQ;
                    end

                    (busy && ~branch): begin // Cache miss without branch (e-break doesn't matter in this case)
                        // Req ren is asserted
                        next_state = WAIT;
                    end

                    default: begin
                        next_state = REQ;
                    end
                endcase
            end

            WAIT: begin
                case(1'b1)

                    (busy && ~branch): begin
                        next_state = WAIT;
                    end

                    (~busy && ~branch): begin
                        pc_increment = 1'b1;
                        next_state = REQ;
                    end

                    (~busy && branch): begin
                        branch_flush = 1'b1; // Flush out the instruction currently going through
                        select_branch_target = 1'b1;
                        next_state = REQ;
                    end

                    (busy && branch): begin
                        save_target = 1'b1;
                        next_state = WAIT_BRANCH;
                    end

                    default: begin
                        next_state = WAIT;
                    end
                endcase
            end

            WAIT_BRANCH: begin
                case(1'b1)

                    (~busy): begin
                        branch_flush = 1'b1;
                        select_saved_branch_target = 1'b1;
                        next_state = REQ;
                    end

                    default: begin
                        next_state = WAIT_BRANCH;
                    end
                endcase
            end

            default: begin
                // Do nothing, stay in the same state
            end
        endcase
    end

endmodule

`default_nettype wire