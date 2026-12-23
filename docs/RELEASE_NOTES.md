# 更新日志（Release Notes）

> 3.0.1 – 3.0.4 的逐版说明目前写在 README 的版本小节里；本文件自 3.0.5 起同步维护。

## 3.0.8 — 2026-12-23

让「充电能力不支持」能自证原因，无功能改动。

### 修复

- **读取失败被当成键不存在**：`SMCConnection.exists(_:)` 用 `try?` 吞掉错误，任何 SMC 打不开/读取失败都返回 false，UI 只显示「四个键缺失 / 不支持」，用户与作者都无法判断是机型不支持还是读取通道受限。现于 `Capabilities` 新增 `smcOpen / smcError / smcKeyCount`（可选类型，旧 Helper 不返回也能正常解码），Helper 启动探测时主动 `open()` 并读 `#KEY` 键数。
- 能力卡新增「SMC 自检」一行与区分性说明：无法打开（附错误码）/ 正常（可读 N 键）但无四个限充键 / 已打开但读不到键表。
- 苹果芯片机器不再显示「不影响 BCLM 限充」这类 Intel 专属提示。

### 验证

- 本地 release 构建通过；universal 打包 8 项发版断言全绿。

## 3.0.7 — 2026-12-23

修安装脚本在未装 Xcode 命令行工具的 Mac 上误报「不含 arm64 Helper」，无功能改动。

### 修复

- **架构判定不再依赖 `lipo`**：`/usr/bin/lipo` 由 Xcode 命令行工具提供，普通用户 Mac 上可能不可用。脚本原来 `lipo -archs` 失败即回退成 `unknown`，进而误判为「此安装包不含 arm64 Helper（实际架构：unknown）」，universal 包也无法安装。现改用系统自带的 `/usr/bin/file -b` 解析 Mach-O 头部信息判定 arm64，`lipo` 仅作兜底；失败时打印 `file` 原始输出（残留目录显示为 `directory`，残缺文件显示为 `data`）。
- **诊断中的 App 版本不再被 PlistBuddy 报错污染**：App 现在把 `Contents/Info.plist` 一并放入 `/tmp/banlance-stage-*`，脚本先判断文件存在再读取，报错首行可直接看到 `App 版本 3.0.7`。
- `diagnose-helper.sh`、`support-report.sh` 同步改为 `file` 判定，未装 CLT 的机器也能正常出报告。

### 验证

- 本地构建 + 8 项发版断言全绿；用 `file` 判定对 universal / 残留目录两种输入分别验证（arm64=1 / arm64=0 并给出 `directory` 原因）。
- CI 四组矩阵照常跑测试与 Helper 实装。

## 3.0.6 — 2026-12-23

修复定时任务在睡眠后失效与一处权限过宽，无界面改动。

### 修复

- **定时任务醒来不补跑**：旧实现只在「当前小时/分钟恰好等于计划时间」的那一刻触发（`DaemonCore.runSchedules`）。Mac 若在那一分钟睡眠（笔记本合盖最常见），该次任务永久丢失且无日志，用户只会看到「我明明设了 08:00 却没生效」。现改为在 `BanlanceKit` 内按「最近一次本应发生的时刻」判定（新增 `ScheduleMatcher`，可单元测试）：唤醒后 30 分钟内补跑一次并记录「定时任务补跑（晚 N 分钟）」；超过 30 分钟视为过期跳过，避免白天开机突然执行陈年任务。跨零点、星期过滤、重复触发去重均有单元测试覆盖。
- **定时校准静默失败**：计划里的 `calibrate` 在已有校准进行中被跳过却不写任何日志。现在写入 `helper.log`，启动失败时同时写入设置页「上次错误」。
- **Helper 权限过宽**：令牌文件由 `0640 root:admin` 改为 `0600`、属主为当前登录用户，每次 Helper 启动都会纠正旧版本遗留的权限；套接字新增连接方 `getpeereid` 校验，仅接受 root 与当前登录用户。修复前同机任一 admin 组进程都能读到令牌并直接驱动风扇与充电上限。

### 验证

- 新增 7 个单元测试覆盖定时判定（到点触发、睡眠补跑、超窗口跳过、去重、停用、星期过滤、跨零点）。
- CI 四组矩阵（macOS 26 / 15 × arm64 / x86_64）跑测试 + universal 构建 + 发版断言 + Helper 实装。

## 3.0.5 — 2026-12-23（正式版）

修复版，无界面改动。

### 修复

- **Apple Silicon 无法安装特权 Helper**：旧安装脚本为绕开 macOS 26 launchd 对 ad-hoc 守护进程的 EIO(5) 拒绝，会执行 `codesign --remove-signature`。Intel 允许执行无签名二进制，但 Apple silicon 内核强制要求有效签名，去签名后 Helper 启动即被终止，表现为「安装后一直离线」「未在 15 秒内就绪」。现按架构分流：Apple Silicon 上只修复签名、绝不删除；新增 `/bin/sh` 启动器方式，launchd 校验平台签名的 `/bin/sh`，Helper 由 sh exec，签名完整保留；`remove-signature` 仅保留为 Intel 末级兜底。
- **架构不匹配不再静默失败**：Apple Silicon 上使用纯 Intel 安装包时直接提示更换 universal 版。
- **安装成功判据**：由「launchctl bootstrap 返回 0」改为「套接字 + 令牌就绪」，避免「命令成功但服务没起来」的假成功。

### 新增

- `scripts/diagnose-helper.sh`：只读诊断脚本（无需管理员权限），一条命令收集架构、签名、launchd 注册、套接字、日志与崩溃报告。
- 安装失败时输出架构、Apple Silicon 标志、签名状态、`launchctl print` 与 `helper.log` 末尾。
- 卸载脚本同步清理 `/bin/sh` 启动器与 `launchctl submit` 临时注册。

### 验证

- CI 四组矩阵全部通过：macOS 26 / 15 × Intel（x86_64）/ Apple silicon（arm64），每组跑单元测试（26 用例 / 5 套件）、universal 构建与发版断言（架构切片、Helper 签名、`--strict` 校验、包内脚本、版本号）。
- **Apple silicon 真机（macOS 26 arm64 runner）实际安装 Helper 成功**：`启动方式：direct`、签名有效、`install-helper` 退出码 0 —— 即本次事故的正面复现。
- Intel 侧同时在 macOS 26.7.3（MacBookPro16,1）与 macOS 26 x86_64 runner 上验证通过。
- 发版断言在四个环境下全绿，缺任一架构切片或无签名 Helper 会直接禁止发布。

## 1.0.0 — 2026-12-21

首个公开版本：**「衡 Banlance」macOS 原生电池健康与散热控制中心**（MIT，自研实现，无第三方运行时代码）。

### 新增 — macOS

- **充电管理**：50–100% 上限、Top Up 临时充满、航行模式（默认 3% 区间）、主动放电（按机型能力）、过热保护（30–65°C，2°C 滞回）、校准流程状态机、定时任务（一次性/按星期，8 种动作）。
- **散热管理**：全部温度传感器枚举（本机 50 个）、CPU/GPU 大字温度与走势、每把风扇实时/最小/最大/目标转速、安静/均衡/性能预设、可拖拽温度曲线编辑器、自定义预设保存/切换/删除、可选主/备控制传感器、一键恢复系统自动。
- **特权 Helper（`banlanced`）**：独立 root LaunchDaemon，17 个白名单命令 + 参数校验 + 随机令牌 + 串行队列；充电与风扇写入均带探测、回读校验与失败回滚；2.5 秒控制循环；`--self-test` 自检。
- **安全兜底**：95°C 无条件全速（90°C 退出滞回）、≥85°C 风扇不低于 70%、温度读不到回 Auto、45 秒心跳看门狗、睡眠唤醒重放、退出/崩溃/卸载恢复系统默认（可选退出后保持）。
- **界面**：深色近黑 `#17171C` 主题、卡片圆角 16–20、自定义滑杆/开关/分段/按钮/电量环/图表/自绘流动功率图；6 页（总览/电池/散热/耗电 App/设置/关于）；菜单栏 `MenuBarExtra` 图标与快捷面板；自制 App 图标；可缩放窗口。
- **系统集成**：快捷指令 App Intents（设置上限 / Top Up / 风扇模式）、LaunchAgent 开机启动、耗电 App 近似排行与状态提示。
- **本地优先**：作者信息与赞赏码在「关于」页内自编辑并持久化（无任何硬编码个人信息）；健康历史曲线（5 分钟采样，JSONL）；日志与诊断包导出（zip，不含个人隐私）；无数据上传。
- **更新检查**：无更新源时如实显示「未配置」；支持 `UpdateFeed`（version/notes/url/sha256/minOS），下载后校验 SHA-256 与 `codesign --verify --deep --strict`。
- **文档与交付**：README、LICENSE（MIT）、THIRD_PARTY_NOTICES、调研/设计/支持矩阵/构建/使用/卸载/FAQ/验证报告、`scripts/` 构建与测试脚本、`dist/` 内 `.app` / `.zip` / `.dmg`、4 张真实渲染截图、26 项单元测试。

### 新增 — Windows（仅源码，未验证）

- `windows/`：WPF（.NET 8）6 页界面、电源/电池 WMI 读取、温度读取、按品牌的充电上限与风扇控制探测（不支持时如实降级为只读）、耗电进程排行、`build.ps1` 与 Inno Setup `.iss`。**未在本机编译或运行，全部标注「未验证」**。

### 验证状态

- **已验证**：编译、26 项单元测试、真机只读探测（MacBookPro16,1 / macOS 26.7.3）、.app/.zip/.dmg 组装与 ad-hoc 签名校验、4 页界面真实渲染截图、应用启动。
- **未验证**：Helper 管理员授权安装、所有真实 SMC 写入（提供 `sudo .build/release/banlanced --self-test` 复现）、Apple Silicon 与其它 Intel 机型、菜单栏/快捷指令/更新下载/校准全程/定时触发/开机启动、Windows 版。
- 详见 `docs/VERIFICATION.md`。

### 已知限制

- 首次启动若被系统拦截，请在访达中右键 → 打开。
- 系统通知中心推送未接入，使用应用内状态与日志提示。
- 耗电 App 为自研近似估算，不是系统「能耗影响」。
- macOS 15+ 的 Intel `BCLM` 写入、以及 macOS 27+ 的系统保留键可能被拒，应用会显示「系统限制」并降级。
