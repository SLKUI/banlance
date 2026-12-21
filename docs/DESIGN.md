# 设计说明与安全模型

## 1. 总体架构

```
┌────────────────────────────┐        Unix 域套接字 /var/run/banlance.sock (0660 root:admin)
│  Banlance.app（SwiftUI）    │        JSON 行协议 + 随机令牌（/Library/Application Support/Banlance/token）
│  · 只读采集：IOKit/SMC 直读  │◄──────────────►┌──────────────────────────────┐
│  · 展示/设置/菜单栏/快捷指令  │  白名单命令     │ banlanced（root LaunchDaemon）│
│  · 不直接写 SMC             │                │  · 唯一 SMC 写入者             │
└────────────────────────────┘                │  · 参数校验 + 回读校验 + 回滚   │
                                              │  · 充电/风扇策略、看门狗、定时任务 │
                                              │  · 历史/功耗/日志均由 App 负责   │
                                              └──────────────────────────────┘
```

- **读写分离**：App 读取硬件走只读的 `BanlanceKit`（IOKit）；任何写操作必须发命令给 Helper。
- **唯一写入者**：Helper 是 root LaunchDaemon，用户态 App 崩溃或被替换都无法直接写 SMC。
- **无第三方依赖**：只用系统框架（IOKit、IOPS、SwiftUI、AppKit、AppIntents、CryptoKit）。
- **代码分层**：`BanlanceKit`（可单测的纯逻辑 + 读取器）→ `Banlanced`（策略执行与写入）→ `BanlanceApp`（展示与交互）。

## 2. 模块清单

| 模块 | 关键文件 | 职责 |
|---|---|---|
| SMC 传输 | `BanlanceKit/SMC/SMC.swift` | 打开 AppleSMC、80 字节定长缓冲、显式偏移：key 0 / keyInfo 28 / result 40 / data8 42 / data32 44 / bytes 48；`SMCCodec` 编解码 ui8/flag/ui16/ui32/si8/si16/sp78/sp87/sp5a/fpe2/flt/ch8* |
| 风扇与传感器 | `BanlanceKit/SMC/FanReader.swift` | `FNum`/`F%dAc`/`F%dMn`/`F%dMx`/`F%dTg`/`F%dMd`/`FS!` 读取；温度传感器目录与读数 |
| 电池 | `BanlanceKit/Battery/BatteryReader.swift` | IOPS 读电量/充电/适配器/剩余时间/健康/循环/容量；AppleSmartBattery 温度；功率分流近似 |
| 策略（纯函数） | `BanlanceKit/Policy/Policy.swift` | `ChargeGovernor`（上限、航行、Top Up、过热滞回、放电、校准）、`FanPreset`/`FanCurve`、`FanSafety` |
| 协议与校验 | `BanlanceKit/Protocol/HelperProtocol.swift` | 请求/响应/状态/定时任务结构；命令白名单与参数范围校验；`HelperClient` |
| 支撑模块 | `BanlanceKit/Support/Support.swift` | 路径、设置、作者信息（默认空，应用内自编辑）、风扇预设、历史、日志、耗电 App 采样、诊断导出、系统概况 |
| 更新检查 | `BanlanceKit/Support/UpdateChecker.swift` | 版本比较、SHA-256 与代码签名校验、下载安装；无更新源返回「未配置」 |
| Helper 写入 | `BanlanceDaemon/ChargeWriter.swift`、`FanWriter.swift` | 按芯片/系统版本探测可写键；写前备份、写后回读、失败回滚 |
| Helper 核心 | `BanlanceDaemon/DaemonCore.swift`、`main.swift` | 串行命令队列、2.5s tick、看门狗 45s、唤醒重放、校准状态机、定时任务、SIGTERM 恢复默认、`--self-test` |
| 应用 | `BanlanceApp/*.swift` | 6 页 UI、菜单栏面板、快捷指令 App Intents、开机启动 LaunchAgent、Helper 安装/卸载授权、通知 |
| 诊断 | `BanlanceProbe/main.swift` | 只读报告 / `--json` / `--keys` / `--sensors` / `--fans` / `--battery` / `--charge` / `--write-test`（root） |

## 3. SMC 写入安全规则

### 3.1 内存布局（硬约束）

- 所有 SMC 调用使用**单一 80 字节缓冲区**，绝不使用 Swift 嵌套结构体/元组直接传指针（避免对齐与 padding 差异）。
- 固定偏移常量：`key=0`（4 字节）、`keyInfo=28`、`result=40`、`data8=42`、`data32=44`、`bytes=48`。
- 传输层统一走 `IOConnectCallStructMethod` / `IOConnectCallMethod`。

### 3.2 白名单命令

`ping`、`snapshot`、`setLimit`、`setSailing`、`setTopUp`、`setDischarge`、`setOverheat`、`setFanMode`、
`setFanCurve`、`restoreAll`、`calibrate`、`heartbeat`、`setKeepOnQuit`、`quitApp`、`setTempSource`、
`saveSchedule`、`deleteSchedule`。任何其他命令直接拒绝。

参数范围：充电上限 50–100；过热阈值 30–65°C；曲线节点 2–12 个且温度单调递增；
定时任务小时 0–23、分钟 0–59、星期 1–7、setLimit 时上限 50–100；传感器键必须存在于温度传感器目录。

### 3.3 充电写入（`ChargeWriter`）

| 平台 / 系统 | 策略 |
|---|---|
| Intel，`BCLM` 存在 | 主要走 `BCLM` 持久上限；macOS 15+ 若写入被拒，回读不一致 → 标记「系统限制」并降级为只读提示，不假装成功 |
| Intel，无 `CH0B`（本机 T2 实测） | 用 `BCLM` 压到当前电量为下限来等效停充；恢复写回 100 |
| Intel，`CH0B/CH0C` 存在 | `BCLM` + `CH0B/CH0C` 组合 |
| Apple Silicon，macOS < 26 | `CH0B/CH0C` 停充；`CHWA` 用于持久化 80% 上限 |
| Apple Silicon，26.0–26.3 | `CH0B/CH0C` 为主，`CHWA` 辅助 |
| Apple Silicon，26.4+ | 原生上限（`CHWA`）配合 `CH0B/CH0C` 停充，逐次回读校验 |
| Apple Silicon，27+ | 组合方案：`CHWA` 原生上限 + `CH0B/CH0C`，被系统拒绝时显示「系统限制」 |
| 探测 | 启动时对存在键做「写回等值 + 回读」探测，确认是否可写 |

安全兜底：`restoreAll` 无条件清零停充键、恢复适配器输入、`BCLM` 恢复 100（或 `BFCL` 95）、`CHWA` 清零。
任何一次策略驱动写入失败/回读不一致：立即恢复系统默认，并记录 `lastError`。

### 3.4 风扇写入（`FanWriter`）

- 探测：`F0Ac && F0Md && F0Tg` 存在才认为可控制；`FS!` 存在时用 16 位掩码**读-改-写**，只置位当前受控风扇的 bit，
  绝不清除其它风扇的 bit；恢复时只清本进程置过的位。
- 顺序：必要时 `Ftst=1`（M3/M4 等）→ 逐风扇 `F%dMd=1` 并回读 → 写 `F%dTg=目标转速`（按 SMC 实际类型 `flt` / `fpe2` 编码）并回读
  （容差 `max(30, 1%)` RPM）→ 若 `FS!` 存在再置位并回读。
- 失败：任一步失败即 `restoreAuto()`（逐风扇 `F%dMd=0`、清 `FS!` 本风扇 bit、清 `Ftst`）并回滚策略为 Auto。
- `Ftst` 仅在存在时写，**本机 T2 实测无 `Ftst`**，不会写不存在的键。

### 3.5 安全优先级（高于所有用户设置）

| 条件 | 行为 |
|---|---|
| 控制传感器温度 ≥ 95°C | 无条件 100% 全速；锁定直到回落到 90°C 以下（滞回） |
| 控制传感器温度 ≥ 85°C | 风扇最终比例不低于 70% |
| 温度读不到 / 不在合理范围 | 立即恢复系统 Auto，策略回落 `.auto` 并提示 |
| 写入回读失败 | 立即回滚系统 Auto / 充电默认，并在状态中保留 `lastError` |
| 主 App 心跳超过 45 秒 | 看门狗：风扇 Auto + 充电上限 100%，状态 `watchdogTriggered=true` |
| 时间跳变（睡眠唤醒） | 重新打开 SMC、刷新传感器目录并重放当前策略 |
| Helper 收到 SIGTERM / 卸载 / 退出且 `keepOnQuit=false` | 先恢复全部默认再退出 |
| 温度传感器选择无效（主/备都读不到） | 回落到系统 Auto |

### 3.6 策略（纯逻辑，均有单测）

- 充电：上限停充并保持适配器供电 → 电量降到「上限 − 航行区间（默认 3%）」恢复充电；
  航行模式下只在区间内保持；Top Up 临时充到 100% 后恢复原上限；过热保护 ≥ 阈值停充，
  回落到 `阈值 − 2°C` 以下才恢复（滞回防抖）；主动放电在机型支持时断开适配器输入（`ACEN`/`CH0I`）。
- 校准：由 Helper 状态机按步骤推进：充电至 100% → 满电静置 1 小时 → 放电至 5% → 低电静置 1 小时 → 充回上限 → 完成；可随时取消并恢复默认。
- 风扇：预设安静/均衡/性能 + 自定义曲线（温度 → 百分比，2–12 个可拖拽节点）；`targetRPM = min + (max − min) × pct`，
  取整到 10 RPM 并夹在 `[minRPM, maxRPM]`。
- 定时任务：`saveSchedule` / `deleteSchedule` 持久化在 Helper 状态文件，`runSchedules` 在 tick 中按「小时:分钟 + 星期 + 日期」去重触发，支持一次性任务。
- 防抖：风扇目标百分比/转速无变化时不重复写 SMC；状态落盘节流 5 秒。

## 4. 权限与通信

- Helper 二进制安装到 `/Library/PrivilegedHelperTools/com.banlance.helper`（root:wheel 0755），
  LaunchDaemon `/Library/LaunchDaemons/com.banlance.helper.plist`（root:wheel 0644）。
- 令牌：首次启动由 Helper 生成 32 字节随机 hex，写入 `/Library/Application Support/Banlance/token`（root:admin 0640）；
  目录 `/Library/Application Support/Banlance` 为 root:admin 0750，保证 admin 组内的 App 可读令牌，其他用户不可读。
- 安装/卸载由 App 通过 `osascript -e 'do shell script "…" with administrator privileges'` 调用 Bundle 内脚本完成，
  用户每次都能看到系统管理员授权框；**不保存管理员密码**。
- 因当前无 Apple Developer 账号，Helper 采用 ad-hoc 签名 + LaunchDaemon 方案，**未使用**需要 Developer ID 的 `SMJobBless`；
  正式分发应切换为 Developer ID 签名 + `SMAppService`/`SMJobBless`（见 `BUILD.md`）。

## 5. 应用层设计

- **视觉**：近黑底 `#17171C`，卡片圆角 16–20，自定义滑杆/开关/分段控件/按钮样式；语义配色：橙=电量/警告、绿=上限/健康、蓝=系统/风扇、紫=循环、红=危险温度。
- **页面**：总览（电量环、上限、功率分流自绘流动图、风扇、温度、状态胶囊）、电池（上限控制、模式开关、校准、能力探测、健康历史曲线、电源详情、定时任务）、散热（CPU/GPU 大字温度与走势、风扇卡片与转速条、预设与曲线编辑器、传感器全列表）、耗电 App、设置（开机启动、菜单栏项、刷新间隔、退出行为、Helper 安装/卸载、日志导出）、关于（作者信息与赞赏码应用内编辑、更新检查、帮助、许可）。
- **菜单栏**：`MenuBarExtra` 自绘模板图标 + 面板（电量、温度、风扇、快捷操作、打开主窗口/退出）。
- **快捷指令**：App Intents 暴露「设置充电上限」「临时充满」「设置风扇模式」。
- **本地持久化**：`~/Library/Application Support/Banlance/`：`settings.json`、`author.json`、`fan-presets.json`、`history.jsonl`、`author-qr.png`（赞赏码）。
  日志：`~/Library/Logs/Banlance/app.log`；Helper 日志：`/Library/Application Support/Banlance/helper.log`。
- **作者信息**：不硬编码任何个人信息；名字、联系方式、赞赏说明、赞赏码图片全部由用户在「关于」页自行填写并持久化，首次为空时显示引导。
- **自动更新**：`UpdateFeed` JSON（version/notes/url/sha256/minOS），无更新源时显示「未配置」；下载后校验 SHA-256 并解包执行 `codesign --verify --deep --strict`，通过后才提示安装。
- **状态提示**：Top Up 完成、过热保护、Helper 断开、写入失败等通过应用内顶部横幅/状态胶囊与日志展示（当前版本未接入系统通知中心）。

## 6. 错误与恢复矩阵

| 异常 | 检测方式 | 恢复动作 |
|---|---|---|
| App 崩溃/强制退出 | Helper 45s 心跳超时 | 看门狗恢复默认，风扇 Auto，充电 100 |
| App 正常退出（默认） | `quitApp` 命令 | Helper 执行恢复默认后保持常驻或退出 |
| App 退出但 `keepOnQuit=true` | `setKeepOnQuit` | 保持当前策略；重启后默认恢复（`detachedKeep`） |
| Helper 被杀死/重启 | socket 断开，App 每 5s 重连 | 新 Helper 启动时执行恢复默认，不继承未知写入状态 |
| Helper 写入失败 | 回读值不一致/异常 | 回滚该类控制到系统默认，状态记录错误并通知 App |
| 温度读不到 | 主/备传感器都失败 | 风扇 Auto，充电策略照常（过热保护失效时提示） |
| 睡眠唤醒 | tick 间隔 > 7.5s（3 个周期） | 重新打开 SMC、刷新传感器、重放策略 |
| 系统拒绝写键（如 macOS 15+ BCLM） | 等值探测 / 策略写入回读 | 标记「系统限制」，界面显示降级说明，不再反复尝试 |
| 卸载 | 脚本先发 `restoreAll`，再 `bootout` | SIGTERM 再次恢复默认，删除文件 |
