`default_nettype none

module addr_prediction #(parameter LINE_LOOKAHEAD = 1'b0) (
    input wire i_clk,
    input wire i_rst,

    input wire [31:0] mem_addr,
    input wire load_valid,

    output wire [31:0] prefetcher_addr,
    output wire prefetcher_valid,
    output wire prefetcher_chance
);

        reg [15:0] last_addr;
    reg [16:0] addr_diff;

    reg addr_valid;
    reg diff_valid;

    wire fetch_chance;
    wire in_range;
    wire [16:0] current_diff;
    wire diff_match;

    assign in_range = (mem_addr[31:16] == 16'b0);

    assign current_diff = {1'b0, mem_addr[15:0]} -
                          {1'b0, last_addr};

    assign diff_match = addr_valid && diff_valid &&
                        in_range && (current_diff == addr_diff);

    always @(posedge i_clk) begin
        if (i_rst) begin
            last_addr  <= 16'b0;
            addr_diff  <= 17'b0;
            addr_valid <= 1'b0;
            diff_valid <= 1'b0;
        end else if (load_valid) begin
            if (!in_range) begin
                addr_valid <= 1'b0;
                diff_valid <= 1'b0;
            end else begin
                if (!addr_valid) begin
                    addr_valid <= 1'b1;
                    diff_valid <= 1'b0;
                end else if (!diff_match) begin
                    addr_diff  <= current_diff;
                    diff_valid <= 1'b1;
                end

                last_addr <= mem_addr[15:0];
            end
        end
    end

    assign fetch_chance = !i_rst && load_valid && diff_match;
    assign prefetcher_chance = fetch_chance;

    wire [16:0] prediction_diff;
    wire [16:0] predicted_wide;

    assign prediction_diff =
        (LINE_LOOKAHEAD && (addr_diff == 17'd4)) ?
        17'd16 :
        (LINE_LOOKAHEAD && (addr_diff == 17'h1FFFC)) ?
        17'h1FFF0 : addr_diff;

    assign predicted_wide = {1'b0, mem_addr[15:0]} +
                            prediction_diff;

    assign prefetcher_addr = {16'b0, predicted_wide[15:4],
                             4'b0000};

    assign prefetcher_valid = prefetcher_chance &&
                              (addr_diff != 17'b0) &&
                              !predicted_wide[16];

endmodule