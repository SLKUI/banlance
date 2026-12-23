import Foundation
import SwiftUI
import AppKit
import BanlanceKit
import Combine

enum AppPage: String, CaseIterable, Identifiable {
    case overview, battery, cooling, apps, settings, about
    var id: String { rawValue }
    var title: String {
        switch self {
        case .overview: return L("总览")
        case .battery: return L("电池")
        case .cooling: return L("散热")
        case .apps: return L("耗电 App")
        case .settings: return L("设置")
        case .about: return L("关于")
        }
    }
    var icon: String {
        switch self {
        case .overview: return "square.grid.2x2.fill"
        case .battery: return "battery.75percent"
        case .cooling: return "fanblades.fill"
        case .apps: return "chart.bar.fill"
        case .settings: return "gearshape.fill"
        case .about: return "info.circle.fill"
        }
    }
    var subtitle: String {
        switch self {
        case .overview: return L("电池与散热一屏掌握")
        case .battery: return L("充电上限、健康度与充电策略")
        case .cooling: return L("风扇曲线、温度传感器与预设")
        case .apps: return L("按 CPU 占用估算当前耗电")
        case .settings: return L("启动项、菜单栏与数据管理")
        case .about: return L("版本、联系作者与开源声明")
        }
    }
}

struct PowerAppRow: Identifiable {
    var id: String { "\(name)#\(pids.first ?? 0)" }
    var name: String
    var cpu: Double
    var share: Double
    var icon: NSImage?
    var pids: [Int32]
}

struct LivePoint: Identifiable {
    var id = UUID()
    var date: Date
    var cpu: Double?
    var gpu: Double?
    var batt: Double?
    var fan0: Double?
    var fan1: Double?
    var battery: Double
}

struct ToastMessage: Identifiable, Equatable {
    var id = UUID()
    var text: String
    var isError: Bool = false
}

enum OnboardingStep: String, Identifiable {
    case consent, helper
    var id: String { rawValue }
}

@MainActor
final class AppModel: ObservableObject {

    // 导航
    @Published var page: AppPage = .overview

    // 硬件读数
    @Published var profile = SystemProfile.current()
    @Published var battery = BatterySnapshot()
    @Published var fans = FanSnapshot()
    @Published var sensors: [TemperatureSensor] = []
    @Published var cpuTemp: Double? = nil
    @Published var gpuTemp: Double? = nil
    @Published var batteryTemp: Double? = nil
    /// 三个代表温度各自取自哪个传感器（用于 UI 标注，避免"上面 57°、下面 54°"的困惑）
    @Published var cpuTempSource: SensorReader.Picked? = nil
    @Published var gpuTempSource: SensorReader.Picked? = nil
    @Published var batteryTempSource: SensorReader.Picked? = nil
    @Published var smcAvailable = true

    // Helper / 控制状态
    @Published var helperState = HelperState()
    @Published var caps = Capabilities()
    @Published var helperOnline = false
    @Published var helperPresent = false
    @Published var helperBusy = false

    /// 已安装的 Helper 版本落后于当前 App 版本时为 true，提示用户点「重新安装 / 更新」
    var helperUpdateAvailable: Bool {
        helperOnline && !caps.helperVersion.isEmpty && caps.helperVersion != BanlanceVersion.app
    }
    /// 正在下发中的风扇模式：轮询回来时不要用它覆盖乐观 UI
    @Published var pendingFanMode: FanMode? = nil
    @Published var helperMessage: String? = nil

    // 配置与数据
    @Published var settings = AppSettings() {
        didSet {
            TempFmt.resolved = TempFmt.resolve(settings.tempUnit)
            let hidden = settings.hideDockIcon
            if AppDelegate.hideDockIcon != hidden { AppDelegate.applyDockVisibility(hidden: hidden) }
            applyAppearance()
        }
    }
    @Published var author = AuthorInfo()
    /// 机型自适应：是否有可控风扇 / 是否有电池（台式机、无风扇机型自动隐藏对应板块）
    var hasFans: Bool { !fans.fans.isEmpty }
    var hasBattery: Bool { battery.present }
    @Published var presets: [FanPreset] = FanPreset.builtIns
    @Published var editingPreset: FanPreset = .balanced
    @Published var history: [HistorySample] = []
    @Published var liveSamples: [LivePoint] = []
    @Published var powerApps: [PowerAppRow] = []
    /// 进程维度排行（不按应用合并），最多保留 40 条
    @Published var powerProcesses: [PowerAppRow] = []
    @Published var powerSampledAt: Date? = nil

    // 界面瞬时状态
    @Published var toast: ToastMessage? = nil
    @Published var sliderDraft: Double? = nil   // 拖动上限滑杆时的临时值
    @Published var lastDiagnosticZip: URL? = nil
    @Published var onboardingStep: OnboardingStep? = nil
    @Published var telemetryStatus: String = ""
    @Published var telemetryPreview: String = ""

    let version = BanlanceVersion.app
    let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "一"

    private let settingsStore = SettingsStore()
    private let authorStore = AuthorStore()
    private let presetStore = PresetStore()
    private let historyStore = HistoryStore()
    private var client: HelperClient?
    private var pollTimer: Timer?
    private var heartbeatTimer: Timer?
    private var historyTimer: Timer?
    private var appsTimer: Timer?
    private var sensorKeys: [String] = []
    private var pollInFlight = false
    private var pollCount = 0
    private var toastWork: DispatchWorkItem?
    private var started = false

    private let isSnapshotRun: Bool

    init() {
        // 启动参数 --page <overview|battery|cooling|apps|settings|about>：首帧即打开指定页面（截图与演示用）
        let args = CommandLine.arguments
        if let idx = args.firstIndex(of: "--page"), idx + 1 < args.count, let p = AppPage(rawValue: args[idx + 1]) {
            page = p
        }
        isSnapshotRun = args.contains("--snapshot") || args.contains("--no-onboarding")
    }

    /// 外观：跟随系统 / 浅色 / 深色
    var preferredColorScheme: ColorScheme? { nil }

    /// 外观：直接改 NSApp.appearance，让自适应配色真正生效（system = 跟随系统）
    func applyAppearance() {
        switch settings.appearance {
        case .system: NSApp.appearance = nil
        case .light: NSApp.appearance = NSAppearance(named: .aqua)
        case .dark: NSApp.appearance = NSAppearance(named: .darkAqua)
        }
        for w in NSApp.windows { w.appearance = NSApp.appearance }
    }

    var percent: Double { battery.percent }

    /// 当前温度单位（用于设置页与菜单栏手动切换）
    var tempUnit: TempUnitOption { TempFmt.resolved }
    func setTempUnit(_ u: TempUnitOption) {
        updateSettings { $0.tempUnit = u.rawValue }
        TempFmt.resolved = TempFmt.resolve(u.rawValue)
    }
    var limit: Int { helperState.chargeLimit }
    var fanMode: FanMode { helperOnline ? helperState.fanMode : .auto }
    var chargeReasonText: String { Lt(helperState.chargeReason.rawValue) }

    var statusTitle: String {
        if !battery.present { return L("未检测到电池") }
        if helperOnline && helperState.topUpActive { return L("临时充满中") }
        if battery.isCharging { return L("正在充电") }
        if battery.isPluggedIn {
            if helperOnline && (helperState.chargeReason == .sailing || helperState.chargeReason == .atLimit) { return L("已接电源 · 停充保持") }
            if helperOnline && helperState.chargeReason == .overheat { return L("已接电源 · 过热保护暂停") }
            if helperOnline && helperState.chargeReason == .discharging { return L("已接电源 · 主动放电") }
            if battery.fullyCharged || battery.percent >= 99.5 { return L("已接电源 · 已充满") }
            return L("已接电源 · 未充电")
        }
        return L("使用电池供电")
    }

    var statusColor: Color {
        if !battery.present { return .bText3 }
        if helperOnline && helperState.chargeReason == .overheat { return .bRed }
        if battery.isCharging || (helperOnline && helperState.topUpActive) { return .bOrange }
        if battery.isPluggedIn { return .bGreen }
        return .bBlue
    }

    var controlAvailable: Bool {
        helperOnline && caps.chargeKind != .none && caps.chargeKind != .limited
    }

    var fanControlAvailable: Bool { helperOnline && caps.fanControl }

    var tempColor: Color {
        guard let t = cpuTemp else { return .bText3 }
        if t >= 90 { return .bRed }
        if t >= 75 { return .bOrange }
        if t >= 55 { return .bAmber }
        return .bTeal
    }

    // MARK: - 生命周期

    func start() {
        applyAppearance()
        guard !started else { return }
        started = true
        AppPaths.ensureDirectories()
        settings = settingsStore.load()
        // 验收用：BANLANCE_SNAPSHOT_LANG / BANLANCE_SNAPSHOT_APPEARANCE 只在截图模式下临时覆盖，不写回设置
        let env = ProcessInfo.processInfo.environment
        if env["BANLANCE_SNAPSHOT_SCROLL"] != nil || env["--snapshot"] != nil || CommandLine.arguments.contains("--snapshot") {
            if let lang = env["BANLANCE_SNAPSHOT_LANG"], ["system", "zh-Hans", "en"].contains(lang) { settings.language = lang }
            if let ap = env["BANLANCE_SNAPSHOT_APPEARANCE"] {
                switch ap { case "light": settings.appearance = .light; case "dark": settings.appearance = .dark; default: settings.appearance = .system }
            }
        }
        L10n.apply(settings.language)
        refreshTelemetryState()
        author = authorStore.load()
        seedAuthorDefaultsIfNeeded()
        seedBundledQRsIfNeeded()
        presets = presetStore.load()
        editingPreset = presets.first(where: { $0.mode == .balanced }) ?? .balanced
        history = historyStore.load()
        reconnectHelper(initial: true)
        restartTimers()

        NotificationCenter.default.addObserver(forName: NSApplication.willTerminateNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.notifyAppWillQuit()
            }
        }
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.poll(force: true)
            }
        }
        FileLogger.shared.log("App 启动 v\(version) (\(build))，\(profile.model)，\(profile.osVersion)")
        poll(force: true)
        refreshPowerApps()
        maybeRunSnapshot()
        if !isSnapshotRun, settings.dataConsent == .undecided {
            onboardingStep = .consent
        }
    }

    // MARK: - 页面自检截图（--snapshot <输出.png>）
    // 用真实硬件读数渲染当前页面，并把主窗口内容以位图方式写出（验收截图用；不依赖屏幕录制权限）。

    private func maybeRunSnapshot() {
        FileLogger.shared.log("snapshot: 进入 maybeRunSnapshot")
        guard let idx = CommandLine.arguments.firstIndex(of: "--snapshot"), idx + 1 < CommandLine.arguments.count else { return }
        let path = CommandLine.arguments[idx + 1]
        if let pi = CommandLine.arguments.firstIndex(of: "--page"), pi + 1 < CommandLine.arguments.count,
           let p = AppPage(rawValue: CommandLine.arguments[pi + 1]) {
            page = p
        }
        FileLogger.shared.log("snapshot: 参数解析完成 page=\(page.rawValue)")
        let dir = (path as NSString).deletingLastPathComponent
        if !dir.isEmpty { try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true) }
        // 先读取几轮真实采样，让趋势图有可见数据
        for i in 0..<5 {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6 + Double(i) * 1.0) { [weak self] in
                self?.poll(force: true)
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 7.5) { [weak self] in
            self?.captureMainWindow(to: path)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { NSApp.terminate(nil) }
        }
    }

    private static func findScrollView(in view: NSView) -> NSScrollView? {
        if let s = view as? NSScrollView { return s }
        for sub in view.subviews {
            if let f = findScrollView(in: sub) { return f }
        }
        return nil
    }

    private func captureMainWindow(to path: String) {
        FileLogger.shared.log("snapshot: capture 开始，windows=\(NSApp.windows.count)")
        NSApp.windows.filter { $0.contentView != nil && $0.frame.width > 600 }.forEach { $0.orderFrontRegardless() }
        // 取面积最大的窗口（主窗口），并强制置前：accessory 模式下窗口可能未标记为 visible
        let candidates = NSApp.windows.filter { $0.contentView != nil && $0.frame.width > 600 }
        guard let win = candidates.max(by: { $0.frame.width * $0.frame.height < $1.frame.width * $1.frame.height }),
              let view = win.contentView else {
            FileLogger.shared.log("snapshot 失败：未找到主窗口 → \(path)")
            return
        }
        // 验收用：BANLANCE_SNAPSHOT_HEIGHT 可临时拉高窗口，拍下滚动区域的更多内容
        if let hStr = ProcessInfo.processInfo.environment["BANLANCE_SNAPSHOT_HEIGHT"], let h = Double(hStr), h > 400 {
            win.setContentSize(NSSize(width: win.contentLayoutRect.width, height: h))
            win.layoutIfNeeded()
        }
        view.layoutSubtreeIfNeeded()
        view.displayIfNeeded()
        guard let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return }
        view.cacheDisplay(in: view.bounds, to: rep)
        // 验收用：BANLANCE_SNAPSHOT_SCROLL=<pt> 时，额外把滚动视图滚到底再拍一张 -bottom.png
        if let fracStr = ProcessInfo.processInfo.environment["BANLANCE_SNAPSHOT_SCROLL"],
           let sv = Self.findScrollView(in: view) {
            sv.layoutSubtreeIfNeeded()
            let frac = min(1, max(0, Double(fracStr) ?? 1))
            let maxY = max(0, sv.documentView!.bounds.height - sv.contentView.bounds.height)
            sv.contentView.scroll(to: NSPoint(x: 0, y: maxY * CGFloat(frac)))
            sv.reflectScrolledClipView(sv.contentView)
            view.layoutSubtreeIfNeeded()
            view.displayIfNeeded()
            if let rep2 = view.bitmapImageRepForCachingDisplay(in: view.bounds) {
                view.cacheDisplay(in: view.bounds, to: rep2)
                let bottom = (path as NSString).deletingPathExtension + "-scroll.png"
                if let d2 = rep2.representation(using: .png, properties: [:]) {
                    try? d2.write(to: URL(fileURLWithPath: bottom), options: .atomic)
                }
            }
        }
        if let data = rep.representation(using: .png, properties: [:]) {
            do {
                try data.write(to: URL(fileURLWithPath: path), options: .atomic)
                FileLogger.shared.log("snapshot 写入：\(path)（page=\(page.rawValue)，\(Int(view.bounds.width))×\(Int(view.bounds.height)) pt，\(rep.pixelsWide)×\(rep.pixelsHigh) px，\(data.count) 字节）")
            } catch {
                FileLogger.shared.log("snapshot 写入失败：\(error)")
            }
        }
    }

    private func reconnectHelper(initial: Bool = false) {
        if let token = HelperClient.readToken() {
            helperPresent = true
            if client?.token != token {
                client = HelperClient(token: token)
            }
            if let c = client, let resp = c.send(HelperRequest(token: token, command: "snapshot"), timeout: 3), resp.ok {
                helperOnline = true
                apply(resp)
                sendHeartbeat()
            } else {
                helperOnline = false
                if !initial { helperMessage = L("特权 Helper 已安装但未响应（可能正在启动）。") }
            }
        } else {
            helperPresent = false
            helperOnline = false
            client = nil
        }
    }

    private func restartTimers() {
        pollTimer?.invalidate()
        heartbeatTimer?.invalidate()
        historyTimer?.invalidate()
        appsTimer?.invalidate()

        let interval = max(1.0, min(10.0, settings.refreshInterval))
        pollTimer = Timer.scheduledTimer(withTimeInterval: interval, repeats: true) { [weak self] _ in
            DispatchQueue.main.async { self?.poll(force: false) }
        }
        if let pollTimer { RunLoop.main.add(pollTimer, forMode: .common) }

        heartbeatTimer = Timer.scheduledTimer(withTimeInterval: 5, repeats: true) { [weak self] _ in
            DispatchQueue.main.async { self?.heartbeatTick() }
        }
        historyTimer = Timer.scheduledTimer(withTimeInterval: 300, repeats: true) { [weak self] _ in
            DispatchQueue.main.async { self?.recordHistorySample() }
        }
        appsTimer = Timer.scheduledTimer(withTimeInterval: 12, repeats: true) { [weak self] _ in
            DispatchQueue.main.async { self?.refreshPowerApps() }
        }
    }

    // MARK: - 轮询

    private func heartbeatTick() {
        if client == nil { reconnectHelper() }
        if helperOnline {
            sendHeartbeat()
        } else if HelperClient.readToken() != nil {
            // 尝试重连（Helper 可能刚启动）
            reconnectHelper()
        }
    }

    private func sendHeartbeat() {
        guard let c = client else { return }
        if let resp = c.send(HelperRequest(token: c.token, command: "heartbeat"), timeout: 3), resp.ok {
            helperOnline = true
        } else {
            helperOnline = false
        }
    }

    func poll(force: Bool) {
        if pollInFlight && !force { return }
        pollInFlight = true
        pollCount += 1

        if let c = client {
            DispatchQueue.global(qos: .userInitiated).async {
                let resp = c.send(HelperRequest(token: c.token, command: "snapshot"), timeout: 4)
                DispatchQueue.main.async { [weak self] in
                    guard let self else { return }
                    if let resp, resp.ok, resp.state != nil {
                        self.helperOnline = true
                        self.apply(resp)
                    } else {
                        self.helperOnline = false
                        self.localRead { }
                    }
                    self.pollInFlight = false
                }
            }
        } else {
            localRead { [weak self] in self?.pollInFlight = false }
        }
    }

    /// 只读本地采样（无 Helper 时使用，绝不写硬件）
    private func localRead(completion: @escaping () -> Void) {
        let keys = sensorKeys
        DispatchQueue.global(qos: .userInitiated).async {
            let b = BatteryReader.read()
            var f = FanSnapshot()
            var s: [TemperatureSensor] = []
            var newKeys: [String]? = nil
            let smc = SMCConnection()
            var ok = false
            if (try? smc.open()) != nil {
                ok = true
                f = FanReader.read(smc)
                var useKeys = keys
                if useKeys.isEmpty {
                    useKeys = SensorReader.catalog(smc)
                    newKeys = useKeys
                }
                s = SensorReader.read(smc, keys: useKeys)
                smc.close()
            }
            DispatchQueue.main.async { [weak self] in
                guard let self else { completion(); return }
                self.smcAvailable = ok
                self.battery = b
                self.fans = f
                self.sensors = s
                if let nk = newKeys { self.sensorKeys = nk }
                self.recomputeTemps()
                self.appendLiveSample()
                completion()
            }
        }
    }

    private func apply(_ resp: HelperResponse) {
        if var st = resp.state {
            if let pending = pendingFanMode, st.fanMode != pending { st.fanMode = pending }
            if st != helperState { helperState = st }
        }
        if let b = resp.battery, b != battery { battery = b }
        if let f = resp.fans, f != fans { fans = f }
        if let s = resp.sensors, s != sensors { sensors = s }
        if let c = resp.capabilities, c != caps { caps = c }
        recomputeTemps()
        appendLiveSample()
    }

    private func recomputeTemps() {
        let c = SensorReader.cpuPick(from: sensors)
        let g = SensorReader.gpuPick(from: sensors)
        let b = SensorReader.batteryPick(from: sensors)
        cpuTempSource = c; cpuTemp = c?.value
        gpuTempSource = g; gpuTemp = g?.value
        batteryTempSource = b ?? battery.temperatureC.map { SensorReader.Picked(value: $0, key: nil, name: "AppleSmartBattery") }
        batteryTemp = b?.value ?? battery.temperatureC
        smcAvailable = !sensors.isEmpty || !fans.fans.isEmpty
    }

    private var sampleTick = 0

    private func appendLiveSample() {
        sampleTick += 1
        // 趋势图不需要每个采样点：每 2 个采样记 1 点，减少图表重绘与内存增长
        if sampleTick % 2 == 0 { return }
        let lp = LivePoint(
            date: Date(),
            cpu: cpuTemp,
            gpu: gpuTemp,
            batt: batteryTemp,
            fan0: fans.fans.first(where: { $0.id == 0 })?.actualRPM,
            fan1: fans.fans.first(where: { $0.id == 1 })?.actualRPM,
            battery: battery.percent
        )
        liveSamples.append(lp)
        if liveSamples.count > 240 { liveSamples.removeFirst(liveSamples.count - 240) }
    }

    // MARK: - 命令发送

    @discardableResult
    /// 当前该风扇的手动固定转速（nil = 跟随曲线）
    func fanOverride(for idx: Int) -> Double? {
        helperState.fanOverrides["\(idx)"].flatMap { $0 > 0 ? $0 : nil }
    }

    /// 单把风扇固定转速（0 = 恢复跟随曲线）。Macs Fan Control 式逐风扇控制。
    func setFanTarget(index: Int, rpm: Int, completion: ((Bool) -> Void)? = nil) {
        var req = HelperRequest(command: "setFanTarget")
        req.fanIndex = index
        req.rpm = rpm
        guard helperOnline, let c = client else {
            showToast(L("特权 Helper 未连接，当前为只读模式。"), error: true)
            completion?(false)
            return
        }
        req.token = c.token
        _ = send(req, successToast: nil) { resp in completion?(resp?.ok == true) }
    }

    /// 异步下发命令：网络与 SMC 写入都在后台线程，主线程只负责应用结果，避免界面卡住。
    @discardableResult
    private func send(_ req: HelperRequest, successToast: String? = nil,
                      completion: ((HelperResponse?) -> Void)? = nil) -> HelperResponse? {
        guard helperOnline, let c = client else {
            showToast(L("特权 Helper 未连接，当前为只读模式。请先在「设置」中安装 Helper。"), error: true)
            completion?(nil)
            return nil
        }
        helperBusy = true
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let resp = c.send(req, timeout: 6)
            DispatchQueue.main.async {
                guard let self else { return }
                self.helperBusy = false
                self.refreshTelemetryState()
                if let resp {
                    if resp.ok {
                        if let st = resp.state { self.helperState = st }
                        if let b = resp.battery { self.battery = b }
                        if let f = resp.fans { self.fans = f }
                        if let successToast { self.showToast(successToast) }
                        else if let msg = resp.message, !msg.isEmpty { self.showToast(msg) }
                    } else {
                        if let st = resp.state { self.helperState = st }
                        self.showToast(resp.error ?? L("操作失败"), error: true)
                    }
                } else {
                    self.helperOnline = false
                    self.showToast(L("与 Helper 通讯失败"), error: true)
                }
                completion?(resp)
                if resp?.ok != true { self.poll(force: true) }
            }
        }
        return nil
    }

    @discardableResult
    private func send(_ build: @escaping (inout HelperRequest) -> Void, successToast: String? = nil,
                      completion: ((HelperResponse?) -> Void)? = nil) -> HelperResponse? {
        guard helperOnline, let c = client else {
            showToast(L("特权 Helper 未连接，当前为只读模式。请先在「设置」中安装 Helper。"), error: true)
            completion?(nil)
            return nil
        }
        var req = HelperRequest(token: c.token, command: "snapshot")
        build(&req)
        helperBusy = true
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let resp = c.send(req, timeout: 6)
            DispatchQueue.main.async {
                guard let self else { return }
                self.helperBusy = false
                if let resp, resp.ok {
                    self.apply(resp)
                    if let msg = successToast ?? resp.message { self.showToast(msg) }
                } else if let resp {
                    if let st = resp.state { self.helperState = st }
                    if let b = resp.battery { self.battery = b }
                    if let f = resp.fans { self.fans = f }
                    self.showToast(resp.error ?? L("操作失败"), error: true)
                    self.poll(force: true)
                } else {
                    self.helperOnline = false
                    self.showToast(L("Helper 无响应，请检查是否被卸载或未启动。"), error: true)
                }
                completion?(resp)
            }
        }
        return nil
    }

    func setChargeLimit(_ value: Int) {
        let v = max(50, min(100, value))
        send({ $0.command = "setLimit"; $0.limit = v }, successToast: "充电上限设为 \(v)%")
    }

    func setTopUp(_ on: Bool) {
        send({ $0.command = "setTopUp"; $0.enabled = on })
    }

    func setDischarge(_ on: Bool) {
        send({ $0.command = "setDischarge"; $0.enabled = on })
    }

    func setSailing(_ on: Bool) {
        send({ $0.command = "setSailing"; $0.enabled = on })
    }

    func setOverheat(enabled: Bool, threshold: Double) {
        send({ $0.command = "setOverheat"; $0.enabled = enabled; $0.threshold = threshold })
    }

    func setFanMode(_ mode: FanMode) {
        // 乐观更新：按钮立刻亮起，后台再下发；失败才回滚，避免「点了几秒才有反应」。
        let previous = helperState.fanMode
        helperState.fanMode = mode
        pendingFanMode = mode
        send({ $0.command = "setFanMode"; $0.mode = mode.rawValue }) { [weak self] resp in
            guard let self else { return }
            self.pendingFanMode = nil
            if resp?.ok != true { self.helperState.fanMode = previous }
        }
    }

    func setTempSource(_ key: String?) {
        send({ $0.command = "setTempSource"; $0.key = key })
    }

    func setKeepOnQuit(_ enabled: Bool) {
        var s = settings
        s.quitBehavior = enabled ? .keep : .restore
        settings = s
        settingsStore.save(s)
        send({ $0.command = "setKeepOnQuit"; $0.enabled = enabled })
    }

    func restoreAll() {
        _ = send({ $0.command = "restoreAll" }, successToast: L("已恢复系统默认：风扇自动、充电上限 100%"))
        poll(force: true)
    }

    func calibrate(_ action: String) {
        send({ $0.command = "calibrate"; $0.action = action })
    }

    // MARK: - 定时任务

    func saveSchedule(_ plan: SchedulePlan) {
        send({ $0.command = "saveSchedule"; $0.schedule = plan })
    }

    func deleteSchedule(_ plan: SchedulePlan) {
        send({ $0.command = "deleteSchedule"; $0.schedule = plan })
    }

    // MARK: - 曲线与预设

    func applyFanCurve() {
        let sanitized = editingPreset.sanitized()
        let isBuiltin = editingPreset.builtIn
        let name = isBuiltin ? "自定义 · \(editingPreset.name)" : (editingPreset.name.isEmpty ? L("自定义") : editingPreset.name)
        let resp = send({ $0.command = "setFanCurve"; $0.points = sanitized.points; $0.presetName = name })
        guard resp?.ok == true else { return }
        let now = Date()
        let preset: FanPreset
        if !isBuiltin, let idx = presets.firstIndex(where: { $0.id == editingPreset.id }) {
            var updated = sanitized
            updated.name = name
            presets[idx] = updated
            preset = updated
        } else {
            let newPreset = FanPreset(name: name, mode: .custom, points: sanitized.points, builtIn: false)
            presets.append(newPreset)
            preset = newPreset
        }
        editingPreset = preset
        presetStore.save(presets)
        _ = now
    }

    func saveEditorAsNewPreset(named name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { showToast(L("请输入预设名称"), error: true); return }
        let sanitized = editingPreset.sanitized()
        let resp = send({ $0.command = "setFanCurve"; $0.points = sanitized.points; $0.presetName = trimmed })
        guard resp?.ok == true else { return }
        let preset = FanPreset(name: trimmed, mode: .custom, points: sanitized.points, builtIn: false)
        presets.append(preset)
        editingPreset = preset
        presetStore.save(presets)
    }

    func selectPreset(_ p: FanPreset) {
        editingPreset = p
        if p.builtIn {
            setFanMode(p.mode)
        } else {
            send({ $0.command = "setFanCurve"; $0.points = p.points; $0.presetName = p.name })
        }
    }

    func deletePreset(_ p: FanPreset) {
        guard !p.builtIn else { return }
        presets.removeAll { $0.id == p.id }
        presetStore.save(presets)
        if editingPreset.id == p.id {
            editingPreset = .balanced
        }
        showToast("已删除预设「\(p.name)」")
    }

    // MARK: - 设置

    func updateSettings(_ mutate: (inout AppSettings) -> Void) {
        var s = settings
        mutate(&s)
        s.refreshInterval = max(1, min(10, s.refreshInterval))
        settings = s
        settingsStore.save(s)
        L10n.apply(s.language)
        restartTimers()
    }

    func setLanguage(_ code: String) {
        updateSettings { $0.language = code }
    }

    func setAppearance(_ appearance: AppAppearance) {
        updateSettings { $0.appearance = appearance }
    }

    // MARK: - 数据授权（匿名兼容性报告，默认不收集）

    /// 把兼容性 JSON 提交到用户自己的 GitHub 仓库（Contents API，单文件 PUT）。
    /// 文件名带机型/时间戳，仓库里便于汇总；Token 只存本机 settings.json，不随包分发。
    func uploadToGitHub(json: Data, name: String) {
        let repo = settings.githubRepo.trimmingCharacters(in: .whitespacesAndNewlines)
        let token = settings.githubToken.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !repo.isEmpty, !token.isEmpty, repo.contains("/") else {
            telemetryStatus = L("尚未配置 GitHub 仓库与 Token，报告仅保存在本机。")
            return
        }
        let stamp = ISO8601DateFormatter().string(from: Date()).replacingOccurrences(of: ":", with: "-")
        let file = "reports/\(name)-\(profile.model)-\(stamp).json"
        guard let url = URL(string: "https://api.github.com/repos/\(repo)/contents/\(file)") else { return }
        var body: [String: Any] = [
            "message": "banlance: compatibility report \(stamp)",
            "content": json.base64EncodedString(),
            "branch": settings.githubBranch,
        ]
        body["committer"] = ["name": "Banlance", "email": "banlance@users.noreply.github.com"]
        telemetryStatus = L("正在提交到 GitHub 仓库 ") + repo + " …"
        var req = URLRequest(url: url)
        req.httpMethod = "PUT"
        req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        req.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        req.setValue("2022-11-28", forHTTPHeaderField: "X-GitHub-Api-Version")
        req.httpBody = try? JSONSerialization.data(withJSONObject: body)
        req.timeoutInterval = 20
        URLSession.shared.dataTask(with: req) { [weak self] _, resp, err in
            DispatchQueue.main.async {
                guard let self else { return }
                if let http = resp as? HTTPURLResponse, (200..<300).contains(http.statusCode), err == nil {
                    self.telemetryStatus = L("已上传到 GitHub：") + file
                } else {
                    let code = (resp as? HTTPURLResponse)?.statusCode ?? -1
                    self.telemetryStatus = L("上传失败（HTTP ") + "\(code)" + L("），报告仍保存在本机；请检查仓库名、分支与 Token 权限。")
                }
            }
        }.resume()
    }

    /// 更新源 / 遥测接收地址：优先 Info.plist，其次 UserDefaults（默认均为空 = 不联网上传）
    static var telemetryEndpoint: URL? {
        let raw = (Bundle.main.object(forInfoDictionaryKey: "BanlanceTelemetryEndpoint") as? String)
            ?? UserDefaults.standard.string(forKey: "BanlanceTelemetryEndpoint")
            ?? ""
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: trimmed), url.scheme == "https" else { return nil }
        return url
    }

    private func refreshTelemetryState() {
        switch settings.dataConsent {
        case .undecided:
            telemetryStatus = L10n.t(L("尚未选择。首次启动会询问是否同意分享匿名兼容性数据。"))
        case .denied:
            telemetryStatus = L10n.t(L("已拒绝：不会生成或上传任何兼容性报告。"))
        case .granted:
            if Self.telemetryEndpoint != nil {
                telemetryStatus = L10n.t(L("已同意：将向配置的接收地址发送匿名兼容性报告，可随时撤回。"))
            } else {
                telemetryStatus = L10n.t(L("已同意：当前版本未配置数据接收地址，报告仅保存在本机，不会上传。"))
            }
        }
        telemetryPreview = (try? String(contentsOf: AppPaths.telemetryPending, encoding: .utf8)) ?? ""
    }

    /// 由用户明确选择是否同意数据收集。只有 granted 才生成报告。
    func setDataConsent(_ consent: DataConsent, advanceOnboarding: Bool = false) {
        updateSettings { $0.dataConsent = consent }
        if consent == .granted {
            generateTelemetryReport()
        } else {
            try? FileManager.default.removeItem(at: AppPaths.telemetryPending)
            refreshTelemetryState()
        }
        if advanceOnboarding, onboardingStep == .consent {
            // 无论是否同意数据收集，都进入下一步：安装 Helper（这是启用控制所必需的系统授权）
            onboardingStep = .helper
        }
    }

    /// 生成匿名兼容性报告：不含序列号、Apple ID、文件名、作者信息或赞赏码。
    func generateTelemetryReport() {
        AppPaths.ensureDirectories()
        let payload: [String: Any] = [
            "schema": 1,
            "createdAt": ISO8601DateFormatter().string(from: Date()),
            "appVersion": version,
            "build": build,
            "language": L10n.current,
            "appearance": settings.appearance.rawValue,
            "model": profile.model,
            "chip": profile.chip,
            "arch": profile.arch,
            "osVersion": profile.osVersion,
            "battery": [
                "present": battery.present,
                "healthPercent": battery.healthPercent.map { ($0 * 10).rounded() / 10 } as Any,
                "cycleCount": battery.cycleCount,
                "designCapacity": battery.designCapacity,
                "maxCapacity": battery.maxCapacity,
            ],
            "fans": [
                "count": fans.fans.count,
                "manualControlAvailable": fans.manualControlAvailable,
            ],
            "sensorCount": sensors.count,
            "capabilities": [
                "chargeKind": caps.chargeKind.rawValue,
                "probeWritable": caps.probeWritable,
                "fanControl": caps.fanControl,
                "bclm": caps.bclmAvailable,
                "ch0b": caps.ch0bAvailable,
                "chwa": caps.chwaAvailable,
                "acen": caps.acenAvailable,
            ],
            "helperOnline": helperOnline,
        ]
        let data = (try? JSONSerialization.data(withJSONObject: payload, options: [.prettyPrinted, .sortedKeys])) ?? Data()
        try? data.write(to: AppPaths.telemetryPending, options: .atomic)
        telemetryPreview = String(data: data, encoding: .utf8) ?? ""
        if settings.dataConsent == .granted, !settings.githubRepo.isEmpty, !settings.githubToken.isEmpty {
            uploadToGitHub(json: data, name: "compat")
            return
        }
        if let endpoint = Self.telemetryEndpoint {
            telemetryStatus = L10n.t(L("正在发送匿名兼容性报告…"))
            var req = URLRequest(url: endpoint)
            req.httpMethod = "POST"
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            req.httpBody = data
            req.timeoutInterval = 12
            URLSession.shared.dataTask(with: req) { [weak self] _, resp, err in
                DispatchQueue.main.async {
                    guard let self else { return }
                    if let http = resp as? HTTPURLResponse, (200..<300).contains(http.statusCode), err == nil {
                        self.telemetryStatus = L10n.t(L("已同意：匿名兼容性报告已发送。可随时撤回并删除本机报告。"))
                    } else {
                        self.telemetryStatus = L10n.t(L("发送失败：报告仅保存在本机，不会重试上传。"))
                    }
                }
            }.resume()
        } else {
            telemetryStatus = L10n.t(L("已同意：当前版本未配置数据接收地址，报告仅保存在本机，不会上传。"))
        }
    }

    func restoreDefaultSettings() {
        var s = AppSettings()
        s.launchAtLogin = settings.launchAtLogin
        s.dataConsent = settings.dataConsent   // 隐私授权是用户的明确决定，不随“恢复默认设置”悄悄改变
        s.language = settings.language
        s.appearance = settings.appearance
        settings = s
        settingsStore.save(s)
        L10n.apply(s.language)
        restartTimers()
        refreshTelemetryState()
        showToast(L("已恢复默认设置"))
    }

    func resetAuthor() {
        author = AuthorInfo()
        authorStore.save(author)
        try? FileManager.default.removeItem(at: AppPaths.qrImage)
        showToast(L("已清空作者信息"))
    }

    // MARK: - 作者信息

    /// 内置默认作者资料（可在本机编辑覆盖）。仅当本地尚未配置时写入，不会覆盖用户改动。
    private func seedAuthorDefaultsIfNeeded() {
        guard !author.isConfigured else { return }
        var a = AuthorInfo()
        a.name = "元流"
        a.wechat = "Regin2100"
        a.contact = "微信：Regin2100"
        a.bioZh = """
大家好，我是元流。做这个工具的理由很朴素：Mac 长期插电怕电池鼓包，风扇吵、机身烫，想管住又得装两个付费软件。于是我把电池充电上限和风扇温度控制做进了同一个软件——Windows、Mac Intel、Apple 芯片三版，全部功能免费，无订阅。

销售经理出身，带过团队，现在用 AI 做自己的产品。信实测不信宣传：这里每个功能都在真机上验过才发。
"""
        a.bioEn = """
Hi, I'm Yuanliu. The reason for this tool is simple: a MacBook left plugged in risks a swollen battery, its fans get loud and the chassis runs hot — and taming that used to take two paid apps. So I put charge limiting and fan control into one app: Windows, Mac Intel and Apple silicon, every feature free, no subscription.

I spent years as a sales manager leading teams; now I build my own products with AI. I trust hands-on tests, not marketing — every feature here has been verified on real hardware before release.
"""
        a.xURL = "https://x.com/jacks95036?s=11"
        a.githubURL = "https://github.com/SLKUI"
        a.xhsURL = "https://xhslink.com/o/AYgjFNm3k1Y"
        a.biliURL = "https://b23.tv/QfgzN8H"
        a.threadsURL = "https://www.threads.com/@badger.856855?invite=0"
        a.redditURL = "https://www.reddit.com/u/yuan_01/s/6iwhrfQhZm"
        a.thanksNote = L10n.isEnglish
            ? "This app is free and never nags. If it saved your battery from swelling and your ears from fan noise, you're welcome to buy me a coffee — exactly one cup, no upsell. I'll spend it on fixing bugs. Genuinely."
            : "这软件不要钱，也不弹窗。要是它真帮你躲过了鼓包、少听了点风扇噪音，欢迎请我喝杯咖啡：不多不少，刚好一杯的量。喝完我继续改 bug（真的）。"
        author = a
        authorStore.save(a)
    }

    /// 把 App 内置的三张二维码复制到用户目录并写回 author.json（已存在则不覆盖）
    func seedBundledQRsIfNeeded() {
        let kinds = [("pay", "pay.png"), ("wechat", "wechat.png"), ("group", "group.png"), ("alipay", "alipay.png")]
        var changed = false
        for (kind, file) in kinds {
            let dst = AppPaths.authorQRDir.appendingPathComponent("\(kind).png")
            if !FileManager.default.fileExists(atPath: dst.path),
               let src = Bundle.main.url(forResource: kind, withExtension: "png", subdirectory: "author-qr") {
                try? FileManager.default.createDirectory(at: AppPaths.authorQRDir, withIntermediateDirectories: true)
                try? FileManager.default.copyItem(at: src, to: dst)
            }
            guard FileManager.default.fileExists(atPath: dst.path) else { continue }
            switch kind {
            case "pay": if author.qrPay.isEmpty { author.qrPay = file; changed = true }
            case "wechat": if author.qrWechat.isEmpty { author.qrWechat = file; changed = true }
            case "alipay": break
            default: if author.qrGroup.isEmpty { author.qrGroup = file; changed = true }
            }
        }
        if changed {
            author.hasQR = true
            authorStore.save(author)
        }
    }

    /// 导入指定用途的二维码（pay 收款 / wechat 加好友 / group 交流群）
    func importQRCode(kind: String, title: String) {
        let panel = NSOpenPanel()
        panel.title = title
        panel.allowedContentTypes = [.png, .jpeg, .heic, .tiff]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        guard panel.runModal() == .OK, let url = panel.url else { return }
        guard let img = NSImage(contentsOf: url),
              let tiff = img.tiffRepresentation,
              let rep = NSBitmapImageRep(data: tiff),
              let png = rep.representation(using: .png, properties: [:]) else {
            showToast(L("无法读取该图片"), error: true)
            return
        }
        let file = AppPaths.authorQRDir.appendingPathComponent("\(kind).png")
        do {
            try png.write(to: file, options: .atomic)
            switch kind {
            case "pay": author.qrPay = file.lastPathComponent; author.hasQR = true
            case "wechat": author.qrWechat = file.lastPathComponent
            default: author.qrGroup = file.lastPathComponent
            }
            authorStore.save(author)
            showToast(L("二维码已导入并保存到本机"))
        } catch {
            showToast("保存失败：\(error.localizedDescription)", error: true)
        }
    }

    func qrImage(kind: String) -> NSImage? {
        let name: String
        switch kind {
        case "pay": name = author.qrPay
        case "wechat": name = author.qrWechat
        case "alipay": name = "alipay.png"
        default: name = author.qrGroup
        }
        if !name.isEmpty, let img = NSImage(contentsOf: AppPaths.authorQRDir.appendingPathComponent(name)) { return img }
        if kind == "pay", author.hasQR, let img = NSImage(contentsOf: AppPaths.qrImage) { return img }
        return nil
    }

    var authorBio: String { L10n.isEnglish ? (author.bioEn.isEmpty ? author.bioZh : author.bioEn) : author.bioZh }

    func saveAuthor(name: String, contact: String, note: String) {
        author.name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        author.contact = contact.trimmingCharacters(in: .whitespacesAndNewlines)
        author.thanksNote = note.trimmingCharacters(in: .whitespacesAndNewlines)
        author.hasQR = FileManager.default.fileExists(atPath: AppPaths.qrImage.path)
        authorStore.save(author)
        showToast(L("作者信息已保存到本机"))
    }

    func importQRCode() {
        let panel = NSOpenPanel()
        panel.title = L("选择赞赏码图片")
        panel.allowedContentTypes = [.png, .jpeg, .heic, .tiff]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        if panel.runModal() == .OK, let url = panel.url {
            guard let img = NSImage(contentsOf: url),
                  let tiff = img.tiffRepresentation,
                  let rep = NSBitmapImageRep(data: tiff),
                  let png = rep.representation(using: .png, properties: [:]) else {
                showToast(L("无法读取该图片"), error: true)
                return
            }
            do {
                AppPaths.ensureDirectories()
                try png.write(to: AppPaths.qrImage, options: .atomic)
                author.hasQR = true
                authorStore.save(author)
                showToast(L("赞赏码已导入并保存到本机"))
            } catch {
                showToast("保存失败：\(error.localizedDescription)", error: true)
            }
        }
    }

    func removeQRCode() {
        try? FileManager.default.removeItem(at: AppPaths.qrImage)
        author.hasQR = false
        authorStore.save(author)
        showToast(L("已移除赞赏码"))
    }

    func qrImage() -> NSImage? {
        guard author.hasQR else { return nil }
        return NSImage(contentsOf: AppPaths.qrImage)
    }

    // MARK: - 开机启动（LaunchAgent 方案，ad-hoc 签名阶段最稳）

    var launchAtLogin: Bool { settings.launchAtLogin }

    private var loginAgentURL: URL {
        FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/LaunchAgents/com.banlance.app.plist")
    }

    func setLaunchAtLogin(_ on: Bool) {
        let fm = FileManager.default
        let url = loginAgentURL
        if on {
            let dir = url.deletingLastPathComponent()
            try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
            let appPath = Bundle.main.bundleURL.path
            let execPath = Bundle.main.executableURL?.path ?? appPath + "/Contents/MacOS/Banlance"
            let plist: [String: Any] = [
                "Label": "com.banlance.app",
                "ProgramArguments": [execPath],
                "RunAtLoad": true,
                "ProcessType": "Interactive",
                "LimitLoadToSessionType": "Aqua",
            ]
            if let data = try? PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0),
               (try? data.write(to: url, options: .atomic)) != nil {
                updateSettings { $0.launchAtLogin = true }
                showToast(L("已开启开机启动"))
            } else {
                showToast(L("写入开机启动项失败"), error: true)
            }
        } else {
            try? fm.removeItem(at: url)
            updateSettings { $0.launchAtLogin = false }
            showToast(L("已关闭开机启动"))
        }
    }

    func refreshLaunchAtLoginState() {
        if FileManager.default.fileExists(atPath: loginAgentURL.path) != settings.launchAtLogin {
            updateSettings { $0.launchAtLogin = FileManager.default.fileExists(atPath: self.loginAgentURL.path) }
        }
    }

    // MARK: - Helper 安装 / 卸载

    private func shellQuote(_ s: String) -> String {
        "'" + s.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }

    private func runAdminScript(resource: String, extraArg: String?, completion: @escaping (Bool, String) -> Void) {
        let bundle = Bundle.main.bundleURL
        let script = bundle.appendingPathComponent("Contents/Resources/\(resource)")
        guard FileManager.default.fileExists(atPath: script.path) else {
            completion(false, "未找到安装脚本（\(resource)）。请从打包后的 .app 运行。")
            return
        }

        // 关键：管理员进程（root）在 macOS 上不一定能读取 App 所在目录（例如桌面/下载目录受隐私保护，
        // 实测会报 /bin/sh: Operation not permitted 126）。因此先把脚本与 Helper 复制到一个
        // 世界可读的暂存目录，再让 root 从那里执行，保证「点了授权就能装好」。
        let stage = URL(fileURLWithPath: "/tmp/banlance-stage-\(UUID().uuidString.prefix(8))")
        do {
            try FileManager.default.createDirectory(at: stage, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o755])
            func copy(_ from: URL, _ name: String, _ mode: Int) throws {
                let to = stage.appendingPathComponent(name)
                if FileManager.default.fileExists(atPath: to.path) { try? FileManager.default.removeItem(at: to) }
                try FileManager.default.copyItem(at: from, to: to)
                try FileManager.default.setAttributes([.posixPermissions: mode], ofItemAtPath: to.path)
            }
            try copy(script, resource, 0o755)
            try copy(bundle.appendingPathComponent("Contents/Library/PrivilegedHelperTools/com.banlance.helper"), "com.banlance.helper", 0o755)
            try copy(bundle.appendingPathComponent("Contents/Library/LaunchDaemons/com.banlance.helper.plist"), "com.banlance.helper.plist", 0o644)
            // 带上 Info.plist：安装脚本据此在报错信息里显示 App 版本，方便用户一句话说清自己在跑哪个版本
            try? copy(bundle.appendingPathComponent("Contents/Info.plist"), "Info.plist", 0o644)
            if let other = Bundle.main.path(forResource: resource == "install-helper.sh" ? "uninstall-helper.sh" : "install-helper.sh", ofType: nil) {
                try? copy(URL(fileURLWithPath: other), URL(fileURLWithPath: other).lastPathComponent, 0o755)
            }
        } catch {
            completion(false, "准备安装文件失败：\(error.localizedDescription)")
            return
        }
        // 保证暂存目录对 root 可读可执行
        _ = try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: stage.path)

        let stagedScript = stage.appendingPathComponent(resource)
        var cmd = "/bin/sh \(shellQuote(stagedScript.path)) \(shellQuote(stage.path))"
        if let extraArg { cmd += " \(shellQuote(extraArg))" }
        let escaped = cmd.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"")
        let apple = "do shell script \"\(escaped)\" with administrator privileges"
        helperBusy = true
        helperMessage = nil
        DispatchQueue.global(qos: .userInitiated).async {
            let p = Process()
            p.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
            p.arguments = ["-e", apple]
            let pipe = Pipe()
            p.standardOutput = pipe
            p.standardError = pipe
            var output = ""
            do {
                try p.run()
                let data = pipe.fileHandleForReading.readDataToEndOfFile()
                p.waitUntilExit()
                output = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            } catch {
                output = error.localizedDescription
            }
            let ok = p.terminationStatus == 0
            try? FileManager.default.removeItem(at: stage)
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.helperBusy = false
                completion(ok, output)
            }
        }
    }

    func installHelper() {
        runAdminScript(resource: "install-helper.sh", extraArg: nil) { [weak self] ok, output in
            guard let self else { return }
            if ok {
                self.helperMessage = "Helper 安装完成：\(output)"
                FileLogger.shared.log("Helper 安装成功：\(output)")
                self.reconnectHelper()
                self.poll(force: true)
                if self.onboardingStep == .helper { self.onboardingStep = nil }
                self.showToast(L("特权 Helper 已安装并获得管理员授权"))
            } else {
                let cancelled = output.contains("-128") || output.contains("User canceled") || output.contains(L("取消"))
                self.helperMessage = cancelled ? L("已取消管理员授权，Helper 未安装。") : "安装失败：\(output)"
                FileLogger.shared.log("Helper 安装失败：\(output)")
                if !cancelled { self.showToast(L("Helper 安装失败"), error: true) }
            }
        }
    }

    func uninstallHelper() {
        runAdminScript(resource: "uninstall-helper.sh", extraArg: nil) { [weak self] ok, output in
            guard let self else { return }
            if ok {
                self.helperMessage = L("Helper 已卸载，充电上限与风扇已恢复系统默认。")
                self.client = nil
                self.helperOnline = false
                self.helperPresent = false
                self.showToast(L("已卸载特权 Helper 并恢复系统默认"))
                self.poll(force: true)
            } else {
                self.helperMessage = "卸载失败：\(output)"
                self.showToast(L("卸载 Helper 失败"), error: true)
            }
        }
    }

    func notifyAppWillQuit() {
        guard let c = client, helperOnline else { return }
        // 按设置通知 Helper：默认恢复系统默认（充电上限 100%、风扇自动）
        let resp = c.send(HelperRequest(token: c.token, command: "quitApp"), timeout: 5)
        FileLogger.shared.log("App 退出 → Helper：\(resp?.message ?? "无响应")")
    }

    // MARK: - 历史与耗电 App

    func recordHistorySample() {
        guard settings.historyEnabled, battery.present else { return }
        let s = HistorySample(percent: battery.percent, healthPercent: battery.healthPercent,
                              cycleCount: battery.cycleCount, batteryTemp: batteryTemp, cpuTemp: cpuTemp,
                              fan0: fans.fans.first(where: { $0.id == 0 })?.actualRPM,
                              fan1: fans.fans.first(where: { $0.id == 1 })?.actualRPM,
                              charging: battery.isCharging)
        history.append(s)
        if history.count > 20000 { history.removeFirst(history.count - 20000) }
        historyStore.append(s)
        if history.count % 20 == 0 { historyStore.prune() }
    }

    func ensureInitialHistory() {
        if history.isEmpty { recordHistorySample() }
    }

    func refreshPowerApps() {
        DispatchQueue.global(qos: .utility).async {
            let coreCap = Double(ProcessInfo.processInfo.activeProcessorCount) * 100
            // top 偶发给出离谱数值（某系统守护进程计数器回绕），这里按物理核数封顶，避免 2 亿 % 这类脏数据
            let items = PowerAppSampler.sample().map { (pid: $0.pid, command: $0.command,
                                                       cpu: min(max($0.cpu, 0), coreCap)) }
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                var grouped: [String: PowerAppRow] = [:]
                var procs: [PowerAppRow] = []
                var seenPIDs = Set<Int32>()
                let ownPID = ProcessInfo.processInfo.processIdentifier

                for it in items {
                    let pid = Int32(it.pid)
                    if pid == ownPID || !seenPIDs.insert(pid).inserted { continue }
                    let app = NSRunningApplication(processIdentifier: pid)
                    let bundleID = app?.bundleIdentifier
                    // 只把 /Applications、/System/Applications、~/Applications 下的真实 .app 算作「App」
                    let isRealApp: Bool = {
                        guard let url = app?.bundleURL, url.pathExtension == "app", app?.localizedName != nil else { return false }
                        let p = url.path
                        if p.hasPrefix("/Applications/") || p.hasPrefix("/System/Applications/") { return true }
                        let home = (NSHomeDirectory() as NSString).appendingPathComponent("Applications")
                        return p.hasPrefix(home + "/")
                    }()
                    let rawName = it.command.split(separator: "/").last.map(String.init) ?? it.command

                    // 排除采样工具自身（top / ps），避免它出现在进程榜里
                    if rawName == "top" || rawName == "ps" { continue }
                    if isRealApp {
                        // App 榜：只收真正的 .app（有 bundle 的进程），并按 App 合并所有子进程
                        let name = app?.localizedName ?? bundleID ?? rawName
                        if var existing = grouped[name] {
                            existing.cpu += it.cpu
                            existing.pids.append(pid)
                            grouped[name] = existing
                        } else {
                            grouped[name] = PowerAppRow(name: name, cpu: it.cpu, share: 0, icon: app?.icon, pids: [pid])
                        }
                    } else {
                        // 进程榜：只收系统守护进程/命令行工具。
                        // 任何位于 .app bundle 内的可执行文件（含 App 的 Helper）一律归入 App，不进进程榜。
                        if app?.bundleURL != nil || it.command.contains(".app/") { continue }
                        // 进程名优先用完整可执行名（top 会把 COMMAND 截断到 15 字符）
                        let fullName = app?.localizedName ?? rawName
                        // App 的 Helper / Renderer / GPU 等子进程（名字里带 Helper 或括号角色）不算系统进程
                        if fullName.contains(" Helper") || fullName.contains("(Renderer)")
                            || fullName.contains("(GPU)") || fullName.hasSuffix("Helper") { continue }
                        let name = fullName
                        procs.append(PowerAppRow(name: name, cpu: it.cpu, share: 0,
                                                 icon: nil, pids: [pid]))
                    }
                }

                // App 榜严格按耗电量（CPU 合计）从大到小排序
                let rows = grouped.values.sorted { $0.cpu > $1.cpu }
                let total = max(rows.reduce(0) { $0 + $1.cpu }, 0.01)
                self.powerApps = rows.prefix(40).map { r in var c = r; c.share = r.cpu / total; return c }

                procs.sort { $0.cpu > $1.cpu }
                let procTotal = max(procs.reduce(0) { $0 + $1.cpu }, 0.01)
                self.powerProcesses = procs.prefix(40).map { r in var c = r; c.share = r.cpu / procTotal; return c }
                self.powerSampledAt = Date()
            }
        }
    }

    // MARK: - 诊断导出

    func exportDiagnostics() {
        let panel = NSOpenPanel()
        panel.title = L("选择诊断包保存位置")
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.prompt = L("保存到此处")
        if panel.runModal() == .OK, let dir = panel.url {
            showToast(L("正在生成诊断包…"))
            DispatchQueue.global(qos: .userInitiated).async {
                let zip = DiagnosticsExporter.export(to: dir)
                DispatchQueue.main.async { [weak self] in
                    if let zip {
                        self?.lastDiagnosticZip = zip
                        NSWorkspace.shared.activateFileViewerSelecting([zip])
                        self?.showToast("诊断包已生成：\(zip.lastPathComponent)")
                    } else {
                        self?.showToast(L("诊断包生成失败"), error: true)
                    }
                }
            }
        }
    }

    // MARK: - Toast

    func showToast(_ text: String, error: Bool = false) {
        let t = ToastMessage(text: text, isError: error)
        withAnimation(.snappy(duration: 0.25)) { toast = t }
        toastWork?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            if self.toast?.id == t.id {
                withAnimation(.easeOut(duration: 0.3)) { self.toast = nil }
            }
        }
        toastWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + (error ? 4.0 : 2.6), execute: work)
    }
}
