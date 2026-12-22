# 衡 Banlance v3.0.1

发布日期 / Released: 2026-12-22

这一版把界面和交互整体重做到了商业软件水准，同时补齐了用户最在意的八处体验问题。
This release rebuilds the whole UI/UX to commercial-app quality and closes the eight issues users cared about most.

## 新增 / New

- **自由画布卡片**：拖左上角手柄移动、拖右下角缩放，位置与尺寸按页保存，不再锁死网格。
  **Free-form canvas**: drag the top-left handle to move, the bottom-right to resize; layout persists per page.
- **菜单栏面板融合版**：上半部分电池（电量条、上限位标记、六档上限、临时充满、状态说明、功率分流），下半部分风扇（左右风扇实时转速、右键改策略、五档预设）。宽 372pt，可滚动。
  **Fused menu-bar panel**: battery on top (charge bar with limit marker, six limits, top-up, status note, power split), fans below (per-fan RPM, right-click strategy menu, five presets).
- **五档风扇**：自动 / 安静 / 均衡 / 性能 / **全速**（30–100°C 恒定 100% 转速）。
  **Five fan presets**, including **Full speed** (constant 100% from 30–100°C).
- **温度单位三选项**：跟随系统 / 摄氏 / 华氏，全局同步，菜单栏胶囊一键切换。
  **Temperature unit**: System / Celsius / Fahrenheit, applied across the app.
- **耗电 App 与进程双榜**：左榜只列真实 .app（子进程合并），右榜只列系统进程（带 PID），各默认 Top 10 可展开。
  **Separate app and process rankings**: apps only on the left, processes only (with PID) on the right, Top 10 with expand.
- **设置页重做**：macOS 系统设置式单列分组行，六组内容，右侧控件对齐。
  **Settings rebuilt** as macOS System Settings–style grouped rows.
- **关窗常驻 + 隐藏 Dock**：关主窗口不退出，菜单栏图标继续可用，不占 Dock/Cmd+Tab。
  **Stays in the menu bar**: closing the window keeps the app alive; Dock icon hidden by default.
- **关于改为独立弹窗**：404×552 居中弹窗（头像、名称、版本、版权、支持入口、赞助者）。
  **About is now its own window** (404×552) instead of a page inside the app.
- **本次修正**：天文 CPU 数值按核心数封顶、重复排行行、面板坐标二次偏移导致的重叠、Helper 通讯后台化（切换即时回显，失败回滚）。

## 安装 / Install

- `Banlance-3.0.1-macOS-universal.dmg`：Intel + Apple 芯片通用，拖进「应用程序」即可。
- `Banlance-3.0.1-macOS-universal.zip`：同样内容，解压后拖入「应用程序」。
- `Banlance-3.0.1-Windows-source.zip`：Windows 版源码（.NET / WPF）。

首次打开如提示「无法验证开发者」，请右键 →「打开」，或在「系统设置 → 隐私与安全性」里允许。
If macOS blocks the first launch, right-click the app → Open, or allow it in System Settings → Privacy & Security.

## 已知限制 / Known limitations

- 风扇与充电上限写入需要安装特权 Helper；旧版 Helper 显示「建议重新安装」，请在设置页点「重新安装 / 更新」。
- 部分机型不暴露 ACEN/CH0I 放电键，界面会标注「仅停充，电量靠系统负载自然下降」。
- Ko-fi / PayPal 收款地址未配置，界面保留「即将开放」占位；微信 / 支付宝收款码已内置。

## 致谢 / Thanks

见 `SPONSORS.md` 与「关于」弹窗的「感谢支持」。不打赏也能用全部功能，Star / Issue / PR 同样欢迎。
See `SPONSORS.md`; every feature stays free without donating — stars, issues and PRs are just as welcome.
