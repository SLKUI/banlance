# 衡 Banlance 1.0.0

第一个公开版本。一个软件管两件事：**MacBook 的充电上限**和**风扇散热**。全部功能免费，无订阅、无内购。

## 下载

- macOS 通用包（Intel + Apple 芯片同一个文件）：
  `Banlance-1.0.0-macOS-universal.zip` / `.dmg`
- Windows：本轮仅提供源码（`windows/BanlanceWin`，WPF/.NET 8），**尚未在 Windows 上编译验证**，未附带安装包。

首次打开若提示「无法验证开发者」，请在访达中**右键 → 打开**，或执行：

```sh
xattr -dr com.apple.quarantine /Applications/Banlance.app
```

## 本版功能

**充电**
- 充电上限（6 档 + 自定义），Top Up 临时充满、航行区间、过热保护、校准流程、定时任务
- 电池健康 / 循环 / 温度 / 功率分流可视化，健康历史曲线

**散热**
- 每把风扇实时 / 最小 / 最大 / 目标转速；安静 / 均衡 / 性能预设 + 可拖拽温度曲线
- **左右风扇单独钉速**（Per-fan pin），跟随曲线或固定 RPM 各自独立
- 温度源可选 CPU / GPU / 电池；全部温度传感器枚举

**菜单栏**
- 卡片面板：电量、Helper 状态、**插电/断电功率分流图**、充电上限快切、风扇独立控制、CPU/GPU/转速、一键恢复、关于作者

**数据与更新**
- 默认只写本机；需显式授权才生成报告，可选上传到**你自己的 GitHub 仓库**
- 检查更新读取 **GitHub Releases** 的 `releases/latest`，比较 tag 后给出下载页

**适配与语言**
- 机型自适应：无风扇机型隐藏散热模块，无电池机型隐藏电池模块；SMC 能力探测逐项显示可用 / 受系统限制
- 中英双语应用内切换，英文界面与帮助中心逐页核对，无中文残留

## 真机验证（MacBookPro16,1 / Intel i9-9880H / macOS 26.7.3）

| 项目 | 结果 |
|---|---|
| 通用二进制 x86_64 + arm64 | 通过 |
| 充电上限 BCLM 写入并回读 | 通过（80% → `0x50`） |
| 风扇 F0/F1 强制与曲线 | 通过 |
| 左右风扇单独钉速 | 通过 |
| Helper 安装 / 卸载 / 重装 | 通过 |
| 主动放电 / ACEN | 本机不可写，界面如实提示「受系统限制」 |
| Apple Silicon 实机 | 未验证（无设备） |
| Windows | 未编译、未验证 |

## 支持范围

逐项能力探测结果、受系统限制的机型差异与验证证据，见 `docs/VERIFICATION.md`。

## 支持项目与致谢 / Support & Thanks

App 的「关于 → 支持项目」新增赞赏入口：海外 Ko-fi / PayPal（即将开放），国内微信赞赏 / 支付宝赞赏（点击弹出收款码，自愿支持）。「关于」页另有「感谢支持 / Thanks」名单，读取仓库根目录的 `SPONSORS.md`；只有明确同意公开的昵称才会出现，其余记为「匿名支持者」。
详情见 [README 的支持章节](https://github.com/SLKUI/banlance#支持这个项目--support-this-project) 与 [SPONSORS.md](https://github.com/SLKUI/banlance/blob/main/SPONSORS.md)。

The About page now has a **Support** area: Ko-fi / PayPal for global (coming soon), WeChat / Alipay tip buttons for China that pop a QR sheet (fully voluntary). A **Thanks** card reads `SPONSORS.md` from the repo root — only nicknames explicitly cleared for publication appear, everyone else is listed as “Anonymous”.

## 许可

MIT。参考来源与许可声明见 `THIRD_PARTY_NOTICES.md`。

## 与同类工具对照

和 AlDente Pro、Macs Fan Control Pro 的功能维度对照见 [docs/COMPARISON.md](https://github.com/SLKUI/banlance/blob/main/docs/COMPARISON.md)。只做客观功能比较，不评价优劣。
