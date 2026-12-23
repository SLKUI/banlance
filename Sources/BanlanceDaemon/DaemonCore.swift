import Foundation
import BanlanceKit

/// 特权 Helper 的核心：唯一允许写 SMC 的进程。
/// 负责：风扇曲线持续循环、充电策略、校准流程、看门狗、安全兜底、状态持久化。
final class DaemonCore {

    let smc = SMCConnection()
    let queue = DispatchQueue(label: "com.banlance.daemon.core")
    private let token: String
    private let chargeWriter: ChargeWriter
    private let fanWriter: FanWriter

    private(set) var state = HelperState()
    private(set) var caps = Capabilities()
    private(set) var battery = BatterySnapshot()
    private(set) var fans = FanSnapshot()
    private(set) var sensors: [TemperatureSensor] = []
    private var sensorKeys: [String] = []
    private var catalogProfile = ""

    private var governor = ChargeGovernor()
    private var timer: DispatchSourceTimer?
    private var lastTick = Date()
    private var lastSave = Date()
    private var dirty = false
    private var emergencyActive = false
    private var watchdogArmed = false
    private var capabilityPending = false
    private var logRing: [String] = []
    private let profile = SystemProfile.current()

    init(token: String) {
        self.token = token
        self.chargeWriter = ChargeWriter(smc: smc)
        self.fanWriter = FanWriter(smc: smc)
        logRing.reserveCapacity(60)
    }

    // MARK: 日志

    private func log(_ message: String) {
        let ts = ISO8601DateFormatter().string(from: Date())
        let line = "[\(ts)] \(message)"
        logRing.append(line)
        if logRing.count > 60 { logRing.removeFirst(logRing.count - 60) }
        if let data = (line + "\n").data(using: .utf8) {
            let url = URL(fileURLWithPath: HelperConstants.logPath)
            try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            if let fh = try? FileHandle(forWritingTo: url) {
                defer { try? fh.close() }
                _ = try? fh.seekToEnd()
                try? fh.write(contentsOf: data)
            } else {
                try? data.write(to: url)
            }
        }
    }

    // MARK: 启动

    func start() {
        queue.async { [weak self] in
            guard let self else { return }
            self.log("banlanced \(HelperConstants.version) 启动，机型 \(self.profile.model)，\(self.profile.osVersion)，\(self.profile.arch)")
            self.prepareFilesystem()
            self.chargeWriter.logHandler = { [weak self] msg in self?.log(msg) }
            self.fanWriter.logHandler = { [weak self] msg in self?.log(msg) }
            // SMC 打开偶发失败（例如系统刚启动、另一个 SMC 客户端占用）：重试几次再判定
            var openError: String?
            for attempt in 0..<4 {
                do {
                    try self.smc.open()
                    self.log("SMC 已打开（root，第 \(attempt + 1) 次尝试）")
                    openError = nil
                    break
                } catch {
                    openError = String(describing: error)
                    self.log("SMC 打开失败（第 \(attempt + 1) 次）：\(openError ?? "")")
                    Thread.sleep(forTimeInterval: 0.4)
                }
            }
            self.capabilityPending = !self.smc.isOpen
            // 安全红线：启动时先恢复系统默认，绝不继承上次崩溃遗留的强制状态
            _ = self.fanWriter.restoreAuto()
            self.chargeWriter.restoreAll()
            self.log("启动恢复：风扇自动、充电上限 100%")
            // 恢复默认之后再探测可写性：此时写入探测不会与恢复动作互相干扰
            if self.smc.isOpen {
                self.detectCapabilities(probeWrites: true)
            } else {
                // SMC 尚未打开时不做写入探测，避免把「暂时读不到」误判成「系统限制」；
                // 由主循环在 SMC 可用后补做一次。
                self.detectCapabilities(probeWrites: false)
                self.capabilityPending = true
            }
            self.loadState()
            self.tick()
            self.startTimer()
        }
    }

    private func prepareFilesystem() {
        try? FileManager.default.createDirectory(atPath: HelperConstants.installDir, withIntermediateDirectories: true)
    }

    private func startTimer() {
        let t = DispatchSource.makeTimerSource(queue: queue)
        t.schedule(deadline: .now() + HelperConstants.tickInterval, repeating: HelperConstants.tickInterval, leeway: .milliseconds(200))
        t.setEventHandler { [weak self] in self?.tick() }
        t.resume()
        timer = t
    }

    // MARK: 能力探测

    private func detectCapabilities(probeWrites: Bool) {
        let (fanOK, fanNote) = fanWriter.detect()
        chargeWriter.detect(profile: profile, probeWrites: probeWrites)
        caps.chargeKind = chargeWriter.caps.chargeKind
        caps.chargeNote = chargeWriter.caps.chargeNote
        caps.bclmAvailable = chargeWriter.caps.bclmAvailable
        caps.ch0bAvailable = chargeWriter.caps.ch0bAvailable
        caps.chwaAvailable = chargeWriter.caps.chwaAvailable
        caps.acenAvailable = chargeWriter.caps.acenAvailable
        caps.dischargeSupported = chargeWriter.caps.dischargeSupported
        caps.probeWritable = chargeWriter.caps.probeWritable
        caps.fanControl = fanOK
        caps.fanNote = fanNote
        caps.model = profile.model
        caps.chip = profile.chip
        caps.osVersion = profile.osVersion
        caps.arch = profile.arch
        caps.helperVersion = HelperConstants.version
        caps.helperInstalled = true
        caps.sensorCount = sensors.count
        caps.batteryPresent = battery.present
        log("能力探测：充电[\(caps.chargeKind.rawValue)] \(caps.chargeNote)；风扇[\(fanOK ? "可用" : "只读")] \(fanNote)")
    }

    private func refreshSensorCatalog() {
        let key = "\(profile.model)-\(profile.osVersion)"
        if key != catalogProfile || sensorKeys.isEmpty {
            sensorKeys = SensorReader.catalog(smc)
            catalogProfile = key
            log("枚举温度传感器：\(sensorKeys.count) 个")
        }
    }

    // MARK: 状态持久化

    private func loadState() {
        let url = URL(fileURLWithPath: HelperConstants.statePath)
        guard let data = try? Data(contentsOf: url),
              let saved = try? JSONDecoder().decode(HelperState.self, from: data) else {
            state = HelperState()
            state.keepOnQuit = false
            dirty = true
            return
        }
        if saved.keepOnQuit && saved.detachedKeep {
            // 用户明确选择"退出后保持设置"：沿用上次运行配置，但看门狗不武装（由 Helper 自主执行）
            state = saved
            state.calibrationActive = saved.calibrationActive && saved.calibrationStep != nil
            if state.calibrationStep != nil, state.calibrationStepStart == nil {
                state.calibrationStepStart = Date()
            }
            watchdogArmed = false
            log("按持久化状态恢复：上限 \(state.chargeLimit)%，风扇模式 \(state.fanMode.rawValue)")
        } else {
            // 默认：恢复系统默认（100% + 风扇自动），仅保留用户偏好
            var fresh = HelperState()
            fresh.keepOnQuit = saved.keepOnQuit
            fresh.overheatThreshold = saved.overheatThreshold
            fresh.tempSourceKey = saved.tempSourceKey
            fresh.customCurve = saved.customCurve
            state = fresh
            dirty = true
        }
    }

    private func saveState(force: Bool = false) {
        let url = URL(fileURLWithPath: HelperConstants.statePath)
        let enc = JSONEncoder(); enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        if let data = try? enc.encode(state) { try? data.write(to: url, options: .atomic) }
        lastSave = Date()
        dirty = false
    }

    // MARK: 主循环

    private func tick() {
        let now = Date()
        let gap = now.timeIntervalSince(lastTick)
        if gap > HelperConstants.tickInterval * 3 {
            wakeRecover(gap: gap)
        }
        lastTick = now

        if !smc.isOpen { try? smc.open() }
        if capabilityPending, smc.isOpen {
            capabilityPending = false
            log("SMC 已就绪，补做一次可写性探测")
            detectCapabilities(probeWrites: true)
        }
        if smc.isOpen { refreshSensorCatalog() }

        battery = BatteryReader.read()
        if smc.isOpen {
            sensors = SensorReader.read(smc, keys: sensorKeys)
            fans = FanReader.read(smc)
        } else {
            sensors = []
            fans = FanSnapshot()
        }

        // 看门狗：主 App 心跳超时 → 自动恢复系统默认
        if watchdogArmed, let hb = state.lastHeartbeat, now.timeIntervalSince(hb) > HelperConstants.heartbeatTimeout {
            watchdog("主 App 心跳超时（超过 \(Int(HelperConstants.heartbeatTimeout)) 秒）")
        }

        runSchedules(now: now)
        advanceCalibration(now: now)
        runChargePolicy(now: now)
        runFanControl()

        caps.sensorCount = sensors.count
        caps.batteryPresent = battery.present
        if state.dischargeRequested, battery.percent <= Double(state.chargeLimit) + 0.5, !state.calibrationActive {
            state.dischargeRequested = false
            dirty = true
        }
        if dirty && now.timeIntervalSince(lastSave) > 5 {
            saveState()
        }
    }

    private func wakeRecover(gap: TimeInterval) {
        log("检测到时间跳变 \(Int(gap))s（睡眠唤醒或系统卡顿），重新打开 SMC 并重放控制")
        try? smc.reopen()
        refreshSensorCatalog()
    }

    private func watchdog(_ reason: String) {
        log("看门狗触发：\(reason) → 恢复风扇自动与充电上限 100%")
        _ = fanWriter.restoreAuto()
        chargeWriter.restoreAll()
        governor = ChargeGovernor()
        emergencyActive = false
        watchdogArmed = false
        state.watchdogTriggered = true
        state.fanMode = .auto
        state.topUpActive = false
        state.dischargeRequested = false
        state.dischargeActive = false
        state.calibrationActive = false
        state.calibrationStep = nil
        state.calibrationStepStart = nil
        state.chargeAction = .allow
        state.chargeReason = .normal
        state.lastFanPercent = nil
        state.lastFanTargets = []
        state.lastError = "看门狗：\(reason)，已恢复系统默认"
        dirty = true
    }

    // MARK: 充电策略

    private func batteryTemp() -> Double? {
        SensorReader.batteryTemperature(from: sensors) ?? battery.temperatureC
    }

    private func runChargePolicy(now: Date) {
        let temp = batteryTemp()
        let input = ChargeInput(
            percent: battery.percent, pluggedIn: battery.isPluggedIn,
            batteryPresent: battery.present && smc.isOpen, batteryTemp: temp,
            limit: state.chargeLimit, sailingEnabled: state.sailingEnabled,
            topUpActive: state.topUpActive, dischargeRequested: state.dischargeRequested,
            overheatEnabled: state.overheatEnabled, overheatThreshold: state.overheatThreshold,
            dischargeSupported: caps.dischargeSupported,
            controlSupported: smc.isOpen && caps.chargeKind != .none,
            calibrationStep: state.calibrationActive ? state.calibrationStep : nil)
        let decision = governor.decide(input)
        state.chargeAction = decision.action
        state.chargeReason = decision.reason
        if decision.clearTopUp {
            state.topUpActive = false
            dirty = true
            log("临时充满完成，自动恢复上限 \(state.chargeLimit)%")
        }
        if caps.chargeKind == .limited {
            state.chargeAction = .unsupported
            state.chargeReason = .limited
            state.lastError = caps.chargeNote
            return
        }
        let ok = chargeWriter.apply(limit: state.chargeLimit, action: decision.action,
                                    currentPercent: battery.percent, pluggedIn: battery.isPluggedIn)
        if !ok {
            if chargeWriter.caps.chargeKind == .limited {
                caps.chargeKind = .limited
                caps.chargeNote = chargeWriter.caps.chargeNote
                state.chargeReason = .limited
                state.chargeAction = .unsupported
            }
            if let e = chargeWriter.lastError {
                state.lastError = e
                log("充电写入异常：\(e)")
            }
        }
        state.dischargeActive = (decision.action == .discharge) && ok
    }

    // MARK: 风扇控制（每 2.5 秒按温度重算）

    private func controlTemp() -> (value: Double?, key: String) {
        if let k = state.tempSourceKey, let s = sensors.first(where: { $0.key == k }) {
            return (s.celsius, k)
        }
        if let v = SensorReader.cpuTemperature(from: sensors) { return (v, "CPU") }
        if let v = sensors.first?.celsius { return (v, sensors.first?.key ?? "?") }
        return (nil, "未读到")
    }

    private func activeCurve() -> FanPreset {
        switch state.fanMode {
        case .custom: return (state.customCurve ?? .balanced).sanitized()
        case .auto: return .balanced
        default: return FanPreset.preset(for: state.fanMode) ?? .balanced
        }
    }

    private func runFanControl() {
        guard caps.fanControl, smc.isOpen, !fans.fans.isEmpty else {
            if !fanWriter.handedToSystem { _ = fanWriter.restoreAuto() }
            state.lastFanPercent = nil
            state.lastFanTargets = []
            return
        }
        let (temp, sourceName) = controlTemp()

        // 95°C 无条件全速（高于一切用户设置）；回落到 90°C 以下退出紧急状态
        if let t = temp, t >= FanSafety.emergencyTemp {
            if !emergencyActive { log("emergency: \(sourceName)=\(String(format: "%.1f", t))°C ≥ 95°C，无条件全速") }
            emergencyActive = true
        } else if emergencyActive {
            if let t = temp, t < 90 { emergencyActive = false; log("emergency cleared: \(String(format: "%.1f", t))°C") }
        }

        let wantControl = state.fanMode != .auto || emergencyActive || !state.fanOverrides.isEmpty

        if !wantControl {
            if !fanWriter.handedToSystem {
                _ = fanWriter.restoreAuto()
                log("风扇交还系统自动")
            }
            state.lastFanPercent = nil
            state.lastFanTargets = []
            return
        }

        guard let t = temp else {
            // 温度读不到：安全兜底，回落系统自动
            _ = fanWriter.restoreAuto()
            state.fanMode = .auto
            state.lastFanPercent = nil
            state.lastFanTargets = []
            state.lastError = "温度传感器 \(sourceName) 读不到，风扇已回落系统自动"
            dirty = true
            log("温度读不到，风扇回落系统自动")
            return
        }

        let curve = activeCurve()
        let rawPercent = emergencyActive ? 100 : curve.percent(at: t)
        guard let finalPercent = FanSafety.clamp(percent: rawPercent, cpuTemp: t) else {
            _ = fanWriter.restoreAuto()
            return
        }

        var targets: [Int: Double] = [:]
        var targetList: [Double] = []
        for f in fans.fans {
            guard let mn = f.minRPM, let mx = f.maxRPM, mx > mn else { continue }
            var rpm = FanSafety.targetRPM(percent: finalPercent, min: mn, max: mx)
            // 单风扇手动覆盖优先（Macs Fan Control 式）：仅在安全阈值内生效
            if let ov = state.fanOverrides["\(f.id)"], ov > 0 {
                rpm = min(max(ov, mn), mx)
            }
            targets[f.id] = rpm
            targetList.append(rpm)
        }
        guard !targets.isEmpty else {
            _ = fanWriter.restoreAuto()
            state.lastError = "未读到风扇最小/最大转速，已回落系统自动"
            return
        }
        do {
            try fanWriter.apply(targets: targets, fans: fans.fans)
            state.lastFanPercent = finalPercent
            state.lastFanTargets = targetList
            if state.lastError?.hasPrefix("风扇") == true || state.lastError?.hasPrefix("F") == true || state.lastError?.hasPrefix("Ftst") == true {
                state.lastError = nil
            }
        } catch {
            // FanWriter 内部已回滚；策略回落到系统自动并记录
            let modeName = state.fanMode.rawValue
            state.fanMode = .auto
            state.lastFanPercent = nil
            state.lastFanTargets = []
            state.lastError = "风扇写入失败（\(modeName) → 自动）：\(error)"
            emergencyActive = false
            dirty = true
            log("风扇写入失败，已回滚系统自动：\(error)")
        }
    }

    // MARK: 定时任务

    private func runSchedules(now: Date) {
        guard !state.schedules.isEmpty else { return }
        // 按「最近一次本应发生的时间」判定：睡眠跨过目标分钟、唤醒后 30 分钟内仍会补跑一次
        let due = ScheduleMatcher.due(plans: state.schedules, now: now)
        guard !due.isEmpty else { return }
        var changed = false
        for item in due {
            let i = item.index
            guard state.schedules.indices.contains(i) else { continue }
            let plan = state.schedules[i]
            state.schedules[i].lastFiredKey = item.occurrenceKey
            changed = true
            switch plan.action {
            case .setLimit:
                if let l = plan.limit { state.chargeLimit = max(50, min(100, l)) }
            case .topUp: state.topUpActive = true
            case .discharge: state.dischargeRequested = true
            case .calibrate:
                if state.calibrationActive {
                    // 之前这里静默 return，用户以为定时校准生效了却毫无线索
                    log("定时任务跳过：校准已在执行中，无法重复启动（\(plan.timeText)）")
                } else if let e = startCalibration(now: now) {
                    state.lastError = e
                    log("定时校准未能启动：\(e)")
                }
            case .fanQuiet: state.fanMode = .quiet
            case .fanBalanced: state.fanMode = .balanced
            case .fanPerformance: state.fanMode = .performance
            case .fanMax: state.fanMode = .max
            case .fanAuto: state.fanMode = .auto
            }
            if item.lateMinutes > 0 {
                log("定时任务补跑（晚 \(item.lateMinutes) 分钟，疑似睡眠跨过目标时间）：\(plan.timeText) \(plan.detailText)")
            } else {
                log("定时任务触发：\(plan.timeText) \(plan.detailText)")
            }
        }
        if changed { dirty = true }
    }

    // MARK: 校准流程

    private func setCalibrationStep(_ step: CalibrationStep?, now: Date) {
        state.calibrationStep = step
        state.calibrationStepStart = now
        dirty = true
    }

    private func advanceCalibration(now: Date) {
        guard state.calibrationActive, let step = state.calibrationStep else { return }
        let start = state.calibrationStepStart ?? now
        let elapsed = now.timeIntervalSince(start)
        switch step {
        case .chargeFull:
            if battery.percent >= 99.5 { setCalibrationStep(.restFull, now: now); log("校准：已充满，静置 1 小时") }
        case .restFull:
            if elapsed >= 3600 { setCalibrationStep(.dischargeEmpty, now: now); log("校准：开始放电至 5%") }
        case .dischargeEmpty:
            if battery.percent <= 5.5 { setCalibrationStep(.restEmpty, now: now); log("校准：已放到 5%，静置 30 分钟") }
        case .restEmpty:
            if elapsed >= 1800 { setCalibrationStep(.chargeBack, now: now); log("校准：开始充回上限") }
        case .chargeBack:
            if battery.percent >= Double(state.chargeLimit) - 0.5 {
                state.calibrationActive = false
                setCalibrationStep(nil, now: now)
                log("校准完成")
            }
        case .done:
            state.calibrationActive = false
            setCalibrationStep(nil, now: now)
        }
    }

    private func startCalibration(now: Date) -> String? {
        guard battery.isPluggedIn else { return "请先连接电源适配器再开始校准" }
        guard caps.fanControl || caps.chargeKind != .none else { return "此机型没有可用的充电控制能力" }
        state.calibrationActive = true
        state.topUpActive = false
        state.dischargeRequested = false
        let first: CalibrationStep = battery.percent >= 99.5 ? .restFull : .chargeFull
        setCalibrationStep(first, now: now)
        log("开始电池校准：第一步 \(first.rawValue)")
        return nil
    }

    private func nextCalibrationStep(now: Date) -> String? {
        guard state.calibrationActive, let step = state.calibrationStep else { return "当前没有进行中的校准" }
        let order: [CalibrationStep] = [.chargeFull, .restFull, .dischargeEmpty, .restEmpty, .chargeBack]
        guard let idx = order.firstIndex(of: step) else { return nil }
        let next: CalibrationStep? = idx + 1 < order.count ? order[idx + 1] : nil
        if next == .dischargeEmpty, !caps.dischargeSupported {
            state.calibrationActive = false
            setCalibrationStep(nil, now: now)
            return "此机型不支持主动放电（无 ACEN/CH0I 键），校准已中止"
        }
        if let n = next {
            setCalibrationStep(n, now: now)
            log("校准：手动进入 \(n.rawValue)")
        } else {
            state.calibrationActive = false
            setCalibrationStep(nil, now: now)
        }
        return nil
    }

    // MARK: 恢复默认

    private func restoreAll(reason: String, resetConfig: Bool) {
        log("恢复默认：\(reason)")
        _ = fanWriter.restoreAuto()
        chargeWriter.restoreAll()
        governor = ChargeGovernor()
        emergencyActive = false
        state.fanMode = .auto
        state.topUpActive = false
        state.dischargeRequested = false
        state.dischargeActive = false
        state.calibrationActive = false
        state.calibrationStep = nil
        state.calibrationStepStart = nil
        state.lastFanPercent = nil
        state.lastFanTargets = []
        state.chargeAction = .allow
        state.chargeReason = .normal
        if resetConfig {
            state.chargeLimit = 100
            state.sailingEnabled = true
            state.overheatEnabled = true
            state.overheatThreshold = 40
            state.keepOnQuit = false
            state.watchdogTriggered = false
            state.lastError = nil
        } else if let e = chargeWriter.lastError {
            state.lastError = e
        }
        dirty = true
        saveState()
    }

    // MARK: 命令处理

    func handle(_ req: HelperRequest) -> HelperResponse {
        guard req.token == token, !token.isEmpty else {
            return HelperResponse(ok: false, error: "鉴权失败")
        }
        switch HelperValidation.validate(req) {
        case .failure(let err):
            return HelperResponse(ok: false, error: err.message)
        case .success(let p):
            return perform(p)
        }
    }

    private func perform(_ p: HelperValidation.Parsed) -> HelperResponse {
        let now = Date()
        switch p.command {
        case "ping":
            // 快速只读响应，不触发硬件写入
            return response(message: "pong")
        case "snapshot":
            return response()
        case "heartbeat":
            state.lastHeartbeat = now
            watchdogArmed = true
            state.watchdogTriggered = false
            state.detachedKeep = false
            return response()
        case "setLimit":
            state.chargeLimit = p.limit ?? 80
            dirty = true
            tick(); return response(message: "充电上限设为 \(state.chargeLimit)%")
        case "setTopUp":
            state.topUpActive = p.enabled ?? false
            dirty = true
            tick(); return response(message: state.topUpActive ? "临时充满已开启" : "临时充满已关闭")
        case "setDischarge":
            state.dischargeRequested = p.enabled ?? false
            dirty = true
            tick()
            var msg = state.dischargeRequested ? "开始放电至 \(state.chargeLimit)%" : "已停止放电"
            if state.dischargeRequested && !caps.dischargeSupported { msg = "此机型无主动放电键，仅停充，电量靠系统负载自然下降" }
            return response(message: msg)
        case "setSailing":
            state.sailingEnabled = p.enabled ?? true
            dirty = true
            tick(); return response(message: state.sailingEnabled ? "航行模式已开启" : "航行模式已关闭")
        case "setOverheat":
            state.overheatEnabled = p.enabled ?? true
            if let t = p.threshold { state.overheatThreshold = t }
            dirty = true
            tick(); return response(message: state.overheatEnabled ? "过热保护阈值 \(Int(state.overheatThreshold))°C" : "过热保护已关闭")
        case "setKeepOnQuit":
            state.keepOnQuit = p.enabled ?? false
            dirty = true; saveState()
            return response(message: state.keepOnQuit ? "退出后保持设置" : "退出时恢复系统默认")
        case "setFanTarget":
            guard let idx = p.fanIndex, let rpm = p.rpm else {
                return HelperResponse(ok: false, error: "缺少风扇编号或转速")
            }
            let key = "\(idx)"
            if rpm == 0 {
                state.fanOverrides.removeValue(forKey: key)
            } else {
                if let f = fans.fans.first(where: { $0.id == idx }), let mn = f.minRPM, let mx = f.maxRPM {
                    guard Double(rpm) >= mn, Double(rpm) <= mx else {
                        return HelperResponse(ok: false, error: "转速需在 \(Int(mn))–\(Int(mx)) RPM 之间")
                    }
                }
                state.fanOverrides[key] = Double(rpm)
                if state.fanMode == .auto { state.fanMode = .custom; state.customCurve = state.customCurve ?? .balanced }
            }
            dirty = true
            tick()
            let names = fans.fans.map { $0.name }
            let label = idx < names.count ? names[idx] : "风扇 \(idx)"
            return response(message: rpm == 0 ? "\(label) 已恢复跟随曲线" : "\(label) 已固定 \(rpm) RPM")
        case "setFanMode":
            guard let mode = p.mode else { return HelperResponse(ok: false, error: "缺少模式") }
            if mode == .custom && state.customCurve == nil { state.customCurve = .balanced }
            state.fanMode = mode
            dirty = true
            tick()
            var msg = "风扇模式：\(mode.title)"
            if let e = state.lastError, state.fanMode == .auto { msg += "（失败已回滚自动：\(e)）" }
            return response(message: msg)
        case "setFanCurve":
            guard let pts = p.points else { return HelperResponse(ok: false, error: "缺少曲线节点") }
            let preset = FanPreset(name: p.presetName ?? "自定义", mode: .custom, points: pts, builtIn: false).sanitized()
            state.customCurve = preset
            state.fanMode = .custom
            dirty = true
            tick()
            return response(message: "已应用自定义曲线「\(preset.name)」")
        case "setTempSource":
            state.tempSourceKey = p.key
            dirty = true
            tick(); return response(message: p.key == nil ? "温度源：CPU（自动）" : "温度源：\(p.key!)")
        case "saveSchedule":
            guard var plan = p.schedule else { return HelperResponse(ok: false, error: "缺少定时计划") }
            if plan.action != .setLimit { plan.limit = nil }
            plan.lastFiredKey = nil
            if let idx = state.schedules.firstIndex(where: { $0.id == plan.id }) {
                state.schedules[idx] = plan
                dirty = true; tick(); return response(message: "已更新定时计划")
            }
            guard state.schedules.count < 16 else { return HelperResponse(ok: false, error: "最多保存 16 条定时计划") }
            state.schedules.append(plan)
            state.schedules.sort { ($0.hour, $0.minute) < ($1.hour, $1.minute) }
            dirty = true; tick(); return response(message: "已添加定时计划：\(plan.timeText) \(plan.detailText)")
        case "deleteSchedule":
            guard let plan = p.schedule else { return HelperResponse(ok: false, error: "缺少定时计划") }
            state.schedules.removeAll { $0.id == plan.id }
            dirty = true; tick(); return response(message: "已删除定时计划")
        case "calibrate":
            let action = p.action ?? ""
            var err: String? = nil
            switch action {
            case "start": err = startCalibration(now: now)
            case "cancel":
                state.calibrationActive = false
                setCalibrationStep(nil, now: now)
                log("校准已取消")
            case "next", "advance": err = nextCalibrationStep(now: now)
            default: err = "未知校准动作"
            }
            tick()
            if let e = err { return HelperResponse(ok: false, error: e, state: state, battery: battery, fans: fans, sensors: sensors, capabilities: caps, log: logRing) }
            return response(message: "校准动作：\(action)")
        case "restoreAll":
            watchdogArmed = false
            restoreAll(reason: "用户请求恢复系统默认", resetConfig: true)
            tick(); return response(message: "已恢复系统默认：风扇自动、充电上限 100%")
        case "quitApp":
            if state.keepOnQuit {
                watchdogArmed = false
                state.detachedKeep = true
                dirty = true; saveState()
                log("主 App 退出：按用户设置保持当前控制（上限 \(state.chargeLimit)%，风扇 \(state.fanMode.rawValue)）")
                return response(message: "已保持当前设置")
            } else {
                watchdogArmed = false
                state.lastHeartbeat = nil
                restoreAll(reason: "主 App 退出", resetConfig: false)
                state.chargeLimit = 80
                dirty = true; saveState()
                return response(message: "主 App 退出：已恢复系统默认")
            }
        default:
            return HelperResponse(ok: false, error: "未实现的命令")
        }
    }

    private func response(message: String? = nil) -> HelperResponse {
        HelperResponse(ok: true, state: state, battery: battery, fans: fans, sensors: sensors,
                       capabilities: caps, message: message, log: logRing)
    }

    // MARK: 退出清理（SIGTERM / SIGINT / 卸载）

    func shutdown(reason: String) {
        queue.sync {
            log("收到退出信号：\(reason) → 恢复系统默认")
            watchdogArmed = false
            _ = fanWriter.restoreAuto()
            chargeWriter.restoreAll()
            var final = state
            final.fanMode = .auto
            final.chargeLimit = 80
            final.topUpActive = false
            final.dischargeRequested = false
            final.dischargeActive = false
            final.calibrationActive = false
            final.calibrationStep = nil
            final.keepOnQuit = false
            final.detachedKeep = false
            let enc = JSONEncoder(); enc.outputFormatting = [.prettyPrinted, .sortedKeys]
            if let data = try? enc.encode(final) { try? data.write(to: URL(fileURLWithPath: HelperConstants.statePath), options: .atomic) }
        }
    }
}
