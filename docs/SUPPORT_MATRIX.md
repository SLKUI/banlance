# 机型与系统支持矩阵

**中文** | [English](SUPPORT_MATRIX.en.md)

> 说明：`衡 Banlance` 的能力**以运行时探测为准**，不是按机型白名单硬编码。下表中标注「已验证」的仅有本机实测行；
> 其余行依据公开的 SMC 键事实与代码分支设计给出「预期行为」，需在对应真机上用 `banlance-probe` 核对后才能改为已验证。

## 0. 覆盖范围与「支持」的定义

「支持」指三件事：**能装**（任一 Intel / Apple silicon、macOS 13 及以上）、**能跑**（不装 Helper 时只读功能完整）、
**能力按探测显示**（写不了的在界面明确降级，不假装成功）。它**不**等于「每款机型都能写 SMC」——写入能力由硬件键决定，代码无法承诺。

### 0.1 系统版本

**地板是 macOS 13 Ventura，不支持 macOS 12 Monterey。** 这是硬限制：外壳用到 `MenuBarExtra`、`Window`、`openWindow`、
`AppIntents`，最低要求均为 13.0；把部署目标降到 12.0 实测得到 64 个编译错误，全部在外壳，核心 SMC 引擎零错误。
支持 12 需要 AppKit 重写整套菜单栏外壳，而 Monterey 已停止安全更新，收益不抵回归风险，因此不做（见 FAQ Q21b）。

| 系统版本 | 验证方式 | 结论 |
|---|---|---|
| macOS 13 Ventura | 编译级：以 13.0 为部署目标编译，所有 API 可用性由编译器强制检查 | 可装可跑；无运行时验证（GitHub 的 macOS 13 镜像 2025-12 已退役） |
| macOS 14 Sonoma | 同上（镜像 2026-11 已退役） | 同上 |
| macOS 15 Sequoia | CI 实跑：单元测试 + universal 构建 + 发版断言，arm64 与 x86_64 各一组 | 通过 |
| macOS 26 | CI 实跑：同上，并在 arm64 组内真实安装 Helper | 通过；Helper 安装成功、启动方式 `direct`、签名有效 |
| macOS 27（将来） | 无 | 按「运行时探测 + 降级」处理；若 ad-hoc 签名政策收紧，随版本适配 |

### 0.2 芯片

安装包是 universal 二进制，`x86_64` 与 `arm64` 切片同包；发版前 `scripts/check-release.sh` 断言两个切片都存在，缺一个就禁止发布。

| 芯片 | 验证方式 | 结论 |
|---|---|---|
| Apple silicon（M1–M4） | CI arm64 runner：构建、断言、Helper 安装与 launchd 启动 | 可装可跑、Helper 可起；SMC 写入无硬件可验 |
| Intel T2 | 站主真机 MacBookPro16,1 / macOS 26.7.3：读取、探测、充电上限写入、双风扇独立写入 | 已验证（写入含回读一致） |
| Intel 传统机型（带 `FS!`） | 构建与签名（CI x86_64） | 可装可跑；`FS!` 读-改-写分支未真机验证 |
| 无电池（Mac mini / Studio）与无风扇机型 | 构建与签名 | 界面走降级分支，未真机验证 |

### 0.3 为什么不做「全机型真机验证」

那需要覆盖 M1/M2/M3/M4、Intel 各代与 macOS 13–27 的设备池，个人免费项目不具备；GitHub 也只剩 macOS 15 / 26 两种公开镜像。
因此策略是 **运行时探测 + 明确降级 + 矩阵持续回填**，而不是宣称「全部机型全部验证通过」。

### 0.4 把你那台机器补进矩阵

任意机器上执行（只读、不需要管理员权限）：

```sh
sh /Applications/Banlance.app/Contents/Resources/support-report.sh > ~/Desktop/support-report.txt
```

第一段就是一行可直接贴进本文件的表格行，第二段是可排查的事实。

## 1. 状态图例

- **已验证（真机）**：本次交付在本机实际运行并取得证据（读数/编译/测试/产物）。
- **已实现，待真机验证**：代码分支完整、单元测试覆盖逻辑部分，但无对应设备做真机写入验证。
- **受系统限制**：键存在但系统拒绝写入，或键缺失无法实现精确控制；界面会明确显示降级说明。
- **不支持**：硬件无对应能力（如无风扇、无电池）。

## 2. 充电控制矩阵

| 平台 / 芯片 | 系统版本 | 探测键 | 策略 | 状态 |
|---|---|---|---|---|
| Intel（本机 MacBookPro16,1，T2） | macOS 26.7.3 | `BCLM` 存在；`CH0B/CH0C/CHWA/CH0I` 缺失；`ACEN` 存在 | `BCLM` 设上限；无 `CH0B` 时以 BCLM 压到当前电量等效停充；恢复写回 100 | 读取/探测**已验证**；写入**待真机验证**（本会话无 root） |
| Intel，带 `CH0B/CH0C` | macOS 13–14 | `BCLM` + `CH0B/CH0C` | 上限 + 即时停充 | 已实现，待真机验证 |
| Intel | macOS 15+ | `BCLM` 可能拒绝写入 | 等值写回探测；被拒则界面标注「系统限制」，降级为只读提示 | 受系统限制（按机型而异），已实现降级 |
| Apple Silicon（M1/M2 等） | macOS < 26 | `CH0B/CH0C`；`CHWA` | `CH0B/CH0C` 停充；`CHWA` 持久化 80% | 已实现，待真机验证 |
| Apple Silicon | macOS 26.0–26.3 | `CH0B/CH0C`、`CHWA` | `CH0B/CH0C` 为主，`CHWA` 辅助；仅 `CHWA` 时只支持 80%/100% | 已实现，待真机验证 |
| Apple Silicon | macOS 26.4+ | `CHWA` + `CH0B/CH0C` | 原生上限（CHWA）配合停充，逐次回读 | 已实现，待真机验证 |
| Apple Silicon | macOS 27+ | `CHWA` + `CH0B/CH0C` | 组合方案；被系统保留的键按「系统限制」降级 | 已实现，待真机验证 |
| 其他 Intel Mac | 任意 | 视键存在情况 | 自动落到 `BCLM` / `CH0B` / 无键只读 | 已实现，待真机验证 |
| 无电池设备（Mac mini / Studio 等） | 任意 | 无电池 | 界面显示「未检测到电池」，充电页禁用 | 已实现，待真机验证 |
| 虚拟机 | 任意 | 通常无 SMC 键 | 只读或提示不可用 | 已实现，待真机验证 |

## 3. 风扇控制矩阵

| 平台 / 芯片 | 探测键 | 写入方式 | 状态 |
|---|---|---|---|
| Intel T2（本机 MacBookPro16,1） | 无 `FS!`、无 `Ftst`；有 `F0Md/F0Tg/F0Ac`、`F1Md/F1Tg/F1Ac` | `F%dMd=1` → `F%dTg=目标`；恢复 `F%dMd=0` | 读取/探测**已验证**（2 把风扇，`flt` 类型）；写入**待真机验证**（本会话无 root） |
| Intel 传统机型 | 有 `FS!` + `F%dMd` + `F%dTg` | `F%dMd=1` → `F%dTg` → `FS!` 读-改-写只置本风扇 bit；恢复清 bit + `F%dMd=0` | 已实现，待真机验证 |
| Apple Silicon（M1/M2，无 `Ftst`） | `F%dMd` + `F%dTg` | 同 T2 顺序 | 已实现，待真机验证 |
| Apple Silicon（M3/M4，带 `Ftst`） | 有 `Ftst` | 先 `Ftst=1` 并回读，再写各风扇；恢复清 `Ftst` | 已实现，待真机验证 |
| 无风扇设备 | 无 `F0Ac/F0Md/F0Tg` | — | 已实现：只读/隐藏控制 |
| 风扇最小/最大转速读不到 | `F%dMn`/`F%dMx` 缺 | 回滚系统 Auto 并记录 `lastError` | 已实现 |
| 写入类型 | `F%dTg` 为 `flt` 或 `fpe2` | 按 `keyInfo` 实际类型编码并回读 | 已实现（本机 `flt` 已实测读取） |

## 4. 传感器与读数

| 能力 | 来源 | 状态 |
|---|---|---|
| 温度传感器枚举与读数 | SMC 温度键，`--sensors` | 已验证（本机 50 个温度键） |
| CPU 温度（大字与控制源） | 优先级选取 CPU 相关键（本机 `TC0F/TC0E` 等，约 64–69°C） | 已验证 |
| GPU 温度 | GPU 相关温度键，缺失时回退显示 | 已验证（本机回退与 CPU 同值，界面已注明来源） |
| 风扇转速/范围/目标/模式 | `F%dAc/Mn/Mx/Tg/Md`、`FS!`、`FNum` | 已验证（只读） |
| 电量/充电/适配器/剩余时间 | IOPS | 已验证 |
| 健康度/循环/设计容量/当前容量 | AppleSmartBattery 与 IOPS | 已验证（本机健康 83.6%、循环 406、2222/7348 mAh、设计 8790 mAh） |
| 电池温度 | AppleSmartBattery `Temperature`（1/100°C） | 已验证（本机约 31°C） |
| 功率分流 | 适配器输入 − 电池功率 ≈ 系统功率 | 已验证（近似值，界面标注） |
| 耗电 App 排行 | 进程 CPU 时间差 + 自身能耗估算 | 已验证（自研近似排行，非私有 `task_info` 能耗接口） |
| 菜单栏/快捷指令/更新/校准/定时任务 | App 内实现 | 编译通过；交互未逐项人工验证 |

## 5. 最低系统与硬件

- macOS 13 Ventura 及以上（部署目标 `13.0`），Swift 5 语言模式，Swift 6 工具链可编译。
- 有 AppleSMC 的 Mac（Intel 或 Apple Silicon）；无 SMC 的环境自动进入只读/不可用提示。
- 应用本体为当前架构构建；`sh scripts/build_app.sh --universal` 可生成 x86_64 + arm64 通用二进制（需完整 Xcode）。

## 6. 真机验证清单（按机型补全此表）

在目标机器上执行：

```sh
# 只读事实采集（无需 root）
.build/release/banlance-probe
.build/release/banlance-probe --charge
# 受控写入自检（需要管理员密码；自动回读并恢复）
sudo .build/release/banlanced --self-test
```

将 `--charge` 的键存在情况与本表对照；如发现新键/新版本策略，请提 issue 并附 `banlance-probe --json` 输出。
