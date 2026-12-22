# v3.0.1 问题分析与改造方案

> 本文是 v3.0.1 大改版的「第一步」：先把用户提出的 8 条反馈翻译成可验证的技术问题，再给出对应方案与影响面。
> 结论先写在这里：**卡顿的根因不是动画，而是主线程同步等待 Helper；布局的根因不是间距，而是面板只能"两列网格"；设置页的问题不是配色，而是缺少分组与行式信息层级。**

## 1. 面板不能自由拖拽 / 自由缩放

- **现状**：`PanelPlacement` 只有 `span(1|2)` 与 `height`，布局由 `PanelBoard.rows()` 贪心两列排布，拖拽只能"换顺序"。
- **问题**：用户要的是"像窗口一样任意位置、任意宽高"，网格模型天生做不到。
- **方案**：
  - 数据模型改为绝对坐标 `x/y/w/h`（point），并记录 `canvasWidth`，窗口变宽时按比例缩放。
  - 画布用 `ZStack(alignment: .topLeading)` + `.offset`，卡片悬停出现拖拽手柄与右下角缩放手柄。
  - 旧的 `panels.json`（span/height）自动迁移：无坐标的面板按两列瀑布重新摆放，用户不会看到空页。
  - 写盘改为 0.5s 合并写入，拖动过程不落盘（原实现每次鼠标移动都写 JSON）。

## 2. 不够丝滑、会卡；温度单位要跟随系统并支持手动切换

- **根因（实测）**：
  1. `AppModel.send()` 在**主线程**调用 `HelperClient.send(..., timeout: 6)`。Helper 往返 + SMC 写入期间主线程被阻塞，任何按钮点下去都会"顿住几秒"。
  2. 每 2.5s 轮询把 `battery/fans/sensors(50 项)/liveSamples` **无条件整体赋值**，SwiftUI 全量重绘（含图表与 50 行传感器）。
  3. 面板拖高时每次 `onChanged` 都 `persist()` 同步写文件。
  4. 菜单栏面板里的 `PowerFlowView` 用 `TimelineView(.animation, 30fps)` 常驻动画，点开面板即放大 CPU 占用。
- **方案**：
  - `send()` 全部改为后台队列执行 + 主线程应用结果；失败才回滚并 `poll(force:)` 校正。
  - `apply()` 改为**值变化才发布**（`HelperState/BatterySnapshot/FanSnapshot` 均已 `Equatable`）。
  - 趋势采样每 2 个点记 1 个，图表重绘减半。
  - 功率分流卡片改为**静止的数值 + 比例条**，删除 30fps Canvas 常驻动画。
  - 温度新增 `TempUnitOption`（跟随系统/摄氏/华氏）与 `TempFmt` 换算层；菜单栏、设置页、总览、散热、电池、面板卡片全部走同一格式化函数。

## 3. 点风扇模式几秒后才切换到「均衡」

- **根因**：`setFanMode` 同步下发，等 Helper 返回后才由 `apply()` 更新 `helperState.fanMode`；按钮选中态完全依赖这次赋值。
- **方案**：乐观更新——点击瞬间写入 `helperState.fanMode` 并记录 `pendingFanMode`，后台下发成功即确认，失败自动回滚；轮询结果在 pending 期间不会覆盖 UI。分段控件沿用 `snappy(0.22)` 的弹簧过渡（与系统分段控件节奏一致）。

## 4. 耗电 App 显示太少、功能太少

- **方案**：数据层同时产出两份榜单——`powerApps`（按 App 名合并）与 `powerProcesses`（进程独立，带 PID），各保留 40 条；界面默认显示 **Top 10**，一键「展开全部」。标题、说明、占比条与行内 PID 全部中英双版。

## 5. 设置页反人性

- **根因**：卡片瀑布流把 8 个主题拆成两张不等高的卡片列，信息没有分组、没有行式对齐。
- **方案**：改为 macOS 系统设置式的**单列分组行**：组标题（图标 + 大写小标题）+ 圆角容器 + 每行「标题/说明」在左、控件在右、细分隔线。通用 / 菜单栏 / 刷新与采样 / 特权 Helper / 退出与恢复 / 隐私与数据 六组，最大宽度 820pt。

## 6. 菜单栏切换卡顿；风扇要加「全速」

- **方案**：由第 2、3 条解决卡顿与延迟；`FanMode` 增加 `.max`（全速，preset 30–100°C 恒定 100%），菜单栏与散热页的分段控件变为**五档**：自动 / 安静 / 均衡 / 性能 / 全速。定时任务同步新增「风扇切到全速」。

## 7. 菜单栏数据太少

- **方案**：快捷面板新增三张核心指标卡：**电池**（百分比 / 上限 / 进度条）、**风扇**（RPM / 当前模式 / 占比）、**温度**（CPU 最高 / 颜色分级 / 进度），并保留功率分流、充电上限快切与五档风扇。

## 8. 关闭主窗口就退出、且占用 Dock

- **根因**：`AppDelegate.applicationDidFinishLaunching` 固定 `.regular`，没有按设置切换激活策略。
- **方案**：新增 `AppSettings.hideDockIcon`（默认开）。启动与设置变更时调用 `AppDelegate.applyDockVisibility(hidden:)`，隐藏 Dock 时使用 `.accessory`（菜单栏常驻、主窗口仍可打开），关闭主窗口不退出（`applicationShouldTerminateAfterLastWindowClosed = false` 保持）。

## 追加：功率分流卡片太丑

- **根因**：虚线串珠 + 三个描边盒子 + 30fps 动画，视觉语言与系统控件不一致，且数值被截断（`94.1…`）。
- **方案**：重做为「三块浅色底指标 + 左侧色条 + 一条极简比例条 + 一行说明」：无描边盒子、无串珠、无 30fps；数字用圆体等宽数字 + `numericText` 过渡，最小宽度不足时按比例缩小而不是截断。

## 追加：关于作者不要进主界面

- **方案**：新增独立 `Window(id: "about")` 小窗（隐藏标题栏、保留红绿灯、固定 404×552），居中头像、名称、版本、版权、支持入口与赞助名单；菜单栏「关于」按钮、应用菜单「关于衡 Banlance」都打开它。主界面「关于」页保留完整文档、许可与声明。

## 影响面清单

| 层 | 文件 |
|---|---|
| 协议 / 策略 | `BanlanceKit/Protocol/HelperProtocol.swift`、`Policy/Policy.swift`、`Support/Support.swift` |
| Helper | `BanlanceDaemon/DaemonCore.swift` |
| 状态与性能 | `BanlanceApp/AppModel.swift`、`TempFormat.swift` |
| 布局 | `PanelBoard.swift`、`OverviewView/BatteryView/CoolingView` 的 PanelSpec |
| 菜单栏 | `BanlanceApp.swift`（MenuBarPanel / AppDelegate / Window scene） |
| 设置 | `SettingsView.swift` |
| 榜单 | `AppsView.swift` |
| 视觉 | `Components.swift`（PowerFlowView） |
| 关于弹窗 | `AboutWindow.swift`（新增） |
