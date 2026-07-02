`ifndef __MMU_SV
`define __MMU_SV

`ifdef VERILATOR
`include "include/common.sv"
`endif

module MMU
    import common::*;(
    input  logic       clk,
    input  logic       reset,

    input  cbus_req_t  req_virt,
    output cbus_req_t  req_phys,
    input  cbus_resp_t resp_phys,
    output cbus_resp_t resp_virt,

    input  u64         satp,
    input  u64         pmpaddr0,
    input  u64         pmpcfg0,
    input  u2          priviledge_mode,
    input  logic       is_fetch,
    output logic       skip,
    output mmu_fault_t fault
);
    typedef enum logic [2:0] {
        ST_IDLE,
        ST_DIRECT,
        ST_PTE2,
        ST_PTE1,
        ST_PTE0,
        ST_ORIG,
        ST_FAULT
    } mmu_state_t;

    localparam u2 PRIV_M = 2'b11;
    localparam u2 PRIV_S = 2'b01;
    localparam u4 SATP_MODE_SV39 = 4'd8;
    localparam u2 PMP_A_OFF = 2'b00;
    localparam u2 PMP_A_TOR = 2'b01;
    localparam u2 PMP_A_NA4 = 2'b10;
    localparam u2 PMP_A_NAPOT = 2'b11;

    mmu_state_t state_q;
    cbus_req_t  saved_req_q;
    u64         pte_q;
    addr_t      pte_addr_q;
    addr_t      phys_addr_q;
    logic       resp_armed_q;
    logic       skip_q;
    logic       is_fetch_q;
    logic       is_store_q;
    mmu_fault_t fault_q;

    logic       translate_en;
    logic       resp_fire;
    logic [8:0] vpn2, vpn1, vpn0;
    cbus_req_t  pte_req, orig_req;
    logic       pte_valid, pte_leaf;
    addr_t      root_pte_addr;

    assign translate_en = (priviledge_mode != PRIV_M) && (satp[63:60] == SATP_MODE_SV39);
    assign vpn2 = saved_req_q.addr[38:30];
    assign vpn1 = saved_req_q.addr[29:21];
    assign vpn0 = saved_req_q.addr[20:12];
    assign pte_valid = pte_q[0];
    assign pte_leaf = pte_q[1] || pte_q[3];
    assign root_pte_addr = {8'b0, satp[43:0], 12'b0} + {52'b0, req_virt.addr[38:30], 3'b000};

    // Sv39 中 V=0 一定非法；W=1 且 R=0 也是保留组合，应触发 page fault。
    function automatic logic pte_base_invalid(input u64 pte);
        pte_base_invalid = !pte[0] || (!pte[1] && pte[2]);
    endfunction

    // R/X 任一为 1 表示叶子 PTE；否则表示指向下一级页表。
    function automatic logic pte_is_leaf(input u64 pte);
        pte_is_leaf = pte[1] || pte[3];
    endfunction

    // 根据本次访问类型检查叶子 PTE 权限。实验页表没有维护 A/D 位，
    // 因此这里不把 A/D 位作为 fault 条件，只检查 V/R/W/X 语义。
    function automatic logic pte_access_fault(input u64 pte);
        if (pte_base_invalid(pte)) begin
            pte_access_fault = 1'b1;
        end else if (!pte_is_leaf(pte)) begin
            pte_access_fault = 1'b0;
        end else if (is_fetch_q) begin
            pte_access_fault = !pte[3];
        end else if (is_store_q) begin
            pte_access_fault = !pte[2];
        end else begin
            pte_access_fault = !pte[1];
        end
    endfunction

    // RISC-V page fault exception code: instruction=12, load=13, store/AMO=15。
    function automatic u64 fault_cause(input logic unused);
        if (is_fetch_q) begin
            fault_cause = 64'd12;
        end else if (is_store_q) begin
            fault_cause = 64'd15;
        end else begin
            fault_cause = 64'd13;
        end
    endfunction

    // fault payload 会被送回 core，最终写入 mcause/mtval 并跳转到 mtvec。
    function automatic mmu_fault_t make_fault(input logic unused);
        mmu_fault_t f;
        f.valid = 1'b1;
        f.is_fetch = is_fetch_q;
        f.is_store = is_store_q;
        f.cause = fault_cause(unused);
        f.tval = saved_req_q.addr;
        make_fault = f;
    endfunction

    function automatic u64 access_fault_cause(input logic fetch, input logic store);
        if (fetch) begin
            access_fault_cause = 64'd1;
        end else if (store) begin
            access_fault_cause = 64'd7;
        end else begin
            access_fault_cause = 64'd5;
        end
    endfunction

    function automatic mmu_fault_t make_access_fault(input logic unused);
        mmu_fault_t f;
        f.valid = 1'b1;
        f.is_fetch = is_fetch_q;
        f.is_store = is_store_q;
        f.cause = access_fault_cause(is_fetch_q, is_store_q);
        f.tval = saved_req_q.addr;
        make_access_fault = f;
    endfunction

    function automatic u64 access_size_bytes(input msize_t size);
        unique case (size)
            MSIZE1: access_size_bytes = 64'd1;
            MSIZE2: access_size_bytes = 64'd2;
            MSIZE4: access_size_bytes = 64'd4;
            default: access_size_bytes = 64'd8;
        endcase
    endfunction

    function automatic u6 napot_low_ones(input u64 pmpaddr);
        napot_low_ones = '0;
        for (int i = 0; i < 54; i++) begin
            if (pmpaddr[i]) begin
                napot_low_ones = napot_low_ones + 1'b1;
            end else begin
                break;
            end
        end
    endfunction

    function automatic addr_t pmp0_base(input u64 pmpaddr, input u2 addr_mode);
        u6 ones;
        u64 mask;
        u64 base_shifted;
        begin
            unique case (addr_mode)
                PMP_A_TOR: begin
                    pmp0_base = '0;
                end
                PMP_A_NA4: begin
                    pmp0_base = {pmpaddr[61:0], 2'b00};
                end
                PMP_A_NAPOT: begin
                    ones = napot_low_ones(pmpaddr);
                    mask = (64'd1 << (ones + 1'b1)) - 64'd1;
                    base_shifted = pmpaddr & ~mask;
                    pmp0_base = {base_shifted[61:0], 2'b00};
                end
                default: begin
                    pmp0_base = '0;
                end
            endcase
        end
    endfunction

    function automatic addr_t pmp0_top(input u64 pmpaddr, input u2 addr_mode);
        u6 ones;
        begin
            unique case (addr_mode)
                PMP_A_TOR: begin
                    pmp0_top = {pmpaddr[61:0], 2'b00};
                end
                PMP_A_NA4: begin
                    pmp0_top = {pmpaddr[61:0], 2'b00} + 64'd4;
                end
                PMP_A_NAPOT: begin
                    ones = napot_low_ones(pmpaddr);
                    pmp0_top = pmp0_base(pmpaddr, addr_mode) + (64'd1 << (ones + 6'd3));
                end
                default: begin
                    pmp0_top = '0;
                end
            endcase
        end
    endfunction

    function automatic logic pmp_access_fault(
        input addr_t addr,
        input msize_t size,
        input logic fetch,
        input logic store,
        input u2 access_priv
    );
        u8 cfg;
        u2 addr_mode;
        addr_t region_base;
        addr_t region_top;
        addr_t access_top;
        logic any_match;
        logic full_match;
        logic perm_ok;
        begin
            cfg = pmpcfg0[7:0];
            addr_mode = cfg[4:3];
            access_top = addr + access_size_bytes(size);
            region_base = pmp0_base(pmpaddr0, addr_mode);
            region_top = pmp0_top(pmpaddr0, addr_mode);
            any_match = (addr_mode != PMP_A_OFF) && (addr < region_top) && (access_top > region_base);
            full_match = any_match && (addr >= region_base) && (access_top <= region_top);
            perm_ok = fetch ? cfg[2] : store ? cfg[1] : cfg[0];

            if (addr_mode == PMP_A_OFF) begin
                pmp_access_fault = 1'b0;
            end else if (any_match) begin
                pmp_access_fault = !full_match || ((cfg[7] || access_priv != PRIV_M) && !perm_ok);
            end else begin
                pmp_access_fault = access_priv != PRIV_M;
            end
        end
    endfunction

    // Vivado BRAM/总线在某些周期可能出现短暂 X，严格用 4-state 判定响应有效。
    assign resp_fire = (state_q == ST_DIRECT || state_q == ST_ORIG) && saved_req_q.is_write
                     ? ((resp_phys.ready === 1'b1) && (resp_phys.last === 1'b1))
                     : (resp_armed_q && (resp_phys.ready === 1'b1) && (resp_phys.last === 1'b1));

    always_comb begin
        pte_req = '0;
        pte_req.valid = 1'b1;
        pte_req.is_write = 1'b0;
        pte_req.size = MSIZE8;
        pte_req.addr = pte_addr_q;
        pte_req.strobe = '0;
        pte_req.data = '0;
        pte_req.len = MLEN1;
        pte_req.burst = AXI_BURST_FIXED;

        orig_req = saved_req_q;
        orig_req.addr = phys_addr_q;
    end

    always_comb begin
        req_phys = '0;
        resp_virt = '0;
        skip = skip_q;
        fault = '0;

        unique case (state_q)
            ST_DIRECT: begin
                req_phys = saved_req_q;
                if (resp_fire) begin
                    resp_virt = resp_phys;
                end
            end
            ST_PTE2,
            ST_PTE1,
            ST_PTE0: begin
                req_phys = pte_req;
            end
            ST_ORIG: begin
                req_phys = orig_req;
                if (resp_fire) begin
                    resp_virt = resp_phys;
                end
            end
            ST_FAULT: begin
                // 不再把 fault 地址回退成原地址访问。这里返回一个完成响应，
                // 让上游总线请求结束，同时通过 fault 端口提交异常元信息。
                resp_virt.ready = 1'b1;
                resp_virt.last = 1'b1;
                resp_virt.data = '0;
                fault = fault_q;
            end
            default: begin end
        endcase
    end

    always_ff @(posedge clk or posedge reset) begin
        if (reset) begin
            state_q <= ST_IDLE;
            saved_req_q <= '0;
            pte_q <= '0;
            pte_addr_q <= '0;
            phys_addr_q <= '0;
            resp_armed_q <= 1'b0;
            skip_q <= 1'b0;
            is_fetch_q <= 1'b0;
            is_store_q <= 1'b0;
            fault_q <= '0;
        end else begin
            resp_armed_q <= 1'b0;
            unique case (state_q)
                ST_IDLE: begin
                    if (req_virt.valid) begin
                        skip_q <= 1'b0;
                        saved_req_q <= req_virt;
                        is_fetch_q <= is_fetch;
                        is_store_q <= req_virt.is_write;
                        fault_q <= '0;
                        if (translate_en) begin
                            pte_addr_q <= root_pte_addr;
                            if (pmp_access_fault(root_pte_addr, MSIZE8, is_fetch, 1'b0, PRIV_S)) begin
                                fault_q <= '{
                                    valid: 1'b1,
                                    is_fetch: is_fetch,
                                    is_store: req_virt.is_write,
                                    cause: access_fault_cause(is_fetch, req_virt.is_write),
                                    tval: req_virt.addr
                                };
                                state_q <= ST_FAULT;
                            end else begin
                                state_q <= ST_PTE2;
                            end
                        end else begin
                            phys_addr_q <= req_virt.addr;
                            if (pmp_access_fault(req_virt.addr, req_virt.size, is_fetch, req_virt.is_write, priviledge_mode)) begin
                                fault_q <= '{
                                    valid: 1'b1,
                                    is_fetch: is_fetch,
                                    is_store: req_virt.is_write,
                                    cause: access_fault_cause(is_fetch, req_virt.is_write),
                                    tval: req_virt.addr
                                };
                                state_q <= ST_FAULT;
                            end else begin
                                state_q <= ST_DIRECT;
                            end
                        end
                    end
                end

                ST_DIRECT: begin
                    if (resp_fire) begin
                        state_q <= ST_IDLE;
                    end else begin
                        resp_armed_q <= 1'b1;
                    end
                end

                ST_PTE2: begin
                    if (resp_fire) begin
                        pte_q <= resp_phys.data;
                        if (pte_access_fault(resp_phys.data)) begin
                            // 根级 PTE 无效、非法或权限不满足，直接报告缺页异常。
                            fault_q <= make_fault(1'b0);
                            state_q <= ST_FAULT;
                        end else if (resp_phys.data[1] || resp_phys.data[3]) begin
                            if (resp_phys.data[27:10] != '0) begin
                                // 1GiB superpage 要求低级 PPN 字段为 0，否则触发 page fault。
                                fault_q <= make_fault(1'b0);
                                state_q <= ST_FAULT;
                            end else begin
                                // 1GiB 巨页
                                phys_addr_q <= {8'b0, resp_phys.data[53:28], saved_req_q.addr[29:0]};
                                if (pmp_access_fault({8'b0, resp_phys.data[53:28], saved_req_q.addr[29:0]},
                                                     saved_req_q.size, is_fetch_q, is_store_q, priviledge_mode)) begin
                                    fault_q <= make_access_fault(1'b0);
                                    state_q <= ST_FAULT;
                                end else begin
                                    state_q <= ST_ORIG;
                                end
                            end
                        end else begin
                            pte_addr_q <= {8'b0, resp_phys.data[53:10], 12'b0} + {52'b0, vpn1, 3'b000};
                            if (pmp_access_fault({8'b0, resp_phys.data[53:10], 12'b0} + {52'b0, vpn1, 3'b000},
                                                 MSIZE8, is_fetch_q, 1'b0, PRIV_S)) begin
                                fault_q <= make_access_fault(1'b0);
                                state_q <= ST_FAULT;
                            end else begin
                                state_q <= ST_PTE1;
                            end
                        end
                    end else begin
                        resp_armed_q <= 1'b1;
                    end
                end

                ST_PTE1: begin
                    if (resp_fire) begin
                        pte_q <= resp_phys.data;
                        if (pte_access_fault(resp_phys.data)) begin
                            // 中间级 PTE 无效、非法或权限不满足，直接报告缺页异常。
                            fault_q <= make_fault(1'b0);
                            state_q <= ST_FAULT;
                        end else if (resp_phys.data[1] || resp_phys.data[3]) begin
                            if (resp_phys.data[18:10] != '0) begin
                                // 2MiB superpage 要求最低级 PPN 字段为 0，否则触发 page fault。
                                fault_q <= make_fault(1'b0);
                                state_q <= ST_FAULT;
                            end else begin
                                // 2MiB 巨页
                                phys_addr_q <= {8'b0, resp_phys.data[53:19], saved_req_q.addr[20:0]};
                                if (pmp_access_fault({8'b0, resp_phys.data[53:19], saved_req_q.addr[20:0]},
                                                     saved_req_q.size, is_fetch_q, is_store_q, priviledge_mode)) begin
                                    fault_q <= make_access_fault(1'b0);
                                    state_q <= ST_FAULT;
                                end else begin
                                    state_q <= ST_ORIG;
                                end
                            end
                        end else begin
                            pte_addr_q <= {8'b0, resp_phys.data[53:10], 12'b0} + {52'b0, vpn0, 3'b000};
                            if (pmp_access_fault({8'b0, resp_phys.data[53:10], 12'b0} + {52'b0, vpn0, 3'b000},
                                                 MSIZE8, is_fetch_q, 1'b0, PRIV_S)) begin
                                fault_q <= make_access_fault(1'b0);
                                state_q <= ST_FAULT;
                            end else begin
                                state_q <= ST_PTE0;
                            end
                        end
                    end else begin
                        resp_armed_q <= 1'b1;
                    end
                end

                ST_PTE0: begin
                    if (resp_fire) begin
                        pte_q <= resp_phys.data;
                        if (pte_access_fault(resp_phys.data) || !pte_is_leaf(resp_phys.data)) begin
                            // 走到最后一级仍不是叶子 PTE，或叶子权限不满足，均为 page fault。
                            fault_q <= make_fault(1'b0);
                            state_q <= ST_FAULT;
                        end else begin
                            phys_addr_q <= {8'b0, resp_phys.data[53:10], saved_req_q.addr[11:0]};
                            if (pmp_access_fault({8'b0, resp_phys.data[53:10], saved_req_q.addr[11:0]},
                                                 saved_req_q.size, is_fetch_q, is_store_q, priviledge_mode)) begin
                                fault_q <= make_access_fault(1'b0);
                                state_q <= ST_FAULT;
                            end else begin
                                state_q <= ST_ORIG;
                            end
                        end
                    end else begin
                        resp_armed_q <= 1'b1;
                    end
                end

                ST_ORIG: begin
                    if (resp_fire) begin
                        skip_q <= 1'b0;
                        state_q <= ST_IDLE;
                    end else begin
                        resp_armed_q <= 1'b1;
                    end
                end

                ST_FAULT: begin
                    skip_q <= 1'b0;
                    state_q <= ST_IDLE;
                end

                default: begin
                    state_q <= ST_IDLE;
                end
            endcase
        end
    end

    `UNUSED_OK({pte_valid, pte_leaf});
endmodule

`endif
