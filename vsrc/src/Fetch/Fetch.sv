`ifdef VERILATOR
`include "include/common.sv"
`endif

module Fetch import common::*; import pipeline::*;(
    input  logic       clk, reset,
    input  logic       stall,
    input  logic       flush,
    output ibus_req_t  ibus_req,
    input  ibus_resp_t ibus_resp,
    input  logic       fetch_page_fault,
    output logic       suppress_fetch_fault,
    output if_id_t     if_id_out,

    input  logic       jump_en,
    input  u64         jump_target,

    input  logic       bp_update_valid,
    input  u64         bp_update_pc,
    input  u32         bp_update_instr,
    input  logic [2:0] bp_update_instr_len,
    input  logic       bp_update_is_branch,
    input  logic       bp_update_taken,
    input  u64         bp_update_target,
    input  logic       bp_update_is_call,
    input  logic       bp_update_is_ret
);
    typedef enum logic [1:0] {
        FETCHING,
        NEED_SECOND,
        STALLED
    } state_t;

    state_t state;
    u64 pc;
    addr_t req_addr_reg;
    logic req_active;
    logic got_response;
    logic jump_pending;
    addr_t pending_target;

    u16 first_half_buf;
    u64 second_pc_buf;

    u64 pc_buf;
    u32 raw_instr_buf;
    u32 instr_buf;
    logic [2:0] instr_len_buf;
    logic is_rvc_buf;
    logic pred_taken_buf;
    u64   pred_target_buf;
    logic pred_valid_buf;
    logic hit_ras_buf;

    u32 raw_candidate;
    u32 dec_instr;
    logic dec_is_rvc;
    logic dec_illegal;
    logic [2:0] instr_len_now;
    logic needs_second;
    logic output_from_response;
    logic output_from_stall;
    logic fetch_valid;
    u64 output_pc;
    u32 output_raw_instr;
    u32 output_instr;
    logic [2:0] output_instr_len;
    logic output_is_rvc;

    logic pred_taken_now;
    logic pred_valid_now;
    logic hit_ras_now;
    u64   pred_target_now;

    function automatic addr_t align_fetch_addr(input addr_t addr);
        align_fetch_addr = {addr[63:2], 2'b00};
    endfunction

    always_comb begin
        raw_candidate = ibus_resp.data;
        if (state == NEED_SECOND) begin
            raw_candidate = {ibus_resp.data[15:0], first_half_buf};
        end else if (pc[1]) begin
            raw_candidate = {16'b0, ibus_resp.data[31:16]};
        end
    end

    Decompressor decompressor_inst (
        .raw_instr(raw_candidate),
        .instr(dec_instr),
        .is_rvc(dec_is_rvc),
        .illegal(dec_illegal)
    );

    assign instr_len_now = dec_is_rvc ? 3'd2 : 3'd4;
    assign needs_second = (state == FETCHING) && pc[1] &&
                          ibus_resp.data_ok && ibus_resp.data[17:16] == 2'b11;
    assign output_from_response = req_active && ibus_resp.data_ok && !needs_second &&
                                  !jump_en && !jump_pending && !flush;
    assign output_from_stall = state == STALLED && !req_active;

    assign output_pc = output_from_stall ? pc_buf :
                       (state == NEED_SECOND) ? second_pc_buf : pc;
    assign output_raw_instr = output_from_stall ? raw_instr_buf : raw_candidate;
    assign output_instr = output_from_stall ? instr_buf : dec_instr;
    assign output_instr_len = output_from_stall ? instr_len_buf : instr_len_now;
    assign output_is_rvc = output_from_stall ? is_rvc_buf : dec_is_rvc;

    BranchPredictor branch_predictor_inst (
        .clk(clk),
        .reset(reset),
        .fetch_pc(output_pc),
        .fetch_instr(output_instr),
        .fetch_instr_len(output_instr_len),
        .pred_taken(pred_taken_now),
        .pred_target(pred_target_now),
        .pred_valid(pred_valid_now),
        .hit_ras(hit_ras_now),
        .update_valid(bp_update_valid),
        .update_pc(bp_update_pc),
        .update_instr(bp_update_instr),
        .update_instr_len(bp_update_instr_len),
        .update_is_branch(bp_update_is_branch),
        .update_taken(bp_update_taken),
        .update_target(bp_update_target),
        .update_is_call(bp_update_is_call),
        .update_is_ret(bp_update_is_ret)
    );

    always_ff @(posedge clk) begin
        if (reset) begin
            state <= FETCHING;
            pc <= PCINIT;
            req_active <= 1'b1;
            req_addr_reg <= align_fetch_addr(PCINIT);
            got_response <= 1'b0;
            jump_pending <= 1'b0;
            pending_target <= '0;
            first_half_buf <= '0;
            second_pc_buf <= '0;
            pc_buf <= '0;
            raw_instr_buf <= '0;
            instr_buf <= '0;
            instr_len_buf <= '0;
            is_rvc_buf <= 1'b0;
            pred_taken_buf <= 1'b0;
            pred_target_buf <= '0;
            pred_valid_buf <= 1'b0;
            hit_ras_buf <= 1'b0;
        end else begin
            if (jump_en && !jump_pending && req_active && !ibus_resp.data_ok) begin
                jump_pending <= 1'b1;
                pending_target <= jump_target;
            end

            if (got_response) begin
                got_response <= 1'b0;

                if (jump_pending) begin
                    req_active <= 1'b1;
                    req_addr_reg <= align_fetch_addr(pending_target);
                    jump_pending <= 1'b0;
                end else if (jump_en) begin
                    req_active <= 1'b1;
                    req_addr_reg <= align_fetch_addr(jump_target);
                end else if (state == NEED_SECOND) begin
                    req_active <= 1'b1;
                    req_addr_reg <= align_fetch_addr(pc + 64'd2);
                end else if (state == FETCHING) begin
                    req_active <= 1'b1;
                    req_addr_reg <= align_fetch_addr(pc);
                end else begin
                    req_active <= 1'b0;
                end
            end else if (req_active && ibus_resp.data_ok) begin
                got_response <= 1'b1;

                if (jump_en) begin
                    state <= FETCHING;
                    pc <= jump_target;
                    pc_buf <= '0;
                    pred_taken_buf <= 1'b0;
                    pred_target_buf <= '0;
                    pred_valid_buf <= 1'b0;
                    hit_ras_buf <= 1'b0;
                end else if (jump_pending) begin
                    state <= FETCHING;
                    pc <= pending_target;
                    pc_buf <= '0;
                    pred_taken_buf <= 1'b0;
                    pred_target_buf <= '0;
                    pred_valid_buf <= 1'b0;
                    hit_ras_buf <= 1'b0;
                end else if (flush) begin
                    state <= FETCHING;
                    pc_buf <= '0;
                    pred_taken_buf <= 1'b0;
                    pred_target_buf <= '0;
                    pred_valid_buf <= 1'b0;
                    hit_ras_buf <= 1'b0;
                end else if (needs_second) begin
                    state <= NEED_SECOND;
                    first_half_buf <= ibus_resp.data[31:16];
                    second_pc_buf <= pc;
                    pc <= pc + 64'd2;
                end else if (stall) begin
                    state <= STALLED;
                    pc_buf <= output_pc;
                    raw_instr_buf <= output_raw_instr;
                    instr_buf <= output_instr;
                    instr_len_buf <= output_instr_len;
                    is_rvc_buf <= output_is_rvc;
                    pred_taken_buf <= pred_taken_now;
                    pred_target_buf <= pred_target_now;
                    pred_valid_buf <= pred_valid_now;
                    hit_ras_buf <= hit_ras_now;
                end else begin
                    state <= FETCHING;
                    pc <= pred_taken_now ? pred_target_now : (output_pc + {61'b0, output_instr_len});
                end
            end else if (!req_active) begin
                if (jump_pending) begin
                    req_active <= 1'b1;
                    req_addr_reg <= align_fetch_addr(pending_target);
                    jump_pending <= 1'b0;
                    state <= FETCHING;
                    pc <= pending_target;
                end else if (jump_en) begin
                    req_active <= 1'b1;
                    req_addr_reg <= align_fetch_addr(jump_target);
                    state <= FETCHING;
                    pc <= jump_target;
                end else if (state == STALLED && !stall) begin
                    req_active <= 1'b1;
                    req_addr_reg <= align_fetch_addr(pred_taken_buf ? pred_target_buf : (pc_buf + {61'b0, instr_len_buf}));
                    state <= FETCHING;
                    pc <= pred_taken_buf ? pred_target_buf : (pc_buf + {61'b0, instr_len_buf});
                end else if (state == FETCHING) begin
                    req_active <= 1'b1;
                    req_addr_reg <= align_fetch_addr(pc);
                end
            end
        end
    end

    assign ibus_req.valid = req_active;
    assign ibus_req.addr = req_addr_reg;
    assign suppress_fetch_fault = jump_pending;
    assign fetch_valid = !fetch_page_fault && !got_response && !jump_en &&
                         !jump_pending && !stall && (output_from_response || output_from_stall);

    always_comb begin
        if_id_out.valid = fetch_valid;
        if_id_out.pc = output_pc;
        if_id_out.instr = output_instr;
        if_id_out.raw_instr = output_raw_instr;
        if_id_out.instr_len = output_instr_len;
        if_id_out.is_rvc = output_is_rvc;
        if_id_out.pred_taken = output_from_stall ? pred_taken_buf : pred_taken_now;
        if_id_out.pred_target = output_from_stall ? pred_target_buf : pred_target_now;
        if_id_out.pred_valid = output_from_stall ? pred_valid_buf : pred_valid_now;
        if_id_out.hit_ras = output_from_stall ? hit_ras_buf : hit_ras_now;
    end
endmodule
