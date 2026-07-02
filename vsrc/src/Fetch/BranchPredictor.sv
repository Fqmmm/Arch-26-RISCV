`ifdef VERILATOR
`include "include/common.sv"
`endif

module BranchPredictor import common::*;(
    input  logic clk,
    input  logic reset,

    input  u64   fetch_pc,
    input  u32   fetch_instr,
    input  logic [2:0] fetch_instr_len,
    output logic pred_taken,
    output u64   pred_target,
    output logic pred_valid,
    output logic hit_ras,

    input  logic update_valid,
    input  u64   update_pc,
    input  u32   update_instr,
    input  logic [2:0] update_instr_len,
    input  logic update_is_branch,
    input  logic update_taken,
    input  u64   update_target,
    input  logic update_is_call,
    input  logic update_is_ret
);
    localparam int BHT_BITS = 8;
    localparam int BHT_SIZE = 1 << BHT_BITS;
    localparam int RAS_DEPTH = 8;

    // BHT 预测条件分支方向，BTB 保存间接跳转/已跳转目标，RAS 预测函数返回。
    logic [1:0] bht [BHT_SIZE-1:0];
    logic       btb_valid [BHT_SIZE-1:0];
    logic [63-BHT_BITS-2:0] btb_tag [BHT_SIZE-1:0];
    u64         btb_target [BHT_SIZE-1:0];
    u64         ras [RAS_DEPTH-1:0];
    logic [3:0] ras_sp;

    logic [BHT_BITS-1:0] pred_idx;
    logic [BHT_BITS-1:0] update_idx;
    logic [63-BHT_BITS-2:0] pred_tag;
    logic [63-BHT_BITS-2:0] update_tag;
    logic btb_hit;
    logic instr_is_branch;
    logic instr_is_jal;
    logic instr_is_jalr;
    logic instr_is_ret;
    u64   seq_pc;
    u64   branch_target;
    u64   jal_target;
    logic [2:0] ras_top_idx;
    logic [2:0] ras_push_idx;

    function automatic u64 branch_imm(input u32 instr);
        logic [12:0] imm;
        begin
            imm = {instr[31], instr[7], instr[30:25], instr[11:8], 1'b0};
            branch_imm = {{51{imm[12]}}, imm};
        end
    endfunction

    function automatic u64 jal_imm(input u32 instr);
        logic [20:0] imm;
        begin
            imm = {instr[31], instr[19:12], instr[20], instr[30:21], 1'b0};
            jal_imm = {{43{imm[20]}}, imm};
        end
    endfunction

    assign pred_idx = fetch_pc[BHT_BITS+1:2];
    assign update_idx = update_pc[BHT_BITS+1:2];
    assign pred_tag = fetch_pc[63:BHT_BITS+2];
    assign update_tag = update_pc[63:BHT_BITS+2];
    assign btb_hit = btb_valid[pred_idx] && btb_tag[pred_idx] == pred_tag;
    assign instr_is_branch = fetch_instr[6:0] == 7'b1100011 &&
                             (fetch_instr[14:12] == 3'b000 ||
                              fetch_instr[14:12] == 3'b001 ||
                              fetch_instr[14]);
    assign instr_is_jal = fetch_instr[6:0] == 7'b1101111;
    assign instr_is_jalr = fetch_instr[6:0] == 7'b1100111;
    assign instr_is_ret = instr_is_jalr &&
                          fetch_instr[11:7] == 5'd0 &&
                          (fetch_instr[19:15] == 5'd1 || fetch_instr[19:15] == 5'd5);
    assign seq_pc = fetch_pc + {61'b0, fetch_instr_len};
    assign branch_target = fetch_pc + branch_imm(fetch_instr);
    assign jal_target = fetch_pc + jal_imm(fetch_instr);
    assign ras_top_idx = ras_sp[2:0] - 3'd1;
    assign ras_push_idx = ras_sp[2:0];

    // IF 阶段只能看到指令编码，因此 jal/branch 目标直接算，jalr 依赖 BTB/RAS。
    always_comb begin
        pred_taken = 1'b0;
        pred_valid = 1'b0;
        hit_ras = 1'b0;
        pred_target = seq_pc;

        if (instr_is_jal) begin
            pred_taken = 1'b1;
            pred_valid = 1'b1;
            pred_target = jal_target;
        end else if (instr_is_branch) begin
            pred_taken = bht[pred_idx][1];
            pred_valid = 1'b1;
            pred_target = pred_taken ? (btb_hit ? btb_target[pred_idx] : branch_target) : seq_pc;
        end else if (instr_is_jalr) begin
            pred_valid = 1'b1;
            if (instr_is_ret && ras_sp != '0) begin
                pred_taken = 1'b1;
                pred_target = ras[ras_top_idx];
                hit_ras = 1'b1;
            end else if (btb_hit) begin
                pred_taken = 1'b1;
                pred_target = btb_target[pred_idx];
            end
        end
    end

    // EX 阶段回传真实结果后训练预测器，并维护返回地址栈。
    always_ff @(posedge clk) begin
        integer i;
        if (reset) begin
            ras_sp <= '0;
            for (i = 0; i < BHT_SIZE; i = i + 1) begin
                bht[i] <= 2'b10;
                btb_valid[i] <= 1'b0;
                btb_tag[i] <= '0;
                btb_target[i] <= '0;
            end
            for (i = 0; i < RAS_DEPTH; i = i + 1) begin
                ras[i] <= '0;
            end
        end else if (update_valid) begin
            if (update_is_branch) begin
                if (update_taken && bht[update_idx] != 2'b11) begin
                    bht[update_idx] <= bht[update_idx] + 2'b01;
                end else if (!update_taken && bht[update_idx] != 2'b00) begin
                    bht[update_idx] <= bht[update_idx] - 2'b01;
                end
            end

            if (update_taken) begin
                btb_valid[update_idx] <= 1'b1;
                btb_tag[update_idx] <= update_tag;
                btb_target[update_idx] <= update_target;
            end

            if (update_is_ret && ras_sp != '0) begin
                ras_sp <= ras_sp - 1'b1;
            end
            if (update_is_call) begin
                if (ras_sp < 4'd8) begin
                    ras[ras_push_idx] <= update_pc + {61'b0, update_instr_len};
                    ras_sp <= ras_sp + 1'b1;
                end else begin
                    ras[RAS_DEPTH-1] <= update_pc + {61'b0, update_instr_len};
                end
            end
        end
    end

    `UNUSED_OK(update_instr);
endmodule
