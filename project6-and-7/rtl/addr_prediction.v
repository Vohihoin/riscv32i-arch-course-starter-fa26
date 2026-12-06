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

    reg [31:0] last_addr;
    reg [31:0] addr_diff;
    wire fetch_chance;

    reg addr_valid;
    reg diff_valid;

    // Signed 33-bit difference between unsigned 32-bit addresses.
    wire [32:0] current_diff_wide;
    wire [31:0] current_diff;
    wire diff_in_range;
    wire diff_match;

    assign current_diff_wide = {1'b0, mem_addr} - {1'b0, last_addr};
    assign current_diff = current_diff_wide[31:0];
    assign diff_in_range = current_diff_wide[32] == current_diff_wide[31];
    assign diff_match = addr_valid && diff_valid && diff_in_range &&
                        (current_diff == addr_diff);

        always @(posedge i_clk) begin
        if (i_rst) begin
            last_addr    <= 32'b0;
            addr_diff    <= 32'b0;
            addr_valid   <= 1'b0;
            diff_valid   <= 1'b0;
        end else if (load_valid) begin
            if (!addr_valid) begin
                addr_valid <= 1'b1;
                diff_valid <= 1'b0;
            end else if (!diff_match) begin
                addr_diff  <= current_diff;
                diff_valid <= diff_in_range;
            end

            last_addr <= mem_addr;
        end
    end

    assign fetch_chance = !i_rst && load_valid && diff_match;
    assign prefetcher_chance = fetch_chance;

    wire [32:0] predicted_wide;
    wire [32:0] current_line;
    wire [32:0] predicted_stride;

    assign current_line = {1'b0, mem_addr[31:4], 4'b0000};
    assign predicted_stride = {1'b0, mem_addr} + {addr_diff[31], addr_diff};

    assign predicted_wide = (LINE_LOOKAHEAD && (addr_diff == 32'd4)) ?
                            (current_line + 33'd16) :
                            (LINE_LOOKAHEAD && (addr_diff == 32'hFFFFFFFC)) ?
                            (current_line - 33'd16) : predicted_stride;

    assign prefetcher_addr = predicted_wide[31:0];
    assign prefetcher_valid = prefetcher_chance &&
                              (addr_diff != 32'b0) && !predicted_wide[32];

endmodule

`default_nettype wire
