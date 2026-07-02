# bonus — 额外测试程序

独立于 ready-to-run 的额外测试，覆盖 S-mode trap 委托、时钟中断和缺页异常处理。

## smode_trap_delegate/ — S-mode 异常委托

测试 M-mode 通过 `medeleg` 将 `ecall` 异常委托给 S-mode 处理。

**测试流程**：
1. M 模式配置 `mtvec` 和 `stvec`
2. 设置 `medeleg[9]`（委托 S-mode `ecall`）
3. 通过 `mret` 进入 S 模式
4. 执行 `ecall`，验证 trap 进入 `stvec` 而非 `mtvec`
5. S-mode handler 检查 `scause`/`sepc`/`sstatus`，修改 `sepc += 4`
6. `sret` 返回继续执行，输出通过信息

**文件**：
| 文件 | 说明 |
|------|------|
| `smode_trap_test.c` | 主测试逻辑 |
| `start.S` | 启动代码，设置栈和跳转到 C 入口 |
| `trap.S` | M/S-mode trap handler |
| `linker.ld` | 链接脚本 |
| `Makefile` | 构建规则 |

**运行**：
```bash
make -C bonus/smode_trap_delegate
make sim
./build/emu --no-diff -i ./bonus/smode_trap_delegate/smode_trap_test.bin
```

## lab6_timer_irq/ — 时钟中断

测试机器态时钟中断（MTI）的触发、handler 执行和返回路径。

**测试流程**：
1. 配置 `mtvec` 指向中断 handler
2. 设置 `mie.MTIE`（开启时钟中断）
3. 设置 `mstatus.MIE`（全局中断使能）
4. 通过 MMIO timer 设置 `mtimecmp` 触发周期性中断
5. handler 打印 `timer irq`，更新 `mtimecmp` 为下一次中断时间

**文件**：
| 文件 | 说明 |
|------|------|
| `timer_irq.c` | 主测试逻辑，配置 timer 和 CSR |
| `start.S` | 启动代码 |
| `trap.S` | M-mode 中断 handler |
| `linker.ld` | 链接脚本 |

## lab6_page_fault/ — 缺页异常

测试 Sv39 MMU 在不同访问类型下的 page fault 处理。

**测试流程**：
1. 开启 Sv39 分页，建立用户态页表映射
2. 通过 `mret` 进入 U 模式
3. 分别触发 instruction page fault（跳转到未映射地址执行）、load page fault（从未映射地址读取）、store page fault（向只读/未映射地址写入）
4. 验证 `scause` 区分 instruction(12)/load(13)/store(15) page fault
5. 验证 `stval` 记录正确的故障虚拟地址
6. handler 修复或跳过故障指令后 `sret` 返回

**文件**：
| 文件 | 说明 |
|------|------|
| `page_fault_test.c` | 主测试逻辑，包含页表构建、异常触发和验证 |
| `start.S` | 启动代码 |
| `trap.S` | M/S-mode trap handler |
| `linker.ld` | 链接脚本 |
