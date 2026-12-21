import Foundation
import IOKit
import IOKit.ps

// MARK: - 电池读取（IOKit AppleSmartBattery，只读，无需特权）

public struct AdapterInfo: Codable, Equatable {
    public var name: String = ""
    public var watts: Double = 0
    public var voltage: Double = 0      // V
    public var current: Double = 0      // A
    public var isConnected: Bool = false
    public init() {}
}

public struct PowerSplit: Codable, Equatable {
    public var adapterIn: Double = 0    // W 适配器实际输入
    public var battery: Double = 0      // W 正=充入，负=放出
    public var system: Double = 0       // W 系统消耗
    public var available: Bool = false
    public init() {}
}

public struct BatterySnapshot: Codable, Equatable {
    public var present: Bool = false
    public var percent: Double = 0
    public var currentCapacity: Int = 0     // mAh
    public var maxCapacity: Int = 0         // mAh
    public var designCapacity: Int = 0      // mAh
    public var cycleCount: Int = 0
    public var temperatureC: Double? = nil
    public var voltage: Double = 0          // V
    public var amperage: Double = 0         // A，负=放电
    public var isCharging: Bool = false
    public var isPluggedIn: Bool = false
    public var fullyCharged: Bool = false
    public var externalChargeCapable: Bool = false
    public var timeToEmptyMinutes: Int? = nil
    public var timeToFullMinutes: Int? = nil
    public var healthPercent: Double? = nil
    public var adapter = AdapterInfo()
    public var power = PowerSplit()
    public var chargingCurrent: Double? = nil   // A
    public var chargingVoltage: Double? = nil   // V
    public var notChargingReason: Int? = nil
    public var manufacturer: String = ""
    public var deviceName: String = "InternalBattery"

    public init() {}

    public var batteryPowerW: Double { voltage * amperage }
}

public enum BatteryReader {

    /// 系统电源来源里的电量百分比（与菜单栏一致）
    public static func iopsPercent() -> Double? {
        guard let blob = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let list = IOPSCopyPowerSourcesList(blob)?.takeRetainedValue() as? [CFTypeRef] else { return nil }
        for ps in list {
            guard let desc = IOPSGetPowerSourceDescription(blob, ps)?.takeUnretainedValue() as? [String: Any] else { continue }
            if let cap = desc[kIOPSCurrentCapacityKey] as? Int, let maxCap = desc[kIOPSMaxCapacityKey] as? Int, maxCap > 0 {
                return (Double(cap) / Double(maxCap) * 100).rounded()
            }
        }
        return nil
    }

    public static func read() -> BatterySnapshot {
        var snap = BatterySnapshot()
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSmartBattery"))
        guard service != 0 else { return snap }
        defer { IOObjectRelease(service) }

        var propsRef: Unmanaged<CFMutableDictionary>?
        guard IORegistryEntryCreateCFProperties(service, &propsRef, kCFAllocatorDefault, 0) == KERN_SUCCESS,
              let props = propsRef?.takeRetainedValue() as? [String: Any] else {
            return snap
        }
        snap.present = props["BatteryInstalled"] as? Bool ?? true

        func int(_ key: String) -> Int? {
            if let v = props[key] as? Int { return v }
            if let v = props[key] as? NSNumber { return v.intValue }
            return nil
        }
        func double(_ key: String) -> Double? {
            if let v = props[key] as? Double { return v }
            if let v = props[key] as? NSNumber { return v.doubleValue }
            return nil
        }
        func bool(_ key: String) -> Bool? {
            if let v = props[key] as? Bool { return v }
            if let v = props[key] as? NSNumber { return v.boolValue }
            return nil
        }

        snap.currentCapacity = int("CurrentCapacity") ?? 0
        snap.maxCapacity = int("MaxCapacity") ?? int("AppleRawMaxCapacity") ?? 0
        snap.designCapacity = int("DesignCapacity") ?? 0
        snap.cycleCount = int("CycleCount") ?? 0
        snap.voltage = (double("Voltage") ?? 0) / 1000.0
        snap.amperage = (double("Amperage") ?? double("InstantAmperage") ?? 0) / 1000.0
        snap.isCharging = bool("IsCharging") ?? false
        snap.isPluggedIn = bool("ExternalConnected") ?? false
        snap.fullyCharged = bool("FullyCharged") ?? false
        snap.externalChargeCapable = bool("ExternalChargeCapable") ?? false
        snap.manufacturer = props["Manufacturer"] as? String ?? ""

        if let t = double("Temperature"), t > 0 {
            // AppleSmartBattery.Temperature 单位 1/100 °C（如 3035 → 30.35°C）
            let c = t / 100.0
            if c > -20 && c < 120 { snap.temperatureC = c }
        }
        if snap.percent == 0, let soc = (props["BatteryData"] as? [String: Any])?["StateOfCharge"] as? Int {
            snap.percent = Double(soc)
        }
        // 电量百分比：优先 IOPS（与系统菜单栏同源，避免容量比与系统显示差 1%），再退容量比
        if let pct = Self.iopsPercent() {
            snap.percent = pct
        } else if let cur = double("CurrentCapacity"), let maxC = double("MaxCapacity"), maxC > 0 {
            snap.percent = (cur / maxC * 100).rounded()
        }
        if snap.designCapacity > 0, snap.maxCapacity > 0 {
            snap.healthPercent = min(100, Double(snap.maxCapacity) / Double(snap.designCapacity) * 100)
        }

        if let tr = int("TimeRemaining"), tr > 0, tr != 65535 { snap.timeToEmptyMinutes = tr }
        if let tt = int("AvgTimeToEmpty"), tt > 0, tt != 65535 { snap.timeToEmptyMinutes = tt }
        if let tf = int("AvgTimeToFull"), tf > 0, tf != 65535 { snap.timeToFullMinutes = tf }
        if let tf = int("TimeToFullCharge"), tf > 0, tf != 65535 { snap.timeToFullMinutes = tf }

        if let adapter = (props["AdapterDetails"] as? [String: Any]) {
            snap.adapter.name = adapter["Name"] as? String ?? ""
            snap.adapter.watts = (adapter["Watts"] as? NSNumber)?.doubleValue ?? 0
            snap.adapter.voltage = ((adapter["AdapterVoltage"] as? NSNumber)?.doubleValue ?? 0) / 1000.0
            snap.adapter.current = ((adapter["Current"] as? NSNumber)?.doubleValue ?? 0) / 1000.0
            snap.adapter.isConnected = snap.isPluggedIn
        }

        if let charger = props["ChargerData"] as? [String: Any] {
            if let c = (charger["ChargingCurrent"] as? NSNumber)?.doubleValue { snap.chargingCurrent = c / 1000.0 }
            if let v = (charger["ChargingVoltage"] as? NSNumber)?.doubleValue { snap.chargingVoltage = v / 1000.0 }
            snap.notChargingReason = (charger["NotChargingReason"] as? NSNumber)?.intValue
        }

        // 实时功率分流。
        // 口径（与 AlDente 一致，且物理自洽）：
        //   适配器输入 = 适配器电压 × 适配器电流
        //   电池功率   = 电池电压 × 电池电流（正=充入，负=放出）
        //   系统消耗   = 适配器输入 − 电池充入（放电时则为 适配器输入 + 放出）
        // AppleSmartBattery 的 PowerTelemetryData 在部分机型（如 MacBookPro16,1）会给出
        // SystemPowerIn=SystemLoad、BatteryPower=0 的不可用值，因此只在实算不足时兜底。
        if snap.isPluggedIn, snap.adapter.voltage > 0, snap.adapter.current > 0 {
            let adapterIn = snap.adapter.voltage * snap.adapter.current
            let battW = snap.batteryPowerW
            snap.power.adapterIn = adapterIn
            snap.power.battery = battW
            snap.power.system = max(0, adapterIn - battW)
            snap.power.available = true
        }
        if !snap.power.available, let tele = props["PowerTelemetryData"] as? [String: Any] {
            let adapterIn = (tele["SystemPowerIn"] as? NSNumber)?.doubleValue ?? 0
            let load = (tele["SystemLoad"] as? NSNumber)?.doubleValue ?? 0
            let batt = (tele["BatteryPower"] as? NSNumber)?.doubleValue ?? 0
            if adapterIn > 0 || load > 0 {
                snap.power.adapterIn = adapterIn / 1000.0
                snap.power.system = load / 1000.0
                snap.power.battery = batt / 1000.0
                snap.power.available = true
            }
        }
        if !snap.power.available, snap.isPluggedIn, snap.adapter.watts > 0 {
            // 最后一层兜底：适配器额定功率（明确标注为额定值，非实时）
            snap.power.adapterIn = snap.adapter.watts
            snap.power.battery = snap.batteryPowerW
            snap.power.system = max(0, snap.adapter.watts - snap.batteryPowerW)
            snap.power.available = true
        }

        return snap
    }
}
