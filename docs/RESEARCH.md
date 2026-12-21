# 基座调研与选型结论

> 目标：在动手写「衡 Banlance」之前，先确认同类开源项目的许可证边界、可借鉴的行为事实，以及自研的范围。

## 1. 调研结论（先说结果）

1. **不做 fork，全部自研。** 现有开源项目普遍是「单一能力工具」（只管充电、只管风扇或只是监控），
   没有任何一个能同时覆盖本项目的充电 + 散热 + 安全兜底 + 精致 UI 需求；且部分关键项目许可证不兼容。
2. **不引入任何第三方运行时代码。** 全部 Swift / SwiftUI / C# 源码为自研，项目以 MIT 发布。
3. **只参考行为事实，不复制代码。** 重点核对三类 SMC 事实：
   - 充电键：`BCLM`、`CH0B/CH0C`、`CHWA`、`CH0I`、`ACEN` 在不同芯片与 macOS 版本的语义；
   - 风扇键：`FS!` 掩码、`F%dMd`、`F%dTg`、`Ftst` 的写入顺序与恢复方式；
   - 读数键：温度、风扇转速、电池健康/循环/温度/功率分流。
4. **许可证红线**：`hholtmann/smcFanControl` 为 GPL-2.0。本项目不复制其任何代码，只使用
   "Intel 风扇需 `FS!`+`F%dMd`+`F%dTg`" 这一硬件行为事实，自行设计实现，因此不构成衍生作品。
5. **选型陷阱已规避**：网络上有多个同名/改名仓库（如 Brise、ChillMac），已核实正确归属为
   `mae1an/brise` 与 `idevtim/chillmac`；`Battery-Toolkit` 已归档。

## 2. 候选项目逐一核对

| 项目 | 许可证 | 定位 | 可借鉴的事实 | 不采用的原因 |
|---|---|---|---|---|
| exelban/stats | MIT | 系统监控 | 传感器键名、风扇转速读取、功耗展示 | 只管监控，不提供稳定写 SMC 的 Helper 与散热策略 |
| zackelia/bclm | MIT | Intel 充电上限 | `BCLM` 持久化上限键；macOS 15+ 可能拒绝写入 | 仅 Intel、仅充电、无 UI/兜底 |
| actuallymentor/battery (smctl) | MIT | 充电 CLI | `BCLM`/`CHWA` 等键的操作方式 | CLI 形态，无散热、无守护与自动恢复 |
| mhaeuser/Battery-Toolkit | BSD-3-Clause | Intel/AS 充电控制 | 两代芯片的充电键差异 | 已归档，不再维护 |
| hholtmann/smcFanControl | **GPL-2.0** | Intel 风扇控制 | 仅核对"需要哪些键"的行为事实 | 许可证不兼容，**零代码复制** |
| mae1an/brise | MIT | Apple Silicon 充电控制 | 分系统版本策略、`CHWA` 与 `CH0B/CH0C` | 仅 Apple Silicon、仅充电 |
| idevtim/chillmac | MIT | 风扇曲线 | 温度曲线调速、守护进程结构参考 | 单一能力，无充电管理与统一安全模型 |
| venkateshguggilla/fanctl-macos | MIT | 风扇控制 | T2 / AS 的 `F%dMd`+`F%dTg` 写入顺序 | 小型工具，无兜底与看门狗 |
| tatsuikeda/mac-fan-assist | MIT | 风扇辅助 | 与上条交叉验证 T2 语义 | 同上 |

## 3. 选型结论如何落到本项目

| 需求 | 选型决定 |
|---|---|
| 语言与 UI | Swift + SwiftUI，macOS 13+，Swift 5 语言模式；不依赖任何第三方包 |
| 唯一写入进程 | 自研 `Banlanced` 特权 Helper（LaunchDaemon，root 运行），白名单命令 + 参数校验 + 管理员授权安装 |
| 进程通信 | Unix 域套接字 `/var/run/banlance.sock`（0660 root:admin）+ 随机令牌（0640 root:admin） |
| SMC 访问 | 直接 IOKit `AppleSMC`，80 字节定长缓冲 + 显式字节偏移，禁止嵌套结构体 |
| 充电策略 | Intel 走 `BCLM`（无 `CH0B` 时用 BCLM 压到当前电量等效停充）；Apple Silicon 按系统版本分策略；全部写入回读校验 |
| 散热策略 | 预设 + 可编辑温度曲线；`F%dMd`/`F%dTg`（+ `FS!` 读-改-写、`Ftst` 解锁）；守护进程 2.5s tick 重算 |
| 安全兜底 | 强制优先级高于用户设置：95°C 全速、≥85°C ≥70%、心跳看门狗 45s、写入失败回滚、退出/崩溃/卸载恢复默认 |
| 更新检查 | 无内置公开更新源时明确显示「未配置」；有源时校验 SHA-256 与代码签名 |
| Windows 版 | WPF + C# 独立源码，能力探测按品牌降级；本机无 Windows 环境，仅交付源码与脚本 |

## 4. 关键硬件事实（本机实测补充）

在本机 **MacBookPro16,1（Intel i9-9880H，T2，macOS 26.7.3）** 上只读探测得到：

- SMC 共 1164 个键、50 个温度键；
- 电池键：`BCLM` 存在（ui8），`ACEN` 存在，`CH0B/CH0C/CH0I/CHWA/CHIE/BFCL` **均不存在**；
- 风扇：2 把，`F0Md/F0Tg/F0Ac` 与 `F1Md/F1Tg/F1Ac` 存在，**无 `FS!`、无 `Ftst`**；
  T2 的实际控制方式为写 `F%dMd=1` + `F%dTg=目标转速`，恢复写 `F%dMd=0`。

这一实测直接决定了 `FanWriter` / `ChargeWriter` 的探测分支：能力以**运行时探测**为准，不靠机型白名单硬编码。
