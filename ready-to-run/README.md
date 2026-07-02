# ready-to-run — 预编译测试程序

包含各实验阶段的 RISC-V 测试程序（汇编源码和预编译二进制）以及 NEMU 差分测试参考模型。

## 参考模型

| 文件 | 说明 |
|------|------|
| `riscv64-nemu-interpreter-so` | NEMU 解释器动态链接库（Linux），作为 Difftest 差分测试的参考模型 |
| `riscv64-nemu-interpreter-so-apple` | NEMU 解释器动态链接库（macOS） |

## 测试程序

### lab1/ — RV64I 基本指令

| 文件 | 说明 |
|------|------|
| `lab1-test.S` / `.bin` | Lab1 基础测试：加减、逻辑运算、移位、立即数等 RV64I 核心整数指令 |
| `lab1-extra-test.S` / `.bin` | Lab1 扩展测试：M 扩展乘除法指令（`mul`/`div`/`divu`/`rem`/`remu` 及 W 后缀），验证乘法器和除法器 |

对应的 `make` 目标：`make test-lab1` / `make test-lab1-extra`

### lab2/ — 流水线与冒险

| 文件 | 说明 |
|------|------|
| `lab2-test.S` / `.bin` | 流水线测试：包含 load-use 数据冒险、控制冒险（分支/jal/jalr）、结构冒险场景，验证 stall、flush 和转发逻辑 |

对应的 `make` 目标：`make test-lab2`

### lab3/ — 控制流

| 文件 | 说明 |
|------|------|
| `lab3-test.S` / `.bin` / `.elf` / `.coe` | 控制流基础测试：函数调用（`jal`/`jalr`）、条件分支、循环、栈操作。含完整启动代码（`_start`），初始化 sp 和 bss 段 |
| `lab3-extra-test.S` / `.bin` / `.elf` / `.coe` | 控制流扩展测试：更多分支模式、嵌套调用、边界条件。COE 文件供 Vivado 上板使用 |

对应的 `make` 目标：`make test-lab3` / `make test-lab3-extra`

### lab4/ — CSR 与异常

| 文件 | 说明 |
|------|------|
| `lab4-test.S` / `.bin` | CSR 和异常测试：CSR 读写（`csrrw`/`csrrs`/`csrrc` 及立即数变体）、`ecall` 异常进入和 `mret` 返回路径、`mstatus`/`mtvec`/`mepc`/`mcause` 等 M-mode CSR 的正确行为 |

对应的 `make` 目标：`make test-lab4`

### lab5/ — MMU 与页表

| 文件 | 说明 |
|------|------|
| `kernel.bin` / `.asm` / `.coe` | Sv39 MMU 测试内核：开启分页后的取指/load/store 通路、页表遍历、trap 返回地址翻译 |
| `bin2coe.py` | 将 `.bin` 文件转换为 Vivado COE 格式的脚本 |
| `lab5_yzy/kernel_bonus.bin` / `.asm` | S-mode + 巨页额外测试（"袁神测试"） |

对应的 `make` 目标：`make test-lab5` / `make test-lab5-extra`

### lab6/ — 系统调用与 S-mode

| 文件 | 说明 |
|------|------|
| `lab6-test.S` / `.bin` | 系统调用和 S-mode 测试：`ecall` 从 U/S 模式陷入 M 模式、S-mode trap 委托、用户态程序加载、`sret` 返回 |

对应的 `make` 目标：`make test-lab6`

### lab+/2/ — 分支预测性能基准

| 文件 | 说明 |
|------|------|
| `microbench-riscv64-nutshell.bin` | Microbench 性能测试集：包含 qsort、queen、bf（Brainf**k 解释器）、fib、sieve、15pz（A* 搜索）、dinic（最大流）、lzip、ssort（后缀排序）、md5 共 10 个 benchmark，用于评估分支预测器性能 |

对应的 `make` 目标：`make test-labplus-2`

### lab+/3/ — 原子指令

| 文件 | 说明 |
|------|------|
| `atomicity.S` / `.bin` | 原子指令测试：`LR.W`/`SC.W` 配对、`AMOSWAP.W`/`AMOADD.W`/`AMOXOR.W`/`AMOAND.W`/`AMOOR.W`/`AMOMIN.W`/`AMOMAX.W`/`AMOMINU.W`/`AMOMAXU.W`，验证原子性（单核下不被中断打断） |

对应的 `make` 目标：`make test-labplus-3`

### lab+/4/ — PMP 与特权级综合

| 文件 | 说明 |
|------|------|
| `all-test-privfull.bin` | 特权级综合测试：PMP 各模式（OFF/TOR/NA4/NAPOT）的 R/W/X 权限检查、S-mode/U-mode 访问控制、lock bit、PMP 与页表交互等 |

对应的 `make` 目标：`make test-labplus-4`

### labplus-b/ — B 扩展（位操作）

| 文件 | 说明 |
|------|------|
| `b-test.S` / `.bin` / `.elf` | B 扩展测试：覆盖 Zba（`sh1add`/`add.uw`/`slli.uw` 等）、Zbb（`andn`/`clz`/`ctz`/`cpop`/`min`/`max`/`sext.b`/`sext.h`/`zext.h`/`rol`/`ror`/`orc.b`/`rev8`）、Zbs（`bset`/`bclr`/`binv`/`bext`），以 `-march=rv64gc_zba_zbb_zbs` 编译 |

对应的 `make` 目标：`make test-labplus-b`

### labplus-c/ — C 扩展（压缩指令）

| 文件 | 说明 |
|------|------|
| `c-test.S` / `.bin` / `.elf` | RVC 压缩指令测试：覆盖整数压缩（`c.nop`/`c.li`/`c.lui`/`c.addi`/`c.addiw`/`c.addi16sp`/`c.addi4spn`/`c.lw`/`c.ld`/`c.lwsp`/`c.ldsp`/`c.sw`/`c.sd`/`c.swsp`/`c.sdsp`/`c.slli`/`c.srli`/`c.srai`/`c.andi`/`c.mv`/`c.add`/`c.sub`/`c.xor`/`c.or`/`c.and`/`c.addw`/`c.subw`/`c.j`/`c.jr`/`c.jalr`/`c.beqz`/`c.bnez`/`c.ebreak`）和双精度浮点压缩（`c.fld`/`c.fsd`/`c.fldsp`/`c.fsdsp`），以 `.option rvc` 编译 |

对应的 `make` 目标：`make test-labplus-c`

### labplus-fd/ — F/D 扩展（浮点）

| 文件 | 说明 |
|------|------|
| `fd-test.S` / `.bin` / `.elf` | 浮点测试：覆盖浮点访存（`flw`/`fld`/`fsw`/`fsd`）、NaN-boxing、基本运算（`fadd.s/d`/`fsub.s/d`/`fmul.s/d`/`fdiv.s/d`/`fsqrt.s/d`）、融合乘加（`fmadd`/`fmsub`/`fnmsub`/`fnmadd`）、符号注入（`fsgnj`/`fsgnjn`/`fsgnjx`）、min/max、比较（`feq`/`flt`/`fle`）、分类（`fclass`）、整数/浮点转换（`fcvt`/`fcvt.w`/`fcvt.wu`/`fcvt.l`/`fcvt.lu`）、位搬运（`fmv.x.w`/`fmv.w.x`）和 `fcsr` 读写 |

对应的 `make` 目标：`make test-labplus-fd`

### xv6/ — xv6-riscv 内核与文件系统

| 文件 | 说明 |
|------|------|
| `kernel.bin` | xv6-riscv 内核二进制 |
| `fs.img` | xv6-riscv 文件系统镜像 |

对应的 `make` 目标：`make run-xv6`
