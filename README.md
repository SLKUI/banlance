# 衡 Banlance

**中文** | [English](README.en.md)

> 为 macOS 打造的电池健康与散热控制中心，对标 AlDente Pro + Macs Fan Control Pro。
> 原生 Swift + SwiftUI，自研实现，**不包含任何第三方运行时代码**（MIT License）。

[![最新版本](https://img.shields.io/github/v/release/SLKUI/banlance?label=%E6%9C%80%E6%96%B0%E7%89%88%E6%9C%AC&color=2ea44f)](https://github.com/SLKUI/banlance/releases/latest)
[![下载次数](https://img.shields.io/github/downloads/SLKUI/banlance/total?label=%E4%B8%8B%E8%BD%BD%E6%AC%A1%E6%95%B0&color=4c8eda)](https://github.com/SLKUI/banlance/releases)
[![macOS 13+](https://img.shields.io/badge/macOS-13%2B-000000?logo=apple&logoColor=white)](#下载)
[![License: MIT](https://img.shields.io/github/license/SLKUI/banlance)](LICENSE)
[![CI](https://github.com/SLKUI/banlance/actions/workflows/ci.yml/badge.svg)](https://github.com/SLKUI/banlance/actions/workflows/ci.yml)

## 下载

**最新版 v3.0.8** · **macOS 13 Ventura 及以上** · Intel / Apple 芯片通用（universal 单包） · 全部功能免费，无内购

| 安装包 | 说明 |
|---|---|
| [**Banlance-3.0.8-macOS-universal.dmg**](https://github.com/SLKUI/banlance/releases/download/v3.0.8/Banlance-3.0.8-macOS-universal.dmg) | **推荐**，7.6 MB，双击挂载后拖进「应用程序」 |
| [Banlance-3.0.8-macOS-universal.zip](https://github.com/SLKUI/banlance/releases/download/v3.0.8/Banlance-3.0.8-macOS-universal.zip) | 免挂载备选，6.8 MB，解压得到 `.app` |

更新日志见 **[Releases](https://github.com/SLKUI/banlance/releases)**。仓库**只保留最新版安装包**，旧版本已下架——请始终下载本页顶部的最新版。

- **首次打开**：当前为 ad-hoc 签名、未经 Apple 公证，系统会拦截一次 —— 在访达里对 App **右键 → 打开**即可放行。
- **控制权限**：启动后进「设置 → 特权 Helper → 安装」，输一次管理员密码（装为 LaunchDaemon），风扇调速与充电上限才会真正写入 SMC。
- **系统要求**：macOS 13 Ventura 及以上。
- **芯片**：同一份安装包同时含 `x86_64` 与 `arm64`，Apple silicon（M1–M4）与 Intel（T2 及传统机型）共用；发版前由 `scripts/check-release.sh` 断言两个切片都在。
- **Windows**：仓库 `windows/` 仅含源码，**暂无 Windows 安装包**。

<!-- 发版时同步更新本节：版本号、dmg/zip 直链文件名、文件大小 -->

![概览](docs/screenshots/01-overview.jpg)

| 电池 | 散热 | 关于 |
|---|---|---|
| ![电池](docs/screenshots/02-battery.jpg) | ![散热](docs/screenshots/03-cooling.jpg) | ![关于](docs/screenshots/04-about.jpg) |

| 耗电 App / 进程 | 设置 |
|---|---|
| ![耗电 App](docs/screenshots/05-apps.jpg) | ![设置](docs/screenshots/06-settings.jpg) |

## v3.0.8 修复（2026-12-23）

- **充电能力显示「不支持」时看不出原因（已修）**：Helper 内部 `exists(key)` 会把「SMC 根本打不开」和「这个键不存在」都算成 false，于是任何读取失败都显示成「机型不支持」。现在能力卡新增「SMC 自检」一行：分别显示「无法打开 AppleSMC（附具体错误）」「正常，可读 N 个键」「已打开但读不到键表」，并在说明里写清是「机型/系统未开放限充通道」还是「读取通道受限」。
- 苹果芯片上「不影响 BCLM 限充」这句误导向的提示已按架构区分，不再对 Apple 芯片机器讲 Intel 的 BCLM。

## v3.0.7 修复（2026-12-23）

- **部分 Mac 上提示「安装包不含 arm64 Helper（实际架构：unknown）」（已修）**：安装脚本原来用 `/usr/bin/lipo` 读架构，而 `lipo` 由 Xcode 命令行工具提供——没装过开发者工具的 Mac 上它不可用，脚本就把「读不到架构」误判成「包里没有 arm64」，明明 universal 包也装不上。现改用系统自带的 `/usr/bin/file` 判定（未装任何开发工具的 Mac 也能用），`lipo` 仅作兜底；诊断信息同时打印 `file` 的原始输出，残留目录会显示成 `directory` 而不是 `unknown`。
- **诊断里的 App 版本显示成一段报错文本（已修）**：安装脚本定位 Info.plist 失败时把 PlistBuddy 的报错拼进了版本号。现在 App 会把 Info.plist 一起放进暂存目录，脚本先确认文件存在再读取，报错首行就能直接看到「App 版本 3.0.7 ／ 架构 x86_64 + arm64」。

## v3.0.6 修复（2026-12-23）

- **定时任务在睡眠 / 合盖跨过目标时间后永久失效（已修）**：旧实现只在「当前分钟恰好等于计划分钟」时触发，笔记本合盖一晚就永远补不上——早上 08:00 的「设为 80%」不会执行，而且没有任何提示。现改为按「最近一次本应发生的时刻」判定，唤醒后 30 分钟内补跑一次，`helper.log` 会写明「定时任务补跑（晚 N 分钟）」；超过 30 分钟视为过期，不再补，避免白天开机突然执行陈年任务。
- **定时「校准」静默跳过（已修）**：计划里的校准动作在已有校准进行时会被跳过却不出声，现在写入日志并显示在设置页「上次错误」。
- **Helper 权限收紧**：令牌文件由 `0640 root:admin` 改为 `0600`、属主改为当前登录用户；套接字增加连接方 `getpeereid` 校验，只接受 root 与当前登录用户。之前同机任何 admin 组进程都能读到令牌并直接控制风扇与充电上限。

## v3.0.5 修复（2026-12-23）

- **Apple Silicon 装不上 Helper（关键修复）**：v3.0.4 及更早的安装脚本会执行 `codesign --remove-signature`，用来绕开 macOS 26 launchd 对 ad-hoc 守护进程的 EIO(5) 拒绝。这在 Intel 上无害，但 Apple Silicon 内核要求可执行文件带有效签名，签名被删后 Helper 一启动就被系统终止，表现就是「装完一直离线 / 未在 15 秒内就绪」。现改为按架构分流：Apple Silicon 上只修复签名、绝不删除，并新增 `/bin/sh` 启动器方式（launchd 校验平台签名的 `/bin/sh`，Helper 由 sh exec，签名完整保留）；`remove-signature` 仅作为 Intel 的末级兜底。
- **安装包架构校验**：Apple Silicon 上用纯 Intel 安装包会直接提示「请下载 universal 版」，不再静默失败。
- **安装成功判据**：从「bootstrap 返回 0」改为「套接字 + 令牌就绪」；失败时打印架构、签名状态、`launchctl print` 与 `helper.log` 末尾，便于定位。
- **新增 `scripts/diagnose-helper.sh`**：只读诊断脚本，不需要管理员权限，一条命令收集 Helper 安装与运行证据。
- **卸载清理**：`uninstall-helper.sh` 同步清理启动器与 `launchctl submit` 临时注册。

> 已经在 CI 上验证：macOS 26 / 15 × Intel / Apple silicon 四组全部通过，其中 Apple silicon（macOS 26 arm64）实际安装 Helper 成功，启动方式 `direct`、签名有效。升级后请在「设置 → 特权 Helper」重新安装一次，让旧的去签名版本被替换。

## v3.0.4 更新（2026-12）

- **功率分流图**：按 AlDente 风格重做——电源 → 电脑 → 漏斗形分叉体 → 芯片 / 电池，流光沿整条路径向右流动，尾端与芯片、电池图标同高；插电与电池供电两套图分别绘制，分叉比例随实际供电变化。
- **充电上限滑块**：修复游标始终停在 0% 的问题，拖动以 5% 步进（50–100%），刻度数字 0–100。
- **分段控件重做**：外观 / 语言 / 温度单位三组改为等宽三段 + 滑动指示块，跟随系统、深色 / 浅色、中文 / 英文、摄氏 / 华氏均可精准切换。
- **设置页**：Helper、退出、隐私分组补齐左右边距，修复文字贴边与溢出；Helper 版本落后于 App 时显示「有新版本」提示与「旧版本 → 新版本」。
- **散热页**：「固定」按钮点击后立即显示「固定中」，固定状态下「跟随曲线」可用。
- **电池页**：适配器名称独占一行；充电上限卡左侧放大数字、右侧纵向排列滑块与预设。
- **耗电 App 页**：顶部统计数值单行显示，不再换行。
- **关于页**：作者头像更换；移除实现性备注文字，只保留功能说明；版本卡用正式图标。
- **侧栏品牌块**：正式图标 + 放大的「衡 / BANLANCE」字样。
- **翻译**：补齐 41 条英文词条，修复英文模式混入中文。

## v3.0.3 更新（2026-12）

- **卡片排版**：内容在设计区内等比缩放并纵向撑满，不再裁切、溢出或在卡片下方留出大块空白；散热页核心温度卡走势图填满整张卡。
- **拖拽交互**：仅卡片顶部标题区可拖动换位，滑块 / 按钮照常操作；右下角自由缩放，卡片尺寸完全由用户决定，不随内容变化。
- **温度来源标注**：CPU / GPU / 电池代表温度下方标注取自哪个传感器（如「取自 CPU 近端 · TC0P」），解释大字温度与下方传感器数值可能不同的原因。
- **菜单栏图标**：改为 SwiftUI 原生模板绘制，修复部分系统上显示成黑方块的问题。
- **菜单栏面板紧凑化**：宽度 372 → 320，只保留电池条 + 三档快捷上限、功率三格、风扇转速 + 五档模式；去掉冗长状态说明与六档按钮，弹窗高度减半。
- **耗电榜排序**：App 榜严格按耗电量从高到低排列，并排除采样工具 `top` / `ps` 自身；进程榜同理。
- **侧边栏 Helper 状态卡放大**：状态点 8 → 26pt 带光环，标题 12.5 → 14pt，机型 11.5 → 13pt，系统信息 10.5 → 11.5pt。
- **功率分流卡精简标签**：去掉重复图例与公式说明，只保留一条电压 · 电流读数和来源标注。
- **跟随系统外观**：三项「跟随系统」真实生效，并在设置页显示当前解析结果。
- **「显示风扇图标」开关**：无实际功能，已移除。

## v3.0.1 更新（2026-12）

这一版是一次彻底的人机体验重做，目标是让界面追上付费商业软件的水准：

- **自由画布**：所有卡片都能拖住左上角手柄移动、拖右下角自由缩放，位置与尺寸按页持久化；不再强制网格。
- **菜单栏面板重做**：上半部分管电池（电量条 + 上限位标记 + 六档上限 + 临时充满 + 状态说明 + 功率分流），下半部分管风扇（左右风扇实时转速、右键「修改控制策略…/重置为自动控制」、五档预设清单）。
- **五档风扇**：自动 / 安静 / 均衡 / 性能 / 全速；全速为 30–100°C 恒定 100% 转速，切换立即回显。
- **温度单位**：跟随系统 / 摄氏 / 华氏，菜单栏、总览、电池、散热与面板全部同步；菜单栏胶囊可一键切换，右键精确选择。
- **耗电榜拆分**：左「耗电 App」只列真正的 .app（同 App 子进程合并），右「进程明细」只列系统守护进程与命令行工具（带 PID），两边默认 Top 10，可一键展开全部。
- **设置页重做**：改成 macOS 系统设置式单列分组行（通用 / 菜单栏 / 刷新与采样 / 特权 Helper / 退出与恢复 / 隐私与数据），右侧控件与说明对齐，不再用卡片瀑布。
- **关窗常驻**：关闭主窗口不再退出，菜单栏图标继续可用；默认隐藏 Dock 图标，不占 Cmd+Tab 一格。
- **关于改成独立弹窗**：从菜单栏或主界面打开 404×552 的居中弹窗（头像、名称、版本、版权、支持入口、赞助者名单），不再跳进主界面。
- **响应更快**：Helper 通讯改为后台队列 + 主线程应用，风扇与上限切换先乐观回显、失败自动回滚并校正。
- **修复**：`systemstats` 等进程偶发的天文 CPU 数值（按核心数封顶）、重复排行行、面板坐标二次偏移导致的重叠。

## 这是什么

「衡」把两件 Mac 用户最常折腾的事放进同一个深色界面里：

- **充电管理**：50–100% 充电上限、Top Up 临时充满、主动放电、航行模式、过热保护、
  校准流程、定时任务、健康/循环/温度/功率分流可视化、健康历史曲线。
- **散热管理**：每把风扇实时/最小/最大/目标转速、安静/均衡/性能预设、
  可拖拽温度曲线编辑器、按可选传感器自动调速、全部温度传感器枚举、CPU/GPU 大字温度与走势。
- **菜单栏面板**：上电池下风扇的融合面板——电量条与上限位、六档上限与临时充满、功率分流、左右风扇转速与
  五档预设（含全速）、一键恢复系统自动，以及「关于」弹窗入口；菜单栏图标常驻，关窗不退出。
- **数据自主**：默认只写本机；授权后才生成报告，还可选上传到**你自己的 GitHub 仓库**；
  检查更新读取 **GitHub Releases** 的最新 tag。
- **安全兜底优先于用户设置**：95°C 无条件全速；≥85°C 风扇至少 70%；主 App 退出/超时/温度读不到时
  自动恢复系统 Auto；所有 SMC 写入都回读校验，失败自动回滚。

这不是一个假装"所有功能都可用"的工具：不同机型、不同 macOS 版本可写的 SMC 键并不相同，界面会直接显示哪些能力可用、哪些受系统限制。

## 目录结构

```
Banlance/
├── Package.swift                  SwiftPM（macOS 13+，Swift 5 语言模式）
├── Sources/
│   ├── BanlanceKit/               共享库：SMC 传输与编解码、电池/风扇/传感器读取、策略、协议与校验、支撑模块
│   ├── BanlanceDaemon/            特权 Helper（唯一下发 SMC 写入的进程）
│   ├── BanlanceProbe/             只读诊断 CLI（banlance-probe）
│   └── BanlanceApp/               SwiftUI 应用（6 页 + 菜单栏 + 快捷指令 App Intents）
├── Tests/BanlanceKitTests/        Swift Testing 单元测试（26 项 / 5 套件）
├── Resources/                     Info.plist、LaunchDaemon plist、AppIcon.icns
├── scripts/                       build_app.sh、build_intel.sh / build_arm64.sh / build_universal.sh、run_tests.sh、install-helper.sh、uninstall-helper.sh、make_icon.swift
├── windows/                       Windows 版（WPF C# 源码 + build.ps1 + Inno Setup 打包脚本，未在本机验证）
├── docs/                          调研、设计、支持矩阵、构建、使用说明、FAQ、验证报告、更新日志、截图
├── dist/                          构建产物（.app / .zip / .dmg）
├── LICENSE                        MIT
└── THIRD_PARTY_NOTICES.md         参考来源与许可声明
```

## 快速开始

环境要求：macOS 13 或更高；本机仅需 Command Line Tools（完整 Xcode 可选）。

```sh
# 1) 运行单元测试
sh scripts/run_tests.sh

# 2) 构建 .app + .zip + .dmg（当前架构，ad-hoc 签名）
sh scripts/build_app.sh

# 2b) 构建 Intel + Apple 芯片通用包（分别编译后 lipo，仅需 Command Line Tools）
sh scripts/build_universal_lipo.sh

# 3) 运行应用
open dist/Banlance.app
```

- 首次打开：因当前使用 **ad-hoc 签名**（无 Apple Developer 账号），首次需在访达中**右键 → 打开**，
  或执行 `xattr -dr com.apple.quarantine dist/Banlance.app`。
- 应用默认**只读模式**运行：可查看电量、温度、风扇、功率分流、耗电 App 排行等。
- 启用控制：进入「设置 → 特权 Helper → 安装」，输入一次管理员密码。Helper 安装为 LaunchDaemon
  `/Library/LaunchDaemons/com.banlance.helper.plist`，是唯一能写 SMC 的进程。
- 卸载 Helper：设置页点「卸载 Helper 并恢复默认」，或 `sudo /bin/sh dist/Banlance.app/Contents/Resources/uninstall-helper.sh`。
  卸载会先把充电上限恢复 100%、风扇恢复系统 Auto，再移除文件。

更多说明见：

- [使用说明与功能清单](docs/USAGE.md)
- [卸载与恢复默认](docs/UNINSTALL.md)
- [FAQ 与受系统限制说明](docs/FAQ.md)
- [功能对照：衡 vs AlDente Pro vs Macs Fan Control Pro](docs/COMPARISON.md)
- [机型支持矩阵](docs/SUPPORT_MATRIX.md)
- [选型调研与许可证结论](docs/RESEARCH.md)
- [设计与安全模型](docs/DESIGN.md)
- [构建、签名、分发与发布节奏](docs/BUILD.md)
- [逐项验收报告（含证据与未验证项）](docs/VERIFICATION.md)
- [更新日志](docs/RELEASE_NOTES.md)
- [讨论区 Discussions（问答 / 想法 / 公告）](https://github.com/SLKUI/banlance/discussions)
- [赞助者名单 SPONSORS.md](SPONSORS.md)
- [讨论区 Discussions](https://github.com/SLKUI/banlance/discussions) · [参与贡献](CONTRIBUTING.md) · [赞助者名单](SPONSORS.md)

## 验证状态一览（摘要）

本机实测环境：**MacBookPro16,1（Intel i9-9880H，T2，x86_64），macOS 26.7.3，仅 Command Line Tools**。

| 项目 | 状态 |
|---|---|
| 编译（App / Helper / Probe，Release） | 已验证 |
| 单元测试 26 项 / 5 套件 | 已验证，全部通过 |
| 只读硬件采集（SMC 1164 键 / 50 温度键 / 2 风扇 / 电池与适配器） | 已验证（真机） |
| 构建 .app / .zip / .dmg、签名与完整性校验 | 已验证 |
| Intel + Apple 芯片通用包（`lipo` 双架构） | 已验证（x86_64 + arm64） |
| 特权 Helper 安装与管理员授权流程 | 已验证（安装 / 卸载 / 重装） |
| 充电上限写入（BCLM）与回读校验 | 已验证（真机，写 80% 回读一致） |
| 风扇强制与曲线调速（F0/F1） | 已验证（真机） |
| 左右风扇**单独**钉速（Per-fan pin） | 已验证（真机，两把风扇独立写入） |
| 主动放电 / 航行模式 | 受机型限制（本机 ACEN 不可写，界面明确提示） |
| 中英双语界面（六页逐页核对） | 已验证（截图比对） |
| 菜单栏卡片面板 | 编译通过，外观未逐项人工核对 |
| GitHub 上报 / GitHub Releases 检查更新 | 代码已实现，未联网实测 |
| 系统版本：macOS 15 / 26（arm64 与 x86_64 各一组） | CI 实跑通过（单元测试 + universal 构建 + 发版断言） |
| 系统版本：macOS 13 / 14 | 编译级验证（以 13.0 为部署目标，API 可用性由编译器强制检查）；GitHub 对应 runner 已退役，无运行时验证 |
| Apple silicon 上的 Helper 安装与启动 | 已验证（CI，macOS 26 arm64：安装成功、启动方式 `direct`、签名有效） |
| Apple silicon 上的 SMC 充电 / 风扇写入 | 未验证（CI 无硬件） |
| Intel 传统机型（带 `FS!`）的真机读写 | 未验证（无设备） |
| Windows 版 | 仅源码与脚本，未编译、未验证 |

完整逐项结果、实测数据与复现命令见 [docs/VERIFICATION.md](docs/VERIFICATION.md)。

## 支持这个项目 / Support this project

### 中文

❤️ **支持这个项目**

本项目由作者在业余时间维护。

目前进度：

- 项目终于跑通了，消耗了 2300 多万 token，部分头发自愿撤离了阵地。😿
- 吃掉了一桶泡面，还加了一根肠和一个卤蛋，奖励自己。🍜
- 作者正因为期待大家的反馈，兴奋得睡不着觉。😝

如果这个软件帮到了你，欢迎请我吃桶泡面，或者喝杯咖啡。
毕竟 Bug 不会自己消失，但泡面可以。🤓

- 🇨🇳 **微信 / 支付宝**（自愿，金额随意）：在 App 的 **关于 → 支持项目** 里点按钮弹出收款码
- Star、Issue、PR 都欢迎，我会边吃泡面边看。

### English

❤️ **Support this project**

Maintained in the developer's spare time.

Current status:

- The project finally runs. It burned through 23 million tokens, and a few strands of hair staged a voluntary retreat. 😿
- Finished a bucket of instant noodles, plus a sausage and a braised egg, as a reward. 🍜
- The developer is way too excited about everyone's feedback to sleep. 😝

If this software helped you out, consider buying me a bucket of instant noodles — or a coffee.
Bugs don't fix themselves, but instant noodles can. 🤓

- 🌍 **Ko-fi:** coming soon
- 💳 **PayPal:** coming soon

No pressure. Stars, issues, and PRs are also welcome. I'll read them while eating my noodles.

> 赞赏完全自愿，不影响任何功能。海外 Ko-fi / PayPal 入口上线前，国内微信、支付宝赞赏码已在 App 内可用。
> Donations are entirely voluntary and unlock nothing. Until Ko-fi / PayPal go live, the WeChat / Alipay QR codes are available inside the app.

## Sponsors / 赞助者

只有**明确同意公开**的赞助者才会以指定昵称出现在这里，其余一律记为「匿名支持者」。
Only sponsors who **explicitly agreed to be public** appear here with their chosen nickname; everyone else is listed as “Anonymous”.

| 昵称 / Name | 渠道 / Via | 时间 / Date |
|---|---|---|
| 匿名支持者 / Anonymous | — | — |

完整名单与上榜方式见 [SPONSORS.md](SPONSORS.md)。App 内「关于 → 感谢支持 / Thanks」读取同一份文件。
Full list and how to get listed: [SPONSORS.md](SPONSORS.md). The app's “About → Thanks” reads this same file.

## 许可

[MIT](LICENSE) © 2026 衡 Banlance contributors。参考来源与许可说明见 [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md)。
