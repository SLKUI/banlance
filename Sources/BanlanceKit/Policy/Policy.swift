import Foundation

// MARK: - 风扇曲线（纯逻辑，可单测）

public struct CurvePoint: Codable, Equatable, Identifiable, Hashable {
    public var id: UUID
    public var temp: Double      // °C
    public var percent: Double   // 0...100（相对 min...max 的百分比）

    public init(id: UUID = UUID(), temp: Double, percent: Double) {
        self.id = id
        self.temp = temp
        self.percent = percent
    }
}

public enum FanMode: String, Codable, CaseIterable, Identifiable {
    case auto, quiet, balanced, performance, max, custom
    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .auto: return "系统自动"
        case .quiet: return "安静"
        case .balanced: return "均衡"
        case .performance: return "性能"
        case .max: return "全速"
        case .custom: return "自定义"
        }
    }
}

public struct FanPreset: Codable, Equatable, Identifiable, Hashable {
    public var id: UUID
    public var name: String
    public var mode: FanMode
    public var points: [CurvePoint]
    public var builtIn: Bool

    public init(id: UUID = UUID(), name: String, mode: FanMode, points: [CurvePoint], builtIn: Bool = false) {
        self.id = id
        self.name = name
        self.mode = mode
        self.points = points
        self.builtIn = builtIn
    }

    public static let quiet = FanPreset(name: "安静", mode: .quiet, points: [
        CurvePoint(temp: 40, percent: 0), CurvePoint(temp: 55, percent: 15),
        CurvePoint(temp: 70, percent: 35), CurvePoint(temp: 85, percent: 60),
        CurvePoint(temp: 95, percent: 85), CurvePoint(temp: 100, percent: 100),
    ], builtIn: true)

    public static let balanced = FanPreset(name: "均衡", mode: .balanced, points: [
        CurvePoint(temp: 35, percent: 0), CurvePoint(temp: 50, percent: 25),
        CurvePoint(temp: 65, percent: 50), CurvePoint(temp: 80, percent: 75),
        CurvePoint(temp: 90, percent: 95), CurvePoint(temp: 100, percent: 100),
    ], builtIn: true)

    public static let performance = FanPreset(name: "性能", mode: .performance, points: [
        CurvePoint(temp: 30, percent: 30), CurvePoint(temp: 45, percent: 55),
        CurvePoint(temp: 60, percent: 80), CurvePoint(temp: 70, percent: 95),
        CurvePoint(temp: 80, percent: 100),
    ], builtIn: true)

    /// 全速：不随温度回落，始终 100%（安全兜底之外的另一种「全力散热」选择）
    public static let fullSpeed = FanPreset(name: "全速", mode: .max, points: [
        CurvePoint(temp: 30, percent: 100), CurvePoint(temp: 100, percent: 100),
    ], builtIn: true)

    public static let builtIns: [FanPreset] = [.quiet, .balanced, .performance, .fullSpeed]

    public static func preset(for mode: FanMode) -> FanPreset? {
        switch mode {
        case .quiet: return .quiet
        case .balanced: return .balanced
        case .performance: return .performance
        case .max: return .fullSpeed
        default: return nil
        }
    }

    /// 线性插值求某温度下的风扇百分比；温度低于首节点取首节点，高于末节点取末节点。
    public func percent(at temp: Double) -> Double {
        let pts = points.sorted { $0.temp < $1.temp }
        guard let first = pts.first, let last = pts.last else { return 0 }
        if temp <= first.temp { return first.percent }
        if temp >= last.temp { return last.percent }
        for i in 0..<(pts.count - 1) {
            let a = pts[i], b = pts[i + 1]
            if temp >= a.temp && temp <= b.temp {
                let span = b.temp - a.temp
                if span <= 0.0001 { return max(a.percent, b.percent) }
                let t = (temp - a.temp) / span
                return a.percent + (b.percent - a.percent) * t
            }
        }
        return last.percent
    }

    /// 曲线合法性：节点数量、范围、排序去重后返回。
    public func sanitized() -> FanPreset {
        var pts = points
            .map { CurvePoint(id: $0.id, temp: min(110, max(20, $0.temp)), percent: min(100, max(0, $0.percent))) }
            .sorted { $0.temp < $1.temp }
        // 温度过近的节点去重，避免除零
        var dedup: [CurvePoint] = []
        for p in pts {
            if let last = dedup.last, abs(last.temp - p.temp) < 1 {
                dedup[dedup.count - 1] = p
            } else {
                dedup.append(p)
            }
        }
        if dedup.count < 2 {
            dedup = [CurvePoint(temp: 40, percent: 20), CurvePoint(temp: 90, percent: 90)]
        }
        pts = Array(dedup.prefix(12))
        var copy = self
        copy.points = pts
        return copy
    }
}

// MARK: - 风扇安全策略（高于一切用户设置）

public enum FanSafety {

    public static let emergencyTemp: Double = 95
    public static let highTemp: Double = 85
    public static let highTempFloorPercent: Double = 70

    /// 返回最终风扇百分比。temp 为 nil（读不到）时返回 nil，表示必须回落到系统自动。
    public static func clamp(percent: Double, cpuTemp: Double?) -> Double? {
        guard let t = cpuTemp, t.isFinite, t > -20, t < 130 else { return nil }
        var p = min(100, max(0, percent))
        if t >= emergencyTemp { p = 100 }
        else if t >= highTemp { p = max(p, highTempFloorPercent) }
        return p
    }

    public static func targetRPM(percent: Double, min minRPM: Double, max maxRPM: Double) -> Double {
        guard maxRPM > minRPM, minRPM >= 0 else { return 0 }
        let p = min(100, max(0, percent)) / 100.0
        let rpm = minRPM + (maxRPM - minRPM) * p
        let rounded = (rpm / 10).rounded() * 10
        // 取整后仍必须落在 [minRPM, maxRPM] 内，避免 100% 时超出固件上限
        return min(maxRPM, max(minRPM, rounded))
    }

    public static func isEmergency(cpuTemp: Double?) -> Bool {
        guard let t = cpuTemp else { return false }
        return t >= emergencyTemp
    }
}

// MARK: - 充电策略（纯状态机，可单测）

public enum ChargeAction: String, Codable, Equatable {
    case allow          // 允许充电
    case inhibit        // 停充（保持适配器供电）
    case discharge      // 停充并断开适配器输入（主动放电，需硬件支持）
    case unsupported    // 无控制能力
}

public enum ChargeReason: String, Codable, Equatable {
    case normal = "正常充电"
    case atLimit = "已达上限"
    case sailing = "航行区间内保持"
    case topUp = "临时充满"
    case topUpDone = "临时充满完成"
    case overheat = "过热保护暂停"
    case overheatRecover = "温度恢复，继续"
    case discharging = "主动放电至上限"
    case calibration = "校准流程"
    case unplugged = "未接电源"
    case noBattery = "未检测到电池"
    case limited = "系统限制，无法控制"
}

public struct ChargeInput: Equatable {
    public var percent: Double
    public var pluggedIn: Bool
    public var batteryPresent: Bool
    public var batteryTemp: Double?
    public var limit: Int
    public var sailingEnabled: Bool
    public var sailingRange: Double      // ±%
    public var topUpActive: Bool
    public var dischargeRequested: Bool
    public var overheatEnabled: Bool
    public var overheatThreshold: Double
    public var dischargeSupported: Bool
    public var controlSupported: Bool
    public var calibrationStep: CalibrationStep?
    public init(percent: Double, pluggedIn: Bool, batteryPresent: Bool = true, batteryTemp: Double? = nil,
                limit: Int = 80, sailingEnabled: Bool = true, sailingRange: Double = 3,
                topUpActive: Bool = false, dischargeRequested: Bool = false,
                overheatEnabled: Bool = true, overheatThreshold: Double = 40,
                dischargeSupported: Bool = false, controlSupported: Bool = true,
                calibrationStep: CalibrationStep? = nil) {
        self.percent = percent; self.pluggedIn = pluggedIn; self.batteryPresent = batteryPresent
        self.batteryTemp = batteryTemp; self.limit = limit; self.sailingEnabled = sailingEnabled
        self.sailingRange = sailingRange; self.topUpActive = topUpActive
        self.dischargeRequested = dischargeRequested; self.overheatEnabled = overheatEnabled
        self.overheatThreshold = overheatThreshold; self.dischargeSupported = dischargeSupported
        self.controlSupported = controlSupported; self.calibrationStep = calibrationStep
    }
}

public enum CalibrationStep: String, Codable, CaseIterable {
    case chargeFull = "充电至 100%"
    case restFull = "满电静置 1 小时"
    case dischargeEmpty = "放电至 5%"
    case restEmpty = "低电静置 1 小时"
    case chargeBack = "充回上限"
    case done = "完成"
}

public struct ChargeDecision: Equatable {
    public var action: ChargeAction
    public var reason: ChargeReason
    public var clearTopUp: Bool = false
    public init(_ action: ChargeAction, _ reason: ChargeReason, clearTopUp: Bool = false) {
        self.action = action; self.reason = reason; self.clearTopUp = clearTopUp
    }
}

public struct ChargeGovernor {
    public private(set) var lastAction: ChargeAction = .allow
    public private(set) var lastReason: ChargeReason = .normal
    private var overheatLatched = false

    public init() {}

    /// 纯函数式决策；带少量滞回，避免上限附近频繁切换。
    public mutating func decide(_ input: ChargeInput) -> ChargeDecision {
        let decision = Self.evaluate(input, overheatLatched: overheatLatched)
        if decision.reason == .overheat { overheatLatched = true }
        if decision.reason == .overheatRecover { overheatLatched = false }
        lastAction = decision.action
        lastReason = decision.reason
        return decision
    }

    public static func evaluate(_ input: ChargeInput, overheatLatched: Bool = false) -> ChargeDecision {
        guard input.batteryPresent else { return ChargeDecision(.allow, .noBattery) }
        guard input.controlSupported else { return ChargeDecision(.unsupported, .limited) }
        guard input.pluggedIn else { return ChargeDecision(.allow, .unplugged) }

        // 校准流程优先（但仍受过热保护约束）
        if let step = input.calibrationStep {
            if input.overheatEnabled, let t = input.batteryTemp, t >= input.overheatThreshold {
                return ChargeDecision(.inhibit, .overheat)
            }
            switch step {
            case .chargeFull, .chargeBack:
                return ChargeDecision(.allow, .calibration)
            case .restFull, .restEmpty:
                return ChargeDecision(.inhibit, .calibration)
            case .dischargeEmpty:
                return input.dischargeSupported ? ChargeDecision(.discharge, .calibration) : ChargeDecision(.inhibit, .calibration)
            case .done:
                return ChargeDecision(.allow, .calibration)
            }
        }

        // 过热保护（滞回 2°C）
        if input.overheatEnabled, let t = input.batteryTemp {
            if overheatLatched {
                // 已触发过热：必须降到阈值以下超过 2°C（严格小于 threshold-2）才恢复充电
                if t > input.overheatThreshold - 2 { return ChargeDecision(.inhibit, .overheat) }
                return ChargeDecision(.allow, .overheatRecover)
            }
            if t >= input.overheatThreshold { return ChargeDecision(.inhibit, .overheat) }
        }

        // 临时充满
        if input.topUpActive {
            if input.percent >= 99.5 { return ChargeDecision(.inhibit, .topUpDone, clearTopUp: true) }
            return ChargeDecision(.allow, .topUp)
        }

        // 主动放电
        if input.dischargeRequested, input.percent > Double(input.limit) + 0.5 {
            return input.dischargeSupported ? ChargeDecision(.discharge, .discharging) : ChargeDecision(.inhibit, .discharging)
        }

        let limit = Double(min(100, max(50, input.limit)))
        if input.percent >= limit - 0.5 {
            return ChargeDecision(.inhibit, input.sailingEnabled ? .sailing : .atLimit)
        }
        if input.sailingEnabled, input.percent >= limit - input.sailingRange {
            return ChargeDecision(.inhibit, .sailing)
        }
        return ChargeDecision(.allow, .normal)
    }
}
