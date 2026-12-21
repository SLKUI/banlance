import SwiftUI
import BanlanceKit
import AppKit

struct SettingsView: View {
    @EnvironmentObject var model: AppModel


    var body: some View {
        ScrollPage {
            PageHeader(L("设置"), L("启动项、菜单栏、刷新频率与数据管理")) {
                Pill(text: L("设置保存在本机"), color: .bText2, icon: "internaldrive.fill")
            }
            // 两列瀑布流（按列堆叠，而不是按行网格）：卡片高度不一致时不会留下大块空白
            HStack(alignment: .top, spacing: 18) {
                VStack(spacing: 18) {
                    appearanceCard
                    helperCard
                    refreshCard
                    quitCard
                }
                .frame(maxWidth: .infinity)
                VStack(spacing: 18) {
                    launchCard
                    menuBarCard
                    dataCard
                    consentCard
                }
                .frame(maxWidth: .infinity)
            }
        }
    }

    // MARK: 外观与语言

    private var appearanceCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            CardTitle(L("外观与语言"), subtitle: L("跟随系统或手动切换，切换后立即生效"), icon: "circle.leipen", tint: .bPurple)
            VStack(alignment: .leading, spacing: 7) {
                Text(L("外观")).font(.bText(11.5, .medium)).foregroundStyle(Color.bText3)
                BSegmented(options: [
                    (AppAppearance.system, L("跟随系统"), nil),
                    (.light, L("浅色"), nil),
                    (.dark, L("深色"), nil),
                ], selection: Binding(get: { model.settings.appearance }, set: { model.setAppearance($0) }), tint: .bPurple)
            }
            VStack(alignment: .leading, spacing: 7) {
                Text(L("界面语言")).font(.bText(11.5, .medium)).foregroundStyle(Color.bText3)
                BSegmented(options: [
                    ("system", L("跟随系统"), nil),
                    ("zh-Hans", L("简体中文"), nil),
                    ("en", "English", nil),
                ], selection: Binding(get: { model.settings.language }, set: { model.setLanguage($0) }), tint: .bBlue)
            }
            Text(L("英文界面覆盖全部菜单、卡片与提示；个别来自系统硬件的名称（如传感器键名）保持原样。"))
                .font(.bText(10.5)).foregroundStyle(Color.bText3).fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    // MARK: 数据授权

    private var consentCard: some View {
        VStack(alignment: .leading, spacing: 13) {
            CardTitle(L("数据授权"), subtitle: L("匿名兼容性数据，用于改进机型覆盖与按键兼容"), icon: "hand.raised.fill", tint: .bGreen) {
                Pill(text: consentPill.text, color: consentPill.color)
            }
            Text(L("可随时在这里更改。拒绝不影响任何功能；无论同意与否，软件都不会上传序列号、作者联系方式或赞赏码。"))
                .font(.bText(11.5)).foregroundStyle(Color.bText2).fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 9) {
                Button(L("我同意（匿名）")) { model.setDataConsent(.granted) }
                    .buttonStyle(CapsuleButtonStyle(tint: .bGreen, filled: model.settings.dataConsent != .granted, compact: true))
                Button(L("不同意")) { model.setDataConsent(.denied) }
                    .buttonStyle(CapsuleButtonStyle(tint: .bText2, filled: model.settings.dataConsent == .denied, compact: true))
                Button(L("查看将上报的内容")) { model.generateTelemetryReport() }
                    .buttonStyle(CapsuleButtonStyle(tint: .bText2, filled: false, compact: true))
            }
            Rectangle().fill(Color.bOverlay(0.06)).frame(height: 1)
            VStack(alignment: .leading, spacing: 7) {
                Text(L("上报到自己的 GitHub 仓库（可选）")).font(.bText(11.5, .semibold)).foregroundStyle(Color.bText2)
                HStack(spacing: 8) {
                    TextField("owner/repo", text: Binding(
                        get: { model.settings.githubRepo },
                        set: { v in model.updateSettings { $0.githubRepo = v } }))
                        .textFieldStyle(.plain)
                        .font(.bNum(11.5))
                        .padding(.horizontal, 9).padding(.vertical, 7)
                        .background(Color.bInset, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    SecureField(L("Token（仅存本机）"), text: Binding(
                        get: { model.settings.githubToken },
                        set: { v in model.updateSettings { $0.githubToken = v } }))
                        .textFieldStyle(.plain)
                        .font(.bNum(11.5))
                        .padding(.horizontal, 9).padding(.vertical, 7)
                        .background(Color.bInset, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                }
                HStack(spacing: 9) {
                    Button(L("立即上报一次")) {
                        model.generateTelemetryReport()
                        if model.settings.githubRepo.isEmpty || model.settings.githubToken.isEmpty {
                            model.telemetryStatus = L("请先填写 owner/repo 与 Token。")
                        }
                    }
                    .buttonStyle(CapsuleButtonStyle(tint: .bGreen, filled: false, compact: true))
                    TextField("branch", text: Binding(
                        get: { model.settings.githubBranch },
                        set: { v in model.updateSettings { $0.githubBranch = v } }))
                        .textFieldStyle(.plain)
                        .font(.bNum(11)).frame(width: 74)
                        .padding(.horizontal, 8).padding(.vertical, 6)
                        .background(Color.bInset, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                }
                Text(L("每份报告写成 reports/ 下的一个 JSON 文件，经 GitHub Contents API 提交到你的仓库。Token 需要 repo 的 Contents 写权限，只保存在本机。"))
                    .font(.bText(10.5)).foregroundStyle(Color.bText3).fixedSize(horizontal: false, vertical: true)
            }
            Text(model.telemetryStatus).font(.bText(10.5)).foregroundStyle(Color.bText3)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    private var consentPill: (text: String, color: Color) {
        switch model.settings.dataConsent {
        case .granted: return (L("已同意"), .bGreen)
        case .denied: return (L("已拒绝"), .bText2)
        case .undecided: return (L("未选择"), .bOrange)
        }
    }

    // MARK: 开机启动

    private var launchCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            CardTitle(L("开机启动"), subtitle: L("登录后在后台启动衡 Banlance 并驻留菜单栏"), icon: "power.circle.fill", tint: .bGreen)
            settingToggle(title: L("登录后自动打开"),
                          desc: L("写入 ~/Library/LaunchAgents/com.banlance.app.plist（当前分发为 ad-hoc 签名，LaunchAgent 方式最稳定）"),
                          isOn: model.settings.launchAtLogin) { on in
                model.setLaunchAtLogin(on)
            }
            HStack(spacing: 8) {
                Image(systemName: model.settings.launchAtLogin ? "checkmark.circle.fill" : "circle.dashed")
                    .foregroundStyle(model.settings.launchAtLogin ? Color.bGreen : Color.bText3)
                Text(model.settings.launchAtLogin ? L("已启用：下次登录自动打开") : L("未启用"))
                    .font(.bText(11.5)).foregroundStyle(Color.bText2)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    // MARK: Helper

    private var helperCard: some View {
        VStack(alignment: .leading, spacing: 13) {
            CardTitle(L("特权 Helper"), subtitle: L("唯一允许写 SMC 的进程：白名单命令 + 参数校验 + 管理员授权"),
                      icon: "lock.shield.fill", tint: .bOrange) {
                Pill(text: model.helperOnline ? L("运行中") : (model.helperPresent ? L("未响应") : L("未安装")),
                     color: model.helperOnline ? .bGreen : (model.helperPresent ? .bOrange : .bText2),
                     icon: model.helperOnline ? "checkmark" : "exclamationmark")
            }
            VStack(alignment: .leading, spacing: 7) {
                InfoRow(label: L("Helper 版本"), value: model.helperOnline ? model.caps.helperVersion : L("未连接"))
                InfoRow(label: L("安装路径"), value: "/Library/PrivilegedHelperTools/com.banlance.helper", color: .bText2)
                InfoRow(label: L("控制套接字"), value: "/var/run/banlance.sock（root:admin 0660）", color: .bText2)
                InfoRow(label: L("充电控制方案"), value: model.helperOnline ? model.caps.chargeKind.rawValue : L("待探测"), color: model.helperOnline && model.caps.chargeKind != .limited ? .bGreen : .bOrange)
                InfoRow(label: L("风扇控制"), value: model.helperOnline ? (model.caps.fanControl ? L("可用") : L("只读")) : L("待探测"), color: model.helperOnline && model.caps.fanControl ? .bGreen : .bOrange)
            }
            if let msg = model.helperMessage {
                Text(msg).font(.bText(11.5)).foregroundStyle(Color.bText2)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.bOverlay(0.045), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
            HStack(spacing: 10) {
                if model.helperBusy {
                    ProgressView().controlSize(.small)
                    Text(L("等待管理员授权…")).font(.bText(12)).foregroundStyle(Color.bText2)
                } else if model.helperPresent {
                    Button(L("重新安装 / 更新 Helper")) { model.installHelper() }
                        .buttonStyle(CapsuleButtonStyle(tint: .bOrange, filled: true, compact: true))
                    Button(L("卸载 Helper 并恢复默认")) { model.uninstallHelper() }
                        .buttonStyle(CapsuleButtonStyle(tint: .bRed, filled: false, compact: true))
                } else {
                    Button(L("安装特权 Helper")) { model.installHelper() }
                        .buttonStyle(CapsuleButtonStyle(tint: .bOrange, filled: true, compact: true))
                }
            }
            Text(L("安装时 macOS 会弹出管理员授权窗口。Helper 只接受白名单命令并校验参数范围；主 App 不直接写硬件。Helper 退出、崩溃或主 App 心跳超时，会自动恢复风扇自动与充电上限 100%。"))
                .font(.bText(10.5)).foregroundStyle(Color.bText3).fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    // MARK: 菜单栏

    private var menuBarCard: some View {
        VStack(alignment: .leading, spacing: 13) {
            CardTitle(L("菜单栏"), subtitle: L("菜单栏只显示图标，数值都在点开的面板里"), icon: "menubar.rectangle", tint: .bBlue)
            settingToggle(title: L("显示风扇图标"), desc: L("菜单栏在电池图标旁再显示一枚风扇图标（接管时实心）"), isOn: model.settings.menuBarShowFan) { on in
                model.updateSettings { $0.menuBarShowFan = on }
            }
            HStack(spacing: 8) {
                Image(systemName: "textformat").foregroundStyle(Color.bText3)
                Text(L("菜单栏不显示百分比与温度数字；电量、上限、风扇转速与温度都在快捷面板中查看。"))
                    .font(.bText(11)).foregroundStyle(Color.bText3).fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    // MARK: 刷新

    private var refreshCard: some View {
        VStack(alignment: .leading, spacing: 13) {
            CardTitle(L("刷新与采样"), subtitle: L("读数刷新频率（Helper 控制循环固定 2.5 秒）"), icon: "timer", tint: .bTeal) {
                Pill(text: String(format: L("%.1f 秒"), model.settings.refreshInterval), color: .bTeal)
            }
            BSlider(value: Binding(get: { model.settings.refreshInterval },
                                   set: { v in model.updateSettings { $0.refreshInterval = v } }),
                    range: 1...10, step: 0.5, tint: .bTeal)
            HStack {
                Text(L("1 秒（更实时）")).font(.bText(10.5)).foregroundStyle(Color.bText3)
                Spacer()
                Text(L("10 秒（更省电）")).font(.bText(10.5)).foregroundStyle(Color.bText3)
            }
            settingToggle(title: L("记录健康历史曲线"), desc: L("每 5 分钟把电量、健康度、温度、转速追加到本地 history.jsonl（保留 90 天）"),
                          isOn: model.settings.historyEnabled) { on in
                model.updateSettings { $0.historyEnabled = on }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    // MARK: 退出行为

    private var quitCard: some View {
        VStack(alignment: .leading, spacing: 13) {
            CardTitle(L("退出应用时"), subtitle: L("退出、崩溃或卸载后的恢复策略"), icon: "rectangle.portrait.and.arrow.right", tint: .bPurple)
            settingToggle(title: L("退出 App 时保持当前设置"),
                          desc: model.settings.quitBehavior == .keep
                            ? L("已开启：退出后 Helper 继续执行当前上限与风扇曲线（不再有心跳看门狗）。")
                            : L("已关闭（默认）：退出时立即恢复系统默认——充电上限 100%、风扇交还系统自动。"),
                          isOn: model.settings.quitBehavior == .keep) { on in
                model.setKeepOnQuit(on)
            }
            HStack(spacing: 8) {
                Image(systemName: "shield.lefthalf.filled").foregroundStyle(Color.bPurple)
                Text(L("无论此选项如何：Helper 崩溃、被卸载或系统重启后，都会自动恢复风扇自动与充电 100%。"))
                    .font(.bText(11)).foregroundStyle(Color.bText3).fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    // MARK: 数据

    private var dataCard: some View {
        VStack(alignment: .leading, spacing: 13) {
            CardTitle(L("数据与诊断"), subtitle: L("全部保存在本机，不收集隐私、不上传"), icon: "internaldrive.fill", tint: .bAmber)
            VStack(alignment: .leading, spacing: 7) {
                InfoRow(label: L("设置 / 预设 / 作者信息"), value: "~/Library/Application Support/Banlance/", color: .bText2)
                InfoRow(label: L("历史采样"), value: "\(model.history.count)" + L(" 条"), color: .bTeal)
                InfoRow(label: L("应用日志"), value: "~/Library/Logs/Banlance/app.log", color: .bText2)
            }
            HStack(spacing: 9) {
                Button {
                    model.exportDiagnostics()
                } label: {
                    HStack(spacing: 6) { Image(systemName: "square.and.arrow.up"); Text(L("导出诊断包")) }
                }
                .buttonStyle(CapsuleButtonStyle(tint: .bAmber, filled: false, compact: true))

                Button {
                    NSWorkspace.shared.open(AppPaths.appSupport)
                } label: {
                    HStack(spacing: 6) { Image(systemName: "folder"); Text(L("打开数据目录")) }
                }
                .buttonStyle(CapsuleButtonStyle(tint: .bText2, filled: false, compact: true))

                Button {
                    model.restoreDefaultSettings()
                } label: {
                    HStack(spacing: 6) { Image(systemName: "arrow.counterclockwise"); Text(L("恢复默认设置")) }
                }
                .buttonStyle(CapsuleButtonStyle(tint: .bRed, filled: false, compact: true))
            }
            if let zip = model.lastDiagnosticZip {
                Text("最近导出：\(zip.path)").font(.bText(10.5)).foregroundStyle(Color.bText3).lineLimit(2)
            }
            Text(L("诊断包含机型、系统版本、硬件读数快照与日志，不含作者联系方式、赞赏码与序列号。"))
                .font(.bText(10.5)).foregroundStyle(Color.bText3)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    private func settingToggle(title: String, desc: String, isOn: Bool, tint: Color = .bOrange, onChange: @escaping (Bool) -> Void) -> some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.bText(13, .semibold)).foregroundStyle(Color.bText)
                Text(desc).font(.bText(11)).foregroundStyle(Color.bText3).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            Toggle("", isOn: Binding(get: { isOn }, set: { onChange($0) }))
                .labelsHidden().toggleStyle(BSwitchStyle(tint: tint))
        }
    }
}
