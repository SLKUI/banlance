# 第三方声明与参考来源（THIRD_PARTY_NOTICES）

「衡 Banlance」**不包含任何第三方运行时代码**。全部 Swift、SwiftUI、C# 与脚本代码均为本项目自研，
仅通过公开的系统框架（IOKit / AppleSMC、IOPS / IOKit.ps、SwiftUI、AppKit、AppIntents、
System.Management、Win32）与公开的 SMC 键语义事实工作。

以下仓库仅在**设计调研与行为事实核对**阶段阅读，用于确认 SMC 键名、写入顺序、风险与许可证边界；
未复制其源代码、未链接其二进制、未随包分发其任何文件。

| 仓库 | 许可证 | 本项目参考的事实 | 是否包含其代码 |
|---|---|---|---|
| [exelban/stats](https://github.com/exelban/stats) | MIT | 传感器键名与读数方式、风扇转速读取、功耗采样思路 | 否 |
| [zackelia/bclm](https://github.com/zackelia/bclm) | MIT | Intel `BCLM` 持久化充电上限键语义 | 否 |
| [actuallymentor/battery](https://github.com/actuallymentor/battery) | MIT | `smctl` 的 SMC 键操作方式与充电键调研 | 否 |
| [mhaeuser/Battery-Toolkit](https://github.com/mhaeuser/Battery-Toolkit) | BSD-3-Clause | Intel/Apple Silicon 充电键差异（已归档项目，仅作事实核对） | 否 |
| [hholtmann/smcFanControl](https://github.com/hholtmann/smcFanControl) | GPL-2.0 | 仅核对「风扇手动控制需要哪些键」这一行为事实；**未复制任何代码**，因此本项目不承担 GPL 传染义务 | 否 |
| [mae1an/brise](https://github.com/mae1an/brise) | MIT | Apple Silicon 分系统版本策略（`CH0B/CH0C`、`CHWA`、macOS 26.4+、macOS 27+ 组合方案）的公开事实线索 | 否 |
| [idevtim/chillmac](https://github.com/idevtim/chillmac) | MIT | 温度曲线调速与守护进程架构的调研对照（未能确认原始归属时按公开仓库为准） | 否 |
| [venkateshguggilla/fanctl-macos](https://github.com/venkateshguggilla/fanctl-macos) | MIT | T2 / Apple Silicon 风扇 `F%dMd` + `F%dTg` 写入顺序与 `Ftst` 解锁线索 | 否 |
| [tatsuikeda/mac-fan-assist](https://github.com/tatsuikeda/mac-fan-assist) | MIT | 同上，T2 风扇强制/恢复语义的事实交叉验证 | 否 |

## 关键结论

1. `hholtmann/smcFanControl` 为 GPL-2.0：本项目**没有**复制、改写或分发其代码，仅把
   「Intel 机型需要 `FS!` 掩码 + `F%dMd` + `F%dTg`」当作硬件行为事实独立实现。
2. 其余仓库为 MIT / BSD-3-Clause，即便只参考事实也不存在许可证障碍；仍在本文件逐一列明来源。
3. 应用内「关于 → 开源与许可」展示本声明与 `LICENSE`。
4. 若未来引入任何第三方组件，必须在此文件登记名称、版本、许可证与分发文件。

## 本项目许可

本项目以 **MIT License** 发布，全文见仓库根目录 `LICENSE`。
