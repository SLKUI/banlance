# 验证报告（逐项验收表）

- 报告日期：2026-12-21
- 验证机器：**MacBookPro16,1**（Intel Core i9-9880H，T2，`x86_64`），**macOS 26.7.3**，Swift 6.3.3，仅安装 Command Line Tools（无 Xcode.app）
- 验证者权限：普通用户（**本会话无法输入管理员密码，也不能免密 sudo**）
- 结论格式：`已真机验证` / `未验证` / `受系统限制` / `仅编译通过`

## 0. 先看结论

| 维度 | 结果 |
|---|---|
| 源码编译（Release：App / Helper / Probe） | 通过 |
| 单元测试（Swift Testing） | **26 项 / 5 套件全部通过** |
| 真机只读数据（SMC、电池、适配器、风扇、温度传感器） | 通过（实测数据见下） |
| .app / .zip / .dmg 组装、ad-hoc 签名与校验 | 通过 |
| 界面真实渲染截图 4 张（总览/电池/散热/关于） | 通过 |
| 应用启动与只读运行 | 通过（进程存活、日志正常、页面切换成功） |
| 特权 Helper 安装 / 管理员授权 | **未验证**（需交互输入密码） |
| 任何 SMC **写入**（充电上限、Top Up、风扇强制、恢复默认） | **未验证**（本会话无 root；已提供 `--self-test`，见第 5 节） |
| Apple Silicon、其它 Intel 机型、macOS 13–15 / 26.4+ / 27+ | **未验证**（无设备） |
| 菜单栏面板 / 快捷指令 / 更新下载 / 校准全程 / 定时任务触发 / 开机启动实际生效 | 仅编译通过，**未逐项人工验证** |
| Windows 版 | **未验证**（本机为 macOS，仅交付源码与脚本） |

## 1. 编译与测试

| 验收项 | 方法 | 结果 | 证据 |
|---|---|---|---|
| `BanlanceKit`、`BanlanceApp`、`Banlanced`、`BanlanceProbe` 编译 | `swift build -c release --product Banlance` 等；`sh scripts/build_app.sh --skip-icon` | 已真机验证 | `Build of product 'Banlance' complete!`、`Build of product 'banlanced' complete!`、`Build of product 'banlance-probe' complete!`；`scripts/build_app.sh` 退出码 0 |
| 单元测试 | `sh scripts/run_tests.sh` | 已真机验证 | `✔ Test run with 26 tests in 5 suites passed after 0.009 seconds.`（多次运行均为 26/26 通过） |
| 测试覆盖范围 | 见 `Tests/BanlanceKitTests/BanlanceKitTests.swift` | 已真机验证 | 5 个套件：SMC 编解码、风扇曲线与安全兜底、充电策略、Helper 白名单与参数校验、支撑模块；共 26 个测试（含 95°C/85°C 兜底、`targetRPM` 夹取、过热滞回、上限 50–100 拒绝越界、过热阈值 30–65 拒绝 NaN、白名单拒绝未知命令、模式与传感器键注入防护、协议 JSON 往返、未配置更新源返回 `notConfigured` 等） |
| 图标生成 | `swift scripts/make_icon.swift Resources/icon_1024.png` → `iconutil` | 已真机验证 | 生成 `Resources/AppIcon.icns`（1,287,901 字节，`Mac OS X icon, "ic12"`） |

## 2. 真机只读硬件数据（`banlance-probe`，普通用户）

命令：`.build/release/banlance-probe` / `--fans` / `--charge`（`swift build -c release --product banlance-probe` 后）。

| 验收项 | 实测值（2026-12-21，采样时电池正在充电） | 结果 |
|---|---|---|
| 机型/系统/架构 | MacBookPro16,1，Intel i9-9880H，macOS 26.7.3，x86_64 | 已真机验证 |
| SMC 键总数 | 1164 个键，其中 50 个温度键 | 已真机验证 |
| 电池 | 电量 30%、健康 83.6%、循环 406 次、2222/7348 mAh（设计 8790 mAh）、温度 31.1°C、电压 11.63 V、电流 +3.18 A、充电中、已接电源、剩余 155 分钟 | 已真机验证 |
| 适配器与功率分流 | 96W USB-C Power Adapter（额定 94 W，20.0 V / 4.70 A）；输入 91.1 W = 电池 0.0 W + 系统 91.1 W | 已真机验证（近似值） |
| 风扇（2 把，`flt` 类型） | 风扇 0：5651 RPM / 范围 1836–5616 / 目标 5616；风扇 1：5193 RPM / 范围 1700–5200 / 目标 5200 | 已真机验证（只读） |
| 风扇控制键事实 | **无 `FS!`、无 `Ftst`**；存在 `F0Md/F0Tg/F1Md/F1Tg`；`FNum=2`；`FanReader` 判定手动控制「可用」 | 已真机验证（只读探测） |
| 充电键事实 | `BCLM` 存在（ui8，采样时值 76）、`ACEN` 存在（=1）；`CH0B/CH0C/CH0I/CH0J/CHWA/CHIE/CH0K/CHSC/CHSV/CHSE` **均缺失** | 已真机验证（只读探测） |
| 温度 | Top：TC0F 68.5°C、TC0E 68.1°C、TGDF 67.1°C、TC2C 67.0°C…；电池 35.9°C | 已真机验证 |
| 早前一次采样（对照，说明数值随负载变化） | 电量 76%、健康 85.0%、循环 405、5658/7468 mAh、适配器 96W（94W）、功率分流 65.1 W = 电池 0 + 系统 65.1 W、`BCLM=76`、`ACEN=1` | 已真机验证 |

说明：`BCLM` 初始值为 76 是这台机器既有状态（非本应用写入，本次会话从未写入硬件）。

## 3. 构建产物、签名与校验

| 验收项 | 结果 | 证据 |
|---|---|---|
| `dist/Banlance.app` 组装 | 已真机验证 | 含 `Contents/MacOS/Banlance`、`Contents/Library/PrivilegedHelperTools/com.banlance.helper`、`Contents/Library/LaunchDaemons/com.banlance.helper.plist`、`Contents/Resources/{AppIcon.icns, install-helper.sh, uninstall-helper.sh, LICENSE, THIRD_PARTY_NOTICES.md}`、`Info.plist`、`PkgInfo` |
| ad-hoc 签名 | 已真机验证 | `codesign -dv`：`Identifier=com.banlance.app`、`Signature=adhoc`、`TeamIdentifier=not set`、`Format=app bundle with Mach-O thin (x86_64)`；Helper 以 `--identifier com.banlance.helper` 单独签名 |
| 签名校验 | 已真机验证 | `codesign --verify --deep --strict dist/Banlance.app` 退出码 0，无输出 |
| 架构 | 已真机验证 | `lipo -archs` → `x86_64`（`--universal` 需完整 Xcode，本机未验证） |
| ZIP 与 DMG 生成 | 已真机验证 | `dist/Banlance-1.0.0-macOS.zip`（2,804,554 字节）、`dist/Banlance-1.0.0-macOS.dmg`（3,371,788 字节，UDZO，含 `Applications` 符号链接与「使用前必读」） |
| SHA-256（最终产物） | 已真机验证 | zip：`bbe47ff2fc734c0be37c93a6f09fb0c440443f8b54aef8d160e951eee6e14d34`；dmg：`1afc6bc58fec70e8361a6b779ccf208fe90553bf944b4861728d9e1decd63c62`（如后续重构建请以 `shasum -a 256 dist/*` 为准） |

## 4. 界面与运行

| 验收项 | 结果 | 证据 |
|---|---|---|
| 应用启动并保持运行 | 已真机验证 | `open -n dist/Banlance.app --args --page <page>` 后 `pgrep -lf Banlance.app` 可见进程；`~/Library/Logs/Banlance/app.log` 写入 `App 启动 v1.0.0 (1)，MacBookPro16,1，macOS 26.7.3` |
| 4 页界面真实渲染（总览 / 电池 / 散热 / 关于） | 已真机验证 | `docs/screenshots/01-overview.png`、`02-battery.png`、`03-cooling.png`、`04-about.png`；各 2480×1640 px（1240×820 pt @2x），2.5–3.1 MB；由应用内 `--snapshot` 用 `cacheDisplay` 导出主窗口实际内容，数据来自上述真机采样 |
| 截图方式的限制 | 说明 | 系统 `screencapture` 在本会话返回 `could not create image from display`（无屏幕录制/显示器会话权限），因此改用应用内导出真实窗口位图；未对菜单栏面板、弹窗、其它页面截图 |
| 只读模式 UI（Helper 离线） | 已真机验证 | 截图来自 Helper 未安装状态：界面显示「未连接 Helper · 仅显示读数」「上限未设置」，不伪造数值；电池页能力探测显示「未探测」，说明已针对离线态单独处理 |
| 设计规范 | 已真机验证（目视） | 深色底 `#17171C`、圆角卡片、语义配色（橙=电量/上限、绿=健康、蓝=系统/风扇、紫=循环、红=危险）、中文字体、侧边栏 6 页、可缩放窗口 1240×820 起 |
| 总览页功率分流自绘流动图 | 已真机验证（渲染） | 见 `01-overview.png`；数值取自真机适配器/电池读数 |
| 其它页面（耗电 App / 设置） | 仅编译通过 | 未截图、未交互验证 |

## 5. 未验证项与复现步骤

### 5.1 特权 Helper 安装与 SMC 写入（未验证，需管理员授权）

原因：本会话是普通用户且无法输入管理员密码；写入 AppleSMC 必须以 root 运行。**未执行过任何真实 SMC 写入**，以下是真机验证步骤：

```sh
cd Banlance

# A) 受控写入自检（推荐先做；需要管理员密码；自动回读并恢复原值，输出 JSON，全 PASS 退出码 0）
sudo .build/release/banlanced --self-test
#    预期覆盖：BCLM 写 80 → 回读 80 → 恢复原值 → 回读原值；
#              风扇 0 写 70% 目标 → 等 7 秒读 F0Ac 是否变化并接近目标 → F0Md=0 恢复自动
#    （本机无 CH0B/CHWA 等键时，这些键的写入分支不会执行）

# B) 应用内安装 Helper 并验证
open dist/Banlance.app
#    设置 → 特权 Helper → 安装并授权 → 输入管理员密码
#    确认输出「Helper 已安装并启动」；状态变「在线」
#    电池页：上限拖到 80% → banlance-probe --charge 看 BCLM 回读；确认停充/恢复
#    散热页：切「性能」→ 看两把风扇转速上升；切「自动」/「恢复系统自动」→ F0Md/F1Md 恢复 0
#    退出 App（默认行为）→ banlance-probe 确认 BCLM=100、风扇自动
#    设置 → 卸载 Helper 并恢复默认 → 检查 /Library/LaunchDaemons 与 /Library/PrivilegedHelperTools 已清理

# C) 异常恢复验证
#    安装 Helper 并开启风扇手动模式后，强制结束 App（Cmd+Q 正常退出应已恢复；可 kill -9 测试看门狗）
#    等待 >45 秒 → 风扇应回到系统自动、充电上限 100%
```

对应验收项：Helper 安装/授权/卸载、BCLM 上限、Top Up、主动放电（本机无 `ACEN` 之外可用放电键，实际为只停充）、
过热保护触发、航行模式、校准流程、风扇预设/曲线/传感器切换、95°C 与 85°C 兜底真实触发（单测已覆盖策略函数，
未在真机加热触发）、看门狗、定时任务、SIGTERM 恢复、唤醒重放。

### 5.2 其它硬件 / 系统组合（未验证）

| 项目 | 状态 | 原因 |
|---|---|---|
| Apple Silicon（M1–M4）读写与 `Ftst` 解锁 | 未验证 | 无设备；代码分支存在，未在真机执行 |
| Intel 传统 `FS!` 掩码机型 | 未验证 | 本机无 `FS!` 键，读-改-写分支未被真机执行（逻辑已审阅，无单测覆盖位运算） |
| macOS 13–15、macOS 26.0–26.3、26.4+、27+ 的充电键差异 | 未验证 | 仅本机 macOS 26.7.3 实测（Intel 路径）；其余版本策略为按公开事实实现 |
| macOS 15+ 下 `BCLM` 被拒的降级 | 未验证 | 本机 BCLM 可读；写入被拒的路径只有探测代码，未实测 |
| 通用二进制（arm64 + x86_64） | 未验证 | 本机无 Xcode，`--universal` 未执行 |

### 5.3 交互与外围功能（仅编译通过 / 部分已验证）

| 项目 | 状态 | 说明 |
|---|---|---|
| 菜单栏图标与面板 | 仅编译通过 | 未截图、未逐项点击 |
| 快捷指令 App Intents（设置上限 / Top Up / 风扇模式） | 仅编译通过 | 未在「快捷指令」App 中实际绑定 |
| 开机启动 LaunchAgent | 未验证 | 未实际写入/登录验证（避免污染本机登录项） |
| 更新检查 | 部分验证 | 单测验证「未配置更新源返回 `notConfigured`」；下载、SHA-256 与 `codesign` 校验路径无更新源可测 |
| 耗电 App 排行 | 仅编译通过 | 采样逻辑存在，未做数值准确性评估（页面标注为估算） |
| 校准状态机全程 | 仅编译通过 | 需数小时与真实充放电，未执行 |
| 定时任务实际触发 | 仅编译通过 | 依赖 Helper 运行，未执行 |
| 作者信息编辑持久化 / 赞赏码 | 仅编译通过 | 未交互验证；默认空，无硬编码个人信息（源码可查） |
| 诊断包导出 | 仅编译通过 | 未点击导出验证（代码路径未被执行） |
| 系统通知 | 未实现 | 当前版本用应用内状态与日志提示，不宣称有通知中心推送 |
| 崩溃日志导出 | 仅编译通过 | 诊断包导出时会收集 `~/Library/Logs/DiagnosticReports` 与 `/Library/Logs/DiagnosticReports` 中名称含 Banlance / banlanced 的 `.ips`/`.crash`/`.diag`（最多 10 份，放入 `crash/`）；未实际点击导出验证，且本机当前无相关崩溃报告可测 |
| 合盖 / 睡眠策略 | 受系统限制 | 不阻止合盖睡眠；已实现唤醒后重开 SMC 并重放策略；睡眠期间充电上限是否维持取决于固件与系统版本，未真机验证 |

### 5.4 Windows 版

| 项目 | 状态 | 说明 |
|---|---|---|
| 编译 / 打包 / 运行 / 真机验证 | **未验证** | 本机为 macOS，无 .NET/Windows；`windows/` 仅交付源码、`build.ps1`、Inno Setup `.iss` 与说明；能力探测为按品牌 WMI 降级的尽力实现，可能不适用于所有品牌 |

## 6. 已发现并修复的问题（供审阅）

- `FanReader` 最初只用 `FS!` 判断风扇可手动控制，导致本机 T2（无 `FS!`）被误判为「不可用」；
  已改为 `FS!` 或 `F0Md && F0Tg` 存在即可用，重建后 `banlance-probe --fans` 输出「手动控制：可用」。
- 截图自检初版每次启动导出全部页面、耗时且不稳定，已改为 `--page` + `--snapshot <png>` 单页导出。
- 只读模式（Helper 未连接）下总览/电池页曾误显示「上限 0%」，已改为显示「上限未设置 / 未探测」。

## 7. 复现命令汇总

```sh
cd Banlance
sh scripts/run_tests.sh
sh scripts/build_app.sh --skip-icon
.build/release/banlance-probe
.build/release/banlance-probe --charge
shasum -a 256 dist/Banlance-1.0.0-macOS.zip dist/Banlance-1.0.0-macOS.dmg
open -n dist/Banlance.app --args --page overview --snapshot /tmp/overview.png
sudo .build/release/banlanced --self-test    # 需要管理员密码，未在本会话执行
```
