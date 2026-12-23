import Foundation

// MARK: - 主 App ↔ 特权 Helper 协议（仅 Unix 域套接字上的 JSON 行）

public struct HelperRequest: Codable {
    public var token: String
    public var command: String
    public var limit: Int?
    public var enabled: Bool?
    public var threshold: Double?
    public var mode: String?
    public var points: [CurvePoint]?
    public var action: String?
    public var presetName: String?
    public var key: String?
    public var schedule: SchedulePlan?
    public var fanIndex: Int?
    public var rpm: Int?

    public init(token: String = "", command: String) {
        self.token = token
        self.command = command
    }
}

public struct HelperResponse: Codable {
    public var ok: Bool
    public var error: String?
    public var state: HelperState?
    public var battery: BatterySnapshot?
    public var fans: FanSnapshot?
    public var sensors: [TemperatureSensor]?
    public var capabilities: Capabilities?
    public var message: String?
    public var log: [String]?

    public init(ok: Bool, error: String? = nil, state: HelperState? = nil, battery: BatterySnapshot? = nil,
                fans: FanSnapshot? = nil, sensors: [TemperatureSensor]? = nil,
                capabilities: Capabilities? = nil, message: String? = nil, log: [String]? = nil) {
        self.ok = ok; self.error = error; self.state = state; self.battery = battery
        self.fans = fans; self.sensors = sensors; self.capabilities = capabilities
        self.message = message; self.log = log
    }
}

// MARK: - 能力与状态

public enum ChargeCapabilityKind: String, Codable {
    case bclm            // Intel: BCLM（持久上限）
    case ch0bc           // CH0B/CH0C 停充键
    case combo           // BCLM + CH0B/CH0C
    case native          //  macOS 原生上限（CHWA，26.4+）
    case limited         // 探测到键但系统拒绝写入
    case none            // 不支持
}

public struct Capabilities: Codable, Equatable {
    public var model: String = ""
    public var chip: String = ""
    public var osVersion: String = ""
    public var arch: String = ""
    public var chargeKind: ChargeCapabilityKind = .none
    public var chargeNote: String = ""
    public var fanControl: Bool = false
    public var fanNote: String = ""
    public var dischargeSupported: Bool = false
    public var sensorCount: Int = 0
    public var batteryPresent: Bool = false
    public var helperVersion: String = ""
    public var writeRt: Bool = false        // 写后回读是否通过当前探测
    public var probeWritable: Bool = false
    public var bclmAvailable: Bool = false
    public var ch0bAvailable: Bool = false
    public var chwaAvailable: Bool = false
    public var acenAvailable: Bool = false
    public var acenWritable: Bool = false
    public var helperInstalled: Bool = false
    public var dylib: String = ""
    // SMC 自检：区分「键不存在」与「SMC 根本读不到」，避免把所有失败都显示成「不支持」
    // 用可选类型：旧版 Helper 不返回这三个字段时解码不会失败（新 App 配旧 Helper 仍可用）
    public var smcOpen: Bool?
    public var smcError: String?
    public var smcKeyCount: Int?

    public init() {}
}

public enum ScheduleAction: String, Codable, CaseIterable, Identifiable {
    case setLimit, topUp, discharge, calibrate, fanQuiet, fanBalanced, fanPerformance, fanMax, fanAuto
    public var id: String { rawValue }
    public var title: String {
        switch self {
        case .setLimit: return "设置充电上限"
        case .topUp: return "临时充满至 100%"
        case .discharge: return "主动放电到上限"
        case .calibrate: return "开始电池校准"
        case .fanQuiet: return "风扇切到安静"
        case .fanBalanced: return "风扇切到均衡"
        case .fanPerformance: return "风扇切到性能"
        case .fanMax: return "风扇切到全速"
        case .fanAuto: return "风扇恢复自动"
        }
    }
    public var needsLimit: Bool { self == .setLimit }
}

public struct SchedulePlan: Codable, Identifiable, Equatable {
    public var id: UUID = UUID()
    public var action: ScheduleAction = .topUp
    public var hour: Int = 22
    public var minute: Int = 0
    public var weekdays: [Int] = []   // 1=周日 … 7=周六；空数组 = 每天
    public var limit: Int? = nil
    public var enabled: Bool = true
    public var lastFiredKey: String? = nil

    public init(action: ScheduleAction = .topUp, hour: Int = 22, minute: Int = 0,
                weekdays: [Int] = [], limit: Int? = nil, enabled: Bool = true) {
        self.action = action; self.hour = hour; self.minute = minute
        self.weekdays = weekdays; self.limit = limit; self.enabled = enabled
    }

    public var timeText: String { String(format: "%02d:%02d", hour, minute) }
    public var detailText: String {
        if action == .setLimit, let l = limit { return "\(action.title) \(l)%" }
        return action.title
    }
    public var weekdaysText: String {
        if weekdays.isEmpty { return "每天" }
        let names = [1: "日", 2: "一", 3: "二", 4: "三", 5: "四", 6: "五", 7: "六"]
        return "每周" + weekdays.sorted().map { names[$0] ?? "" }.joined(separator: "、")
    }
}

public struct HelperState: Codable, Equatable {
    public var version: String = HelperConstants.version
    public var pid: Int32 = 0
    public var startedAt: Date = Date()
    public var chargeLimit: Int = 80
    public var topUpActive: Bool = false
    public var sailingEnabled: Bool = true
    public var sailingRange: Double = 3
    public var overheatEnabled: Bool = true
    public var overheatThreshold: Double = 40
    public var dischargeRequested: Bool = false
    public var dischargeActive: Bool = false
    public var calibrationStep: CalibrationStep? = nil
    public var calibrationActive: Bool = false
    public var fanMode: FanMode = .auto
    public var customCurve: FanPreset? = nil
    public var lastHeartbeat: Date? = nil
    public var keepOnQuit: Bool = false
    public var lastError: String? = nil
    public var chargeAction: ChargeAction = .allow
    public var chargeReason: ChargeReason = .normal
    public var lastFanPercent: Double? = nil
    public var lastFanTargets: [Double] = []
    /// 用户对单把风扇的固定转速覆盖（key 为风扇 id 字符串，0 表示跟随曲线）
    public var fanOverrides: [String: Double] = [:]
    public var watchdogTriggered: Bool = false
    public var tempSourceKey: String? = nil
    public var calibrationStepStart: Date? = nil
    public var detachedKeep: Bool = false
    public var maxTempSourceKey: String? = nil // 备用传感器（主传感器读不到时）
    public var schedules: [SchedulePlan] = []

    public init() {}
}

public enum HelperConstants {
    public static let version = "3.0.8"
    public static let socketPath = "/var/run/banlance.sock"
    public static let installDir = "/Library/Application Support/Banlance"
    public static let helperBinaryPath = "/Library/PrivilegedHelperTools/com.banlance.helper"
    public static let launchdPlistPath = "/Library/LaunchDaemons/com.banlance.helper.plist"
    public static let launchdLabel = "com.banlance.helper"
    public static let tokenPath = "/Library/Application Support/Banlance/token"
    public static let statePath = "/Library/Application Support/Banlance/daemon-state.json"
    public static let logPath = "/Library/Application Support/Banlance/helper.log"
    public static let bundleID = "com.banlance.app"
    public static let heartbeatTimeout: TimeInterval = 45
    public static let tickInterval: TimeInterval = 2.5
    public static let safetyTempEmergency = 95.0
    public static let safetyTempHigh = 85.0
}

// MARK: - 白名单与参数校验（严格）

public enum HelperValidation {

    public static let allowedCommands: Set<String> = [
        "ping", "snapshot", "setLimit", "setSailing", "setTopUp", "setDischarge",
        "setOverheat", "setFanMode", "setFanCurve", "setFanTarget", "restoreAll", "calibrate",
        "heartbeat", "setKeepOnQuit", "quitApp", "setTempSource", "saveSchedule", "deleteSchedule",
    ]

    public struct Parsed {
        public var command: String
        public var limit: Int?
        public var enabled: Bool?
        public var threshold: Double?
        public var mode: FanMode?
        public var points: [CurvePoint]?
        public var action: String?
        public var presetName: String?
        public var key: String?
        public var schedule: SchedulePlan?
        public var fanIndex: Int?
    public var rpm: Int?
}

    public static func validate(_ req: HelperRequest) -> Result<Parsed, ValidationError> {
        guard allowedCommands.contains(req.command) else {
            return .failure(ValidationError("命令不在白名单内：\(req.command)"))
        }
        var out = Parsed(command: req.command)
        switch req.command {
        case "setLimit":
            guard let l = req.limit, (50...100).contains(l) else {
                return .failure(ValidationError("充电上限必须在 50–100 之间"))
            }
            out.limit = l
        case "setOverheat":
            guard let e = req.enabled else { return .failure(ValidationError("缺少 enabled 参数")) }
            out.enabled = e
            if let t = req.threshold {
                guard t.isFinite, (30...65).contains(t) else {
                    return .failure(ValidationError("过热阈值必须在 30–65°C 之间"))
                }
                out.threshold = t
            }
        case "setSailing", "setTopUp", "setDischarge", "setKeepOnQuit":
            guard let e = req.enabled else { return .failure(ValidationError("缺少 enabled 参数")) }
            out.enabled = e
        case "setFanTarget":
            guard let idx = req.fanIndex, (0...1).contains(idx) else {
                return .failure(ValidationError("风扇编号必须是 0 或 1"))
            }
            guard let rpm = req.rpm, (0...6000).contains(rpm) else {
                return .failure(ValidationError("风扇转速必须在 0–6000 RPM 之间（0 = 跟随曲线）"))
            }
            out.fanIndex = idx
            out.rpm = rpm
        case "setFanMode":
            guard let raw = req.mode, let m = FanMode(rawValue: raw) else {
                return .failure(ValidationError("未知风扇模式"))
            }
            out.mode = m
        case "setFanCurve":
            guard let pts = req.points, (2...12).contains(pts.count) else {
                return .failure(ValidationError("曲线节点数必须在 2–12 之间"))
            }
            for p in pts {
                guard p.temp.isFinite, p.percent.isFinite, (20...110).contains(p.temp), (0...100).contains(p.percent) else {
                    return .failure(ValidationError("曲线节点超出范围（温度 20–110°C，转速 0–100%）"))
                }
            }
            let sorted = pts.sorted { $0.temp < $1.temp }
            for i in 1..<sorted.count where sorted[i].temp - sorted[i-1].temp < 1.0 {
                return .failure(ValidationError("相邻曲线节点温差不能小于 1°C"))
            }
            out.points = pts
            if let name = req.presetName {
                let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
                guard trimmed.count <= 24 else { return .failure(ValidationError("预设名称过长（最多 24 字）")) }
                out.presetName = trimmed.isEmpty ? "自定义" : trimmed
            }
        case "calibrate":
            guard let a = req.action, ["start", "cancel", "next", "advance"].contains(a) else {
                return .failure(ValidationError("校准动作无效"))
            }
            out.action = a
        case "setTempSource":
            guard let k = req.key, k == "auto" || (k.count == 4 && k.hasPrefix("T")) else {
                return .failure(ValidationError("温度传感器键无效"))
            }
            out.key = k == "auto" ? nil : k
        case "saveSchedule":
            guard let plan = req.schedule else { return .failure(ValidationError("缺少定时计划")) }
            guard (0...23).contains(plan.hour), (0...59).contains(plan.minute) else {
                return .failure(ValidationError("时间超出范围"))
            }
            guard plan.weekdays.allSatisfy({ (1...7).contains($0) }) else { return .failure(ValidationError("星期参数无效")) }
            if plan.action == .setLimit {
                guard let l = plan.limit, (50...100).contains(l) else { return .failure(ValidationError("定时上限必须在 50–100 之间")) }
            }
            out.schedule = plan
        case "deleteSchedule":
            guard let plan = req.schedule else { return .failure(ValidationError("缺少定时计划 ID")) }
            out.schedule = plan
        case "quitApp":
            break
        default:
            break
        }
        return .success(out)
    }

    public struct ValidationError: Error, CustomStringConvertible {
        public let message: String
        public init(_ m: String) { message = m }
        public var description: String { message }
    }
}

// MARK: - 客户端

public final class HelperClient {
    public var token: String
    public var socketPath: String
    public init(token: String, socketPath: String = HelperConstants.socketPath) {
        self.token = token
        self.socketPath = socketPath
    }

    public static func readToken() -> String? {
        guard let data = FileManager.default.contents(atPath: HelperConstants.tokenPath),
              let s = String(data: data, encoding: .utf8) else { return nil }
        let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
        return t.isEmpty ? nil : t
    }

    public func send(_ req: HelperRequest, timeout: TimeInterval = 6) -> HelperResponse? {
        var r = req
        r.token = token
        guard let payload = try? JSONEncoder().encode(r) else { return nil }
        let fd = socket(AF_UNIX, SOCK_STREAM, 0)
        guard fd >= 0 else { return nil }
        defer { close(fd) }

        var tv = timeval(tv_sec: Int(timeout), tv_usec: 0)
        setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &tv, socklen_t(MemoryLayout<timeval>.size))
        setsockopt(fd, SOL_SOCKET, SO_SNDTIMEO, &tv, socklen_t(MemoryLayout<timeval>.size))

        var addr = sockaddr_un()
        addr.sun_family = sa_family_t(AF_UNIX)
        let pathBytes = socketPath.utf8CString
        guard pathBytes.count <= MemoryLayout.size(ofValue: addr.sun_path) else { return nil }
        withUnsafeMutableBytes(of: &addr.sun_path) { dst in
            pathBytes.withUnsafeBytes { src in
                dst.baseAddress!.copyMemory(from: src.baseAddress!, byteCount: pathBytes.count)
            }
        }
        let len = socklen_t(MemoryLayout<sockaddr_un>.size)
        let rc = withUnsafePointer(to: &addr) { ptr in
            ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { connect(fd, $0, len) }
        }
        guard rc == 0 else { return nil }

        var data = payload
        data.append(0x0A)
        _ = data.withUnsafeBytes { Darwin.send(fd, $0.baseAddress, data.count, 0) }

        var buf = [UInt8]()
        var chunk = [UInt8](repeating: 0, count: 65536)
        while true {
            let n = recv(fd, &chunk, chunk.count, 0)
            if n <= 0 { break }
            buf.append(contentsOf: chunk[0..<n])
            if chunk[0..<n].contains(0x0A) { break }
            if buf.count > 8 * 1024 * 1024 { break }
        }
        if let nl = buf.firstIndex(of: 0x0A) { buf = Array(buf[..<nl]) }
        guard !buf.isEmpty else { return nil }
        return try? JSONDecoder().decode(HelperResponse.self, from: Data(buf))
    }
}
