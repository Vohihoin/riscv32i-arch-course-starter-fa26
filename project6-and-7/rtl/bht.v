module bht 
#(
    parameter BHT_SIZE = 8
)
(
    input i_clk,
    input i_rst,

    input wire [31:0] if_pc,
    input wire [31:0] ex_pc,

    input wire mispredict,
    input wire was_predicted,

    // Taken = 1, Not taken = 0
    output wire prediction
);
    localparam BHT_INDEX_BITS = $clog2(BHT_SIZE);

    reg [1:0] bht_entry [BHT_SIZE-1:0];

    genvar i;
    generate
        for (i = 0; i < BHT_SIZE; i = i + 1) begin : bht_entries
            always @(posedge i_clk) begin
                if (i_rst) begin
                    bht_entry[i] <= 2'b0;
                end else begin
                        // Branch and there is a mispredict, update the specific bht entry
                        if (was_predicted && (ex_pc[BHT_INDEX_BITS + 1:2] == i) && mispredict) begin
                            if (bht_entry[i][1]) begin
                                // if entry[1] is 1 means taken -> subtract by one
                                bht_entry[i] <= bht_entry[i] - 1;
                            end else begin
                                // if 0 means not taken -> add by one
                                bht_entry[i] <= bht_entry[i] + 1;
                            end
                        end

                        // Branch and there is no mispredict, update the specific bht entry
                        if (was_predicted && (ex_pc[BHT_INDEX_BITS + 1:2] == i) && !mispredict) begin
                            if (bht_entry[i] == 2'b10) begin
                                // if entry is 10, it means weak taken -> make it strong taken
                                bht_entry[i] <= bht_entry[i] + 1;
                            end else if (bht_entry[i] == 2'b01) begin
                                // if entry is 01, it means weak not taken -> make it strong not taken
                                bht_entry[i] <= bht_entry[i] - 1;
                            end
                        end
                end
            end
        end
    endgenerate

    // Read current prediction depending on pc
    assign prediction = bht_entry[if_pc[BHT_INDEX_BITS + 1:2]][1];

endmodule