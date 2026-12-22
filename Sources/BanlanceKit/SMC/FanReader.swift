import Foundation

// MARK: - 风扇（SMC，只读；写入由特权 Helper 执行）

public struct FanInfo: Codable, Equatable, Identifiable {
    public var id: Int
    public var actualRPM: Double?
    public var minRPM: Double?
    public var maxRPM: Double?
    public var targetRPM: Double?
    public var mode: Int?          // F%dMd: 0=auto, 1=forced
    public var forced: Bool = false
    /// 0 = 左风扇，1 = 右风扇；更多风扇按 2 号、3 号顺延（不把 0/1 直接暴露给用户）。
    public var name: String {
        switch id {
        case 0: return "左风扇"
        case 1: return "右风扇"
        default: return "风扇 \(id + 1)"
        }
    }
}

public struct FanSnapshot: Codable, Equatable {
    public var fans: [FanInfo] = []
    public var forcedMask: UInt16? = nil
    public var manualControlAvailable: Bool = false
    public var limitation: String? = nil
    public var timestamp: Date = Date()

    public init() {}

    public var isManual: Bool {
        if let m = forcedMask { return m != 0 }
        return fans.contains { $0.forced }
    }
}

public enum FanReader {

    public static func read(_ smc: SMCConnection) -> FanSnapshot {
        var snap = FanSnapshot()
        var count = 0
        if let n = try? smc.readDouble("FNum") { count = Int(n) }
        if count <= 0 {
            for i in 0..<8 where smc.exists("F\(i)Ac") { count = i + 1 }
        }
        guard count > 0 else {
            snap.limitation = "未读到风扇（此机型无风扇或 SMC 键不可用）"
            return snap
        }
        if let mask = try? smc.readDouble("FS!") { snap.forcedMask = UInt16(max(0, min(65535, mask))) }

        for i in 0..<min(count, 8) {
            var f = FanInfo(id: i)
            f.actualRPM = try? smc.readDouble("F\(i)Ac")
            f.minRPM = try? smc.readDouble("F\(i)Mn")
            f.maxRPM = try? smc.readDouble("F\(i)Mx")
            f.targetRPM = try? smc.readDouble("F\(i)Tg")
            f.mode = (try? smc.readDouble("F\(i)Md")).map { Int($0) }
            if let mask = snap.forcedMask, i < 16 {
                f.forced = (mask & (1 << UInt16(i))) != 0
            }
            snap.fans.append(f)
        }
        // 手动控制能力：传统 Intel 有 FS! 掩码；T2（无 FS!）以 F0Md/F0Tg 存在为准；Apple Silicon 同 F%dMd/F%dTg
        snap.manualControlAvailable = smc.exists("FS!") || (smc.exists("F0Md") && smc.exists("F0Tg"))
        if !snap.manualControlAvailable {
            snap.limitation = "此机型未暴露风扇手动控制键（FS!/F%dMd/F%dTg）"
        }
        return snap
    }
}

// MARK: - 温度传感器

public struct TemperatureSensor: Codable, Equatable, Identifiable {
    public var key: String
    public var name: String
    public var celsius: Double
    public var type: String
    public var id: String { key }
}

public enum SensorReader {

    /// 已知 SMC 温度键 → 中文名称。未列出的键按 SMC 键名显示。
    public static let knownNames: [String: String] = [
        "TC0P": "CPU 近端", "TC0E": "CPU 效率核", "TC0F": "CPU 性能核", "TC0D": "CPU 二极管",
        "TC0H": "CPU 散热片", "TC1C": "CPU 核心 1", "TC2C": "CPU 核心 2", "TC3C": "CPU 核心 3",
        "TC4C": "CPU 核心 4", "TC5C": "CPU 核心 5", "TC6C": "CPU 核心 6", "TC7C": "CPU 核心 7",
        "TC8C": "CPU 核心 8", "TC9C": "CPU 核心 9", "TCAC": "CPU 核心 10", "TCBC": "CPU 核心 11",
        "TCCC": "CPU 核心 12", "TCDC": "CPU 核心 13", "TCEC": "CPU 核心 14", "TCFC": "CPU 核心 15",
        "TG0P": "GPU 近端", "TG0D": "GPU 二极管", "TG0E": "GPU 效率核", "TG0F": "GPU 性能核",
        "TG1D": "GPU 核心 2", "TG0H": "GPU 散热片",
        "TB0T": "电池 1", "TB1T": "电池 2", "TB2T": "电池 3", "TB3T": "电池 4",
        "TA0P": "环境 1", "TA1P": "环境 2", "TA0p": "环境 3",
        "TH0P": "硬盘", "TH0H": "硬盘散热片", "TH1P": "硬盘 2",
        "Ts0P": "掌托 1", "Ts1P": "掌托 2", "Ts0S": "掌托传感器",
        "Tm0P": "内存 1", "Tm1P": "内存 2", "Tm2P": "内存 3", "Tm0S": "内存传感器",
        "TN0P": "北桥", "TN0D": "北桥二极管", "TN0H": "北桥散热片",
        "TP0P": "电源", "TP1P": "电源 2", "TW0P": "无线网卡", "TW1P": "无线网卡 2",
        "TI0P": "Thunderbolt 1", "TI1P": "Thunderbolt 2",
        "Tp0P": "CPU 封装", "Tp1P": "GPU 封装", "Tp2P": "SoC 封装",
        "Tg0P": "GPU 近端 2", "Tf0P": "风扇区域",
        "TCHP": "充电器", "TCH0": "充电器 1", "TCH1": "充电器 2",
        "TV0P": "VRM 1", "TV1P": "VRM 2", "TV2P": "VRM 3",
        "Te0P": "以太网", "Te1P": "以太网 2",
        "Tz0P": "其他 1", "Tz1P": "其他 2", "Tz2P": "其他 3",
        "Tg0f": "GPU 频率域", "Tg0e": "GPU 效率域",
        "TH0a": "硬盘 A", "TH0b": "硬盘 B",
    ]

    /// 枚举全部 SMC 温度键（一次性建目录，后续只刷新数值）
    public static func catalog(_ smc: SMCConnection) -> [String] {
        guard let keys = try? smc.allKeys() else { return [] }
        var result: [String] = []
        for k in keys {
            guard k.count == 4, k.hasPrefix("T") else { continue }
            guard let info = try? smc.keyInfo(k) else { continue }
            let type = info.type
            guard type == "sp78" || type == "flt " || type == "fpe2" || type == "sp87" || type == "sp5a" else { continue }
            result.append(k)
        }
        return result.sorted()
    }

    public static func read(_ smc: SMCConnection, keys: [String]) -> [TemperatureSensor] {
        var out: [TemperatureSensor] = []
        out.reserveCapacity(keys.count)
        for k in keys {
            guard let info = try? smc.keyInfo(k), let v = try? smc.readDouble(k) else { continue }
            // 过滤明显不合理的值
            guard v > -20, v < 130 else { continue }
            out.append(TemperatureSensor(key: k, name: knownNames[k] ?? k, celsius: v, type: info.type))
        }
        return out.sorted { $0.celsius > $1.celsius }
    }

    public static func cpuTemperature(from sensors: [TemperatureSensor]) -> Double? { cpuPick(from: sensors)?.value }
    public static func gpuTemperature(from sensors: [TemperatureSensor]) -> Double? { gpuPick(from: sensors)?.value }
    public static func batteryTemperature(from sensors: [TemperatureSensor]) -> Double? { batteryPick(from: sensors)?.value }

    public struct Picked: Equatable {
        public var value: Double
        public var key: String?
        public var name: String
        public init(value: Double, key: String?, name: String) {
            self.value = value; self.key = key; self.name = name
        }
    }

    /// CPU / GPU 代表温度选择（优先近端，其次核心最高值），同时返回来源传感器，便于 UI 标注
    public static func cpuPick(from sensors: [TemperatureSensor]) -> Picked? {
        let prefs = ["TC0P", "Tp0P", "TC0D", "TC0E", "TC0F", "TC0H"]
        for p in prefs {
            if let s = sensors.first(where: { $0.key == p }) {
                return Picked(value: s.celsius, key: s.key, name: s.name)
            }
        }
        let cores = sensors.filter { $0.key.hasPrefix("TC") || $0.key.hasPrefix("Tp0") }
        guard let top = cores.max(by: { $0.celsius < $1.celsius }) else { return nil }
        return Picked(value: top.celsius, key: top.key, name: "核心最高值")
    }

    public static func gpuPick(from sensors: [TemperatureSensor]) -> Picked? {
        let prefs = ["TG0P", "TG0D", "Tp1P", "Tg0P"]
        for p in prefs {
            if let s = sensors.first(where: { $0.key == p }) {
                return Picked(value: s.celsius, key: s.key, name: s.name)
            }
        }
        let g = sensors.filter { $0.key.hasPrefix("TG") }
        guard let top = g.max(by: { $0.celsius < $1.celsius }) else { return nil }
        return Picked(value: top.celsius, key: top.key, name: "核心最高值")
    }

    public static func batteryPick(from sensors: [TemperatureSensor]) -> Picked? {
        let prefs = ["TB0T", "TB1T", "TB2T", "TB0t"]
        for loop_i in 0..<prefs.count {
            let p = prefs[loop_i]
            if let s = sensors.first(where: { $0.key == p }) {
                return Picked(value: s.celsius, key: s.key, name: s.name)
            }
        }
        return sensors.filter { $0.key.hasPrefix("TB") }
            .max(by: { $0.celsius < $1.celsius })
            .map { Picked(value: $0.celsius, key: $0.key, name: $0.name) }
    }
}
