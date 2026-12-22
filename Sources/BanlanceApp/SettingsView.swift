import SwiftUI
import BanlanceKit
import AppKit

/// 设置页：参照 macOS 系统设置的单列分组行式布局——
/// 左侧是标题与说明，右侧是控件，组与组之间用分隔和留白区分，不再使用卡片瀑布流。
struct SettingsView: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        ScrollPage {
            PageHeader(L("设置"), L("通用、菜单栏、采样、Helper 与数据")) {
                Pill(text: L("设置只保存在本机"), color: .bText2, icon: "internaldrive.fill")
            }
            VStack(spacing: 22) {
                generalGroup
                menuBarGroup
                samplingGroup
                helperGroup
                quitGroup
                privacyGroup
            }
            .frame(maxWidth: 820)
            .frame(maxWidth: .infinity)
        }
    }

    private var appearanceNow: String {
        switch model.settings.appearance {
        case .system:
            let dark = NSApp.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            return dark ? L("深色") : L("浅色")
        case .light: return L("浅色")
        case .dark: return L("深色")
        }
    }

    private var languageNow: String {
        switch L10n.current {
        case "en": return "English"
        default: return L("简体中文")
        }
    }

    // MARK: - 通用

    private var generalGroup: some View {
        SettingsGroup(title: L("通用"), icon: "gearshape.fill", tint: .bText2) {
            SettingsRow(title: L("外观"), desc: L("跟随系统，或固定浅色 / 深色") + " · " + L("当前") + " " + appearanceNow) {
                BSegmented(options: [
                    (AppAppearance.system, L("跟随系统"), nil),
                    (.light, L("浅色"), nil),
                    (.dark, L("深色"), nil),
                ], selection: Binding(get: { model.settings.appearance }, set: { model.setAppearance($0) }), tint: .bPurple)
                .frame(width: 260)
            }
            SettingsDivider()
            SettingsRow(title: L("界面语言"), desc: L("全部菜单、卡片与提示均为中英双版") + " · " + L("当前") + " " + languageNow) {
                BSegmented(options: [
                    ("system", L("跟随系统"), nil),
                    ("zh-Hans", L("简体中文"), nil),
                    ("en", "English", nil),
                ], selection: Binding(get: { model.settings.language }, set: { model.setLanguage($0) }), tint: .bBlue)
                .frame(width: 260)
            }
            SettingsDivider()
            SettingsRow(title: L("温度单位"), desc: L("默认跟随系统区域；也可手动固定为摄氏或华氏") + " · " + L("当前") + " " + TempFmt.suffix) {
                BSegmented(options: TempUnitOption.allCases.map { ($0, $0.title(en: L10n.isEnglish), nil) },
                           selection: Binding(get: { model.tempUnit }, set: { model.setTempUnit($0) }), tint: .bOrange)
                .frame(width: 260)
            }
            SettingsDivider()
            SettingsRow(title: L("登录后自动打开"),
                        desc: L("写入 LaunchAgents，登录时静默启动并常驻菜单栏")) {
                Toggle("", isOn: Binding(get: { model.settings.launchAtLogin }, set: { model.setLaunchAtLogin($0) }))
                    .labelsHidden().toggleStyle(BSwitchStyle(tint: .bGreen))
            }
            SettingsDivider()
            SettingsRow(title: L("关闭窗口后常驻菜单栏"),
                        desc: L("关闭主窗口不退出 App，菜单栏图标继续可用（推荐开启）")) {
                Toggle("", isOn: Binding(get: { model.settings.hideDockIcon }, set: { on in
                    model.updateSettings { $0.hideDockIcon = on }
                    AppDelegate.applyDockVisibility(hidden: on)
                }))
                .labelsHidden().toggleStyle(BSwitchStyle(tint: .bGreen))
            }
        }
    }

    // MARK: - 菜单栏

    private var menuBarGroup: some View {
        SettingsGroup(title: L("菜单栏"), icon: "menubar.rectangle", tint: .bBlue) {
            SettingsRow(title: L("快捷面板内容"), desc: L("面板包含电池、风扇、温度三项核心指标与功率分流")) {
                HStack(spacing: 6) {
                    Pill(text: L("电池"), color: .bGreen)
                    Pill(text: L("风扇"), color: .bBlue)
                    Pill(text: L("温度"), color: .bOrange)
                }
            }
        }
    }

    // MARK: - 采样

    private var samplingGroup: some View {
        SettingsGroup(title: L("刷新与采样"), icon: "timer", tint: .bTeal) {
            SettingsRow(title: L("刷新频率"), desc: L("UI 刷新间隔；Helper 内部采样固定 2.5 秒"),
                        trailing: String(format: L("%.1f 秒"), model.settings.refreshInterval)) {
                BSlider(value: Binding(get: { model.settings.refreshInterval },
                                       set: { v in model.updateSettings { $0.refreshInterval = v } }),
                        range: 1...10, step: 0.5, tint: .bTeal)
                .frame(width: 260)
            }
            SettingsDivider()
            SettingsRow(title: L("记录健康历史曲线"),
                        desc: L("每 5 分钟追加电量、健康、温度与转速到 history.jsonl，保留 90 天")) {
                Toggle("", isOn: Binding(get: { model.settings.historyEnabled }, set: { on in
                    model.updateSettings { $0.historyEnabled = on }
                }))
                .labelsHidden().toggleStyle(BSwitchStyle(tint: .bTeal))
            }
        }
    }

    // MARK: - Helper

    private var helperGroup: some View {
        SettingsGroup(title: L("特权 Helper"), icon: "lock.shield.fill", tint: .bOrange) {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(L("运行状态")).font(.bText(13, .semibold)).foregroundStyle(Color.bText)
                    Text(L("唯一允许写 SMC 的进程：白名单命令 + 参数校验 + 管理员授权"))
                        .font(.bText(11)).foregroundStyle(Color.bText3)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 8)
                Pill(text: model.helperOnline ? L("运行中") : (model.helperPresent ? L("未响应") : L("未安装")),
                     color: model.helperOnline ? .bGreen : (model.helperPresent ? .bOrange : .bText2),
                     icon: model.helperOnline ? "checkmark" : "exclamationmark")
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 11)

            SettingsDivider()
            VStack(spacing: 8) {
                InfoRow(label: L("Helper 版本"),
                        value: model.helperOnline ? (model.helperUpdateAvailable ? "\(model.caps.helperVersion) → \(BanlanceVersion.app)" : model.caps.helperVersion) : L("未连接"),
                        color: model.helperUpdateAvailable ? .bOrange : .bText)
                InfoRow(label: L("安装路径"), value: "/Library/PrivilegedHelperTools/com.banlance.helper".replacingOccurrences(of: "/", with: "/\u{200B}"), color: .bText2)
                InfoRow(label: L("充电控制方案"), value: model.helperOnline ? model.caps.chargeKind.rawValue : L("待探测"),
                        color: model.helperOnline && model.caps.chargeKind != .limited ? .bGreen : .bOrange)
                InfoRow(label: L("风扇控制"), value: model.helperOnline ? (model.caps.fanControl ? L("可用") : L("只读")) : L("待探测"),
                        color: model.helperOnline && model.caps.fanControl ? .bGreen : .bOrange)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)

            if model.helperUpdateAvailable {
                SettingsDivider()
                HStack(spacing: 8) {
                    Image(systemName: "arrow.triangle.2.circlepath").font(.system(size: 12, weight: .semibold)).foregroundStyle(Color.bOrange)
                    Text(Lf("Helper 有新版本（%@ → %@），更新后即可使用本版的充电与风扇控制。", model.caps.helperVersion as NSString, BanlanceVersion.app as NSString))
                        .font(.bText(11.5)).foregroundStyle(Color.bText2)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
            }

            if let msg = model.helperMessage {
                SettingsDivider()
                Text(msg).font(.bText(11.5)).foregroundStyle(Color.bText2)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
            }

            SettingsDivider()
            HStack(spacing: 9) {
                if model.helperBusy {
                    ProgressView().controlSize(.small)
                    Text(L("等待管理员授权…")).font(.bText(12)).foregroundStyle(Color.bText2)
                } else if model.helperPresent {
                    Button(L("重新安装 / 更新")) { model.installHelper() }
                        .buttonStyle(CapsuleButtonStyle(tint: .bOrange, filled: true, compact: true))
                    Button(L("卸载并恢复默认")) { model.uninstallHelper() }
                        .buttonStyle(CapsuleButtonStyle(tint: .bRed, filled: false, compact: true))
                } else {
                    Button(L("安装特权 Helper")) { model.installHelper() }
                        .buttonStyle(CapsuleButtonStyle(tint: .bOrange, filled: true, compact: true))
                }
                Spacer()
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 11)
        }
    }

    // MARK: - 退出

    private var quitGroup: some View {
        SettingsGroup(title: L("退出与恢复"), icon: "rectangle.portrait.and.arrow.right", tint: .bPurple) {
            SettingsRow(title: L("退出 App 时保持当前设置"),
                        desc: model.settings.quitBehavior == .keep
                            ? L("已开启：退出后 Helper 继续执行当前上限与风扇曲线")
                            : L("已关闭：退出时立即恢复充电 100% 与风扇自动")) {
                Toggle("", isOn: Binding(get: { model.settings.quitBehavior == .keep }, set: { model.setKeepOnQuit($0) }))
                    .labelsHidden().toggleStyle(BSwitchStyle(tint: .bPurple))
            }
            SettingsDivider()
            HStack(spacing: 8) {
                Image(systemName: "shield.lefthalf.filled").foregroundStyle(Color.bPurple)
                Text(L("Helper 崩溃、被卸载或系统重启后，一律自动恢复风扇自动与充电 100%。"))
                    .font(.bText(11)).foregroundStyle(Color.bText3)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer()
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
        }
    }

    // MARK: - 隐私与数据

    private var privacyGroup: some View {
        SettingsGroup(title: L("隐私与数据"), icon: "hand.raised.fill", tint: .bGreen) {
            SettingsRow(title: L("匿名兼容性数据"),
                        desc: L("只上报机型与硬件键语义，用于改进兼容性；拒绝不影响任何功能")) {
                HStack(spacing: 7) {
                    Pill(text: consentText, color: consentColor)
                    Button(L("查看内容")) { model.generateTelemetryReport() }
                        .buttonStyle(CapsuleButtonStyle(tint: .bText2, filled: false, compact: true))
                    Button(L("同意")) { model.setDataConsent(.granted) }
                        .buttonStyle(CapsuleButtonStyle(tint: .bGreen, filled: model.settings.dataConsent != .granted, compact: true))
                    Button(L("拒绝")) { model.setDataConsent(.denied) }
                        .buttonStyle(CapsuleButtonStyle(tint: .bText2, filled: model.settings.dataConsent == .denied, compact: true))
                }
            }
            SettingsDivider()
            SettingsRow(title: L("数据存储位置"), desc: L("设置、预设、历史与二维码，全部只在本机")) {
                Button {
                    NSWorkspace.shared.open(AppPaths.appSupport)
                } label: {
                    HStack(spacing: 5) { Image(systemName: "folder"); Text(L("打开数据目录")) }
                }
                .buttonStyle(CapsuleButtonStyle(tint: .bText2, filled: false, compact: true))
            }
            SettingsDivider()
            SettingsRow(title: L("诊断与日志"), desc: L("导出机型、读数快照与日志，便于排查问题；不含序列号与赞赏码")) {
                HStack(spacing: 7) {
                    Button {
                        model.exportDiagnostics()
                    } label: {
                        HStack(spacing: 5) { Image(systemName: "square.and.arrow.up"); Text(L("导出诊断包")) }
                    }
                    .buttonStyle(CapsuleButtonStyle(tint: .bAmber, filled: false, compact: true))
                    Button(L("恢复默认设置")) { model.restoreDefaultSettings() }
                        .buttonStyle(CapsuleButtonStyle(tint: .bRed, filled: false, compact: true))
                }
            }
            if !model.telemetryStatus.isEmpty {
                SettingsDivider()
                HStack {
                    Text(model.telemetryStatus).font(.bText(11)).foregroundStyle(Color.bText3)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer()
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
            }
        }
    }

    private var consentText: String {
        switch model.settings.dataConsent {
        case .granted: return L("已同意")
        case .denied: return L("已拒绝")
        case .undecided: return L("未选择")
        }
    }

    private var consentColor: Color {
        switch model.settings.dataConsent {
        case .granted: return .bGreen
        case .denied: return .bText2
        case .undecided: return .bOrange
        }
    }
}

// MARK: - 设置分组与行

struct SettingsGroup<Content: View>: View {
    let title: String
    var icon: String = "gearshape.fill"
    var tint: Color = .bText2
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: icon).font(.system(size: 10.5, weight: .semibold)).foregroundStyle(tint)
                Text(title)
                    .font(.bText(12, .semibold))
                    .foregroundStyle(Color.bText2)
                    .textCase(.uppercase)
                    .kerning(0.4)
                Spacer()
            }
            .padding(.leading, 4)
            VStack(spacing: 0) { content }
                .background(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(Color.bPanel)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(Color.bOverlay(0.06), lineWidth: 1)
                )
        }
    }
}

struct SettingsRow<Trailing: View>: View {
    let title: String
    var desc: String? = nil
    var trailing: String? = nil
    @ViewBuilder var control: Trailing

    var body: some View {
        HStack(alignment: .center, spacing: 14) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(title).font(.bText(13, .medium)).foregroundStyle(Color.bText)
                    if let trailing {
                        Text(trailing).font(.bNum(11.5, .semibold)).foregroundStyle(Color.bText3)
                    }
                }
                if let desc {
                    Text(desc)
                        .font(.bText(11)).foregroundStyle(Color.bText3)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            control
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
    }
}

struct SettingsDivider: View {
    var body: some View {
        Rectangle().fill(Color.bOverlay(0.06)).frame(height: 1).padding(.leading, 14)
    }
}
