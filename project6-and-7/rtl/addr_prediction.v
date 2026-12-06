`default_nettype none

module addr_prediction (
    input wire i_clk,
    input wire i_rst,

    input wire [31:0] mem_addr,
    input wire load_valid,

    output wire [31:0] prefetcher_addr,
    output wire prefetcher_valid,
    output wire [1:0] prefetcher_chance
);

    reg [31:0] last_addr;
    reg [31:0] addr_diff;
    reg [1:0] fetch_chance;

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
            fetch_chance <= 2'b00;
            addr_valid   <= 1'b0;
            diff_valid   <= 1'b0;
        end else if (load_valid) begin
            if (!addr_valid) begin
                addr_valid   <= 1'b1;
                diff_valid   <= 1'b0;
                fetch_chance <= 2'b00;
            end else begin
                if (diff_match) begin
                    case (fetch_chance)
                        2'b00: fetch_chance <= 2'b01;
                        2'b01: fetch_chance <= 2'b10;
                        2'b10: fetch_chance <= 2'b11;
                        2'b11: fetch_chance <= 2'b11;

                        default: fetch_chance <= 2'b00;
                    endcase
                end else begin
                    fetch_chance <= 2'b00;
                    addr_diff    <= current_diff;
                    diff_valid   <= diff_in_range;
                end
            end

            last_addr <= mem_addr;
        end
    end

    assign prefetcher_chance = (!i_rst && load_valid && diff_match) ?
                               ((fetch_chance == 2'b11) ? 2'b11 : fetch_chance + 2'b01) :
                               2'b00;

    wire [32:0] predicted_wide;
    assign predicted_wide = {1'b0, mem_addr} + {addr_diff[31], addr_diff};

    assign prefetcher_addr = predicted_wide[31:0];
    assign prefetcher_valid = (|prefetcher_chance) &&
                              (addr_diff != 32'b0) && !predicted_wide[32];

endmodule

`default_nettype wire
