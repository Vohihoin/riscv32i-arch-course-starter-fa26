`default_nettype none

module cache_d (
    // Global clock.
    input  wire        i_clk,
    // Synchronous active-high reset.
    input  wire        i_rst,
    // External memory interface. See hart interface for details. This
    // interface is nearly identical to the phase 5 memory interface, with the
    // exception that the byte mask (`o_mem_mask`) has been removed. This is
    // no longer needed as the cache will only access the memory at word
    // granularity, and implement masking internally.
    input  wire        i_mem_ready,
    output wire [31:0] o_mem_addr,
    output wire        o_mem_ren,
    output wire        o_mem_wen,
    output wire [31:0] o_mem_wdata,
    input  wire [31:0] i_mem_rdata,
    input  wire        i_mem_valid,
    // Interface to CPU hart. This is nearly identical to the phase 5 hart memory
    // interface, but includes a stall signal (`o_busy`), and the input/output
    // polarities are swapped for obvious reasons.
    //
    // The CPU should use this as a stall signal for both instruction fetch
    // (IF) and memory (MEM) stages, from the instruction or data cache
    // respectively. If a memory request is made (`i_req_ren` for instruction
    // cache, or either `i_req_ren` or `i_req_wen` for data cache), this
    // should be asserted *combinationally* if the request results in a cache
    // miss.
    //
    // In case of a cache miss, the CPU must stall the respective pipeline
    // stage and deassert ren/wen on subsequent cycles, until the cache
    // deasserts `o_busy` to indicate it has serviced the cache miss. However,
    // the CPU must keep the other request lines constant. For example, the
    // CPU should not change the request address while stalling.
    output wire        o_busy,
    // 32-bit read/write address to access from the cache. This should be
    // 32-bit aligned (i.e. the two LSBs should be zero). See `i_req_mask` for
    // how to perform half-word and byte accesses to unaligned addresses.
    input  wire [31:0] i_req_addr,
    // When asserted, the cache should perform a read at the aligned address
    // specified by `i_req_addr` and return the 32-bit word at that address,
    // either immediately (i.e. combinationally) on a cache hit, or
    // synchronously on a cache miss. It is illegal to assert this and
    // `i_dmem_wen` on the same cycle.
    input  wire        i_req_ren,
    // When asserted, the cache should perform a write at the aligned address
    // specified by `i_req_addr` with the 32-bit word provided in
    // `o_req_wdata` (specified by the mask). This is necessarily synchronous,
    // but may either happen on the next clock edge (on a cache hit) or after
    // multiple cycles of latency (cache miss). As the cache is write-through
    // and write-allocate, writes must be applied to both the cache and
    // underlying memory.
    // It is illegal to assert this and `i_dmem_ren` on the same cycle.
    input  wire        i_req_wen,
    // The memory interface expects word (32 bit) aligned addresses. However,
    // the processor supports byte and half-word loads and stores at unaligned and
    // 16-bit aligned addresses, respectively. To support this, the access
    // mask specifies which bytes within the 32-bit word are actually read
    // from or written to memory.
    input  wire [ 3:0] i_req_mask,
    // The 32-bit word to write to memory, if the request is a write
    // (i_req_wen is asserted). Only the bytes corresponding to set bits in
    // the mask should be written into the cache (and to backing memory).
    input  wire [31:0] i_req_wdata,
    // THe 32-bit data word read from memory on a read request.
    output wire [31:0] o_res_rdata
);
    // These parameters are equivalent to those provided in the project
    // 6 specification. Feel free to use them, but hardcoding these numbers
    // rather than using the localparams is also permitted, as long as the
    // same values are used (and consistent with the project specification).
    //
    // 32 sets * 2 ways per set * 16 bytes per way = 1K cache
    localparam O = 4;            // 4 bit offset => 16 byte cache line
    localparam S = 5;            // 5 bit set index => 32 sets
    // ** and / are course-rules-banned (real hardware power/divide
    // operators synthesize poorly); O and S are fixed per the note above,
    // so these are equivalent shift-based constant expressions, not a
    // behavior change.
    localparam DEPTH = 1 << S;   // 32 sets
    localparam W = 2;            // 2 way set associative, NMRU
    localparam T = 32 - O - S;   // 23 bit tag
    localparam D = (1 << O) >> 2; // 16 bytes per line / 4 bytes per word = 4 words per line

    // The following memory arrays model the cache structure. As this is
    // an internal implementation detail, you are *free* to modify these
    // arrays as you please.

    // Backing memory, modeled as two separate ways.
    reg [   31:0] datas0 [DEPTH - 1:0][D - 1:0];
    reg [   31:0] datas1 [DEPTH - 1:0][D - 1:0];
    reg [T - 1:0] tags0  [DEPTH - 1:0];
    reg [T - 1:0] tags1  [DEPTH - 1:0];
    reg [1:0] valid [DEPTH - 1:0]; // valid bits for each way in each set, bit 0 for way 0, bit 1 for way 1 per set
    reg       lru   [DEPTH - 1:0];

    // Fill in your implementation here.

    // Bit splice the address into tag, set index, and offset.
    wire [T - 1:0] tag;
    wire [S - 1:0] set;
    wire [O - 1:0] offset;
    wire [O-2-1:0] word_bits; // bits to identify a word within a block

    assign tag    = i_req_addr[31:32 - T];
    assign set    = i_req_addr[O + S - 1: O];
    assign offset = i_req_addr[O - 1:0];
    assign word_bits = i_req_addr[O - 1:2]; // bits to identify a word within a block

    // Determine if the request is a hit or miss.
    wire hit;
    wire hit0, hit1;

    assign hit0 = (valid[set][0] && (tags0[set] == tag));
    assign hit1 = (valid[set][1] && (tags1[set] == tag));

    assign hit = hit0 || hit1;

    reg [2:0] send_cnt;
    reg o_mem_ren_reg;
    reg o_mem_wen_reg;
    reg o_busy_reg;
    reg load_word;

    // Saving i_req_ren and i_req_wen
    reg i_req_wen_saved;
    reg i_req_ren_saved;
    reg save_request;

    always @(posedge i_clk) begin
        if (i_rst) begin
            i_req_wen_saved <= 1'b0;
            i_req_ren_saved <= 1'b0;
        end else if (save_request) begin
            i_req_wen_saved <= i_req_wen;
            i_req_ren_saved <= i_req_ren;
        end
    end

    reg load_tag;
    reg load_cache;
    reg update_lru_hit;
    reg update_lru_miss;
    reg store_hit; // Hit store, so store new data into the cache line

    reg [1:0] rec_cnt;

    // One Entry Buffer (address + merged word).
    reg pend;
    reg [31:0] pend_addr, pend_data;
    reg set_pend;
    wire pend_issue = pend && i_mem_ready;   // drain when memory is ready
    wire [31:0] merged_word;

    always @(posedge i_clk) begin
        if (i_rst) begin
            pend <= 1'b0;
        end else if (set_pend) begin
            pend      <= 1'b1;
            pend_addr <= {i_req_addr[31:2], 2'b00};
            pend_data <= merged_word;
        end else if (pend_issue) begin
            pend <= 1'b0;
        end
    end

    // Per-set valid/LRU: each generate copy owns exactly one set.
    genvar i;
    generate
        for (i = 0; i < DEPTH; i = i + 1) begin : g_set
            always @(posedge i_clk) begin
                if (i_rst) begin
                    valid[i] <= 2'b00;
                    lru[i]   <= 1'b0;
                end else if (set == i) begin
                    if (update_lru_hit)
                        lru[i] <= hit0 ? 1'b1 : 1'b0;

                    if (update_lru_miss) begin // After a miss has been resolved and all the data
                                               // has been entered into the cache line, we mark
                                               // the corresponding cache line as valid.
                        lru[i] <= ~lru[i];
                        valid[i][lru[i]] <= 1'b1;
                    end

                    if (load_tag) // you're writing into the least recently used set, but you don't
                                  // want to mark it as valid until all the data has been loaded into the cache line
                        valid[i][lru[i]] <= 1'b0;
                end
            end
        end
    endgenerate

    always @(posedge i_clk) begin
        if (load_tag) begin
            if (lru[set]) begin
                tags1[set] <= tag;
            end else begin
                tags0[set] <= tag;
            end
        end
        
        if (store_hit) begin
            if (hit0) begin
                datas0[set][word_bits] <= { (i_req_mask[3]) ? i_req_wdata[31:24] : datas0[set][word_bits][31:24], 
                                            (i_req_mask[2]) ? i_req_wdata[23:16] : datas0[set][word_bits][23:16], 
                                            (i_req_mask[1]) ? i_req_wdata[15:8] : datas0[set][word_bits][15:8], 
                                            (i_req_mask[0]) ? i_req_wdata[7:0] : datas0[set][word_bits][7:0] 
                                            };
            end else begin
                datas1[set][word_bits] <= { (i_req_mask[3]) ? i_req_wdata[31:24] : datas1[set][word_bits][31:24], 
                                            (i_req_mask[2]) ? i_req_wdata[23:16] : datas1[set][word_bits][23:16], 
                                            (i_req_mask[1]) ? i_req_wdata[15:8] : datas1[set][word_bits][15:8], 
                                            (i_req_mask[0]) ? i_req_wdata[7:0] : datas1[set][word_bits][7:0] 
                                            };
            end
        end
        if (load_cache) begin
            if (load_word) begin
                if (i_req_wen_saved && word_bits == rec_cnt) begin
                    if (lru[set] == 1'b0) begin
                        datas0[set][rec_cnt] <= { (i_req_mask[3]) ? i_req_wdata[31:24] : i_mem_rdata[31:24], 
                                                (i_req_mask[2]) ? i_req_wdata[23:16] : i_mem_rdata[23:16], 
                                                (i_req_mask[1]) ? i_req_wdata[15:8] : i_mem_rdata[15:8], 
                                                (i_req_mask[0]) ? i_req_wdata[7:0] : i_mem_rdata[7:0]
                                                };
                    end else begin
                        datas1[set][rec_cnt] <= { (i_req_mask[3]) ? i_req_wdata[31:24] : i_mem_rdata[31:24], 
                                                (i_req_mask[2]) ? i_req_wdata[23:16] : i_mem_rdata[23:16], 
                                                (i_req_mask[1]) ? i_req_wdata[15:8] : i_mem_rdata[15:8], 
                                                (i_req_mask[0]) ? i_req_wdata[7:0] : i_mem_rdata[7:0]
                                                };
                    end
                end
                else begin
                    if (lru[set] == 1'b0)
                        datas0[set][rec_cnt] <= i_mem_rdata;
                    else begin
                        datas1[set][rec_cnt] <= i_mem_rdata;
                    end
                end
            end
        end
    end

    // Output logic
    assign o_mem_ren = o_mem_ren_reg;
    assign o_mem_wen = o_mem_wen_reg || pend_issue;
    
    wire [31:0] hit_word = hit1 ? datas1[set][word_bits] : datas0[set][word_bits];

    assign o_mem_addr  = pend_issue    ? pend_addr :
                                        o_mem_wen_reg ? {i_req_addr[31:2], 2'b00} :
                                                        {i_req_addr[31:4], send_cnt[1:0], 2'b00};

    assign o_mem_wdata = pend_issue ? pend_data : merged_word;

    assign merged_word = { i_req_mask[3] ? i_req_wdata[31:24] : hit_word[31:24],
                           i_req_mask[2] ? i_req_wdata[23:16] : hit_word[23:16],
                           i_req_mask[1] ? i_req_wdata[15:8]  : hit_word[15:8],
                           i_req_mask[0] ? i_req_wdata[7:0]   : hit_word[7:0] };

    assign o_busy = o_busy_reg;
    assign o_res_rdata = (hit0) ? datas0[set][word_bits] : datas1[set][word_bits];


    // STATE MACHINE LOGIC ------------------------------------------------------------------------
    reg rst_cnt;

    // Send count for counting how many load requests you've sent (3 bits)
    reg inc_send_cnt;

    always @(posedge i_clk) begin
        if (i_rst) begin
            send_cnt <= 3'b000;
        end else if (inc_send_cnt) begin
            send_cnt <= send_cnt + 1;
        end else if (rst_cnt) begin
            send_cnt <= 3'b000;
        end
    end

    // Receive count for counting how many valid load requests have been satisfied (2 bits)
    reg inc_rec_cnt;

    always @(posedge i_clk) begin
        if (i_rst) begin
            rec_cnt <= 2'b00;
        end else if (inc_rec_cnt) begin
            rec_cnt <= rec_cnt + 1;
        end else if (rst_cnt) begin
            rec_cnt <= 2'b00;
        end
    end

    // State Machine for cache controller
    localparam IDLE = 2'b00;
    localparam LOAD_CACHE = 2'b10;
    localparam STORE_MEM = 2'b11;
    localparam WAIT_MEM = 2'b01;

    wire active = (i_req_ren || i_req_wen);

    reg [1:0] state, next_state;

    // State Register
    always @(posedge i_clk) begin
        if (i_rst) begin
            state <= IDLE;
        end else begin
            state <= next_state;
        end
    end

    
    // State Transition Logic
    always @(*) begin
        next_state = state;
        rst_cnt = 1'b0;
        inc_send_cnt = 1'b0;
        inc_rec_cnt = 1'b0;
        store_hit = 1'b0;
        set_pend = 1'b0;
        update_lru_hit = 1'b0;
        update_lru_miss = 1'b0;
        load_word = 1'b0;
        load_cache = 1'b0;
        load_tag = 1'b0;
        save_request = 1'b0;
        o_mem_ren_reg = 1'b0;
        o_mem_wen_reg = 1'b0;
        o_busy_reg = 1'b1;

        case (state)

            IDLE: begin
                o_busy_reg = 1'b0;  
                case (1'b1)

                    // Load hit: update LRU and return data immediately
                    (hit && i_req_ren): begin
                        update_lru_hit = 1'b1;
                        next_state = IDLE;
                    end

                    // Store hit with memory ready && buffer empty
                    (hit && i_req_wen && i_mem_ready && !pend): begin
                        store_hit = 1'b1;
                        o_mem_wen_reg = 1'b1;
                        update_lru_hit = 1'b1;
                        next_state = IDLE;
                    end

                    // Store hit with memory busy or buffer full... or if buffer is full and pending store is the same address as the current store, then we can just merge the data and send it to memory
                    (hit && i_req_wen && ((!i_mem_ready ^ pend) ||
                        (pend && (pend_addr == {i_req_addr[31:2], 2'b00})))): begin
                        store_hit = 1'b1;
                        set_pend = 1'b1;
                        update_lru_hit = 1'b1;
                        next_state = IDLE;
                    end

                    // Store hit & Buffer is full & Memory is busy: so stall in store mem state
                    (hit && i_req_wen): begin
                        o_busy_reg = 1'b1;
                        next_state = STORE_MEM;
                    end

                    (!hit && active && i_mem_ready && !pend): begin
                        o_mem_ren_reg = 1'b1;
                        inc_send_cnt = 1'b1;
                        save_request = 1'b1;
                        load_tag = 1'b1;
                        o_busy_reg = 1'b1;
                        next_state = LOAD_CACHE;
                    end

                    (!hit && active): begin
                        load_tag = 1'b1;
                        save_request = 1'b1;
                        o_busy_reg = 1'b1;
                        next_state = LOAD_CACHE;
                    end

                    default: begin
                        next_state = IDLE;
                    end

                endcase
            end

            LOAD_CACHE: begin
                load_cache = 1'b1;

                case (1'b1)

                    (i_mem_valid && (rec_cnt == 2'b11) && i_req_ren_saved): begin
                        rst_cnt = 1'b1;
                        load_word = 1'b1;
                        update_lru_miss = 1'b1;
                        next_state = IDLE;
                    end

                    (i_mem_valid && (rec_cnt == 2'b11) && i_req_wen_saved): begin
                        rst_cnt = 1'b1;
                        load_word = 1'b1;
                        update_lru_miss = 1'b1;
                        next_state = STORE_MEM;
                    end

                    (i_mem_valid && (i_mem_ready && !send_cnt[2]) && !pend): begin
                        o_mem_ren_reg = 1'b1;
                        inc_send_cnt = 1'b1;
                        load_word = 1'b1;
                        inc_rec_cnt = 1'b1;
                        next_state = LOAD_CACHE;
                    end

                    (!i_mem_valid && (i_mem_ready && !send_cnt[2]) && !pend): begin
                        o_mem_ren_reg = 1'b1;
                        inc_send_cnt = 1'b1;
                        next_state = LOAD_CACHE;
                    end

                    (i_mem_valid && !(i_mem_ready && !send_cnt[2] && !pend)): begin
                        o_mem_ren_reg = 1'b0;
                        inc_rec_cnt = 1'b1;
                        load_word = 1'b1;
                        next_state = LOAD_CACHE;
                    end

                    default: begin
                        next_state = LOAD_CACHE;
                    end

                endcase
            end

            STORE_MEM: begin
                case (i_mem_ready && !pend)

                    1'b1: begin
                        o_mem_wen_reg = 1'b1;
                        store_hit = 1'b1;
                        next_state = WAIT_MEM;
                    end

                    default: begin
                        next_state = STORE_MEM;
                    end

                endcase
            end

            WAIT_MEM: begin
                case (i_mem_ready)

                    1'b1: begin
                        next_state = IDLE;
                    end

                    default: begin
                        next_state = WAIT_MEM;
                    end

                endcase
            end

            default: begin
                next_state = state;
            end

        endcase
    end


endmodule

`default_nettype wire
                               