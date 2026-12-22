# v3.0.1 参考调研（GitHub / CSDN / Gitee / Discord / Reddit）

> 原则：**只借鉴交互模型与工程做法，不引入第三方运行时代码、不复制源码/图标/文案。** 本项目保持 MIT + 自研实现。

## 1. 自由拖拽 / 缩放面板

| 来源 | 可借鉴点 | 采用情况 |
|---|---|---|
| PartitionKit（SwiftUI 可拖拽分区/网格，MIT）<br>https://open-awesome.com/projects/partitionkit | 拖拽手柄 + 分割线交互模型；拖拽期间只更新本地状态，结束才落盘 | 借鉴交互模型；未引入依赖 |
| react-grid-layout（GitHub 高星仪表盘布局） | 绝对坐标 + 容器宽度归一化 + 缩放时按比例重排；拖拽合并写盘 | 借鉴「归一化 + 合并写盘」 |
| CSDN / 掘金「SwiftUI 拖拽排序 / 自定义 Layout」系列 | `DragGesture` + `@State` 临时位置 + `onEnded` 提交，避免每帧触发数据层 | 直接采用该模式 |
| Apple HIG · Windows / Panels | 面板悬停才显示 chrome，拖拽时提升阴影与 zIndex | 采用 |

## 2. 菜单栏常驻 / 不占 Dock

| 来源 | 要点 | 采用 |
|---|---|---|
| polpiella.dev「Keep menu bar app running after quitting」<br>https://www.polpiella.dev/keep-menu-bar-running-after-quitting-app | `applicationShouldTerminateAfterLastWindowClosed = false` + 需要时 `setActivationPolicy(.accessory)` | 采用 |
| Apple「Managing ongoing background processes」<br>https://developer.apple.com/documentation/appkit/managing-ongoing-background-processes-in-your-mac | 后台常驻必须可被用户随时唤出、并能干净退出 | 采用：菜单栏「打开主窗口 / 退出」 |
| fazm.ai「SwiftUI menu bar floating panel best practices」<br>https://fazm.ai/blog/swiftui-menu-bar-app-floating-window-best-practices | `MenuBarExtra(.window)`、面板宽度 360–380、避免常驻动画 | 采用；并删掉 30fps Canvas 动画 |
| Reddit r/macapps（菜单栏工具讨论串） | 用户普遍反感「关窗即退出」和 Dock 占位；偏好"图标常驻 + 点开即用" | 佐证第 8 条需求 |

## 3. 卡顿与"按钮延迟"治理

| 来源 | 要点 | 采用 |
|---|---|---|
| Apple「Improving app responsiveness」/ SwiftUI 性能实践 | 主线程不做同步 I/O 与 IPC；跨线程回主线程只做赋值 | 采用：`send()` 后台化 |
| Discord（Swift/SwiftUI 社区）关于 XPC/socket 阻塞主线程的讨论 | 同步 socket + 超时会直接冻结 UI | 佐证根因 |
| CSDN「SwiftUI 列表/图表卡顿排查」 | 避免无变化也发布 `@Published`；差分更新 | 采用：`apply()` 值变化才赋值 |
| 系统「设置」App（macOS Ventura+） | 开关/分段控件用弹簧过渡（≈0.2s），并提供即时选中态 | 采用：乐观更新 + `snappy(0.22)` |

## 4. 设置页信息架构

| 来源 | 要点 | 采用 |
|---|---|---|
| Apple HIG · Settings | 单列分组、行式布局、右侧控件对齐、组间留白 | 采用（6 组 / 行式） |
| macOS 系统设置（电池、通用） | 组标题小号大写 + 图标；危险操作单独成行并用红色 | 采用 |
| GitHub 上 macOS SwiftUI 设置窗口样例（SettingsKit 类项目） | `Form`/自定义 Row 混合；分组容器统一圆角与描边 | 借鉴视觉，未引入依赖 |

## 5. 耗电 / 进程榜单

| 来源 | 要点 | 采用 |
|---|---|---|
| iStat Menus / Activity Monitor | App 与进程分开；默认 Top 10，可展开 | 采用 |
| GitHub activity-monitor 类开源项目 | 进程行显示 PID；占比条按相对最大值归一 | 采用 |
| Reddit r/macapps 反馈 | "只显示 5 条不如不显示" | 佐证第 4 条 |

## 6. 功率分流卡片视觉重做

| 来源 | 要点 | 采用 |
|---|---|---|
| Apple 电池/能源面板（iOS/macOS） | 数值优先：大号等宽数字 + 单位弱化；用浅色底块而非描边盒子 | 采用 |
| Stats / Sensei 等 macOS 监控工具 | 单条比例条 + 图例点；不使用流动串珠 | 采用 |
| Material 3 / HIG 动效 | 数值变化用 `numericText` 过渡，不做无限循环动画 | 采用 |

## 7. 关于窗口

| 来源 | 要点 | 采用 |
|---|---|---|
| 豆包 macOS 客户端「关于」 | 独立小窗、居中头像、名称、版本、版权、底部按钮 | 采用 |
| Apple 自家 About 面板 | 固定尺寸、内容居中、无滚动优先 | 采用（404×552，内容可滚动兜底） |

## 未采用 / 明确排除

- 引入 PartitionKit、react-grid-layout 等运行时依赖（违反"零第三方运行时"）。
- 复制对标软件（AlDente / Macs Fan Control / Stats）的源码、图标、文案或商标。
- 用私有 API 或注入方式改写窗口行为。
