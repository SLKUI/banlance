import SwiftUI
import AppKit
import AppIntents
import BanlanceKit

// MARK: - 应用入口

@main
struct BanlanceAppMain: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var model = AppModel()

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

        MenuBarExtra {
            MenuBarPanel()
                .environmentObject(model)
        } label: {
            MenuBarLabel()
                .environmentObject(model)
        }
        .menuBarExtraStyle(.window)
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        // 关闭主窗口后仍驻留菜单栏，方便快捷控制
        false
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag {
            for w in sender.windows where w.canBecomeMain {
                w.makeKeyAndOrderFront(nil)
            }
        }
        NSApp.activate(ignoringOtherApps: true)
        return true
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

struct MenuBarLabel: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        // 菜单栏只显示图标（不显示百分比/温度数字），细节都在点开的面板里
        HStack(spacing: 5) {
            Image(nsImage: model.battery.isCharging ? MenuBarIcon.charging : MenuBarIcon.normal)
                .renderingMode(.template)
            if model.settings.menuBarShowFan {
                Image(systemName: model.fanMode == .auto ? "fanblades" : "fanblades.fill")
                    .font(.system(size: 13, weight: .medium))
            }
        }
        .help(model.battery.present ? "\(Int(model.battery.percent))% · 上限 \(model.helperState.chargeLimit)%" : L("衡 Banlance"))
    }
}

struct MenuBarPanel: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            // 顶部：品牌 + 电量 + Helper 状态
            HStack(spacing: 10) {
                ZStack {
                    Circle().fill(LinearGradient(colors: [.bOrange, .bPurple], startPoint: .topLeading, endPoint: .bottomTrailing))
                        .frame(width: 30, height: 30)
                    Text("衡").font(.bText(14, .bold)).foregroundStyle(.white)
                }
                VStack(alignment: .leading, spacing: 1) {
                    Text("Heng Banlance").font(.bText(13, .semibold)).foregroundStyle(Color.bText)
                    Text(model.helperOnline ? L("特权 Helper 在线") : L("只读模式（未连接 Helper）"))
                        .font(.bText(10)).foregroundStyle(model.helperOnline ? Color.bGreen : Color.bOrange)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 1) {
                    Text("\(Int(model.battery.percent))%").font(.bNum(20, .bold)).foregroundStyle(Color.bText).monospacedDigit()
                    Text(model.helperOnline ? L("上限 ") + "\(model.helperState.chargeLimit)%" : "—")
                        .font(.bText(10)).foregroundStyle(Color.bText3)
                }
            }

            // 功率分流（与主窗口同一套渲染：插电=适配器分流；未插电=电池供电）
            PowerFlowView(power: model.battery.power,
                          pluggedIn: model.battery.isPluggedIn && ProcessInfo.processInfo.environment["BANLANCE_SIM_BATTERY"] != "1",
                          height: 128)

            // 充电上限快捷档位
            HStack(spacing: 6) {
                ForEach([60, 70, 80, 85, 90, 100], id: \.self) { v in
                    Button {
                        model.setChargeLimit(v)
                    } label: {
                        Text("\(v)")
                            .font(.bNum(11.5, .semibold))
                            .frame(maxWidth: .infinity).padding(.vertical, 6)
                            .background(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .fill(model.helperOnline && model.helperState.chargeLimit == v ? Color.bOrange : Color.bOverlay(0.06))
                            )
                            .foregroundStyle(model.helperOnline && model.helperState.chargeLimit == v ? Color.bOnAccent : Color.bText2)
                    }
                    .buttonStyle(.plain)
                    .disabled(!model.controlAvailable)
                }
            }

            // 风扇模式（无风扇机型自动隐藏）
            if model.hasFans {
                BSegmented(options: [
                    (FanMode.auto, L("自动"), "gearshape.fill"),
                    (FanMode.quiet, L("安静"), "moon.fill"),
                    (FanMode.balanced, L("均衡"), "dial.medium.fill"),
                    (FanMode.performance, L("性能"), "flame.fill"),
                ], selection: Binding(get: { model.fanMode == .custom ? .balanced : model.fanMode },
                                      set: { model.setFanMode($0) }), tint: .bBlue)
                .disabled(!model.fanControlAvailable)
            }

            // 温度 + 风扇转速
            HStack(spacing: 10) {
                if let t = model.cpuTemp {
                    Label(String(format: "CPU %.1f°C", t), systemImage: "thermometer.medium")
                }
                if let g = model.gpuTemp {
                    Label(String(format: "GPU %.1f°C", g), systemImage: "square.stack.3d.up.fill")
                }
                Spacer()
                if model.hasFans, let f = model.fans.fans.first, let rpm = f.actualRPM {
                    Label(String(format: "%.0f RPM", rpm), systemImage: "fanblades.fill")
                }
            }
            .font(.bText(10.5, .medium)).foregroundStyle(Color.bText3)

            Divider().overlay(Color.bOverlay(0.08))

            HStack(spacing: 8) {
                Button(L("打开主窗口")) {
                    openWindow(id: "main")
                    NSApp.activate(ignoringOtherApps: true)
                }
                .buttonStyle(CapsuleButtonStyle(tint: .bOrange, filled: true, compact: true))
                Button(L("一键恢复系统自动")) { model.restoreAll() }
                    .buttonStyle(CapsuleButtonStyle(tint: .bText2, filled: false, compact: true))
                    .disabled(!model.helperOnline)
                Button(L("关于作者")) {
                    model.page = .about
                    openWindow(id: "main")
                    NSApp.activate(ignoringOtherApps: true)
                }
                .buttonStyle(CapsuleButtonStyle(tint: .bText2, filled: false, compact: true))
                Spacer()
                Button(L("退出")) { NSApp.terminate(nil) }
                    .buttonStyle(CapsuleButtonStyle(tint: .bText2, filled: false, compact: true))
            }
        }
        .padding(16)
        .frame(width: 360)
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
