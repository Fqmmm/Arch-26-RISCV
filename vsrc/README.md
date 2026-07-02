# vsrc — CPU 源码

五级流水线 RISC-V 处理器的 SystemVerilog 实现，包含取指、译码、执行、访存、写回五个阶段，支持 RV64IMAFDCB 指令集、S-mode 特权级、Sv39 MMU 和 PMP。

## 顶层模块

| 文件 | 说明 |
|------|------|
| `mycpu_top.sv` | 最顶层封装，将 `VTop` 的 CBus 接口适配为 AXI 兼容接口 |
| `VTop.sv` | 仿真验证顶层，实例化 `core`、取指/数据总线转换器、CBus 仲裁器和 RAM 仿真模块 |
| `SimTop.sv` | Verilator 仿真顶层，连接 `core` + IBus/DBus → CBus 转换 + CBusArbiter + RAMHelper2，并提供 UART IO 和性能/日志接口 |

## include/ — 共享定义

| 文件 | 说明 |
|------|------|
| `common.sv` | 基础类型定义（`u8`–`u128`）、总线接口（`ibus_req_t/resp_t`、`dbus_req_t/resp_t`、`cbus_req_t/resp_t`）、页表/MMU 故障结构体、参数常量（XLEN=64、复位 PC=`0x8000_0000` 等） |
| `config.sv` | 可配置参数包（`AXI_BURST_NUM` 等） |
| `pipeline.sv` | 流水线控制信号定义：ALU op 枚举（含 B 扩展）、MDU op、立即数类型、转发控制、分支类型、CSR op、浮点 op/fmt、原子 op、memory size、控制信号打包（`ctrl_t`）、流水线寄存器打包（`if_id_t`、`id_ex_t`、`ex_mem_t`、`mem_wb_t`）、冒险控制（`hazard_ctrl_t`）等 |
| `csr.sv` | CSR 地址宏定义和 `csr_state_t` 结构体，包含完整 M-mode 和 S-mode CSR（`mstatus`、`mtvec`、`mepc`、`mcause`、`mtval`、`mie/mip`、`stvec`、`sepc`、`scause`、`stval`、`sscratch`、`sie/sip`、`satp`、`medeleg`、`mideleg`、`pmpaddr0/cfg0`、`fflags`、`frm`、`fcsr` 等） |
| `csr_yzy.sv` | 袁神测试用 CSR 定义（可选） |

## src/ — 流水线核心

### core.sv

实例化所有流水段寄存器、功能单元和冒险控制模块，连接各段之间的数据通

路信号、转发路径、跳转重定向和分支预测更新。

### PipelineReg.sv

带 stall 和 flush 的通用流水线寄存器，参数化类型 `T`，依次串联组成 IF/ID → ID/EX → EX/MEM → MEM/WB。

### Fetch/ — 取指阶段

| 文件 | 说明 |
|------|------|
| `Fetch.sv` | 取指阶段：向 IBus 发起读请求，处理 16/32-bit 指令边界（含跨 word 拼接），接收跳转重定向和分支预测结果，输出 `if_id_t` 到译码阶段。状态机：`FETCHING` → `NEED_SECOND`（跨 word 场景） |
| `BranchPredictor.sv` | 动态分支预测器：含 BHT（2-bit 饱和计数器，8-bit 索引）、BTB（tag + target）和 RAS（8 深度返回地址栈）。识别 `jal`/`jalr`/条件分支/`ret`，在取指阶段给出 `pred_taken`、`pred_target` 和 `pred_valid` |
| `Decompressor.sv` | RVC 压缩指令解压器：16-bit 压缩指令 → 32-bit 等价指令。支持 `Zca`（整数压缩）和 `Zcd`（双精度浮点压缩）。非法指令或未实现 quadrant 会标记 `illegal` |

### Decode/ — 译码阶段

| 文件 | 说明 |
|------|------|
| `Decode.sv` | 译码阶段顶层：从 `if_id_in` 读取指令，连接 Control/ImmGen/RegFile/FRegFile，填充 `id_ex_t` 输出 |
| `Control.sv` | 主译码逻辑：根据 opcode、funct3、funct7 生成 `ctrl_t` 控制信号，覆盖 RV64I/M/A/F/D/C/B 全部指令。识别非法指令（含原子指令的非法 `funct5`、浮点指令的非法 `fmt`） |
| `ImmGen.sv` | 立即数生成器：支持 I/S/B/U/J 五种立即数格式 |
| `RegFile.sv` | 整数寄存器文件：32×64-bit，`x0` 硬连线为 0。写回端口接受 `regs_nxt` 数组更新 |
| `FRegFile.sv` | 浮点寄存器文件：32×64-bit。单精度写入时自动 NaN-boxing（高 32-bit 置 1） |

### Execute/ — 执行阶段

| 文件 | 说明 |
|------|------|
| `Execute.sv` | 执行阶段顶层：连接 ALU/MDU、FPU、分支/跳转单元、CSR、异常/中断/trap 处理。接收转发数据，输出 `ex_mem_t` 和跳转/重定向信号 |
| `CsrFile.sv` | CSR 寄存器文件：实现全部 M/S-mode CSR 的读写与 trap 时自动更新。处理 `mret`/`sret` 特权级返回、`medeleg`/`mideleg` 异常委托、`fflags` 累积。`sstatus`/`sie`/`sip` 作为 `mstatus`/`mie`/`mip` 的受限视图 |

#### Arithmetic/ — 运算单元

| 文件 | 说明 |
|------|------|
| `ALU.sv` | 算术逻辑单元：支持基础运算（ADD/SUB/XOR/OR/AND/SLL/SRL/SRA/SLT/SLTU）和 B 扩展全部位操作（移位加法、andn/orn/xnor、clz/ctz/cpop、min/max、sext/zext、rol/ror、orc.b/rev8、bset/bclr/binv/bext） |
| `MDU.sv` | 乘除法单元顶层：实例化 `Multiplier` 和 `Divider`，根据 `mdu_op_t` 选择结果。mul/mulw 使用乘法器，div/rem 使用除法器 |
| `Multiplier.sv` | 乘法器：单周期组合逻辑实现 64×64→64（mul）和 32×32→64（mulw） |
| `Divider.sv` | 除法器：多周期实现，支持有符号和无符号除法/取余。`busy` 时暂停流水线 |
| `FpuCvfpu.sv` | 浮点单元：实例化 CVFPU `fpnew_top`（`RV64D` 特性集），支持 F/D 扩展全部运算（add/sub/mul/div/sqrt/fma/sgnj/minmax/cmp/classify/f2i/i2f/f2f），位搬运指令（fmv.x.w/fmv.w.x 等）直接处理 |

#### ControlFlow/ — 控制流

| 文件 | 说明 |
|------|------|
| `BranchUnit.sv` | 分支判定：根据 `branch_type_t` 和操作数计算分支方向和目标地址 |
| `JumpUnit.sv` | 跳转单元：处理 `jal`/`jalr` 的目标计算和返回地址写入 |
| `BranchPredictorUpdate.sv` | 预测器训练：根据 EX 阶段真实的控制流结果（方向、目标、是否为 call/ret）生成 `BranchPredictor` 的更新信号 |

#### Trap/ — 异常与中断

| 文件 | 说明 |
|------|------|
| `AsyncTrapSync.sv` | 异步中断同步器：将 `trint`/`swint`/`exint` 同步到时钟沿 |
| `InterruptFrontEnd.sv` | 中断前端：根据 `mie`/`mip`/`sie`/`sip` 和当前特权级判断是否触发中断（M/S-mode timer/software/external），输出 `cause` 和 `is_interrupt` |
| `ExceptionUnit.sv` | 异常检测：判断指令地址未对齐、非法指令、断点、`ecall`、load/store/instruction page fault、PMP access fault 等异常类型 |
| `TrapUnit.sv` | Trap 汇总：综合异常和中断，决定最终跳转目标（`mtvec`/`stvec`）、`cause`、`tval` 和委托路径 |

### Memory/ — 访存阶段

| 文件 | 说明 |
|------|------|
| `Memory.sv` | 访存阶段：处理 load/store/AMO 指令。load 支持 lb/lh/lw/ld/lbu/lhu/lwu 及浮点 flw/fld；store 支持 sb/sh/sw/sd 及浮点 fsw/fsd。原子指令（LR.W/SC.W/AMO.W）采用两阶段读-改-写流程，维护 reservation set，`atomic_mem_busy` 期间屏蔽异步 trap |

### WriteBack/ — 写回阶段

| 文件 | 说明 |
|------|------|
| `WriteBack.sv` | 写回阶段：从 `mem_wb_in` 提取 `wb_data`、`wb_addr` 和 `reg_we`，写入寄存器文件（整数和浮点） |

### Hazard/ — 冒险处理

| 文件 | 说明 |
|------|------|
| `StallUnit.sv` | 暂停控制：检测 load-use 冒险（包括浮点和原子指令）、MDU busy、FPU busy 和 MEM busy，生成各级 stall 信号 |
| `ForwardingUnit.sv` | 转发控制：检测 EX/MEM/WB 阶段的 RAW 数据冒险，为 ALU 的 `rs1`、`rs2`、`frs1`、`frs2`、`frs3` 生成 `forward_t` 转发选择信号 |
| `HazardUnit.sv` | 综合冒险控制：汇总 Stall 和 Forwarding 结果，生成最终的 `hazard_ctrl_t`（含各级 flush 和 stall），处理跳转/异常/trap 引发的流水线冲刷 |

## util/ — 总线与存储辅助模块

| 文件 | 说明 |
|------|------|
| `MMU.sv` | Sv39 内存管理单元：三级页表遍历（支持 1 GiB/2 MiB 巨页）、PMP 地址匹配和权限检查（TOR/NA4/NAPOT、R/W/X、lock bit）。检查位包括 instruction/load/store page fault 和 access fault，覆盖取指、load/store 和页表遍历访问 |
| `IBusToCBus.sv` | 取指总线适配器：将 core 的 `ibus_req_t` 转换为 `cbus_req_t` |
| `DBusToCBus.sv` | 数据总线适配器：将 core 的 `dbus_req_t` 转换为 `cbus_req_t` |
| `CBusArbiter.sv` | CBus 仲裁器：对取指和数据两个 CBus 请求进行仲裁，内含 MMU，在访存路径中进行地址翻译和 PMP 检查，输出 `skip` 和 `mmu_fault` |
| `CBusMultiplexer.sv` | CBus 多路复用器：合并多个 CBus 请求 |
| `CBusToAXI.sv` | CBus → AXI 转换：将 CBus 接口转换为标准 AXI4 接口 |
| `SimpleArbiter.sv` | 简单仲裁器：固定优先级仲裁 |

## 设计说明

### 流水线

经典五级流水线（IF → ID → EX → MEM → WB），各段之间通过参数化的 `PipelineReg` 寄存器隔离。流水线支持 stall（暂停，如等待 load 数据或 MDU/FPU 完成）和 flush（冲刷，如分支预测失败或 trap）。

### 数据转发

`ForwardingUnit` 检测 RAW 冒险并将 EX/MEM 或 MEM/WB 的结果转发到 EX 阶段的 ALU 输入，避免不必要的 stall。转发覆盖整数和浮点操作数。

### 分支预测

`BranchPredictor` 在取指阶段给出预测方向和目标。BHT 使用 8-bit PC 索引的 2-bit 饱和计数器，BTB 缓存最近跳转的目标地址，RAS 预测函数返回。EX 阶段通过 `BranchPredictorUpdate` 将真实结果反馈给预测器。预测失败时冲刷流水线，从正确目标重新取指。

### SV39 虚拟内存

`MMU` 模块实现 RISC-V Sv39 三级页表遍历。PTE 检查包括 V/R/W/X/U 位、A/D 位处理、巨页对齐和权限继承。地址翻译失败的异常（page fault）和 PMP 权限不足的异常（access fault）都会通过 trap 路径上报。

### 异常与中断

同步异常（指令非法、未对齐、ecall/ebreak、page fault 等）在 EX 阶段检测；异步中断（timer/software/external）通过 `InterruptFrontEnd` 在每个周期判断。`TrapUnit` 综合两类 trap，根据 `medeleg`/`mideleg` 决定进入 M-mode 或 S-mode handler。

### RVC 解压

压缩指令在取指阶段通过 `Decompressor` 展开为 32-bit 等价指令，后端（译码/执行/访存/写回）无需感知压缩格式。取指逻辑根据指令低两位判断 16/32-bit 长度，并处理半字 PC 对齐和跨 word 拼接。
