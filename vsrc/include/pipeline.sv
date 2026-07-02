`ifndef PIPELINE_SV
`define PIPELINE_SV
`ifdef VERILATOR
`include "include/common.sv"
`endif

package pipeline;
    import common::*;

    // ALU 控制信号
    typedef enum logic [5:0] {
        ALU_ADD      = 6'b00_0000, // 加法
        ALU_SUB      = 6'b00_1000, // 减法
        ALU_XOR      = 6'b00_0100, // 异或
        ALU_OR       = 6'b00_0110, // 或
        ALU_AND      = 6'b00_0111, // 与
        ALU_SLL      = 6'b00_0001, // 左移
        ALU_SRL      = 6'b00_0101, // 逻辑右移
        ALU_SRA      = 6'b00_1101, // 算术右移
        ALU_SLT      = 6'b00_0010, // 有符号比较
        ALU_SLTU     = 6'b00_0011, // 无符号比较
        ALU_SH1ADD   = 6'b01_0000,
        ALU_SH2ADD   = 6'b01_0001,
        ALU_SH3ADD   = 6'b01_0010,
        ALU_ADD_UW   = 6'b01_0011,
        ALU_SH1ADD_UW= 6'b01_0100,
        ALU_SH2ADD_UW= 6'b01_0101,
        ALU_SH3ADD_UW= 6'b01_0110,
        ALU_SLLI_UW  = 6'b01_0111,
        ALU_ANDN     = 6'b01_1000,
        ALU_ORN      = 6'b01_1001,
        ALU_XNOR     = 6'b01_1010,
        ALU_CLZ      = 6'b01_1011,
        ALU_CTZ      = 6'b01_1100,
        ALU_CPOP     = 6'b01_1101,
        ALU_MIN      = 6'b01_1110,
        ALU_MAX      = 6'b01_1111,
        ALU_MINU     = 6'b10_0000,
        ALU_MAXU     = 6'b10_0001,
        ALU_SEXT_B   = 6'b10_0010,
        ALU_SEXT_H   = 6'b10_0011,
        ALU_ZEXT_H   = 6'b10_0100,
        ALU_ROL      = 6'b10_0101,
        ALU_ROR      = 6'b10_0110,
        ALU_ORC_B    = 6'b10_0111,
        ALU_REV8     = 6'b10_1000,
        ALU_BSET     = 6'b10_1001,
        ALU_BCLR     = 6'b10_1010,
        ALU_BINV     = 6'b10_1011,
        ALU_BEXT     = 6'b10_1100
    } alu_op_t;

    // MDU 控制信号
    typedef enum logic [2:0] {
        MDU_MUL    = 3'b000,    // 低位乘法：rd = (a * b)[31:0]
        MDU_DIV    = 3'b100,    // signed 除法
        MDU_DIVU   = 3'b101,    // unsigned 除法
        MDU_REM    = 3'b110,    // signed 取余数：rd = (signed)a % (signed)b
        MDU_REMU   = 3'b111     // unsigned 取余数
    } mdu_op_t;

    // 立即数类型（取决于指令类型）
    typedef enum logic [2:0] {
        IMM_I,  // I型指令的立即数
        IMM_S,  // S型指令的立即数
        IMM_B,  // B型指令的立即数
        IMM_U,  // U型指令的立即数
        IMM_J   // J型指令的立即数
    } imm_type_t;

    // 转发控制信号
    typedef enum logic [1:0] {
        FORWARD_NONE = 2'b00,   // 不转发
        FORWARD_MEM  = 2'b01,   // 来自 MEM/WB 阶段
        FORWARD_EX   = 2'b10    // 来自 EX/MEM 阶段
    } forward_t;

    // 分支类型枚举
    typedef enum logic [2:0] {
        BRANCH_BEQ   = 3'b000,   // beq:  rs1 == rs2
        BRANCH_BNE   = 3'b001,   // bne:  rs1 != rs2
        BRANCH_BLT   = 3'b100,   // blt:  rs1 < rs2 (signed)
        BRANCH_BGE   = 3'b101,   // bge:  rs1 >= rs2 (signed)
        BRANCH_BLTU  = 3'b110,   // bltu: rs1 < rs2 (unsigned)
        BRANCH_BGEU  = 3'b111    // bgeu: rs1 >= rs2 (unsigned)
    } branch_type_t;

    // CSR 指令操作类型
    typedef enum logic [1:0] {
        CSR_OP_W = 2'b00,  // CSRRW/CSRRWI
        CSR_OP_S = 2'b01,  // CSRRS/CSRRSI
        CSR_OP_C = 2'b10   // CSRRC/CSRRCI
    } csr_op_t;

    typedef struct packed {
        logic    valid;
        logic    we;
        logic    use_imm;
        csr_op_t op;
    } csr_ctrl_t;

    typedef enum logic [4:0] {
        AMO_ADD  = 5'b00000,
        AMO_SWAP = 5'b00001,
        AMO_LR   = 5'b00010,
        AMO_SC   = 5'b00011,
        AMO_XOR  = 5'b00100,
        AMO_OR   = 5'b01000,
        AMO_AND  = 5'b01100,
        AMO_MIN  = 5'b10000,
        AMO_MAX  = 5'b10100,
        AMO_MINU = 5'b11000,
        AMO_MAXU = 5'b11100
    } atomic_op_t;

    typedef enum logic [4:0] {
        FPU_NONE,
        FPU_FADD,
        FPU_FSUB,
        FPU_FMUL,
        FPU_FDIV,
        FPU_FSQRT,
        FPU_FMADD,
        FPU_FMSUB,
        FPU_FNMSUB,
        FPU_FNMADD,
        FPU_FSGNJ,
        FPU_FSGNJN,
        FPU_FSGNJX,
        FPU_FMIN,
        FPU_FMAX,
        FPU_FEQ,
        FPU_FLT,
        FPU_FLE,
        FPU_FCLASS,
        FPU_FCVT_F2I,
        FPU_FCVT_I2F,
        FPU_FCVT_F2F,
        FPU_FMV_X_F,
        FPU_FMV_F_X
    } fp_op_t;

    typedef enum logic [0:0] {
        FP_FMT_S = 1'b0,
        FP_FMT_D = 1'b1
    } fp_fmt_t;

    typedef enum logic [1:0] {
        FP_INT_W  = 2'b00,
        FP_INT_WU = 2'b01,
        FP_INT_L  = 2'b10,
        FP_INT_LU = 2'b11
    } fp_int_fmt_t;

    typedef struct packed {
        u12 addr;
        u64 rs1_data;
        u5  uimm;
    } csr_data_t;

    typedef struct packed {
        logic        valid;
        fp_op_t      op;
        fp_fmt_t     fmt;
        fp_fmt_t     src_fmt;
        fp_int_fmt_t int_fmt;
        logic        reg_we;
        logic        load;
        logic        store;
        logic        uses_rs1;
        logic        uses_rs2;
        logic        uses_rs3;
        logic        writes_fflags;
        u3           rm;
    } fp_ctrl_t;

    // CSR 状态快照（用于模块间打包传递）
    typedef struct packed {
        u64 mstatus;
        u64 mtvec;
        u64 mip;
        u64 mie;
        u64 mscratch;
        u64 mcause;
        u64 mtval;
        u64 mepc;
        u64 mcycle;
        u64 mhartid;
        u5  fflags;
        u3  frm;
        u64 satp;
        u64 stvec;
        u64 sstatus;
        u64 sscratch;
        u64 sepc;
        u64 scause;
        u64 stval;
        u64 sie;
        u64 sip;
        u64 pmpaddr0;
        u64 pmpcfg0;
        u64 medeleg;
        u64 mideleg;
        u2  priv_mode;
    } csr_state_t;

    // 所有控制信号
    typedef struct packed {
        logic       reg_we;     // 寄存器写使能
        logic       alu_src_b;  // 0: rs2, 1: imm
        alu_op_t    alu_ctrl;   // ALU 控制信号
        logic       is_word;    // 是否为 32-bit 操作，例如 addw, subw
        logic       is_mdu;     // 是否为 MDU 操作
        mdu_op_t    mdu_ctrl;   // MDU 控制信号
        imm_type_t  imm_type;   // 立即数生成类型
        logic       mem_we;     // 存储器写使能
        logic       mem_re;     // 存储器读使能
        msize_t     mem_size;   // 访存宽度（1/2/4/8字节）
        logic       mem_unsigned; // 仅 load 生效：1=零扩展，0=符号扩展
        logic       is_lui;     // 是否为LUI指令
        logic       is_auipc;   // 是否为auipc指令
        logic       is_jal;     // 是否为jal指令
        logic       is_jalr;    // 是否为jalr指令
        logic       is_branch;  // 是否为分支指令
        branch_type_t branch_type;
        csr_ctrl_t  csr_ctrl;
        logic       is_ecall;    // 是否为 ECALL
        logic       is_mret;     // 是否为 MRET
        logic       is_sret;     // 是否为 SRET
        logic       is_illegal;  // 是否为非法指令异常
        logic       is_atomic;   // RV64A 32-bit atomic instruction
        atomic_op_t atomic_op;
        fp_ctrl_t   fp_ctrl;
    } ctrl_t;

    // 流水线冒险控制信号（统一封装）
    typedef struct packed {
        logic stall_IF;
        logic stall_ID;
        logic stall_EX;
        logic stall_MEM;
        logic flush_IF;     // 新增：flush IF/ID 寄存器
        logic flush_ID;
        logic flush_EX;
        logic flush_MEM;
    } hazard_ctrl_t;

    // 异步 trap 信号的流水传递
    typedef struct packed {
        logic raw;
        logic raw_is_interrupt;
        u64   raw_pc;
        u64   raw_cause;
        u64   raw_tval;
        logic trap_valid;
        logic is_interrupt;
        u64   trap_pc;
        u64   trap_cause;
        u64   trap_tval;
    } async_trap_t;

    // 寄存器定义
    // IF/ID
    typedef struct packed {
        logic       valid;      // valid=1: 有效指令，valid=0: 气泡/flush
        u64         pc;
        u32         instr;
        u32         raw_instr;
        logic [2:0] instr_len;
        logic       is_rvc;
        logic       pred_taken;
        u64         pred_target;
        logic       pred_valid;
        logic       hit_ras;
    } if_id_t;

    // ID/Ex
    typedef struct packed {
        logic       valid;
        u64         pc;
        u32         instr;
        u32         raw_instr;
        logic [2:0] instr_len;
        logic       is_rvc;
        u64         rs1_data;
        u64         rs2_data;
        u64         frs1_data;
        u64         frs2_data;
        u64         frs3_data;
        u64         imm;
        u5          rs1_addr;
        u5          rs2_addr;
        u5          rs3_addr;
        u5          rd_addr;
        u12         csr_addr;
        u5          csr_uimm;
        ctrl_t      ctrl;
        logic       pred_taken;
        u64         pred_target;
        logic       pred_valid;
        logic       hit_ras;
    } id_ex_t;

    // Ex/Mem
    typedef struct packed {
        logic       valid;
        u64         pc;
        u32         instr;
        u32         raw_instr;
        logic [2:0] instr_len;
        logic       is_rvc;
        u64         exe_result;
        u64         rs2_data;   // store指令的写入数据，这里先留着
        u64         frs2_data;
        u64         fp_result;
        u5          fp_rd_addr;
        u5          fp_fflags;
        u5          rd_addr;
        ctrl_t      ctrl;
    } ex_mem_t;

    // Mem/Wb
    typedef struct packed {
        logic       valid;
        u64         pc;
        u32         instr;
        u32         raw_instr;
        logic       is_rvc;
        u64         wb_data;
        u5          wb_addr;
        logic       reg_we;
        u64         fp_wb_data;
        u5          fp_wb_addr;
        logic       fp_reg_we;
        u5          fp_fflags;
        logic       fp_fflags_we;
        u64         mem_addr;   // 内存地址（用于 Difftest skip）
        logic       difftest_skip; // MMU 页表 walk 期间跳过比对
        ctrl_t      ctrl;
    } mem_wb_t;

endpackage
`endif
