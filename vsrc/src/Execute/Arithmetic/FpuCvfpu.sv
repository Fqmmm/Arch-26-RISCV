`ifdef VERILATOR
`include "include/common.sv"
`include "include/pipeline.sv"
`endif

module FpuCvfpu
    import common::*;
    import pipeline::*;
    import fpnew_pkg::*;
(
    input  logic       clk,
    input  logic       reset,
    input  logic       valid,
    input  fp_op_t     op,
    input  fp_fmt_t    fmt,
    input  fp_fmt_t    src_fmt,
    input  fp_int_fmt_t int_fmt,
    input  u3          rm,
    input  u3          frm,
    input  u64         a,
    input  u64         b,
    input  u64         c,
    output u64         result,
    output u5          fflags,
    output logic       busy
);
    logic [2:0][63:0] operands;
    roundmode_e       cv_rm;
    operation_e       cv_op;
    logic             cv_op_mod;
    fp_format_e       cv_src_fmt;
    fp_format_e       cv_dst_fmt;
    int_format_e      cv_int_fmt;
    logic             use_cvfpu;
    logic             in_ready;
    logic [63:0]      cv_result;
    status_t          cv_status;
    logic             out_valid;
    logic [63:0]      direct_result;
    u3                effective_rm;

    function automatic fp_format_e map_fmt(input fp_fmt_t f);
        map_fmt = (f == FP_FMT_D) ? FP64 : FP32;
    endfunction

    function automatic int_format_e map_int_fmt(input fp_int_fmt_t f);
        map_int_fmt = (f == FP_INT_L || f == FP_INT_LU) ? INT64 : INT32;
    endfunction

    always_comb begin
        effective_rm = (rm == 3'b111) ? frm : rm;
        unique case (effective_rm)
            3'b001: cv_rm = RTZ;
            3'b010: cv_rm = RDN;
            3'b011: cv_rm = RUP;
            3'b100: cv_rm = RMM;
            default: cv_rm = RNE;
        endcase

        cv_op = ADD;
        cv_op_mod = 1'b0;
        cv_src_fmt = map_fmt(src_fmt);
        cv_dst_fmt = map_fmt(fmt);
        cv_int_fmt = map_int_fmt(int_fmt);
        operands = '0;
        use_cvfpu = 1'b1;
        direct_result = '0;

        unique case (op)
            FPU_FADD: begin
                cv_op = ADD;
                operands[1] = a;
                operands[2] = b;
            end
            FPU_FSUB: begin
                cv_op = ADD;
                cv_op_mod = 1'b1;
                operands[1] = a;
                operands[2] = b;
            end
            FPU_FMUL: begin
                cv_op = MUL;
                operands[0] = a;
                operands[1] = b;
            end
            FPU_FDIV: begin
                cv_op = DIV;
                operands[0] = a;
                operands[1] = b;
            end
            FPU_FSQRT: begin
                cv_op = SQRT;
                operands[0] = a;
            end
            FPU_FMADD: begin
                cv_op = FMADD;
                operands[0] = a;
                operands[1] = b;
                operands[2] = c;
            end
            FPU_FMSUB: begin
                cv_op = FMADD;
                cv_op_mod = 1'b1;
                operands[0] = a;
                operands[1] = b;
                operands[2] = c;
            end
            FPU_FNMSUB: begin
                cv_op = FNMSUB;
                operands[0] = a;
                operands[1] = b;
                operands[2] = c;
            end
            FPU_FNMADD: begin
                cv_op = FNMSUB;
                cv_op_mod = 1'b1;
                operands[0] = a;
                operands[1] = b;
                operands[2] = c;
            end
            FPU_FSGNJ, FPU_FSGNJN, FPU_FSGNJX: begin
                cv_op = SGNJ;
                unique case (op)
                    FPU_FSGNJ:  cv_rm = RNE;
                    FPU_FSGNJN: cv_rm = RTZ;
                    default:    cv_rm = RDN;
                endcase
                operands[0] = a;
                operands[1] = b;
            end
            FPU_FMIN, FPU_FMAX: begin
                cv_op = MINMAX;
                cv_rm = (op == FPU_FMAX) ? RTZ : RNE;
                operands[0] = a;
                operands[1] = b;
            end
            FPU_FEQ, FPU_FLT, FPU_FLE: begin
                cv_op = CMP;
                unique case (op)
                    FPU_FLE: cv_rm = RNE;
                    FPU_FLT: cv_rm = RTZ;
                    default: cv_rm = RDN;
                endcase
                operands[0] = a;
                operands[1] = b;
            end
            FPU_FCLASS: begin
                cv_op = CLASSIFY;
                operands[0] = a;
            end
            FPU_FCVT_F2I: begin
                cv_op = F2I;
                cv_op_mod = (int_fmt == FP_INT_WU || int_fmt == FP_INT_LU);
                operands[0] = a;
            end
            FPU_FCVT_I2F: begin
                cv_op = I2F;
                cv_op_mod = (int_fmt == FP_INT_WU || int_fmt == FP_INT_LU);
                operands[0] = a;
            end
            FPU_FCVT_F2F: begin
                cv_op = F2F;
                operands[0] = a;
            end
            FPU_FMV_X_F: begin
                use_cvfpu = 1'b0;
                direct_result = (fmt == FP_FMT_D) ? a : {{32{a[31]}}, a[31:0]};
            end
            FPU_FMV_F_X: begin
                use_cvfpu = 1'b0;
                direct_result = (fmt == FP_FMT_D) ? a : {32'hffff_ffff, a[31:0]};
            end
            default: begin
                use_cvfpu = 1'b0;
                direct_result = '0;
            end
        endcase
    end

    fpnew_top #(
        .Features       ( RV64D         ),
        .Implementation ( DEFAULT_NOREGS ),
        .DivSqrtSel     ( THMULTI       ),
        .TagType        ( logic         )
    ) cvfpu (
        .clk_i          ( clk           ),
        .rst_ni         ( ~reset        ),
        .operands_i     ( operands      ),
        .rnd_mode_i     ( cv_rm         ),
        .op_i           ( cv_op         ),
        .op_mod_i       ( cv_op_mod     ),
        .src_fmt_i      ( cv_src_fmt    ),
        .dst_fmt_i      ( cv_dst_fmt    ),
        .int_fmt_i      ( cv_int_fmt    ),
        .vectorial_op_i ( 1'b0          ),
        .tag_i          ( 1'b0          ),
        .simd_mask_i    ( 1'b1          ),
        .in_valid_i     ( valid && use_cvfpu ),
        .in_ready_o     ( in_ready      ),
        .flush_i        ( 1'b0          ),
        .result_o       ( cv_result     ),
        .status_o       ( cv_status     ),
        .tag_o          (               ),
        .out_valid_o    ( out_valid     ),
        .out_ready_i    ( 1'b1          ),
        .busy_o         (               ),
        .early_valid_o  (               )
    );

    assign result = use_cvfpu ? cv_result : direct_result;
    assign fflags = use_cvfpu ? u5'(cv_status) : '0;
    assign busy = valid && use_cvfpu && !out_valid;

endmodule
