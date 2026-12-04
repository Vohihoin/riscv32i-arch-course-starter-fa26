
`default_nettype none

module cpref (
    input wire i_clk,
    input wire i_rst,

    input wire [31:0] mem_pc,
    input wire [31:0] mem_addr,
    input wire load_valid,

    output wire [31:0] prefetcher_addr,
    output wire prefetcher_valid,
    output wire [1:0] prefetcher_chance
);

    reg [31:0] last_addr [7:0];
    reg [31:0] addr_diff [7:0];
    reg [1:0] fetch_chance [7:0];

    reg addr_valid [7:0];
    reg diff_valid [7:0];
    reg [26:0] pc_tag [7:0];

    wire [2:0] index = mem_pc[4:2];

    wire [31:0] current_diff = mem_addr - last_addr[index];

    wire tag_match = addr_valid[index] && (pc_tag[index] == mem_pc[31:5]);

    wire diff_match = tag_match && diff_valid[index] && (current_diff == addr_diff[index]);

    genvar i;
    generate
        for (i = 0; i < 8; i = i + 1)
        begin : prefetch_entries

            always @(posedge i_clk) begin
                if (i_rst) begin
                    last_addr[i]    <= 32'b0;
                    addr_diff[i]    <= 32'b0;
                    fetch_chance[i] <= 2'b00;
                    addr_valid[i]   <= 1'b0;
                    diff_valid[i]   <= 1'b0;
                    pc_tag[i]       <= 27'b0;

                end else if (load_valid && (index == i)) begin
                    // First access from this PC
                    if (!tag_match) begin

                        last_addr[i]    <= mem_addr;
                        addr_diff[i]    <= 32'b0;
                        fetch_chance[i] <= 2'b00;

                        addr_valid[i]   <= 1'b1;
                        diff_valid[i]   <= 1'b0;
                        pc_tag[i]       <= mem_pc[31:5];

                    end else begin
                        if (diff_match); begin
                            case (fetch_chance[i])
                                2'b00: fetch_chance[i] <= 2'b01;
                                2'b01: fetch_chance[i] <= 2'b10;
                                2'b10: fetch_chance[i] <= 2'b11;
                                2'b11: fetch_chance[i] <= 2'b11;
                                default:
                                    fetch_chance[i] <= 2'b00;
                            endcase

                        end else begin
                            fetch_chance[i] <= 2'b00;
                            addr_diff[i]    <= current_diff;
                            diff_valid[i]   <= 1'b1;
                        end

                        last_addr[i] <= mem_addr;

                    end
                end
            end
        end
    endgenerate

    // Confidence for the current prediction
    assign prefetcher_chance = (!i_rst && load_valid && diff_match) ?
         ((fetch_chance[index] == 2'b11) ? 2'b11 : fetch_chance[index] + 2'b01) : 2'b00;

    // Predict next address, supporting negative differences
    wire [32:0] predicted_wide = {1'b0, mem_addr} + {addr_diff[index][31], addr_diff[index]};

    assign prefetcher_addr = predicted_wide[31:0];

    assign prefetcher_valid = (|prefetcher_chance) && (addr_diff[index] != 32'b0) && !predicted_wide[32];

endmodule

`default_nettype wire
