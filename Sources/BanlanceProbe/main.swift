import Foundation
import BanlanceKit

// banlance-probe —— 只读硬件自检工具（诊断/验收用）
// 用法：
//   banlance-probe                 完整只读报告
//   banlance-probe --json          机器可读 JSON
//   banlance-probe --keys          枚举全部 SMC 键
//   banlance-probe --sensors       温度传感器
//   banlance-probe --fans          风扇
//   banlance-probe --battery       电池
//   banlance-probe --charge        充电相关键
//   banlance-probe --write-test fan|charge   需要 root，写入并回读校验（危险，仅诊断）

func out(_ s: String) { FileHandle.standardOutput.write((s + "\n").data(using: .utf8)!) }
func pad(_ s: String, _ n: Int) -> String {
    let w = s.count
    return w >= n ? s : s + String(repeating: " ", count: n - w)
}

struct SystemInfo {
    static func model() -> String { sysctlString("hw.model") ?? "未知" }
    static func chip() -> String {
        if let brand = sysctlString("machdep.cpu.brand_string") { return brand }
        return sysctlString("hw.model") ?? "Apple Silicon"
    }
    static func os() -> String {
        let v = ProcessInfo.processInfo.operatingSystemVersion
        return "macOS \(v.majorVersion).\(v.minorVersion).\(v.patchVersion)"
    }
    static func arch() -> String {
        var info = utsname()
        uname(&info)
        return withUnsafePointer(to: &info.machine) {
            $0.withMemoryRebound(to: CChar.self, capacity: 1) { String(cString: $0) }
        }
    }
    static func sysctlString(_ name: String) -> String? {
        var size = 0
        guard sysctlbyname(name, nil, &size, nil, 0) == 0, size > 0 else { return nil }
        var buf = [CChar](repeating: 0, count: size)
        guard sysctlbyname(name, &buf, &size, nil, 0) == 0 else { return nil }
        return String(cString: buf)
    }
}

let args = Set(CommandLine.arguments.dropFirst())
let smc = SMCConnection()
do { try smc.open() } catch {
    out("AppleSMC 打开失败：\(error)")
    exit(2)
}

let battery = BatteryReader.read()
let fans = FanReader.read(smc)
let keys = (try? smc.allKeys()) ?? []
let tempKeys = SensorReader.catalog(smc)
let sensors = SensorReader.read(smc, keys: tempKeys)

let chargeKeys = ["BCLM", "CH0B", "CH0C", "CH0I", "CH0J", "CHWA", "ACEN", "CHIE", "CH0K", "CHSC", "CHSV", "CHSE"]

struct ChargeProbe: Codable {
    var key: String
    var exists: Bool
    var type: String?
    var size: Int?
    var value: Double?
    var raw: String?
}

func probeCharge() -> [ChargeProbe] {
    chargeKeys.map { k in
        guard let info = try? smc.keyInfo(k) else {
            return ChargeProbe(key: k, exists: false, type: nil, size: nil, value: nil, raw: nil)
        }
        let rb = try? smc.readBytes(k)
        let v = rb.flatMap { SMCCodec.decode(type: $0.type, bytes: $0.bytes) }
        let raw = rb?.bytes.map { String(format: "%02x", $0) }.joined()
        return ChargeProbe(key: k, exists: true, type: info.type, size: info.size, value: v, raw: raw)
    }
}

if args.contains("--json") {
    struct Report: Codable {
        var model: String
        var chip: String
        var os: String
        var arch: String
        var timestamp: String
        var battery: BatterySnapshot
        var fans: FanSnapshot
        var sensors: [TemperatureSensor]
        var charge: [ChargeProbe]
        var smcKeyCount: Int
        var smcWritable: Bool
        var euid: Int
    }
    let rep = Report(model: SystemInfo.model(), chip: SystemInfo.chip(), os: SystemInfo.os(),
                     arch: SystemInfo.arch(), timestamp: ISO8601DateFormatter().string(from: Date()),
                     battery: battery, fans: fans,
                     sensors: Array(sensors.prefix(80)), charge: probeCharge(),
                     smcKeyCount: keys.count, smcWritable: geteuid() == 0, euid: Int(geteuid()))
    let enc = JSONEncoder()
    enc.outputFormatting = [.prettyPrinted, .sortedKeys]
    if let data = try? enc.encode(rep) {
        out(String(data: data, encoding: .utf8) ?? "{}")
    }
    exit(0)
}

// MARK: - 写入自检（需 root；只做一次受控写入并立即恢复）

if args.contains("--write-test") {
    guard geteuid() == 0 else {
        out("需要 root：sudo banlance-probe --write-test fan|charge")
        exit(2)
    }
    func hex(_ b: [UInt8]) -> String { b.isEmpty ? "（空）" : b.map { String(format: "%02x", $0) }.joined(separator: " ") }

    if let bclm = try? smc.readBytes("BCLM") {
        out("BCLM 写前：type=\(bclm.type) bytes=\(hex(bclm.bytes)) value=\(String(format: "%.0f", SMCCodec.decode(type: bclm.type, bytes: bclm.bytes) ?? -1))")
        for target in [80, 100] {
            do {
                let ret = try smc.writeBytes("BCLM", bytes: [UInt8(target)])
                let back = try smc.readBytes("BCLM")
                out("BCLM 写 \(target) → 写入返回 bytes=\(hex(ret))，回读 bytes=\(hex(back.bytes))")
            } catch {
                out("BCLM 写 \(target) 失败：\(error)")
            }
        }
    } else {
        out("BCLM 键不可读（此机型可能不支持）")
    }

    if smc.exists("F0Md"), let mn = try? smc.readDouble("F0Mn"), let mx = try? smc.readDouble("F0Mx") {
        let mid = ((mn + mx) / 2).rounded()
        out("风扇写前：F0Md=\((try? smc.readDouble("F0Md")).map { String(format: "%.0f", $0) } ?? "?") F0Ac=\((try? smc.readDouble("F0Ac")).map { String(format: "%.0f", $0) } ?? "?") 区间 \(Int(mn))–\(Int(mx))")
        do {
            let r1 = try smc.writeBytes("F0Md", bytes: [1])
            out("F0Md 写 1 → 返回 \(hex(r1))")
            var samples: [String] = []
            for _ in 0..<12 {
                Thread.sleep(forTimeInterval: 0.15)
                let v = (try? smc.readDouble("F0Md")).map { String(format: "%.0f", $0) } ?? "?"
                samples.append(v)
            }
            out("F0Md 回读序列（每 150ms）：\(samples.joined(separator: " "))")
        } catch { out("F0Md 写 1 失败：\(error)") }
        do {
            let info = try smc.keyInfo("F0Tg")
            let bytes = SMCCodec.encode(type: info.type, value: mid, size: info.size) ?? []
            let r2 = try smc.writeBytes("F0Tg", bytes: bytes)
            let backTg = try smc.readBytes("F0Tg")
            out("F0Tg 写 \(Int(mid))（type=\(info.type)）→ 返回 \(hex(r2))，立即回读 \(hex(backTg.bytes))")
            var tg: [String] = []
            for _ in 0..<12 {
                Thread.sleep(forTimeInterval: 0.15)
                tg.append((try? smc.readDouble("F0Tg")).map { String(format: "%.0f", $0) } ?? "?")
            }
            out("F0Tg 回读序列：\(tg.joined(separator: " "))")
        } catch { out("F0Tg 写失败：\(error)") }
        Thread.sleep(forTimeInterval: 5)
        out("5 秒后实测 F0Ac=\((try? smc.readDouble("F0Ac")).map { String(format: "%.0f", $0) } ?? "?") RPM（目标 \(Int(mid))）")
        try? smc.writeBytes("F0Md", bytes: [0])
        out("已恢复 F0Md=\((try? smc.readDouble("F0Md")).map { String(format: "%.0f", $0) } ?? "?")（0=系统自动）")
    } else {
        out("此机型无 F0Md/F0Mn/F0Mx，跳过风扇写入")
    }
    exit(0)
}

if args.contains("--keys") {
    for k in keys {
        if let info = try? smc.keyInfo(k) {
            let v = (try? smc.readDouble(k)).map { String(format: "%.2f", $0) } ?? "-"
            out("\(k)  \(pad(info.type, 6)) size=\(info.size)  \(v)")
        }
    }
    exit(0)
}

if args.contains("--sensors") {
    out("\(pad("键", 8))\(pad("名称", 18))\(pad("类型", 8))温度")
    for s in sensors {
        out("\(pad(s.key, 8))\(pad(s.name, 18))\(pad(s.type, 8))\(String(format: "%.2f", s.celsius))")
    }
    exit(0)
}

if args.contains("--fans") {
    out("风扇数量：\(fans.fans.count)  手动控制：\(fans.manualControlAvailable ? "可用" : "不可用")")
    for f in fans.fans {
        out("风扇 \(f.id): 当前 \(f.actualRPM.map { String(format: "%.0f", $0) } ?? "未读到") RPM, 最小 \(f.minRPM.map { String(format: "%.0f", $0) } ?? "-"), 最大 \(f.maxRPM.map { String(format: "%.0f", $0) } ?? "-"), 目标 \(f.targetRPM.map { String(format: "%.0f", $0) } ?? "-"), 模式 \(f.mode.map(String.init) ?? "-")")
    }
    exit(0)
}

if args.contains("--battery") {
    out("电量 \(String(format: "%.0f", battery.percent))%  健康 \(battery.healthPercent.map { String(format: "%.1f", $0) } ?? "未读到")%  循环 \(battery.cycleCount)")
    out("温度 \(battery.temperatureC.map { String(format: "%.1f", $0) } ?? "未读到")°C  电压 \(String(format: "%.2f", battery.voltage))V  电流 \(String(format: "%.2f", battery.amperage))A")
    out("适配器 \(battery.adapter.name) \(String(format: "%.0f", battery.adapter.watts))W  充电中 \(battery.isCharging)  已连接 \(battery.isPluggedIn)")
    exit(0)
}

if args.contains("--charge") {
    for p in probeCharge() {
        out("\(pad(p.key, 6)) \(p.exists ? "存在" : "不存在")  \(p.type ?? "-")  value=\(p.value.map { String(format: "%.2f", $0) } ?? "-")  raw=\(p.raw ?? "-")")
    }
    exit(0)
}

// 完整报告
out("衡 Banlance 硬件自检报告")
out(String(repeating: "─", count: 64))
out("机型：\(SystemInfo.model())  芯片：\(SystemInfo.chip())")
out("系统：\(SystemInfo.os())  架构：\(SystemInfo.arch())  权限：\(geteuid() == 0 ? "root（可写 SMC）" : "普通用户（只读）")")
out("SMC：\(keys.count) 个键，\(tempKeys.count) 个温度键")
out("")
out("【电池】")
out("  电量：\(String(format: "%.0f", battery.percent))%   健康度：\(battery.healthPercent.map { String(format: "%.1f%%", $0) } ?? "未读到")   循环：\(battery.cycleCount) 次")
out("  容量：\(battery.currentCapacity) / \(battery.maxCapacity) mAh（设计 \(battery.designCapacity) mAh）")
out("  温度：\(battery.temperatureC.map { String(format: "%.1f°C", $0) } ?? "未读到")   电压：\(String(format: "%.2f V", battery.voltage))   电流：\(String(format: "%+.2f A", battery.amperage))")
out("  充电中：\(battery.isCharging ? "是" : "否")   已接电源：\(battery.isPluggedIn ? "是" : "否")   已充满：\(battery.fullyCharged ? "是" : "否")")
out("  适配器：\(battery.adapter.name) 额定 \(String(format: "%.0f W", battery.adapter.watts))  \(String(format: "%.1f V", battery.adapter.voltage)) / \(String(format: "%.2f A", battery.adapter.current))")
out("  剩余时间：\(battery.timeToEmptyMinutes.map { "\($0) 分钟" } ?? "未读到")   充满还需：\(battery.timeToFullMinutes.map { "\($0) 分钟" } ?? "未读到")")
out("  功率分流：适配器输入 \(String(format: "%.1f W", battery.power.adapterIn)) = 电池 \(String(format: "%+.1f W", battery.power.battery)) + 系统 \(String(format: "%.1f W", battery.power.system))\(battery.power.available ? "" : "（未读到遥测）")")
out("")
out("【散热】")
out("  风扇：\(fans.fans.count) 把   手动控制：\(fans.manualControlAvailable ? "可用" : "不可用（\(fans.limitation ?? "")）")")
for f in fans.fans {
    out("  \(f.name)：\(f.actualRPM.map { String(format: "%.0f", $0) } ?? "未读到") RPM / 范围 \(f.minRPM.map { String(format: "%.0f", $0) } ?? "?")–\(f.maxRPM.map { String(format: "%.0f", $0) } ?? "?")  目标 \(f.targetRPM.map { String(format: "%.0f", $0) } ?? "-")  模式 \(f.mode.map(String.init) ?? "-")  强制位 \(f.forced ? "1" : "0")")
}
out("  CPU：\(SensorReader.cpuTemperature(from: sensors).map { String(format: "%.1f°C", $0) } ?? "未读到")   GPU：\(SensorReader.gpuTemperature(from: sensors).map { String(format: "%.1f°C", $0) } ?? "未读到")   电池：\(SensorReader.batteryTemperature(from: sensors).map { String(format: "%.1f°C", $0) } ?? "未读到")")
out("")
out("【充电控制键】")
for p in probeCharge() {
    out("  \(pad(p.key, 6)) \(p.exists ? "存在" : "缺失")  \(p.type ?? "-")  value=\(p.value.map { String(format: "%.0f", $0) } ?? "-")  raw=\(p.raw ?? "-")")
}
out("")
out("【最热传感器 Top 12】")
for s in sensors.prefix(12) {
    out("  \(pad(s.key, 8))\(pad(s.name, 18))\(String(format: "%.1f°C", s.celsius))")
}
out("")
out("提示：写入测试需 root。使用 sudo banlance-probe --write-test fan 进行受控验证（自动回读并恢复）。")
