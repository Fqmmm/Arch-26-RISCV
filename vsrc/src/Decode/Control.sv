`ifdef VERILATOR
`include "include/common.sv"
`endif

module Control import common::*; import pipeline::*;(
    input  u32 instr,
    output ctrl_t ctrl
);
    // Field提取
    u7 opcode;
    u3 funct3;
    u7 funct7;
    atomic_op_t atomic_op;
    u2 fp_fmt_bits;
    assign opcode = instr[6:0];
    assign funct3 = instr[14:12];
    assign funct7 = instr[31:25];
    assign atomic_op = atomic_op_t'(instr[31:27]);
    assign fp_fmt_bits = instr[26:25];

    // 清空已译码控制信号，并标记为非法指令。
    task automatic set_illegal(output ctrl_t next_ctrl);
        begin
            next_ctrl = '0;
            next_ctrl.is_illegal = 1'b1;
        end
    endtask

    // FP 双源操作：写浮点目的寄存器，读 frs1/frs2，并写 fflags。
    task automatic set_fp_rr_fflags(inout ctrl_t next_ctrl, input fp_op_t op);
        begin
            next_ctrl.fp_ctrl.op = op;
            next_ctrl.fp_ctrl.reg_we = 1'b1;
            next_ctrl.fp_ctrl.uses_rs1 = 1'b1;
            next_ctrl.fp_ctrl.uses_rs2 = 1'b1;
            next_ctrl.fp_ctrl.writes_fflags = 1'b1;
        end
    endtask

    // FP 单源操作：写浮点目的寄存器，读 frs1，并写 fflags。
    task automatic set_fp_r_fflags(inout ctrl_t next_ctrl, input fp_op_t op);
        begin
            next_ctrl.fp_ctrl.op = op;
            next_ctrl.fp_ctrl.reg_we = 1'b1;
            next_ctrl.fp_ctrl.uses_rs1 = 1'b1;
            next_ctrl.fp_ctrl.writes_fflags = 1'b1;
        end
    endtask

    // FP 双源操作：写浮点目的寄存器，读 frs1/frs2，不写 fflags。
    task automatic set_fp_rr(inout ctrl_t next_ctrl, input fp_op_t op);
        begin
            next_ctrl.fp_ctrl.op = op;
            next_ctrl.fp_ctrl.reg_we = 1'b1;
            next_ctrl.fp_ctrl.uses_rs1 = 1'b1;
            next_ctrl.fp_ctrl.uses_rs2 = 1'b1;
        end
    endtask

    // 生成控制信号
    always_comb begin
        ctrl = '0;
        
        case (opcode)
            7'b0000111: begin // floating-point load
                ctrl.mem_re = 1'b1;
                ctrl.fp_ctrl.reg_we = 1'b1;
                ctrl.fp_ctrl.load = 1'b1;
                ctrl.imm_type = IMM_I;
                ctrl.alu_src_b = 1'b1;
                ctrl.alu_ctrl = ALU_ADD;
                unique case (funct3)
                    3'b010: begin
                        ctrl.mem_size = MSIZE4;
                        ctrl.fp_ctrl.fmt = FP_FMT_S;
                    end
                    3'b011: begin
                        ctrl.mem_size = MSIZE8;
                        ctrl.fp_ctrl.fmt = FP_FMT_D;
                    end
                    default: begin
                        set_illegal(ctrl);
                    end
                endcase
            end

            7'b0110111: begin // LUI
                ctrl.reg_we = 1;
                ctrl.imm_type = IMM_U;
                ctrl.alu_src_b = 1;
                ctrl.alu_ctrl = ALU_ADD;
                ctrl.is_lui = 1;
            end

            7'b0000011: begin // load
                ctrl.reg_we = 1;
                ctrl.mem_re = 1;
                ctrl.imm_type = IMM_I;
                ctrl.alu_src_b = 1;         // 来自立即数
                ctrl.alu_ctrl = ALU_ADD;    // address = rs1 + imm
                unique case (funct3)
                    3'b000: begin // lb
                        ctrl.mem_size = MSIZE1;
                        ctrl.mem_unsigned = 1'b0;
                    end
                    3'b001: begin // lh
                        ctrl.mem_size = MSIZE2;
                        ctrl.mem_unsigned = 1'b0;
                    end
                    3'b010: begin // lw
                        ctrl.mem_size = MSIZE4;
                        ctrl.mem_unsigned = 1'b0;
                    end
                    3'b011: begin // ld
                        ctrl.mem_size = MSIZE8;
                        ctrl.mem_unsigned = 1'b0;
                    end
                    3'b100: begin // lbu
                        ctrl.mem_size = MSIZE1;
                        ctrl.mem_unsigned = 1'b1;
                    end
                    3'b101: begin // lhu
                        ctrl.mem_size = MSIZE2;
                        ctrl.mem_unsigned = 1'b1;
                    end
                    3'b110: begin // lwu
                        ctrl.mem_size = MSIZE4;
                        ctrl.mem_unsigned = 1'b1;
                    end
                    default: begin
                        set_illegal(ctrl);
                    end
                endcase
            end

            7'b0100011: begin // store
                ctrl.mem_we = 1;
                ctrl.imm_type = IMM_S;
                ctrl.alu_src_b = 1;         // 来自立即数
                ctrl.alu_ctrl = ALU_ADD;    // address = rs1 + imm
                unique case (funct3)
                    3'b000: ctrl.mem_size = MSIZE1; // sb
                    3'b001: ctrl.mem_size = MSIZE2; // sh
                    3'b010: ctrl.mem_size = MSIZE4; // sw
                    3'b011: ctrl.mem_size = MSIZE8; // sd
                    default: begin
                        set_illegal(ctrl);
                    end
                endcase
            end

            7'b0100111: begin // floating-point store
                ctrl.mem_we = 1'b1;
                ctrl.fp_ctrl.store = 1'b1;
                ctrl.fp_ctrl.uses_rs2 = 1'b1;
                ctrl.imm_type = IMM_S;
                ctrl.alu_src_b = 1'b1;
                ctrl.alu_ctrl = ALU_ADD;
                unique case (funct3)
                    3'b010: begin
                        ctrl.mem_size = MSIZE4;
                        ctrl.fp_ctrl.fmt = FP_FMT_S;
                    end
                    3'b011: begin
                        ctrl.mem_size = MSIZE8;
                        ctrl.fp_ctrl.fmt = FP_FMT_D;
                    end
                    default: begin
                        set_illegal(ctrl);
                    end
                endcase
            end

            7'b1000011, 7'b1000111, 7'b1001011, 7'b1001111: begin // FMA
                ctrl.fp_ctrl.valid = 1'b1;
                ctrl.fp_ctrl.reg_we = 1'b1;
                ctrl.fp_ctrl.uses_rs1 = 1'b1;
                ctrl.fp_ctrl.uses_rs2 = 1'b1;
                ctrl.fp_ctrl.uses_rs3 = 1'b1;
                ctrl.fp_ctrl.writes_fflags = 1'b1;
                ctrl.fp_ctrl.rm = funct3;
                ctrl.fp_ctrl.fmt = fp_fmt_bits[0] ? FP_FMT_D : FP_FMT_S;
                unique case (opcode)
                    7'b1000011: ctrl.fp_ctrl.op = FPU_FMADD;
                    7'b1000111: ctrl.fp_ctrl.op = FPU_FMSUB;
                    7'b1001011: ctrl.fp_ctrl.op = FPU_FNMSUB;
                    default:    ctrl.fp_ctrl.op = FPU_FNMADD;
                endcase
                if (fp_fmt_bits[1] || funct3 == 3'b101 || funct3 == 3'b110) begin
                    set_illegal(ctrl);
                end
            end

            7'b0101111: begin // RV64A 32-bit atomics
                ctrl.reg_we = 1'b1;
                ctrl.mem_size = MSIZE4;
                ctrl.is_atomic = 1'b1;
                ctrl.atomic_op = atomic_op;

                if (funct3 != 3'b010) begin
                    set_illegal(ctrl);
                end else begin
                    unique case (atomic_op)
                        AMO_ADD, AMO_SWAP, AMO_LR, AMO_SC, AMO_XOR,
                        AMO_OR, AMO_AND, AMO_MIN, AMO_MAX, AMO_MINU, AMO_MAXU: begin
                            if (atomic_op == AMO_LR && instr[24:20] != 5'b0) begin
                                set_illegal(ctrl);
                            end
                        end
                        default: begin
                            set_illegal(ctrl);
                        end
                    endcase
                end
            end

            7'b0110011: begin // R-Type 64
                ctrl.reg_we = 1;
                ctrl.alu_src_b = 0;     // 来自 rs2
                
                if (funct7 == 7'b0000001) begin // MDU
                    ctrl.is_mdu = 1;
                    ctrl.mdu_ctrl = mdu_op_t'(funct3); 
                end else begin // ALU
                    unique case ({funct7, funct3})
                        {7'b0010000, 3'b010}: ctrl.alu_ctrl = ALU_SH1ADD;
                        {7'b0010000, 3'b100}: ctrl.alu_ctrl = ALU_SH2ADD;
                        {7'b0010000, 3'b110}: ctrl.alu_ctrl = ALU_SH3ADD;
                        {7'b0100000, 3'b111}: ctrl.alu_ctrl = ALU_ANDN;
                        {7'b0100000, 3'b110}: ctrl.alu_ctrl = ALU_ORN;
                        {7'b0100000, 3'b100}: ctrl.alu_ctrl = ALU_XNOR;
                        {7'b0000101, 3'b100}: ctrl.alu_ctrl = ALU_MIN;
                        {7'b0000101, 3'b101}: ctrl.alu_ctrl = ALU_MAX;
                        {7'b0000101, 3'b110}: ctrl.alu_ctrl = ALU_MINU;
                        {7'b0000101, 3'b111}: ctrl.alu_ctrl = ALU_MAXU;
                        {7'b0110000, 3'b001}: ctrl.alu_ctrl = ALU_ROL;
                        {7'b0110000, 3'b101}: ctrl.alu_ctrl = ALU_ROR;
                        {7'b0010100, 3'b001}: ctrl.alu_ctrl = ALU_BSET;
                        {7'b0100100, 3'b001}: ctrl.alu_ctrl = ALU_BCLR;
                        {7'b0110100, 3'b001}: ctrl.alu_ctrl = ALU_BINV;
                        {7'b0100100, 3'b101}: ctrl.alu_ctrl = ALU_BEXT;
                        default: ctrl.alu_ctrl = alu_op_t'({2'b00, funct7[5], funct3});
                    endcase
                end
            end
            
            7'b0010011: begin // I-Type 64
                ctrl.reg_we = 1;
                ctrl.alu_src_b = 1;     // 来自立即数
                ctrl.imm_type = IMM_I;
                if (funct3 == 3'b001 && funct7 == 7'b0110000) begin
                    unique case (instr[24:20])
                        5'b00000: ctrl.alu_ctrl = ALU_CLZ;
                        5'b00001: ctrl.alu_ctrl = ALU_CTZ;
                        5'b00010: ctrl.alu_ctrl = ALU_CPOP;
                        5'b00100: ctrl.alu_ctrl = ALU_SEXT_B;
                        5'b00101: ctrl.alu_ctrl = ALU_SEXT_H;
                        default: begin
                            set_illegal(ctrl);
                        end
                    endcase
                end else if (funct3 == 3'b101 && instr[31:26] == 6'b011000) begin
                    ctrl.alu_ctrl = ALU_ROR;
                end else if (funct3 == 3'b101 && instr[31:20] == 12'b001010000111) begin
                    ctrl.alu_ctrl = ALU_ORC_B;
                end else if (funct3 == 3'b101 && instr[31:20] == 12'b011010111000) begin
                    ctrl.alu_ctrl = ALU_REV8;
                end else if (funct3 == 3'b001 && instr[31:26] == 6'b001010) begin
                    ctrl.alu_ctrl = ALU_BSET;
                end else if (funct3 == 3'b001 && instr[31:26] == 6'b010010) begin
                    ctrl.alu_ctrl = ALU_BCLR;
                end else if (funct3 == 3'b001 && instr[31:26] == 6'b011010) begin
                    ctrl.alu_ctrl = ALU_BINV;
                end else if (funct3 == 3'b101 && instr[31:26] == 6'b010010) begin
                    ctrl.alu_ctrl = ALU_BEXT;
                end else if (funct3 == 3'b001 || funct3 == 3'b101) begin
                    ctrl.alu_ctrl = alu_op_t'({2'b00, funct7[5], funct3});
                end else begin
                    ctrl.alu_ctrl = alu_op_t'({2'b00, 1'b0, funct3});
                end
            end
            
            7'b0111011: begin // R-Type 32
                ctrl.reg_we = 1;
                ctrl.is_word = 1;
                ctrl.alu_src_b = 0; // rs2
                
                if (funct7 == 7'b0000001) begin // MDU 32
                    ctrl.is_mdu = 1;
                    ctrl.mdu_ctrl = mdu_op_t'(funct3);
                end else begin // ALU 32
                    unique case ({funct7, funct3})
                        {7'b0000100, 3'b000}: begin
                            ctrl.is_word = 1'b0;
                            ctrl.alu_ctrl = ALU_ADD_UW;
                        end
                        {7'b0010000, 3'b010}: begin
                            ctrl.is_word = 1'b0;
                            ctrl.alu_ctrl = ALU_SH1ADD_UW;
                        end
                        {7'b0010000, 3'b100}: begin
                            ctrl.is_word = 1'b0;
                            ctrl.alu_ctrl = ALU_SH2ADD_UW;
                        end
                        {7'b0010000, 3'b110}: begin
                            ctrl.is_word = 1'b0;
                            ctrl.alu_ctrl = ALU_SH3ADD_UW;
                        end
                        {7'b0000100, 3'b100}: begin
                            if (instr[24:20] == 5'b0) begin
                                ctrl.is_word = 1'b0;
                                ctrl.alu_ctrl = ALU_ZEXT_H;
                            end else begin
                                set_illegal(ctrl);
                            end
                        end
                        {7'b0110000, 3'b001}: ctrl.alu_ctrl = ALU_ROL;
                        {7'b0110000, 3'b101}: ctrl.alu_ctrl = ALU_ROR;
                        default: ctrl.alu_ctrl = alu_op_t'({2'b00, funct7[5], funct3});
                    endcase
                end
            end

            7'b0011011: begin // I-Type 32
                ctrl.reg_we = 1;
                ctrl.is_word = 1;
                ctrl.alu_src_b = 1; // imm
                ctrl.imm_type = IMM_I;
                if (funct3 == 3'b001 && funct7 == 7'b0110000) begin
                    unique case (instr[24:20])
                        5'b00000: ctrl.alu_ctrl = ALU_CLZ;
                        5'b00001: ctrl.alu_ctrl = ALU_CTZ;
                        5'b00010: ctrl.alu_ctrl = ALU_CPOP;
                        default: begin
                            set_illegal(ctrl);
                        end
                    endcase
                end else if (funct3 == 3'b101 && funct7 == 7'b0110000) begin
                    ctrl.alu_ctrl = ALU_ROR;
                end else if (funct3 == 3'b001 && instr[31:26] == 6'b000010) begin
                    ctrl.is_word = 1'b0;
                    ctrl.alu_ctrl = ALU_SLLI_UW;
                end else if (funct3 == 3'b001 || funct3 == 3'b101) begin
                    ctrl.alu_ctrl = alu_op_t'({2'b00, funct7[5], funct3});
                end else begin
                    ctrl.alu_ctrl = alu_op_t'({2'b00, 1'b0, funct3});
                end
            end
            
            7'b0010111: begin   // AUIPC
                ctrl.reg_we = 1;
                ctrl.imm_type = IMM_U;
                ctrl.alu_src_b = 1;     // 来自立即数
                ctrl.alu_ctrl = ALU_ADD;
                ctrl.is_auipc = 1;
            end

            7'b1010011: begin // OP-FP
                ctrl.fp_ctrl.valid = 1'b1;
                ctrl.fp_ctrl.rm = funct3;
                ctrl.fp_ctrl.fmt = fp_fmt_bits[0] ? FP_FMT_D : FP_FMT_S;
                ctrl.fp_ctrl.src_fmt = ctrl.fp_ctrl.fmt;

                if (fp_fmt_bits[1]) begin
                    set_illegal(ctrl);
                end else begin
                    unique case (funct7)
                        7'b0000000, 7'b0000001: begin
                            set_fp_rr_fflags(ctrl, FPU_FADD);
                        end
                        7'b0000100, 7'b0000101: begin
                            set_fp_rr_fflags(ctrl, FPU_FSUB);
                        end
                        7'b0001000, 7'b0001001: begin
                            set_fp_rr_fflags(ctrl, FPU_FMUL);
                        end
                        7'b0001100, 7'b0001101: begin
                            set_fp_rr_fflags(ctrl, FPU_FDIV);
                        end
                        7'b0101100, 7'b0101101: begin
                            set_fp_r_fflags(ctrl, FPU_FSQRT);
                            if (instr[24:20] != 5'b0) begin
                                set_illegal(ctrl);
                            end
                        end
                        7'b0010000, 7'b0010001: begin
                            unique case (funct3)
                                3'b000: set_fp_rr(ctrl, FPU_FSGNJ);
                                3'b001: set_fp_rr(ctrl, FPU_FSGNJN);
                                3'b010: set_fp_rr(ctrl, FPU_FSGNJX);
                                default: begin
                                    set_illegal(ctrl);
                                end
                            endcase
                        end
                        7'b0010100, 7'b0010101: begin
                            unique case (funct3)
                                3'b000: set_fp_rr_fflags(ctrl, FPU_FMIN);
                                3'b001: set_fp_rr_fflags(ctrl, FPU_FMAX);
                                default: begin
                                    set_illegal(ctrl);
                                end
                            endcase
                        end
                        7'b1010000, 7'b1010001: begin
                            ctrl.reg_we = 1'b1;
                            ctrl.fp_ctrl.uses_rs1 = 1'b1;
                            ctrl.fp_ctrl.uses_rs2 = 1'b1;
                            ctrl.fp_ctrl.writes_fflags = 1'b1;
                            unique case (funct3)
                                3'b010: ctrl.fp_ctrl.op = FPU_FEQ;
                                3'b001: ctrl.fp_ctrl.op = FPU_FLT;
                                3'b000: ctrl.fp_ctrl.op = FPU_FLE;
                                default: begin
                                    set_illegal(ctrl);
                                end
                            endcase
                        end
                        7'b1100000, 7'b1100001: begin
                            ctrl.reg_we = 1'b1;
                            ctrl.fp_ctrl.op = FPU_FCVT_F2I;
                            ctrl.fp_ctrl.uses_rs1 = 1'b1;
                            ctrl.fp_ctrl.int_fmt = fp_int_fmt_t'(instr[21:20]);
                            ctrl.fp_ctrl.writes_fflags = 1'b1;
                            if (instr[24:22] != 3'b0) begin
                                set_illegal(ctrl);
                            end
                        end
                        7'b1101000, 7'b1101001: begin
                            ctrl.fp_ctrl.reg_we = 1'b1;
                            ctrl.fp_ctrl.op = FPU_FCVT_I2F;
                            ctrl.fp_ctrl.int_fmt = fp_int_fmt_t'(instr[21:20]);
                            ctrl.fp_ctrl.writes_fflags = 1'b1;
                            if (instr[24:22] != 3'b0) begin
                                set_illegal(ctrl);
                            end
                        end
                        7'b0100000, 7'b0100001: begin
                            ctrl.fp_ctrl.reg_we = 1'b1;
                            ctrl.fp_ctrl.op = FPU_FCVT_F2F;
                            ctrl.fp_ctrl.uses_rs1 = 1'b1;
                            ctrl.fp_ctrl.src_fmt = instr[20] ? FP_FMT_D : FP_FMT_S;
                            ctrl.fp_ctrl.writes_fflags = 1'b1;
                            if (instr[24:21] != 4'b0 || ctrl.fp_ctrl.src_fmt == ctrl.fp_ctrl.fmt) begin
                                set_illegal(ctrl);
                            end
                        end
                        7'b1110000, 7'b1110001: begin
                            ctrl.fp_ctrl.uses_rs1 = 1'b1;
                            if (funct3 == 3'b000) begin
                                ctrl.reg_we = 1'b1;
                                ctrl.fp_ctrl.op = FPU_FMV_X_F;
                            end else if (funct3 == 3'b001) begin
                                ctrl.reg_we = 1'b1;
                                ctrl.fp_ctrl.op = FPU_FCLASS;
                            end else begin
                                set_illegal(ctrl);
                            end
                            if (instr[24:20] != 5'b0) begin
                                set_illegal(ctrl);
                            end
                        end
                        7'b1111000, 7'b1111001: begin
                            ctrl.fp_ctrl.reg_we = 1'b1;
                            ctrl.fp_ctrl.op = FPU_FMV_F_X;
                            if (funct3 != 3'b000 || instr[24:20] != 5'b0) begin
                                set_illegal(ctrl);
                            end
                        end
                        default: begin
                            set_illegal(ctrl);
                        end
                    endcase

                    if (!ctrl.is_illegal && ctrl.fp_ctrl.writes_fflags &&
                        ctrl.fp_ctrl.rm != 3'b111 && (ctrl.fp_ctrl.rm == 3'b101 || ctrl.fp_ctrl.rm == 3'b110)) begin
                        set_illegal(ctrl);
                    end
                end
            end

            7'b1101111: begin   // jal
                ctrl.reg_we = 1;
                ctrl.imm_type = IMM_J;
                ctrl.is_jal = 1;
            end

            7'b1100111: begin   // jalr
                ctrl.reg_we = 1;
                ctrl.imm_type = IMM_I;
                ctrl.is_jalr = 1;
            end

            7'b1100011: begin   // B-type 分支指令
                if (funct3 == 3'b000 || funct3 == 3'b001 || funct3[2]) begin
                    ctrl.imm_type = IMM_B;
                    ctrl.is_branch = 1;
                    ctrl.branch_type = branch_type_t'(funct3);
                end else begin
                    set_illegal(ctrl);
                end
            end

            7'b0001111: begin // FENCE/FENCE.I
                ctrl = '0;
            end

            7'b1110011: begin   // SYSTEM: CSR 指令
                unique case (funct3)
                    3'b001: begin // CSRRW
                        ctrl.reg_we = 1;
                        ctrl.csr_ctrl.valid = 1;
                        ctrl.csr_ctrl.we = 1;
                        ctrl.csr_ctrl.op = CSR_OP_W;
                    end
                    3'b010: begin // CSRRS
                        ctrl.reg_we = 1;
                        ctrl.csr_ctrl.valid = 1;
                        ctrl.csr_ctrl.we = (instr[19:15] != 5'b0);
                        ctrl.csr_ctrl.op = CSR_OP_S;
                    end
                    3'b011: begin // CSRRC
                        ctrl.reg_we = 1;
                        ctrl.csr_ctrl.valid = 1;
                        ctrl.csr_ctrl.we = (instr[19:15] != 5'b0);
                        ctrl.csr_ctrl.op = CSR_OP_C;
                    end
                    3'b101: begin // CSRRWI
                        ctrl.reg_we = 1;
                        ctrl.csr_ctrl.valid = 1;
                        ctrl.csr_ctrl.use_imm = 1;
                        ctrl.csr_ctrl.we = 1;
                        ctrl.csr_ctrl.op = CSR_OP_W;
                    end
                    3'b110: begin // CSRRSI
                        ctrl.reg_we = 1;
                        ctrl.csr_ctrl.valid = 1;
                        ctrl.csr_ctrl.use_imm = 1;
                        ctrl.csr_ctrl.we = (instr[19:15] != 5'b0);
                        ctrl.csr_ctrl.op = CSR_OP_S;
                    end
                    3'b111: begin // CSRRCI
                        ctrl.reg_we = 1;
                        ctrl.csr_ctrl.valid = 1;
                        ctrl.csr_ctrl.use_imm = 1;
                        ctrl.csr_ctrl.we = (instr[19:15] != 5'b0);
                        ctrl.csr_ctrl.op = CSR_OP_C;
                    end
                    default: begin
                        ctrl = '0;
                        if (instr == 32'h0000_0073) begin
                            ctrl.is_ecall = 1'b1;
                        end else if (instr == 32'h0010_0073) begin
                            ctrl = '0; // EBREAK: commit for difftest trap reporting.
                        end else if (instr == 32'h3020_0073) begin
                            ctrl.is_mret = 1'b1;
                        end else if (instr == 32'h1020_0073) begin
                            ctrl.is_sret = 1'b1;
                        end else if (instr == 32'h1200_0073) begin
                            ctrl = '0; // SFENCE.VMA
                        end else if (instr == 32'h1050_0073) begin
                            ctrl = '0; // WFI: treat as NOP in this single-hart simulator.
                        end else begin
                            ctrl.is_illegal = 1'b1;
                        end
                    end
                endcase
            end
            default: begin
                set_illegal(ctrl);
            end
        endcase
    end
endmodule
