# 衡 Banlance · Windows 版（源码交付，未验证）

> **重要：本目录未在本机编译、运行或真机验证。** 作者只在 macOS 上完成了 macOS 版；
> Windows 版是独立实现的源码与构建脚本，用于后续在 Windows 10/11 上编译与验证。
> 所有能力均按设备探测降级，不伪造成功。

## 功能范围（与 macOS 版对齐的部分）

| 页面 | 内容 |
|---|---|
| 总览 | 电量、健康度、循环、电池温度、ACPI 主温度、电源状态、安全阈值提示、能力概览 |
| 电池与充电 | 充电上限滑杆（50–100，仅厂商接口支持时尝试 80/100 两档）、能力探测、电池详情、校准步骤引导（不自动改硬件） |
| 散热与温度 | ACPI 热区温度列表、主温度大字、≥85°C 橙色 / ≥95°C 红色警告、风扇能力说明（无通用接口，只读） |
| 耗电应用 | 进程 CPU 时间增量占比排行（近似值） |
| 设置 | 刷新间隔、历史 CSV、窗口置顶、打开数据目录、导出诊断 zip |
| 关于 | 作者信息本地自编辑、检查更新（未配置时如实显示）、已知限制 |

## 构建

环境：Windows 10 1809+ / Windows 11 x64，**.NET 8 SDK**；可选 **Inno Setup 6**。

```powershell
cd windows
powershell -ExecutionPolicy Bypass -File build.ps1                 # 依赖框架发布
powershell -ExecutionPolicy Bypass -File build.ps1 -SelfContained  # 自包含发布（体积大，无需预装 .NET）
powershell -ExecutionPolicy Bypass -File build.ps1 -Installer      # 额外打 Inno Setup 安装包
```

产物：

- `windows/dist/win-x64/BanlanceWin.exe` 及依赖；
- `windows/dist/BanlanceWin-1.0.0-win-x64.zip`；
- `windows/dist/BanlanceSetup-1.0.0.exe`（安装 Inno Setup 后）。

手动等价命令：

```powershell
dotnet publish BanlanceWin\BanlanceWin.csproj -c Release -r win-x64 --self-contained false -o dist\win-x64
```

## 能力与降级（务必阅读）

- **充电上限**：Windows 没有系统级 API。`ChargeLimitService` 只探测已知厂商 WMI 类：
  - 联想 `root\wmi:Lenovo_SetBatteryChargeMode`：探测到才尝试 80/100 两档；
  - 戴尔 `root\dcim\sysman:DCIM_BIOSEnumeration`：仅探测，未实现具体 BIOS 项写入；
  - 华硕 `root\wmi:ASUSWMI`：探测到但本版本不写入，提示使用 MyASUS；
  - 其他设备：显示「不支持（仅显示电量）」。
  写入失败或返回码非 0 时如实提示，不重试、不伪造。
- **风扇**：Windows 无通用风扇转速/调速接口；本应用只读 ACPI 温度并给出安全提示，
  不显示猜测的 RPM，也不调用未经验证的厂商写入。
- **电池健康/循环/温度**：来自 `root\wmi` 的 `BatteryFullChargedCapacity`、`BatteryCycleCount`、
  `BatteryStaticData`、`BatteryStatus`；部分设备不暴露设计容量，此时健康度显示「不可用」。
- **耗电排行**：CPU 时间占比的近似值，不是系统「能耗影响」。
- **无特权 Helper**：全部在用户态运行；关闭即退出，不常驻、不留下未恢复的写入。

## 签名与 SmartScreen

- 未签名 exe 首次运行会提示「Windows 已保护你的电脑」→「更多信息」→「仍要运行」。
- 正式分发：购买代码签名证书（OV/EV），执行

```powershell
signtool sign /fd sha256 /tr http://timestamp.digicert.com /td sha256 /a BanlanceWin.exe
signtool sign /fd sha256 /tr http://timestamp.digicert.com /td sha256 /a BanlanceSetup-1.0.0.exe
```

## 已知未验证项

- 未编译（无 Windows / .NET 环境）；XAML 与 C# 可能存在编译期问题，需在 Windows 上首次修正。
- 未验证任何厂商 WMI 类的实际类名、方法与参数；不同 BIOS 版本差异很大。
- 未验证 Inno Setup 脚本（`PrivilegesRequired=lowest` 下写入厂商 WMI 可能因权限失败，需按提示以管理员运行）。
- 未验证高 DPI、多显示器、Windows 11 主题下的视觉表现。

## 许可

与主项目一致：MIT。参考来源见仓库根目录 `THIRD_PARTY_NOTICES.md`（Windows 版同样未复制任何第三方代码）。
