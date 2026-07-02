`ifdef VERILATOR
`include "include/common.sv"
`include "include/csr.sv"
`endif

module CsrFile import common::*; import pipeline::*; import csr_pkg::*;(
    input  logic   clk,
    input  logic   reset,
    input  async_trap_t async_trap,
    input  logic   trap_valid,   // 同步异常/中断 trap
    input  logic   trap_is_interrupt,
    input  logic   trap_is_mret, // mret 返回路径
    input  logic   trap_is_sret, // sret 返回路径
    input  u64     trap_pc,      // 触发 trap 的指令 PC（用于写 mepc）
    input  u64     trap_cause,
    input  u64     trap_tval,
    input  logic   trint,
    input  logic   swint,
    input  logic   exint,
    input  logic      csr_en,
    input  csr_ctrl_t csr_ctrl,
    input  csr_data_t csr_data,
    input  logic   fp_fflags_we,
    input  u5      fp_fflags,
    output u64     csr_rdata,
    output csr_state_t csr_state
);
    // CSR storage. Some supervisor CSRs are aliases of machine CSRs below.
    u64 mstatus, mtvec, mip, mie, mscratch, mcause, mtval, mepc, mcycle, satp;
    u64 stvec, sscratch, sepc, scause, stval;
    u64 pmpaddr0, pmpcfg0, medeleg, mideleg;
    u5  fflags;
    u3  frm;
    u2  priv_mode;
    localparam u64 MHARTID = 64'b0;
    localparam u2 PRIV_U = 2'b00;
    localparam u2 PRIV_S = 2'b01;
    localparam u2 PRIV_M = 2'b11;
    localparam u64 S_INTERRUPT_MASK = 64'h222;

    u64 csr_operand;
    u64 csr_wdata_raw;
    u64 csr_wdata;
    logic csr_addr_hit;
    logic csr_write_fire;

    function automatic logic trap_delegated(input logic is_interrupt, input u64 cause);
        if (cause < 64 && priv_mode != PRIV_M) begin
            trap_delegated = is_interrupt ? mideleg[cause[5:0]] : medeleg[cause[5:0]];
        end else begin
            trap_delegated = 1'b0;
        end
    endfunction

    function automatic u64 mstatus_with_sd(input u64 value);
        begin
            mstatus_with_sd = value;
            mstatus_with_sd[63] = (value[14:13] == 2'b11) || (value[16:15] == 2'b11);
        end
    endfunction

    task automatic take_m_trap(input logic is_interrupt, input u64 pc, input u64 cause, input u64 tval);
        mstatus_t mstatus_view;
        mstatus_view = mstatus_t'(mstatus);
        mstatus_view.mpie = mstatus_view.mie;
        mstatus_view.mie = 1'b0;
        mstatus_view.mpp = priv_mode;
        mstatus <= u64'(mstatus_view);
        mepc <= pc;
        mcause <= {is_interrupt, cause[62:0]};
        mtval <= tval;
        priv_mode <= PRIV_M;
    endtask

    task automatic take_s_trap(input logic is_interrupt, input u64 pc, input u64 cause, input u64 tval);
        mstatus_t mstatus_view;
        mstatus_view = mstatus_t'(mstatus);
        mstatus_view.spie = mstatus_view.sie;
        mstatus_view.sie = 1'b0;
        mstatus_view.spp = (priv_mode == PRIV_S);
        mstatus <= u64'(mstatus_view);
        sepc <= pc;
        scause <= {is_interrupt, cause[62:0]};
        stval <= tval;
        priv_mode <= PRIV_S;
    endtask

    // 读 CSR 旧值
    always_comb begin
        unique case (csr_data.addr)
            CSR_FFLAGS:  csr_rdata = {59'b0, fflags};
            CSR_FRM:     csr_rdata = {61'b0, frm};
            CSR_FCSR:    csr_rdata = {56'b0, frm, fflags};
            CSR_MSTATUS:  csr_rdata = mstatus_with_sd(mstatus);
            CSR_MTVEC:    csr_rdata = mtvec;
            CSR_MIP:      csr_rdata = mip;
            CSR_MIE:      csr_rdata = mie;
            CSR_MSCRATCH: csr_rdata = mscratch;
            CSR_MCAUSE:   csr_rdata = mcause;
            CSR_MTVAL:    csr_rdata = mtval;
            CSR_MEPC:     csr_rdata = mepc;
            CSR_MCYCLE:   csr_rdata = mcycle;
            CSR_MHARTID:  csr_rdata = MHARTID;
            CSR_SATP:     csr_rdata = satp;
            CSR_STVEC:    csr_rdata = stvec;
            CSR_SSTATUS:  csr_rdata = mstatus_with_sd(mstatus) & SSTATUS_MASK;
            CSR_SSCRATCH: csr_rdata = sscratch;
            CSR_SEPC:     csr_rdata = sepc;
            CSR_SCAUSE:   csr_rdata = scause;
            CSR_STVAL:    csr_rdata = stval;
            CSR_SIE:      csr_rdata = mie & S_INTERRUPT_MASK;
            CSR_SIP:      csr_rdata = mip & S_INTERRUPT_MASK;
            CSR_PMPADDR0: csr_rdata = pmpaddr0;
            CSR_PMPCFG0:  csr_rdata = pmpcfg0;
            CSR_MEDELEG:  csr_rdata = medeleg;
            CSR_MIDELEG:  csr_rdata = mideleg;
            default:      csr_rdata = '0;
        endcase
    end

    // 当前 CSR file 支持的 CSR 地址集合
    always_comb begin
        csr_addr_hit = 1'b0;
        unique case (csr_data.addr)
            CSR_MSTATUS,
            CSR_FFLAGS,
            CSR_FRM,
            CSR_FCSR,
            CSR_MTVEC,
            CSR_MIP,
            CSR_MIE,
            CSR_MSCRATCH,
            CSR_MCAUSE,
            CSR_MTVAL,
            CSR_MEPC,
            CSR_MCYCLE,
            CSR_MHARTID,
            CSR_SATP,
            CSR_STVEC,
            CSR_SSTATUS,
            CSR_SSCRATCH,
            CSR_SEPC,
            CSR_SCAUSE,
            CSR_STVAL,
            CSR_SIE,
            CSR_SIP,
            CSR_PMPADDR0,
            CSR_PMPCFG0,
            CSR_MEDELEG,
            CSR_MIDELEG: csr_addr_hit = 1'b1;
            default:  csr_addr_hit = 1'b0;
        endcase
    end

    assign csr_operand = csr_ctrl.use_imm ? {59'b0, csr_data.uimm} : csr_data.rs1_data;

    // CSR 指令语义：W/S/C
    always_comb begin
        // W/S/C 语义
        unique case (csr_ctrl.op)
            CSR_OP_W: csr_wdata_raw = csr_operand;
            CSR_OP_S: csr_wdata_raw = csr_rdata | csr_operand;
            CSR_OP_C: csr_wdata_raw = csr_rdata & ~csr_operand;
            default:  csr_wdata_raw = csr_rdata;
        endcase

        // 掩码写保护
        unique case (csr_data.addr)
            CSR_MSTATUS: csr_wdata = (csr_wdata_raw & MSTATUS_MASK) | (csr_rdata & ~MSTATUS_MASK);
            CSR_MIP:     csr_wdata = (csr_wdata_raw & MIP_MASK) | (csr_rdata & ~MIP_MASK);
            CSR_MTVEC:   csr_wdata = (csr_wdata_raw & MTVEC_MASK) | (csr_rdata & ~MTVEC_MASK);
            CSR_STVEC:   csr_wdata = (csr_wdata_raw & MTVEC_MASK) | (csr_rdata & ~MTVEC_MASK);
            CSR_SSTATUS: csr_wdata = csr_wdata_raw & SSTATUS_MASK;
            CSR_SIE:     csr_wdata = csr_wdata_raw & S_INTERRUPT_MASK;
            CSR_SIP:     csr_wdata = csr_wdata_raw & S_INTERRUPT_MASK;
            CSR_FFLAGS:  csr_wdata = csr_wdata_raw & 64'h1f;
            CSR_FRM:     csr_wdata = csr_wdata_raw & 64'h7;
            CSR_FCSR:    csr_wdata = csr_wdata_raw & 64'hff;
            CSR_MEDELEG: csr_wdata = csr_wdata_raw & MEDELEG_MASK;
            CSR_MIDELEG: csr_wdata = csr_wdata_raw & MIDELEG_MASK;
            default:     csr_wdata = csr_wdata_raw;
        endcase
    end

    assign csr_write_fire = csr_en && csr_ctrl.we && csr_addr_hit;
    wire pmp0_locked = pmpcfg0[7];

    // CSR 时序更新
    always_ff @(posedge clk) begin
        if (reset) begin
            mstatus  <= '0;
            mtvec    <= '0;
            mip      <= '0;
            mie      <= '0;
            mscratch <= '0;
            mcause   <= '0;
            mtval    <= '0;
            mepc     <= '0;
            mcycle   <= '0;
            satp     <= '0;
            stvec    <= '0;
            sscratch <= '0;
            sepc     <= '0;
            scause   <= '0;
            stval    <= '0;
            pmpaddr0 <= '0;
            pmpcfg0  <= '0;
            medeleg  <= '0;
            mideleg  <= '0;
            fflags   <= '0;
            frm      <= '0;
            priv_mode <= PRIV_M;
        end else begin
            // mcycle 每周期 +1；写 mcycle 时由写入值覆盖
            mcycle <= mcycle + 64'd1;
            mip[11] <= exint;
            mip[7] <= trint;
            mip[3] <= swint;

            if (trap_valid) begin
                if (trap_delegated(trap_is_interrupt, trap_cause)) begin
                    take_s_trap(trap_is_interrupt, trap_pc, trap_cause, trap_tval);
                end else begin
                    take_m_trap(trap_is_interrupt, trap_pc, trap_cause, trap_tval);
                end
            end else if (async_trap.trap_valid) begin
                if (trap_delegated(async_trap.is_interrupt, async_trap.trap_cause)) begin
                    take_s_trap(async_trap.is_interrupt, async_trap.trap_pc, async_trap.trap_cause, async_trap.trap_tval);
                end else begin
                    take_m_trap(async_trap.is_interrupt, async_trap.trap_pc, async_trap.trap_cause, async_trap.trap_tval);
                end
            end else if (trap_is_mret) begin
                mstatus_t mstatus_view;
                u2 ret_mode;
                mstatus_view = mstatus_t'(mstatus);
                ret_mode = mstatus_view.mpp;
                mstatus_view.mie = mstatus_view.mpie;
                mstatus_view.mpie = 1'b1;
                mstatus_view.mpp = PRIV_U;
                mstatus_view.xs = 2'b00;
                if (ret_mode != PRIV_M) begin
                    mstatus_view.mprv = 1'b0;
                end
                mstatus <= u64'(mstatus_view);
                priv_mode <= ret_mode;
            end else if (trap_is_sret) begin
                mstatus_t mstatus_view;
                u2 ret_mode;
                mstatus_view = mstatus_t'(mstatus);
                ret_mode = mstatus_view.spp ? PRIV_S : PRIV_U;
                mstatus_view.sie = mstatus_view.spie;
                mstatus_view.spie = 1'b1;
                mstatus_view.spp = 1'b0;
                mstatus_view.xs = 2'b00;
                mstatus_view.mprv = 1'b0;
                mstatus <= u64'(mstatus_view);
                priv_mode <= ret_mode;
            end else if (csr_write_fire) begin
                unique case (csr_data.addr)
                    CSR_FFLAGS: begin
                        fflags <= csr_wdata[4:0];
                        mstatus[14:13] <= 2'b11;
                    end
                    CSR_FRM: begin
                        frm <= csr_wdata[2:0];
                        mstatus[14:13] <= 2'b11;
                    end
                    CSR_FCSR: begin
                        fflags <= csr_wdata[4:0];
                        frm <= csr_wdata[7:5];
                        mstatus[14:13] <= 2'b11;
                    end
                    CSR_MSTATUS:  mstatus  <= csr_wdata;
                    CSR_MTVEC:    mtvec    <= csr_wdata;
                    CSR_MIP:      mip      <= csr_wdata;
                    CSR_MIE:      mie      <= csr_wdata;
                    CSR_MSCRATCH: mscratch <= csr_wdata;
                    CSR_MCAUSE:   mcause   <= csr_wdata;
                    CSR_MTVAL:    mtval    <= csr_wdata;
                    CSR_MEPC:     mepc     <= csr_wdata;
                    CSR_MCYCLE:   mcycle   <= csr_wdata;
                    CSR_SATP:     satp     <= csr_wdata;
                    CSR_STVEC:    stvec    <= csr_wdata;
                    CSR_SSTATUS:  mstatus  <= (mstatus & ~SSTATUS_MASK) | csr_wdata;
                    CSR_SSCRATCH: sscratch <= csr_wdata;
                    CSR_SEPC:     sepc     <= csr_wdata;
                    CSR_SCAUSE:   scause   <= csr_wdata;
                    CSR_STVAL:    stval    <= csr_wdata;
                    CSR_SIE:      mie      <= (mie & ~S_INTERRUPT_MASK) | csr_wdata;
                    CSR_SIP:      mip      <= (mip & ~S_INTERRUPT_MASK) | csr_wdata;
                    CSR_PMPADDR0: begin
                        if (!pmp0_locked) begin
                            pmpaddr0 <= csr_wdata;
                        end
                    end
                    CSR_PMPCFG0: begin
                        if (!pmp0_locked) begin
                            pmpcfg0 <= csr_wdata;
                        end
                    end
                    CSR_MEDELEG:  medeleg  <= csr_wdata;
                    CSR_MIDELEG:  mideleg  <= csr_wdata;
                    default: ; // mhartid 固定为 0，未支持 CSR 忽略写入
                endcase
            end else if (fp_fflags_we) begin
                fflags <= fflags | fp_fflags;
                mstatus[14:13] <= 2'b11;
            end
        end
    end

    always_comb begin
        csr_state = '0;
        csr_state.mstatus  = mstatus_with_sd(mstatus);
        csr_state.mtvec    = mtvec;
        csr_state.mip      = mip;
        csr_state.mie      = mie;
        csr_state.mscratch = mscratch;
        csr_state.mcause   = mcause;
        csr_state.mtval    = mtval;
        csr_state.mepc     = mepc;
        csr_state.mcycle   = mcycle;
        csr_state.mhartid  = MHARTID;
        csr_state.fflags   = fflags;
        csr_state.frm      = frm;
        csr_state.satp     = satp;
        csr_state.stvec    = stvec;
        csr_state.sstatus  = mstatus_with_sd(mstatus) & SSTATUS_MASK;
        csr_state.sscratch = sscratch;
        csr_state.sepc     = sepc;
        csr_state.scause   = scause;
        csr_state.stval    = stval;
        csr_state.sie      = mie & S_INTERRUPT_MASK;
        csr_state.sip      = mip & S_INTERRUPT_MASK;
        csr_state.pmpaddr0 = pmpaddr0;
        csr_state.pmpcfg0  = pmpcfg0;
        csr_state.medeleg  = medeleg;
        csr_state.mideleg  = mideleg;
        csr_state.priv_mode = priv_mode;
    end
    `UNUSED_OK({trap_is_interrupt});
endmodule
