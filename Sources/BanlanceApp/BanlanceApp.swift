import SwiftUI
import AppKit
import AppIntents
import BanlanceKit

// MARK: - 应用入口

@main
struct BanlanceAppMain: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var model = AppModel()
    @Environment(\.openWindow) private var aboutWindow

    var body: some Scene {
        // 使用单实例 Window（而不是 WindowGroup）：点击 Dock / 菜单栏「打开主窗口」只聚焦已有窗口，
        // 不会每次弹出新窗口；关闭后再次打开仍是同一个主窗口。
        Window(L("衡 Banlance"), id: "main") {
            RootView()
                .environmentObject(model)
                .frame(minWidth: 1110, minHeight: 720)
                .background(Color.bBg)
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1240, height: 820)
        .windowResizability(.contentMinSize)
        .commands {
            CommandGroup(replacing: .newItem) { }
            CommandGroup(replacing: .appInfo) {
                Button(L("关于衡 Banlance")) {
                    aboutWindow(id: "about")
                    NSApp.activate(ignoringOtherApps: true)
                }
            }
            CommandMenu(L("控制")) {
                Button(L("设置上限 80%")) { model.setChargeLimit(80) }
                Button(L("设置上限 60%")) { model.setChargeLimit(60) }
                Divider()
                Button(L("临时充满")) { model.setTopUp(!model.helperState.topUpActive) }
                Button(L("停止临时充满")) { model.setTopUp(false) }
                Divider()
                Button(L("风扇：安静")) { model.setFanMode(.quiet) }
                Button(L("风扇：均衡")) { model.setFanMode(.balanced) }
                Button(L("风扇：性能")) { model.setFanMode(.performance) }
                Button(L("一键恢复系统自动")) { model.restoreAll() }
            }
        }

        // 「关于」独立小窗（类似豆包 About）：不把用户带进主界面
        Window(L("关于衡 Banlance"), id: "about") {
            AboutWindowView()
                .environmentObject(model)
        }
        .windowStyle(.hiddenTitleBar)
        .windowResizability(.contentSize)
        .defaultSize(width: 404, height: 552)

        MenuBarExtra {
            MenuBarPanel()
                .environmentObject(model)
        } label: {
            // 用 SwiftUI 直接绘制模板图标：不依赖 NSImage 模板标记，避免在部分系统上显示成黑方块
            MenuBarGlyph(charging: model.battery.isCharging)
        }
        .menuBarExtraStyle(.window)
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    /// 是否隐藏 Dock 图标（由设置驱动；默认隐藏，让 Dock 只留给办公软件）
    nonisolated(unsafe) static var hideDockIcon = true

    static func applyDockVisibility(hidden: Bool) {
        hideDockIcon = hidden
        let policy: NSApplication.ActivationPolicy = hidden ? .accessory : .regular
        if Thread.isMainThread {
            NSApp.setActivationPolicy(policy)
        } else {
            DispatchQueue.main.async { NSApp.setActivationPolicy(policy) }
        }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        FileLogger.shared.log("didFinishLaunching, snapshot=\(CommandLine.arguments.contains("--snapshot"))")
        // 自检截图需要常规窗口层级（且不能是 accessory），否则抓不到主窗口
        let isSnapshot = CommandLine.arguments.contains("--snapshot")
        NSApp.setActivationPolicy(isSnapshot ? .regular : (Self.hideDockIcon ? .accessory : .regular))
        NSApp.activate(ignoringOtherApps: true)
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
            for w in NSApp.windows where w.canBecomeMain && w.frame.width > 600 {
                w.makeKeyAndOrderFront(nil)
            }
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        // 关闭主窗口后仍驻留菜单栏，方便快捷控制
        false
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        // 点 Dock（若显示）或再次点菜单栏「打开主窗口」时，把主窗口叫回来
        if !flag {
            for w in sender.windows where w.canBecomeMain {
                w.makeKeyAndOrderFront(nil)
            }
        }
        NSApp.activate(ignoringOtherApps: true)
        return true
    }

    /// 主窗口关闭后不退出；若开启了隐藏 Dock，则回到 accessory 状态
    func applicationDidHide(_ notification: Notification) {
        if Self.hideDockIcon { NSApp.setActivationPolicy(.accessory) }
    }
}

// MARK: - 菜单栏图标（运行时自绘模板图标）

enum MenuBarIcon {
    static let charging: NSImage = draw(charging: true)
    static let normal: NSImage = draw(charging: false)

    /// 18×18 模板图片：圆形轮廓 + 中间闪电/叶片造型，随系统菜单栏明暗自动着色
    private static func draw(charging: Bool) -> NSImage {
        let size = NSSize(width: 18, height: 18)
        let img = NSImage(size: size, flipped: false) { _ in
            NSColor.black.setStroke()
            NSColor.black.setFill()
            // 外圈（缺口圆环，像一枚仪表）
            let ring = NSBezierPath()
            ring.appendArc(withCenter: NSPoint(x: 9, y: 9), radius: 7.2, startAngle: 135, endAngle: 45, clockwise: false)
            ring.lineWidth = 1.9
            ring.lineCapStyle = .round
            ring.stroke()
            // 中央指针 / 闪电
            let bolt = NSBezierPath()
            if charging {
                bolt.move(to: NSPoint(x: 10.2, y: 13.2))
                bolt.line(to: NSPoint(x: 6.0, y: 7.6))
                bolt.line(to: NSPoint(x: 8.8, y: 7.6))
                bolt.line(to: NSPoint(x: 7.6, y: 3.6))
                bolt.line(to: NSPoint(x: 12.2, y: 9.4))
                bolt.line(to: NSPoint(x: 9.4, y: 9.4))
                bolt.close()
            } else {
                bolt.move(to: NSPoint(x: 9, y: 9))
                bolt.line(to: NSPoint(x: 12.6, y: 12.4))
                bolt.line(to: NSPoint(x: 11.2, y: 12.8))
                bolt.line(to: NSPoint(x: 9.1, y: 10.7))
                bolt.line(to: NSPoint(x: 6.6, y: 13.0))
                bolt.line(to: NSPoint(x: 5.6, y: 12.0))
                bolt.close()
                bolt.fill()
                let dot = NSBezierPath(ovalIn: NSRect(x: 7.6, y: 7.6, width: 2.8, height: 2.8))
                dot.fill()
            }
            bolt.fill()
            return true
        }
        img.isTemplate = true
        return img
    }
}

/// 菜单栏图标：纯 SwiftUI 形状（模板色），不会出现黑方块
struct MenuBarGlyph: View {
    var charging: Bool

    var body: some View {
        ZStack {
            // 外圈：缺口圆环（仪表造型）
            Circle()
                .trim(from: 0.12, to: 0.88)
                .stroke(style: StrokeStyle(lineWidth: 1.9, lineCap: .round))
                .frame(width: 15, height: 15)
            // 中央闪电 / 指针
            if charging {
                Image(systemName: "bolt.fill")
                    .font(.system(size: 8.5, weight: .bold))
                    .offset(x: 0.3, y: 0.3)
            } else {
                Circle().frame(width: 4.5, height: 4.5)
            }
        }
        .frame(width: 18, height: 18)
        .help(charging ? L("充电中") : L("衡 Banlance"))
    }
}

struct MenuBarLabel: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        MenuBarGlyph(charging: model.battery.isCharging)
    }
}

struct MenuBarPanel: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.openWindow) private var openWindow

    private var pluggedIn: Bool {
        model.battery.isPluggedIn && ProcessInfo.processInfo.environment["BANLANCE_SIM_BATTERY"] != "1"
    }

    private var limit: Int { model.helperState.chargeLimit > 0 ? model.helperState.chargeLimit : 100 }

    var body: some View {
        // 紧凑版：只保留 电池 + 功率 + 一行风扇模式，不再堆完整预设列表
        VStack(spacing: 0) {
            header.padding(.horizontal, 14).padding(.top, 11).padding(.bottom, 8)
            Divider().overlay(Color.bOverlay(0.10))
            VStack(alignment: .leading, spacing: 12) {
                batterySection
                miniPowerRow
                fanSectionCompact
            }
            .padding(.horizontal, 14).padding(.vertical, 11)
            Divider().overlay(Color.bOverlay(0.10))
            footer.padding(.horizontal, 14).padding(.vertical, 9)
        }
        .frame(width: 320)
        .background(VisualEffectView(material: .popover, blending: .behindWindow).ignoresSafeArea())
    }

    // MARK: 顶部（只有身份与温度单位，不再堆指标）

    private var header: some View {
        HStack(spacing: 9) {
            ZStack {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(LinearGradient(colors: [.bOrange, .bPurple], startPoint: .topLeading, endPoint: .bottomTrailing))
                    .frame(width: 26, height: 26)
                Text("衡").font(.bText(13, .bold)).foregroundStyle(.white)
            }
            VStack(alignment: .leading, spacing: 1) {
                Text("Heng Banlance").font(.bText(12.5, .semibold)).foregroundStyle(Color.bText)
                HStack(spacing: 4) {
                    Circle().fill(model.helperOnline ? Color.bGreen : Color.bOrange).frame(width: 5, height: 5)
                    Text(model.helperOnline ? L("Helper 在线") : L("只读模式"))
                        .font(.bText(9.5)).foregroundStyle(Color.bText3)
                }
            }
            Spacer(minLength: 6)
            Button {
                let next: TempUnitOption = model.tempUnit == .system ? .celsius
                    : (model.tempUnit == .celsius ? .fahrenheit : .system)
                model.setTempUnit(next)
            } label: {
                Text(TempFmt.suffix)
                    .font(.bNum(11, .semibold))
                    .padding(.horizontal, 7).padding(.vertical, 3)
                    .background(Capsule().fill(Color.bOverlay(0.06)))
                    .foregroundStyle(Color.bText2)
            }
            .buttonStyle(.plain)
            .help(L("切换温度单位（右键菜单可精确选择）"))
            .contextMenu(menuItems: {
                ForEach(TempUnitOption.allCases) { opt in
                    Button(opt.title(en: L10n.isEnglish)) { model.setTempUnit(opt) }
                }
            })
        }
    }

    // MARK: 上半部分：电池

    private var batterySection: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionTitle(icon: "battery.100", title: L("电池"),
                         trailing: model.battery.isCharging ? L("充电中")
                            : (pluggedIn ? L("已接电源") : L("电池供电")),
                         tint: model.battery.isCharging ? .bGreen : (pluggedIn ? .bBlue : .bOrange))
            batteryBar
            HStack(spacing: 6) {
                Text(L("上限")).font(.bText(10)).foregroundStyle(Color.bText3)
                Text("\(limit)%").font(.bNum(11.5, .semibold)).foregroundStyle(Color.bOrange)
                Spacer(minLength: 4)
                ForEach([80, 60, 100], id: \.self) { v in
                    let on = model.helperOnline && model.helperState.chargeLimit == v
                    Button { model.setChargeLimit(v) } label: {
                        Text(v == 100 ? L("充满") : "\(v)%")
                            .font(.bNum(10.5, .semibold)).monospacedDigit()
                            .padding(.horizontal, 8).padding(.vertical, 3.5)
                            .background(Capsule().fill(on ? Color.bOrange : Color.bOverlay(0.07)))
                            .foregroundStyle(on ? Color.bOnAccent : Color.bText2)
                    }
                    .buttonStyle(.plain)
                    .disabled(!model.controlAvailable)
                }
            }
        }
    }

    private var batteryBar: some View {
        GeometryReader { g in
            let w = g.size.width
            let pct = min(max(model.battery.percent / 100, 0), 1)
            let limitX = w * CGFloat(min(max(Double(limit) / 100, 0), 1))
            ZStack(alignment: .leading) {
                Capsule().fill(Color.bOverlay(0.08))
                Capsule()
                    .fill(LinearGradient(colors: model.battery.percent < 20 ? [.bRed, .bOrange] : [.bTeal, .bBlue],
                                         startPoint: .leading, endPoint: .trailing))
                    .frame(width: max(6, w * pct))
                if limit > 0 && limit < 100 {
                    RoundedRectangle(cornerRadius: 1)
                        .fill(Color.white.opacity(0.85))
                        .frame(width: 2, height: 16)
                        .offset(x: max(0, min(w - 2, limitX - 1)))
                }
                HStack(spacing: 5) {
                    Text(String(format: "%.0f%%", model.battery.percent))
                        .font(.bNum(12.5, .bold)).monospacedDigit()
                        .foregroundStyle(.white)
                    if model.battery.isCharging {
                        Image(systemName: "bolt.fill").font(.system(size: 9, weight: .bold)).foregroundStyle(.white.opacity(0.9))
                    }
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 10)
            }
        }
        .frame(height: 26)
    }

    private var miniPowerRow: some View {
        let p = model.battery.power
        let battery = p.battery
        let batteryLabel = abs(battery) < 0.1 ? L("电池待机") : (battery > 0 ? L("电池充入") : L("电池放出"))
        return HStack(spacing: 6) {
            miniMetric(icon: "powerplug.fill", title: L("适配器"),
                       value: String(format: "%.1f W", p.adapterIn), tint: .bBlue)
            Image(systemName: "chevron.right").font(.system(size: 8, weight: .semibold)).foregroundStyle(Color.bText3)
            miniMetric(icon: "desktopcomputer", title: L("系统使用"),
                       value: String(format: "%.1f W", p.system), tint: .bPurple)
            Image(systemName: "chevron.right").font(.system(size: 8, weight: .semibold)).foregroundStyle(Color.bText3)
            miniMetric(icon: "battery.50", title: batteryLabel,
                       value: String(format: "%.1f W", abs(battery)), tint: .bOrange)
        }
    }

    private func miniMetric(icon: String, title: String, value: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 3) {
                Image(systemName: icon).font(.system(size: 8.5, weight: .semibold)).foregroundStyle(tint)
                Text(title).font(.bText(9)).foregroundStyle(Color.bText3).lineLimit(1)
            }
            Text(value).font(.bNum(12, .semibold)).monospacedDigit().foregroundStyle(Color.bText)
                .lineLimit(1).minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 8).padding(.vertical, 7)
        .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Color.bOverlay(0.04)))
    }

    // MARK: 下半部分：风扇（紧凑，一行模式切换）

    private var fanSectionCompact: some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionTitle(icon: model.hasFans ? "fanblades.fill" : "fanblades.slash",
                         title: L("风扇"),
                         trailing: model.hasFans ? L(model.fanMode.title) : L("被动散热"),
                         tint: model.fanMode == .max ? .bRed : .bBlue)
            if model.hasFans {
                HStack(spacing: 6) {
                    ForEach(model.fans.fans.prefix(2)) { fan in
                        HStack(spacing: 5) {
                            Image(systemName: "fanblades").font(.system(size: 9.5, weight: .semibold))
                                .foregroundStyle(fan.forced ? Color.bOrange : Color.bBlue)
                            Text(String(format: "%.0f", fan.actualRPM ?? 0))
                                .font(.bNum(11.5, .semibold)).monospacedDigit().foregroundStyle(Color.bText)
                            Text(L("RPM")).font(.bNum(9)).foregroundStyle(Color.bText3)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 5)
                        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color.bOverlay(0.045)))
                    }
                }
                HStack(spacing: 4) {
                    ForEach(presetItems, id: \.0) { item in
                        let on = model.fanMode == item.0
                        Button { model.setFanMode(item.0) } label: {
                            Text(item.1)
                                .font(.bText(10, on ? .semibold : .medium))
                                .lineLimit(1)
                                .frame(maxWidth: .infinity).padding(.vertical, 4.5)
                                .background(RoundedRectangle(cornerRadius: 6, style: .continuous)
                                    .fill(on ? Color.bBlue : Color.bOverlay(0.055)))
                                .foregroundStyle(on ? Color.bOnAccent : Color.bText2)
                        }
                        .buttonStyle(.plain)
                        .disabled(!model.fanControlAvailable)
                        .opacity(model.fanControlAvailable ? 1 : 0.5)
                    }
                }
            } else {
                Text(L("此机型没有可控风扇，仅显示温度"))
                    .font(.bText(10.5)).foregroundStyle(Color.bText3)
            }
        }
    }

    private var presetItems: [(FanMode, String, String, String)] {
        [(.auto, L("自动"), L("按温度曲线调速"), "gearshape.fill"),
         (.quiet, L("安静"), L("优先静音，温度上限更宽松"), "moon.fill"),
         (.balanced, L("均衡"), L("噪音与温度折中"), "dial.medium.fill"),
         (.performance, L("性能"), L("更早提速，压制温度"), "bolt.fill"),
         (.max, L("全速"), L("恒定 100% 转速"), "hurricane")]
    }

    private func sectionTitle(icon: String, title: String, trailing: String, tint: Color) -> some View {
        HStack(spacing: 6) {
            Image(systemName: icon).font(.system(size: 10, weight: .semibold)).foregroundStyle(tint)
            Text(title).font(.bText(11, .semibold)).foregroundStyle(Color.bText)
            Spacer(minLength: 6)
            Text(trailing)
                .font(.bText(9.5, .medium))
                .lineLimit(1).fixedSize()
                .padding(.horizontal, 7).padding(.vertical, 2)
                .background(Capsule().fill(tint.opacity(0.12)))
                .foregroundStyle(tint)
        }
    }

    // MARK: 底部

    private var footer: some View {
        HStack(spacing: 7) {
            Button(L("主窗口")) {
                openWindow(id: "main")
                NSApp.activate(ignoringOtherApps: true)
            }
            .buttonStyle(CapsuleButtonStyle(tint: .bOrange, filled: true, compact: true))
            .help(L("打开主窗口"))

            Button {
                openWindow(id: "about")
                NSApp.activate(ignoringOtherApps: true)
            } label: {
                Text(L("关于")).font(.bText(11.5, .medium))
            }
            .buttonStyle(CapsuleButtonStyle(tint: .bText2, filled: false, compact: true))

            Button {
                model.page = .settings
                openWindow(id: "main")
                NSApp.activate(ignoringOtherApps: true)
            } label: {
                Image(systemName: "gearshape").font(.system(size: 11, weight: .semibold))
            }
            .buttonStyle(CapsuleButtonStyle(tint: .bText2, filled: false, compact: true))
            .help(L("设置"))

            Spacer(minLength: 2)
            Button {
                NSApp.terminate(nil)
            } label: {
                Image(systemName: "power").font(.system(size: 11, weight: .semibold))
            }
            .buttonStyle(CapsuleButtonStyle(tint: .bText2, filled: false, compact: true))
            .help(L("退出 衡 Banlance"))
        }
    }
}

// MARK: - 快捷指令 App Intents

enum FanModeEntity: String, AppEnum {
    case auto, quiet, balanced, performance
    static var typeDisplayRepresentation: TypeDisplayRepresentation = "风扇模式"
    static var caseDisplayRepresentations: [FanModeEntity: DisplayRepresentation] {
        [.auto: "自动", .quiet: "安静", .balanced: "均衡", .performance: "性能"]
    }
    var mode: FanMode {
        switch self {
        case .auto: return .auto
        case .quiet: return .quiet
        case .balanced: return .balanced
        case .performance: return .performance
        }
    }
}

@available(macOS 13.0, *)
struct SetChargeLimitIntent: AppIntent {
    static var title: LocalizedStringResource = "设置充电上限"
    static var description = IntentDescription("把衡 Banlance 的充电上限设为 50–100%（需已安装特权 Helper）")
    static var openAppWhenRun = false

    @Parameter(title: "上限百分比", default: 80, inclusiveRange: (50, 100))
    var limit: Int

    func perform() async throws -> some IntentResult & ProvidesDialog {
        guard let token = HelperClient.readToken() else {
            return .result(dialog: "特权 Helper 未安装，请先在衡 Banlance 中安装。")
        }
        var req = HelperRequest(token: token, command: "setLimit")
        req.limit = max(50, min(100, limit))
        if let resp = HelperClient(token: token).send(req), resp.ok {
            return .result(dialog: "充电上限已设为 \(req.limit!)%。")
        }
        return .result(dialog: "设置失败：Helper 未响应或写入被系统拒绝。")
    }
}

@available(macOS 13.0, *)
struct TopUpIntent: AppIntent {
    static var title: LocalizedStringResource = "临时充满电池"
    static var description = IntentDescription("把电池临时充到 100%，完成后自动恢复充电上限")
    static var openAppWhenRun = false

    @Parameter(title: "开启", default: true)
    var enabled: Bool

    func perform() async throws -> some IntentResult & ProvidesDialog {
        guard let token = HelperClient.readToken() else {
            return .result(dialog: "特权 Helper 未安装，请先在衡 Banlance 中安装。")
        }
        var req = HelperRequest(token: token, command: "setTopUp")
        req.enabled = enabled
        if let resp = HelperClient(token: token).send(req), resp.ok {
            return .result(dialog: enabled ? IntentDialog(stringLiteral: "已开启临时充满至 100%。") : IntentDialog(stringLiteral: "已停止临时充满。"))
        }
        return .result(dialog: "操作失败：请确认 Helper 在线。")
    }
}

@available(macOS 13.0, *)
struct SetFanModeIntent: AppIntent {
    static var title: LocalizedStringResource = "切换风扇模式"
    static var description = IntentDescription("把衡 Banlance 的风扇切换到 自动 / 安静 / 均衡 / 性能")
    static var openAppWhenRun = false

    @Parameter(title: "风扇模式")
    var mode: FanModeEntity

    init() {}

    init(mode: FanModeEntity) { self.mode = mode }

    func perform() async throws -> some IntentResult & ProvidesDialog {
        guard let token = HelperClient.readToken() else {
            return .result(dialog: "特权 Helper 未安装，请先在衡 Banlance 中安装。")
        }
        var req = HelperRequest(token: token, command: "setFanMode")
        req.mode = mode.mode.rawValue
        if let resp = HelperClient(token: token).send(req), resp.ok {
            return .result(dialog: "风扇已切换到\(mode.mode.title)。")
        }
        return .result(dialog: "切换失败：Helper 未响应或该机型不支持风扇控制。")
    }
}

@available(macOS 13.0, *)
struct BanlanceShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: SetChargeLimitIntent(),
            phrases: [
                "用\(.applicationName)设置充电上限",
                "让\(.applicationName)限制充电到 \(\.$limit) %",
            ],
            shortTitle: "设置充电上限",
            systemImageName: "battery.75percent"
        )
        AppShortcut(
            intent: TopUpIntent(),
            phrases: [
                "用\(.applicationName)临时充满电池",
                "让\(.applicationName)充满到百分之百",
            ],
            shortTitle: "临时充满电池",
            systemImageName: "bolt.fill"
        )
        AppShortcut(
            intent: SetFanModeIntent(),
            phrases: [
                "用\(.applicationName)切换风扇模式",
                "用\(.applicationName)把风扇切到\(\.$mode)",
            ],
            shortTitle: "切换风扇模式",
            systemImageName: "fanblades.fill"
        )
    }
}

// MARK: - 毛玻璃背景

struct VisualEffectView: NSViewRepresentable {
    var material: NSVisualEffectView.Material = .popover
    var blending: NSVisualEffectView.BlendingMode = .behindWindow

    func makeNSView(context: Context) -> NSVisualEffectView {
        let v = NSVisualEffectView()
        v.material = material
        v.blendingMode = blending
        v.state = .active
        v.isEmphasized = true
        return v
    }

    func updateNSView(_ v: NSVisualEffectView, context: Context) {
        v.material = material
        v.blendingMode = blending
    }
}
