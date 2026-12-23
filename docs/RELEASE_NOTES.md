# 更新日志（Release Notes）

> 3.0.1 – 3.0.4 的逐版说明目前写在 README 的版本小节里；本文件自 3.0.5 起同步维护。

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
