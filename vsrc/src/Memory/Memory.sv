`ifdef VERILATOR
`include "include/common.sv"
`endif

module Memory import common::*; import pipeline::*;(
    input  logic       clk, reset,
    input  ex_mem_t    ex_mem_in,
    output dbus_req_t  dreq,
    input  dbus_resp_t dresp,
    output logic       mem_busy,
    output mem_wb_t    mem_wb_out,
    input  logic       skip,
    input  logic       data_page_fault
);
    logic is_load, is_store, is_mem;
    logic is_atomic, is_lr, is_sc, is_amo;
    u3 byte_off;
    u6 bit_off;
    u64 shifted_data;
    msize_t mem_size;
    logic mem_unsigned;
    u64 load_data;
    u64 fp_load_data;
    u64 atomic_read_word;
    u64 atomic_wb_data;
    u64 atomic_store_word;
    addr_t mem_access_addr;
    logic sc_success;

    // 内部中间信号：通用内存请求
    logic    mem_req_valid;
    addr_t   mem_req_addr;
    msize_t  mem_req_size;
    // 内部中间信号：store专用
    strobe_t store_strobe;
    word_t   store_data;
    logic    load_difftest_skip;
    logic    amo_write_phase_q;
    addr_t   amo_addr_q;
    word_t   amo_store_data_q;
    u64      amo_wb_data_q;
    logic    reservation_valid_q [1:0];
    addr_t   reservation_addr_q [1:0];

    assign is_load = ex_mem_in.ctrl.mem_re;
    assign is_store = ex_mem_in.ctrl.mem_we;
    assign is_atomic = ex_mem_in.ctrl.is_atomic;
    assign is_lr = is_atomic && ex_mem_in.ctrl.atomic_op == AMO_LR;
    assign is_sc = is_atomic && ex_mem_in.ctrl.atomic_op == AMO_SC;
    assign is_amo = is_atomic && !is_lr && !is_sc;
    assign is_mem = is_load || is_store || is_atomic || amo_write_phase_q;
    assign mem_size = ex_mem_in.ctrl.mem_size;
    assign mem_unsigned = ex_mem_in.ctrl.mem_unsigned;
    assign mem_access_addr = amo_write_phase_q ? amo_addr_q : ex_mem_in.exe_result;
    assign byte_off = mem_access_addr[2:0];    // 字节偏移量
    assign bit_off = {3'b0, byte_off} << 3;         // 比特偏移量

    assign shifted_data = dresp.data >> bit_off;    // 用于load
    assign atomic_read_word = {{32{shifted_data[31]}}, shifted_data[31:0]};
    assign sc_success = (reservation_valid_q[0] && reservation_addr_q[0][63:2] == ex_mem_in.exe_result[63:2]) ||
                        (reservation_valid_q[1] && reservation_addr_q[1][63:2] == ex_mem_in.exe_result[63:2]);

    function automatic u64 compute_amo_word(input atomic_op_t op, input u64 old_word, input u64 rs2_data);
        logic signed [31:0] old_s;
        logic signed [31:0] rs2_s;
        logic [31:0] old_u;
        logic [31:0] rs2_u;
        logic [31:0] result_u;
        begin
            old_s = old_word[31:0];
            rs2_s = rs2_data[31:0];
            old_u = old_word[31:0];
            rs2_u = rs2_data[31:0];
            result_u = '0;
            unique case (op)
                AMO_SWAP: result_u = rs2_u;
                AMO_ADD:  result_u = old_u + rs2_u;
                AMO_XOR:  result_u = old_u ^ rs2_u;
                AMO_AND:  result_u = old_u & rs2_u;
                AMO_OR:   result_u = old_u | rs2_u;
                AMO_MIN:  compute_amo_word = old_s < rs2_s ? {{32{old_u[31]}}, old_u} : {{32{rs2_u[31]}}, rs2_u};
                AMO_MAX:  compute_amo_word = old_s > rs2_s ? {{32{old_u[31]}}, old_u} : {{32{rs2_u[31]}}, rs2_u};
                AMO_MINU: compute_amo_word = old_u < rs2_u ? {{32{old_u[31]}}, old_u} : {{32{rs2_u[31]}}, rs2_u};
                AMO_MAXU: compute_amo_word = old_u > rs2_u ? {{32{old_u[31]}}, old_u} : {{32{rs2_u[31]}}, rs2_u};
                default:  compute_amo_word = old_word;
            endcase
            if (op == AMO_SWAP || op == AMO_ADD || op == AMO_XOR || op == AMO_AND || op == AMO_OR) begin
                compute_amo_word = {{32{result_u[31]}}, result_u};
            end
        end
    endfunction

    function automatic strobe_t word_strobe(input addr_t addr);
        word_strobe = 8'b0000_1111 << addr[2:0];
    endfunction

    function automatic word_t word_store_data(input addr_t addr, input u64 word_data);
        word_store_data = ({32'b0, word_data[31:0]} << ({3'b0, addr[2:0]} << 3));
    endfunction

    assign atomic_store_word = compute_amo_word(ex_mem_in.ctrl.atomic_op, atomic_read_word, ex_mem_in.rs2_data);

    // 通用内存请求逻辑 (load/store/atomic共用)
    always_comb begin
        mem_req_valid = ex_mem_in.valid && (is_load || is_store);
        mem_req_addr = ex_mem_in.exe_result;
        if (amo_write_phase_q) begin
            mem_req_valid = 1'b1;
            mem_req_addr = amo_addr_q;
        end else if (ex_mem_in.valid && is_atomic) begin
            mem_req_valid = is_lr || is_amo || (is_sc && sc_success);
            mem_req_addr = ex_mem_in.exe_result;
        end
    end
    assign mem_req_size  = mem_size;

    // load: 数据符号/零扩展
    always_comb begin
        unique case (mem_size)
            MSIZE1: load_data = mem_unsigned ? {56'b0, shifted_data[7:0]} : {{56{shifted_data[7]}}, shifted_data[7:0]};
            MSIZE2: load_data = mem_unsigned ? {48'b0, shifted_data[15:0]} : {{48{shifted_data[15]}}, shifted_data[15:0]};
            MSIZE4: load_data = mem_unsigned ? {32'b0, shifted_data[31:0]} : {{32{shifted_data[31]}}, shifted_data[31:0]};
            MSIZE8: load_data = shifted_data;
            default: load_data = shifted_data;
        endcase
    end

    assign fp_load_data = (mem_size == MSIZE4) ? {32'hffff_ffff, shifted_data[31:0]} : shifted_data;

    // store: 计算strobe和data
    always_comb begin
        store_strobe = '0;
        store_data = '0;
        if (amo_write_phase_q) begin
            store_strobe = word_strobe(amo_addr_q);
            store_data = amo_store_data_q;
        end else if (is_sc && sc_success) begin
            store_strobe = word_strobe(ex_mem_in.exe_result);
            store_data = word_store_data(ex_mem_in.exe_result, ex_mem_in.rs2_data);
        end else if (is_store) begin
            unique case (mem_size)
                MSIZE1: begin // sb
                    store_strobe = (8'b0000_0001 << byte_off);
                    store_data = ({56'b0, ex_mem_in.rs2_data[7:0]} << bit_off);
                end
                MSIZE2: begin // sh
                    store_strobe = (8'b0000_0011 << byte_off);
                    store_data = ({48'b0, ex_mem_in.rs2_data[15:0]} << bit_off);
                end
                MSIZE4: begin // sw
                    store_strobe = (8'b0000_1111 << byte_off);
                    store_data = ({32'b0, (ex_mem_in.ctrl.fp_ctrl.store ? ex_mem_in.frs2_data[31:0] : ex_mem_in.rs2_data[31:0])} << bit_off);
                end
                default: begin // sd
                    store_strobe = 8'hff;
                    store_data = ex_mem_in.ctrl.fp_ctrl.store ? ex_mem_in.frs2_data : ex_mem_in.rs2_data;
                end
            endcase
        end
    end

    // 组合最终的dreq
    assign dreq.valid  = mem_req_valid;
    assign dreq.addr   = mem_req_addr;
    assign dreq.size   = mem_req_size;
    assign dreq.strobe = store_strobe;
    assign dreq.data   = store_data;

    // 每个周期检查：如果有内存请求，但还没收到响应，那么mem_busy=1
    always_comb begin
        mem_busy = 1'b0;
        if (!data_page_fault) begin
            if (amo_write_phase_q) begin
                mem_busy = !dresp.data_ok;
            end else if (ex_mem_in.valid && is_amo) begin
                mem_busy = 1'b1;
            end else if (ex_mem_in.valid && is_lr) begin
                mem_busy = !dresp.data_ok;
            end else if (ex_mem_in.valid && is_sc) begin
                mem_busy = sc_success && !dresp.data_ok;
            end else if (ex_mem_in.valid && (is_load || is_store)) begin
                mem_busy = !dresp.data_ok;
            end
        end
    end

    assign mem_wb_out.valid        = amo_write_phase_q ? (!data_page_fault && dresp.data_ok) :
                                     is_atomic ? (ex_mem_in.valid && !data_page_fault &&
                                                  ((is_lr && dresp.data_ok) || (is_sc && (!sc_success || dresp.data_ok)))) :
                                     (ex_mem_in.valid && !data_page_fault && (!is_mem || dresp.data_ok));
    assign mem_wb_out.pc           = ex_mem_in.pc;
    assign mem_wb_out.instr        = ex_mem_in.instr;
    assign mem_wb_out.raw_instr    = ex_mem_in.raw_instr;
    assign mem_wb_out.is_rvc       = ex_mem_in.is_rvc;
    assign atomic_wb_data          = is_lr ? atomic_read_word :
                                     is_sc ? (sc_success ? 64'b0 : 64'b1) :
                                     amo_wb_data_q;
    assign mem_wb_out.wb_data      = is_atomic || amo_write_phase_q ? atomic_wb_data :
                                     is_load ? load_data : ex_mem_in.exe_result;
    assign mem_wb_out.wb_addr      = ex_mem_in.rd_addr;
    assign mem_wb_out.reg_we       = ex_mem_in.ctrl.reg_we && mem_wb_out.valid;
    assign mem_wb_out.fp_wb_data   = ex_mem_in.ctrl.fp_ctrl.load ? fp_load_data : ex_mem_in.fp_result;
    assign mem_wb_out.fp_wb_addr   = ex_mem_in.fp_rd_addr;
    assign mem_wb_out.fp_reg_we    = ex_mem_in.ctrl.fp_ctrl.reg_we && mem_wb_out.valid;
    assign mem_wb_out.fp_fflags    = ex_mem_in.fp_fflags;
    assign mem_wb_out.fp_fflags_we = ex_mem_in.ctrl.fp_ctrl.valid && ex_mem_in.ctrl.fp_ctrl.writes_fflags && mem_wb_out.valid;
    assign mem_wb_out.mem_addr     = ex_mem_in.exe_result;

    assign load_difftest_skip = ex_mem_in.valid && is_load;
    assign mem_wb_out.difftest_skip = ((is_load || is_store || is_atomic) && skip) || load_difftest_skip;
    assign mem_wb_out.ctrl         = ex_mem_in.ctrl;

    always_ff @(posedge clk or posedge reset) begin
        if (reset) begin
            amo_write_phase_q <= 1'b0;
            amo_addr_q <= '0;
            amo_store_data_q <= '0;
            amo_wb_data_q <= '0;
            reservation_valid_q[0] <= 1'b0;
            reservation_valid_q[1] <= 1'b0;
            reservation_addr_q[0] <= '0;
            reservation_addr_q[1] <= '0;
        end else begin
            if (amo_write_phase_q && (dresp.data_ok || data_page_fault)) begin
                amo_write_phase_q <= 1'b0;
            end else if (ex_mem_in.valid && is_amo && dresp.data_ok && !data_page_fault) begin
                amo_write_phase_q <= 1'b1;
                amo_addr_q <= ex_mem_in.exe_result;
                amo_store_data_q <= word_store_data(ex_mem_in.exe_result, atomic_store_word);
                amo_wb_data_q <= atomic_read_word;
            end

            if (ex_mem_in.valid && is_lr && dresp.data_ok && !data_page_fault) begin
                reservation_valid_q[1] <= reservation_valid_q[0];
                reservation_addr_q[1] <= reservation_addr_q[0];
                reservation_valid_q[0] <= 1'b1;
                reservation_addr_q[0] <= ex_mem_in.exe_result;
            end else if (ex_mem_in.valid && is_sc && (!sc_success || dresp.data_ok || data_page_fault)) begin
                reservation_valid_q[0] <= 1'b0;
                reservation_valid_q[1] <= 1'b0;
            end
        end
    end

endmodule
