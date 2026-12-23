# 构建、签名、分发与发布

**中文** | [English](BUILD.en.md)

## 1. 环境要求（macOS）

- macOS 13+，Swift 6 工具链（Swift 6.3.3 实测通过）；**只装 Command Line Tools 即可**完成全部构建，无需 Xcode.app。
- 可选：完整 Xcode（用于 `--universal` 通用二进制，以及 `SMAppService` 等需要完整 SDK 的后续工作）。

## 2. 一键脚本

```sh
# 单元测试（Swift Testing，26 项 / 5 套件）
sh scripts/run_tests.sh

# 构建 Release + 图标 + .app + ad-hoc 签名 + .zip + .dmg → dist/
sh scripts/build_app.sh

# 跳过图标重绘；或构建通用二进制（需完整 Xcode）
sh scripts/build_app.sh --skip-icon
sh scripts/build_app.sh --universal

# 三个架构包装脚本（均转发到 build_app.sh，可追加 --skip-icon）
sh scripts/build_intel.sh        # Intel x86_64
sh scripts/build_arm64.sh        # Apple Silicon arm64（在 Apple Silicon 上原生构建；Intel 上交叉编译未验证）
sh scripts/build_universal.sh    # Universal（需完整 Xcode；本机仅 CLT，未验证）
```

| 版本 | 脚本 | 状态 |
|---|---|---|
| Intel x86_64 | `scripts/build_intel.sh` / `build_app.sh --arch x86_64` | 本机（x86_64）已实际构建通过（即当前 `dist/` 产物） |
| Apple Silicon arm64 | `scripts/build_arm64.sh` / `build_app.sh --arch arm64` | 脚本就绪，本机无 arm64 工具链/设备，未验证 |
| Universal | `scripts/build_universal.sh` / `build_app.sh --universal` | 脚本就绪，需完整 Xcode，本机未验证 |

`scripts/run_tests.sh` 在「只有 CLT、没有 Xcode.app」时自动追加 Swift Testing 框架的链接参数
（`-F` 与 `-rpath` 指向 `/Library/Developer/CommandLineTools/Library/Developer/Frameworks`）；装有完整 Xcode 时直接 `swift test`。

`scripts/build_app.sh` 产物：

| 产物 | 说明 |
|---|---|
| `dist/Banlance.app` | 应用包（含 `Contents/Library/PrivilegedHelperTools/com.banlance.helper` 与 `Contents/Library/LaunchDaemons/com.banlance.helper.plist`、安装/卸载脚本、LICENSE、THIRD_PARTY_NOTICES.md） |
| `dist/Banlance-3.0.5-macOS.zip` | `ditto` 压缩包 |
| `dist/Banlance-3.0.5-macOS.dmg` | 含 `Applications` 快捷方式与「使用前必读」目录的安装镜像 |

手动等价命令：

```sh
swift build -c release --product Banlance
swift build -c release --product banlanced
swift build -c release --product banlance-probe   # 只读诊断 CLI
```

## 3. 签名现状（无 Apple Developer 账号阶段）

- 当前为 **ad-hoc 签名**（`codesign --force --sign - --identifier com.banlance.app`），Helper 先单独签名。
- 首次打开需**右键 → 打开**，或 `xattr -dr com.apple.quarantine dist/Banlance.app`。
- Helper 安装使用 LaunchDaemon + 一次性管理员授权（`osascript … with administrator privileges`），**不依赖** Developer ID 才能工作的 `SMJobBless`。
- 局限：ad-hoc 签名无法通过 Gatekeeper 首次双击放行，也无法做公证（notarization）；正式分发前必须切换到下一节方案。

## 4. 正式分发路线（取得 Developer ID 后）

1. 用 Developer ID Application 证书签名：先 `Contents/Library/PrivilegedHelperTools/com.banlance.helper`，再 `.app`（`codesign --force --options runtime --timestamp --sign "Developer ID Application: …"`）。
2. 把 Helper 安装切换为 `SMAppService.daemon(plistName:)`（macOS 13+）并要求 Helper 与主 App 同一 Team ID、启用 hardened runtime；删除 `osascript` 安装脚本路径（保留为无法注册时的回退）。
3. `xcrun notarytool submit dist/Banlance-3.0.5-macOS.zip --wait` 并 `xcrun stapler staple dist/Banlance.app`。
4. 更新源使用 HTTPS，`UpdateFeed.sha256` 对应公证后的 zip；App 内安装前再次 `codesign --verify --deep --strict`。
5. 每次发布附 `banlance-probe --json` 的支持机型记录与 `VERIFICATION.md` 更新。

## 5. 发布节奏

| 通道 | 版本号 | 内容 | 节奏 |
|---|---|---|---|
| 内测（alpha） | 1.0.x-alpha.N | 新机型键表、新策略分支，要求附自检输出 | 按合并即发 |
| 稳定（stable） | 1.0.x | 修复与文档；同一个次版本不改变 SMC 写入语义 | 每 2–4 周或按需 |
| 功能版本 | 1.x.0 | 新模块（如通知中心、更多定时动作）；升次版本号 | 每季度评估 |

- 版本号规则：`MAJOR.MINOR.PATCH`；`CFBundleShortVersionString` 与 `HelperConstants.version` 同步，`UpdateChecker` 按点分数字比较。
- 发布检查单：`run_tests.sh` 全绿 → `build_app.sh` → 真机 `--self-test`（至少 Intel T2 与一台 Apple Silicon）→ 截图更新 → `VERIFICATION.md` 更新 → 打 tag 并附 dmg/zip 与 SHA-256。

## 6. Windows 版（源码与脚本，本机无法验证）

`windows/` 目录提供 WPF（.NET 8）独立实现与打包脚本；**本机为 macOS，未编译、未运行、未在 Windows 10/11 真机验证**。

| 文件 | 作用 |
|---|---|
| `windows/BanlanceWin/BanlanceWin.csproj` | WPF 项目，`net8.0-windows`，引用 `System.Management` |
| `windows/BanlanceWin/App.xaml(.cs)`、`MainWindow.xaml(.cs)` | 主窗口与侧边栏 6 页导航（概览/电池/散热/耗电应用/设置/关于） |
| `windows/BanlanceWin/Services/PowerService.cs` | `GetSystemPowerStatus`、`PowerCfg /getactivescheme`、电池 WMI `BatteryFullChargedCapacity`/`CycleCount`/`DesignCapacity`（按厂商可用性降级） |
| `windows/BanlanceWin/Services/FanService.cs` | 通过 WMI `root\wmi` 的 `MSAcpi_ThermalZoneTemperature` 读温度；OEM 风扇接口（Dell `root\dcim\sysman` 等）探测，不支持时明确只读并引导 OEM 工具 |
| `windows/BanlanceWin/Services/ChargeLimitService.cs` | 按品牌探测厂商 WMI 类（Lenovo `root\wmi:Lenovo_…SetBatteryChargeMode` 等），未探测到则标注「不支持的设备」 |
| `windows/BanlanceWin/Services/AppPowerService.cs` | `Process` CPU 时间差排行 |
| `windows/build.ps1` | `dotnet publish -c Release -r win-x64 --self-contained` 发布 + 可选 Inno Setup 编译 |
| `windows/installer/BanlanceWin.iss` | Inno Setup 6 脚本：x64、仅当前用户/全用户、开始菜单、卸载程序；需管理员调用厂商 WMI 时在安装时说明 |

在 Windows 10/11（x64）上构建：

```powershell
# 需要 .NET 8 SDK；可选 Inno Setup 6（ISCC.exe 在 PATH 中）
cd windows
powershell -ExecutionPolicy Bypass -File build.ps1
# 产物：windows/dist/win-x64/BanlanceWin.exe、windows/dist/BanlanceSetup-1.0.0.exe（若安装 Inno Setup）
```

Windows 版的分发说明：未签名 exe 首次运行会触发 SmartScreen「Windows 已保护你的电脑」→ 点「更多信息 → 仍要运行」；正式分发需购买代码签名证书（EV/OV），对 exe 与安装包执行 `signtool sign /fd sha256 /tr <时间戳> /td sha256`。

## 7. 发版断言与 CI（v3.0.5 起）

发版流程最后一步是 `scripts/check-release.sh`，两个构建脚本都会自动调用它，任何一条不满足就 `exit 1` 中止打包：

| 断言 | 为什么存在 |
|---|---|
| 主程序与 Helper 都是 universal（x86_64 + arm64） | 缺 arm64 切片 = Apple Silicon 装不上 |
| Helper 必须带代码签名 | `code object is not signed at all` 在 arm64 上等于无法执行（v3.0.4 的真实事故） |
| Helper / App 签名 `--strict` 可校验 | 捕捉 lipo、替换、压缩后签名失效 |
| 包内 `install-helper.sh` 含架构分流 | 防止旧脚本被打进新包 |
| `remove-signature` 只出现在 Intel 分支 | 同上 |
| 包内含 `diagnose-helper.sh` | 用户报障时要能直接跑 |
| `Info.plist` 版本号与脚本 `VERSION` 一致 | 防止包内版本与 tag 不一致 |

手动跑：`sh scripts/check-release.sh dist universal`（单架构构建传 `x86_64` / `arm64`）。

CI（`.github/workflows/ci.yml`）跑在 **Apple silicon 的 `macos-15` runner** 上，因为开发机是 Intel，arm64 的问题在本地永远是绿的：

- `build-arm64`：跑单元测试 → 构建 universal 包 → 跑发版断言 → 上传 dmg/zip；
- `helper-smoke`：`sudo` 安装 Helper，打印 `launchctl print`、已安装 Helper 的签名与 `helper.log`，用来观察实际走的是 `direct` 还是 `launcher`。这个 job 标了 `continue-on-error`，因为 runner 是无 SMC 的虚拟机，它只提供证据、不阻断构建。

> 本机只有 Intel 时，改完任何涉及二进制或签名的东西，请以 CI 的 `helper-smoke` 日志为准，别以本地绿灯为准。
