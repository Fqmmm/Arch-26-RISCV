# 26-Arch RISC-V 处理器

一个用 SystemVerilog 实现的五级流水线 RISC-V 处理器，支持 RV64IMAFDCB 指令集、S-mode 特权级、Sv39 MMU、PMP，并能启动 xv6-riscv 操作系统。

## 功能特性

### 指令集扩展

- **RV64I** — 基本整数指令集
- **M** — 乘除法指令（mul、div、rem 及 W 后缀变体）
- **A** — 原子访存指令（LR.W、SC.W、AMO.W）
- **F/D** — 单/双精度浮点指令（通过 [CVFPU](https://github.com/openhwgroup/cvfpu) 实现）
- **C** — 16 位压缩指令（Zca + Zcd），在取指阶段解压为 32 位指令
- **B** — 位操作指令（Zba、Zbb、Zbs）：移位加法、计数、旋转、符号/零扩展、位提取/置位/清除/翻转、按位逻辑等

### 特权架构

- 支持机器模式（M-mode）和监管模式（S-mode）
- 完整 CSR 寄存器文件，包含 M-mode 和 S-mode 控制/状态寄存器
- 通过 `medeleg`/`mideleg` 实现异常和中断的 S-mode 委托
- `mret`/`sret` 特权级返回路径
- 支持时钟中断、软件中断和外部中断

### 内存子系统

- **Sv39 MMU** — 三级页表遍历，支持 1 GiB 和 2 MiB 巨页
- **PMP** — 物理内存保护，支持 TOR/NA4/NAPOT 地址匹配、R/W/X 权限检查和 lock 位
- 取指和数据通路使用 AXI 兼容总线接口

### 微架构

- 经典五级流水线：取指 → 译码 → 执行 → 访存 → 写回
- 动态分支预测器：含 BHT（2-bit 饱和计数器）、BTB 和 RAS
- 完整的数据转发与冒险检测
- 取指阶段压缩指令解码器

### 系统软件

启动 [xv6-riscv](https://github.com/mit-pdos/xv6-riscv) 并进入用户态 shell，展示端到端的 M→S→U 特权级切换、Sv39 分页、异常/中断处理及 MMIO 设备 I/O。

## 项目结构

```
.
├── vsrc/                   # CPU SystemVerilog 源码
│   ├── mycpu_top.sv        # 顶层 AXI 接口封装
│   ├── VTop.sv             # Core + 总线适配器
│   ├── SimTop.sv           # 仿真顶层
│   ├── include/            # 共享定义（类型、CSR、流水线信号）
│   ├── src/
│   │   ├── core.sv         # 五级流水线核心
│   │   ├── PipelineReg.sv  # 流水线寄存器
│   │   ├── Fetch/          # IF 阶段、分支预测器、解压器
│   │   ├── Decode/         # ID 阶段、寄存器文件、立即数生成
│   │   ├── Execute/        # EX 阶段、ALU、MDU、FPU、CSR、分支、异常
│   │   ├── Memory/         # MEM 阶段、load/store、原子指令
│   │   ├── WriteBack/      # WB 阶段
│   │   └── Hazard/         # 暂停、转发与冲刷控制
│   └── util/               # 总线适配器、MMU、仲裁器
├── difftest/               # Difftest 差分测试框架（已内置）
├── cvfpu/                  # CVFPU 浮点单元（submodule，未修改）
├── xv6-riscv/              # xv6-riscv 操作系统（submodule，有修改）
├── ready-to-run/           # 预编译测试程序和 NEMU 参考模型
├── bonus/                  # 额外测试程序（S-mode trap、时钟中断、缺页异常）
├── docs/                   # 实验文档与报告
├── verilate/               # Verilator 构建支持
└── Makefile                # 构建和测试目标
```

## 环境依赖

具体操作步骤可参考[这里](https://github.com/26-Arch/26-Arch/wiki/%E5%AE%9E%E9%AA%8C%E5%87%86%E5%A4%87)

### 操作系统

项目使用 Verilator 进行仿真，Verilator 没有 Windows 版本，需要 Linux 环境。推荐以下三种方案之一：

- **Windows + WSL**：在 Microsoft Store 安装 Ubuntu，参考 [WSL 安装教程](https://learn.microsoft.com/zh-cn/windows/wsl/setup/environment)
- **Linux 虚拟机**（VMware 等）
- **Linux 原生系统**

推荐 Ubuntu 20.04 或更高版本。安装后可配置 apt 源（[中科大](https://mirrors.ustc.edu.cn/help/ubuntu.html) 或 [清华](https://mirrors.tuna.tsinghua.edu.cn/help/ubuntu/)）以加速下载。

### 基础依赖

```bash
sudo apt update
sudo apt install git help2man perl python3 make autoconf g++ flex bison ccache libgoogle-perftools-dev numactl perl-doc
sudo apt install libsdl2-dev
sudo apt install libfl2  # 如果报错，可以忽略
sudo apt install libfl-dev  # 如果报错，可以忽略
sudo apt install zlib1g zlib1g-dev  # 如果报错，可以忽略
```

### Verilator

需要 **Verilator >= 4.200**，推荐从源码编译安装：

```bash
cd ~
git clone https://github.com/verilator/verilator.git #卡了可以换成https://gitlab.com/fudan-systa/verilator.git
cd verilator
git checkout v5.032
autoconf
./configure
make -j12  #如果这一步出现问题，改成make -j4或者直接make
sudo apt remove verilator #卸载已有的版本
sudo make uninstall
sudo make install
verilator --version  #查看verilator的版本
```

如报头文件 not found，参考 [官方安装指南](https://verilator.org/guide/latest/install.html#git-quick-install)。

### RISC-V GNU 工具链

用于编译测试程序和 xv6。Ubuntu 下可直接安装：

```bash
sudo apt install gcc-riscv64-unknown-elf
```

或从源码编译（[riscv-gnu-toolchain](https://github.com/riscv-collab/riscv-gnu-toolchain)），配置时指定 `--enable-multilib`。

### GTKWave（可选）

用于查看仿真波形图：

```bash
sudo apt install gtkwave
```

如果使用不带 GUI 的 WSL，可下载 [Windows 版 GTKWave](https://gitlab.com/fudan-systa/arch-2025/-/wikis/uploads/gtkwave.zip)，在 Windows 端双击 `.fst` 文件打开。

## 快速开始

```bash
# 克隆仓库并初始化子模块
git clone --recurse-submodules https://github.com/Fqmmm/Arch-26_RISCV.git
cd Arch-26-RISCV

# 构建并运行 lab1 测试
make test-lab1
```

## 运行测试

每个实验/特性对应一个 `make` 目标：

| 目标 | 说明 |
|------|------|
| `make test-lab1` | RV64I 基本整数指令 |
| `make test-lab1-extra` | M 扩展（乘除法） |
| `make test-lab2` | 流水线与冒险处理 |
| `make test-lab3` | 控制流与分支 |
| `make test-lab3-extra` | 额外控制流测试 |
| `make test-lab4` | CSR 与异常处理 |
| `make test-lab5` | Sv39 MMU 与页表 |
| `make test-lab5-extra` | S-mode + 巨页 |
| `make test-lab6` | S-mode trap 与系统调用 |
| `make test-labplus-b` | B 扩展（位操作） |
| `make test-labplus-c` | C 扩展（压缩指令） |
| `make test-labplus-fd` | F/D 扩展（浮点） |
| `make test-labplus-2` | 分支预测性能测试 |
| `make test-labplus-3` | A 扩展（原子指令） |
| `make test-labplus-4` | PMP + 特权级综合测试 |

### 测试原理

项目使用 [Difftest](https://github.com/OpenXiangShan/difftest) 差分测试框架。每次测试同时运行仿真的 CPU 和 NEMU（RISC-V 指令参考模拟器）执行同一程序。每条指令提交后，比对架构状态（PC、寄存器、CSR），不一致时立即报错。

- 带 `--diff` 参数的测试在差分模式下运行，与 NEMU 逐条比对
- 带 `--no-diff` 参数的测试独立运行，检查最终是否到达 `HIT GOOD TRAP`

### 运行 xv6

```bash
make run-xv6
```

构建并在仿真 CPU 上运行 xv6-riscv。出现 `$` 提示符后，可以输入 `ls`、`cat`、`echo` 等命令。

### xv6-riscv 适配

原版 xv6-riscv 面向 QEMU virt 机器，依赖 16550 UART、virtio-blk、PLIC 等外设。本项目将其适配到 difftest 仿真环境，主要修改如下：

**外设驱动**

- **磁盘**：用同步 MMIO 窗口（`0x10001000`）替代 virtio-blk，按 block 在 MMIO 窗口与 buffer cache 之间直接拷贝数据，仿真器通过 `mmap` 映射宿主 `fs.img` 并通过 DPI-C 暴露给 Verilog。
- **UART**：改为直接读写 MMIO 寄存器（TX 写 `0x40600004`，RX 轮询 `0x40600010`），不再依赖 16550 中断。

**构建和地址布局**

- 默认 ISA 改为 `rv64gc_zbb_zbs`，对个别不稳定模块（`fs.o`、`vm.o` 等）使用单独编译选项。
- UART 地址调整为 `0x40600000`，`VIRTIO0` 磁盘窗口设为 4 MiB 映射，`PHYSTOP` 调整为 32 MiB。
- 新增 `kernel/kernel.bin` 构建规则，生成适合 difftest 加载的二进制文件。

**多核与中断简化**

- 单 hart 运行，关闭 PLIC、timer 中断和多核同步逻辑（`plic.c`、`start.c` 中的多 hart 启动代码被简化）。
- spinlock 简化为单核下的无操作实现。

**修复与调试**

- 修复 `exec.c` 中参数字符串长度重复计算的问题。
- `console.c` 在等待输入时主动轮询 `uartintr()`，替代中断驱动模式。
- 保留部分启动阶段的调试打印，便于定位问题。

## 许可证

本项目使用 MIT 许可证，详见 [LICENSE](LICENSE)。

### 第三方组件

- [Difftest](https://github.com/OpenXiangShan/difftest) — Mulan PSL v2
- [CVFPU](https://github.com/openhwgroup/cvfpu) — Solderpad / Apache 2.0
- [xv6-riscv](https://github.com/mit-pdos/xv6-riscv) — MIT（有本地修改，见[上方说明](#xv6-riscv-适配)）

## 致谢

本项目为复旦大学计算机组成与体系结构（H）课程实验项目。
