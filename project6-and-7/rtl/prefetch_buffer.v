`default_nettype none

module prefetch_buffer (
    input wire i_clk,
    input wire i_rst,

    input wire [31:0] prefetcher_addr,
    input wire prefetcher_valid,

    output reg [31:0] buffer_addr,
    output reg buffer_valid
);

    always @(posedge i_clk) begin

        if (i_rst) begin

            buffer_addr  <= 32'b0;
            buffer_valid <= 1'b0;

        end else begin

            buffer_valid <= prefetcher_valid;

            if (prefetcher_valid) begin
                buffer_addr <= prefetcher_addr;
            end

        end
    end

endmodule

`default_nettype wire