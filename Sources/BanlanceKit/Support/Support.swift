public enum BanlanceVersion {
    /// 应用对外版本号（与 scripts/build_universal_lipo.sh 的 VERSION 保持一致）
    public static let app = "3.0.7"
}

import Foundation

// MARK: - 路径

public enum AppPaths {
    public static let supportDirName = "Banlance"
    public static var appSupport: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support")
        return base.appendingPathComponent(supportDirName, isDirectory: true)
    }
    public static var logsDir: URL {
        let base = FileManager.default.urls(for: .libraryDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library")
        return base.appendingPathComponent("Logs/Banlance", isDirectory: true)
    }
    public static var settings: URL { appSupport.appendingPathComponent("settings.json") }
    public static var author: URL { appSupport.appendingPathComponent("author.json") }
    public static var presets: URL { appSupport.appendingPathComponent("fan-presets.json") }
    public static var history: URL { appSupport.appendingPathComponent("history.jsonl") }
    public static var appLog: URL { logsDir.appendingPathComponent("app.log") }
    public static var authorQRDir: URL {
        let u = appSupport.appendingPathComponent("author-qr", isDirectory: true)
        try? FileManager.default.createDirectory(at: u, withIntermediateDirectories: true)
        return u
    }
    public static var qrImage: URL { appSupport.appendingPathComponent("author-qr.png") }
    public static var telemetryPending: URL { appSupport.appendingPathComponent("telemetry-pending.json") }
    public static var helperInstallScript: URL { appSupport.appendingPathComponent("helper-setup.sh") }

    public static func ensureDirectories() {
        try? FileManager.default.createDirectory(at: appSupport, withIntermediateDirectories: true)
        try? FileManager.default.createDirectory(at: logsDir, withIntermediateDirectories: true)
    }
}

// MARK: - 设置

public enum QuitBehavior: String, Codable, CaseIterable {
    case restore = "退出时恢复系统默认（充电上限 100%、风扇自动）"
    case keep = "退出后保持当前设置（由 Helper 继续执行）"
}

public enum AppAppearance: String, Codable, CaseIterable, Identifiable {
    case system, light, dark
    public var id: String { rawValue }
    public var title: String {
        switch self {
        case .system: return "跟随系统"
        case .light: return "浅色"
        case .dark: return "深色"
        }
    }
}

public enum DataConsent: String, Codable {
    case undecided
    case granted
    case denied
}

public struct AppSettings: Codable, Equatable {
    public var launchAtLogin: Bool = false
    public var menuBarShowBattery: Bool = true
    public var menuBarShowFan: Bool = true
    public var menuBarShowTemp: Bool = true
    public var refreshInterval: Double = 2.5
    public var quitBehavior: QuitBehavior = .restore
    public var historyEnabled: Bool = true
    /// "system"（跟随系统）| "zh-Hans"（简体中文）| "en"（English）
    public var language: String = "system"
    public var appearance: AppAppearance = .system
    /// 是否同意匿名兼容性数据收集（默认未决定，首次启动时明确询问）
    public var dataConsent: DataConsent = .undecided
    /// 兼容性数据上报目标：用户自己的 GitHub 仓库（owner/repo）与 fine-grained token（仅存本机）
    public var githubRepo: String = "SLKUI/banlance"
    public var githubToken: String = ""
    public var githubBranch: String = "main"
    /// "system"（跟随系统区域设置）| "celsius" | "fahrenheit"
    public var tempUnit: String = "system"
    /// 是否隐藏 Dock 图标（默认 true：只驻留菜单栏，不占 Dock）
    public var hideDockIcon: Bool = true

    public init() {}

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        launchAtLogin = try c.decodeIfPresent(Bool.self, forKey: .launchAtLogin) ?? false
        menuBarShowBattery = try c.decodeIfPresent(Bool.self, forKey: .menuBarShowBattery) ?? true
        menuBarShowFan = try c.decodeIfPresent(Bool.self, forKey: .menuBarShowFan) ?? true
        menuBarShowTemp = try c.decodeIfPresent(Bool.self, forKey: .menuBarShowTemp) ?? true
        refreshInterval = try c.decodeIfPresent(Double.self, forKey: .refreshInterval) ?? 2.5
        quitBehavior = try c.decodeIfPresent(QuitBehavior.self, forKey: .quitBehavior) ?? .restore
        historyEnabled = try c.decodeIfPresent(Bool.self, forKey: .historyEnabled) ?? true
        language = try c.decodeIfPresent(String.self, forKey: .language) ?? "system"
        appearance = try c.decodeIfPresent(AppAppearance.self, forKey: .appearance) ?? .system
        dataConsent = try c.decodeIfPresent(DataConsent.self, forKey: .dataConsent) ?? .undecided
        githubRepo = try c.decodeIfPresent(String.self, forKey: .githubRepo) ?? "SLKUI/banlance"
        githubToken = try c.decodeIfPresent(String.self, forKey: .githubToken) ?? ""
        githubBranch = try c.decodeIfPresent(String.self, forKey: .githubBranch) ?? "main"
        tempUnit = try c.decodeIfPresent(String.self, forKey: .tempUnit) ?? "system"
        hideDockIcon = try c.decodeIfPresent(Bool.self, forKey: .hideDockIcon) ?? true
    }
}

public struct HistorySample: Codable, Equatable, Identifiable {
    public var id: UUID = UUID()
    public var date: Date = Date()
    public var percent: Double
    public var healthPercent: Double?
    public var cycleCount: Int
    public var batteryTemp: Double?
    public var cpuTemp: Double?
    public var fan0: Double?
    public var fan1: Double?
    public var charging: Bool
    public init(date: Date = Date(), percent: Double, healthPercent: Double?, cycleCount: Int,
                batteryTemp: Double?, cpuTemp: Double?, fan0: Double?, fan1: Double?, charging: Bool) {
        self.date = date; self.percent = percent; self.healthPercent = healthPercent; self.cycleCount = cycleCount
        self.batteryTemp = batteryTemp; self.cpuTemp = cpuTemp; self.fan0 = fan0; self.fan1 = fan1; self.charging = charging
    }
}

// MARK: - 作者信息（软件内自管理，无任何硬编码个人信息）

public struct AuthorInfo: Codable, Equatable {
    public var name: String = ""
    public var contact: String = ""       // 多行：微信 / 邮箱 / GitHub / 网站
    public var thanksNote: String = ""    // 赞赏说明
    public var hasQR: Bool = false
    public var wechat: String = ""
    public var bioZh: String = ""
    public var bioEn: String = ""
    public var xURL: String = ""
    public var githubURL: String = ""
    public var xhsURL: String = ""
    public var biliURL: String = ""
    public var threadsURL: String = ""
    public var redditURL: String = ""
    /// 三张二维码在本机应用目录中的文件名（收款 / 加好友 / 群聊）
    public var qrPay: String = ""
    public var qrWechat: String = ""
    public var qrGroup: String = ""

    public init() {}

    /// 兼容旧版本 author.json（缺少新增字段时按空串处理，不丢已有资料）
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        func str(_ k: CodingKeys) -> String { (try? c.decodeIfPresent(String.self, forKey: k)) ?? nil ?? "" }
        name = str(.name)
        contact = str(.contact)
        thanksNote = str(.thanksNote)
        hasQR = (try? c.decodeIfPresent(Bool.self, forKey: .hasQR)) ?? false ?? false
        wechat = str(.wechat)
        bioZh = str(.bioZh)
        bioEn = str(.bioEn)
        xURL = str(.xURL)
        githubURL = str(.githubURL)
        xhsURL = str(.xhsURL)
        biliURL = str(.biliURL)
        threadsURL = str(.threadsURL)
        redditURL = str(.redditURL)
        qrPay = str(.qrPay)
        qrWechat = str(.qrWechat)
        qrGroup = str(.qrGroup)
    }

    public var isConfigured: Bool {
        !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ||
        !contact.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ||
        !thanksNote.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || hasQR
    }
}

// MARK: - 本地存储

public final class SettingsStore {
    public let fileURL: URL
    public init(fileURL: URL = AppPaths.settings) { self.fileURL = fileURL }

    public func load() -> AppSettings {
        guard let data = try? Data(contentsOf: fileURL),
              let s = try? JSONDecoder().decode(AppSettings.self, from: data) else { return AppSettings() }
        return s
    }

    public func save(_ s: AppSettings) {
        let enc = JSONEncoder(); enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        if let data = try? enc.encode(s) { try? data.write(to: fileURL, options: .atomic) }
    }
}

public final class AuthorStore {
    public let fileURL: URL
    public init(fileURL: URL = AppPaths.author) { self.fileURL = fileURL }

    public func load() -> AuthorInfo {
        guard let data = try? Data(contentsOf: fileURL),
              let a = try? JSONDecoder().decode(AuthorInfo.self, from: data) else { return AuthorInfo() }
        return a
    }

    public func save(_ a: AuthorInfo) {
        let enc = JSONEncoder(); enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        if let data = try? enc.encode(a) { try? data.write(to: fileURL, options: .atomic) }
    }
}

public final class PresetStore {
    public let fileURL: URL
    public init(fileURL: URL = AppPaths.presets) { self.fileURL = fileURL }

    public func load() -> [FanPreset] {
        guard let data = try? Data(contentsOf: fileURL),
              let list = try? JSONDecoder().decode([FanPreset].self, from: data), !list.isEmpty else {
            return FanPreset.builtIns
        }
        return list
    }

    public func save(_ presets: [FanPreset]) {
        let enc = JSONEncoder(); enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        if let data = try? enc.encode(presets) { try? data.write(to: fileURL, options: .atomic) }
    }
}

public final class HistoryStore {
    public let fileURL: URL
    public let maxSamples: Int
    public init(fileURL: URL = AppPaths.history, maxSamples: Int = 20000) {
        self.fileURL = fileURL
        self.maxSamples = maxSamples
    }

    public func append(_ sample: HistorySample) {
        let enc = JSONEncoder()
        guard var line = try? enc.encode(sample) else { return }
        line.append(0x0A)
        if let fh = try? FileHandle(forWritingTo: fileURL) {
            defer { try? fh.close() }
            _ = try? fh.seekToEnd()
            try? fh.write(contentsOf: line)
        } else {
            try? line.write(to: fileURL)
        }
    }

    public func load() -> [HistorySample] {
        guard let data = try? Data(contentsOf: fileURL),
              let text = String(data: data, encoding: .utf8) else { return [] }
        let dec = JSONDecoder()
        var samples: [HistorySample] = []
        for line in text.split(separator: "\n") {
            if let s = try? dec.decode(HistorySample.self, from: Data(line.utf8)) { samples.append(s) }
        }
        return Array(samples.suffix(maxSamples))
    }

    public func prune(keepDays: Int = 90) {
        let cutoff = Date().addingTimeInterval(-Double(keepDays) * 86400)
        let kept = load().filter { $0.date >= cutoff }
        let enc = JSONEncoder()
        let text = kept.compactMap { try? enc.encode($0) }.compactMap { String(data: $0, encoding: .utf8) }.joined(separator: "\n") + "\n"
        try? text.data(using: .utf8)?.write(to: fileURL, options: .atomic)
    }
}

// MARK: - 日志

public final class FileLogger {
    public static let shared = FileLogger()
    private let queue = DispatchQueue(label: "com.banlance.logger", qos: .utility)
    private let maxBytes: UInt64 = 512 * 1024

    public func log(_ message: String, to url: URL = AppPaths.appLog) {
        queue.async {
            AppPaths.ensureDirectories()
            let ts = ISO8601DateFormatter().string(from: Date())
            let line = "[\(ts)] \(message)\n"
            let fm = FileManager.default
            if let attrs = try? fm.attributesOfItem(atPath: url.path), let size = attrs[.size] as? UInt64, size > self.maxBytes {
                let old = url.appendingPathExtension("old")
                try? fm.removeItem(at: old)
                try? fm.moveItem(at: url, to: old)
            }
            if let handle = try? FileHandle(forWritingTo: url) {
                defer { try? handle.close() }
                _ = try? handle.seekToEnd()
                try? handle.write(contentsOf: Data(line.utf8))
            } else {
                try? Data(line.utf8).write(to: url)
            }
        }
    }

    public func tail(_ url: URL, lines: Int = 200) -> [String] {
        guard let text = try? String(contentsOf: url, encoding: .utf8) else { return [] }
        return Array(text.split(separator: "\n").suffix(lines).map(String.init))
    }
}

// MARK: - CPU 占用采样（用于耗电 App 排行）

public struct PowerApp: Identifiable, Equatable {
    public var id: Int32 { pid }
    public var pid: Int32
    public var name: String
    public var cpuPercent: Double
    public init(pid: Int32, name: String, cpuPercent: Double) {
        self.pid = pid; self.name = name; self.cpuPercent = cpuPercent
    }
}

public enum PowerAppSampler {

    /// 解析 `top -l 2 -s 1 -n 30 -o cpu -stats pid,command,cpu` 的输出（取最后一次采样）
    public static func parseTop(_ output: String) -> [(pid: Int, command: String, cpu: Double)] {
        let lines = output.components(separatedBy: "\n")
        var sections: [[String]] = []
        var current: [String] = []
        var inTable = false
        for line in lines {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.hasPrefix("PID") && trimmed.contains("COMMAND") && trimmed.contains("%CPU") {
                if inTable { sections.append(current) }
                current = []; inTable = true
                continue
            }
            if inTable {
                if trimmed.isEmpty {
                    sections.append(current); current = []; inTable = false; continue
                }
                current.append(trimmed)
            }
        }
        if !current.isEmpty { sections.append(current) }
        guard let last = sections.last else { return [] }
        var out: [(pid: Int, command: String, cpu: Double)] = []
        for l in last {
            let tokens = l.split(separator: " ", omittingEmptySubsequences: true).map(String.init)
            guard tokens.count >= 3, let pid = Int(tokens[0]), let cpu = Double(tokens[tokens.count - 1]) else { continue }
            let cmd = tokens[1..<(tokens.count - 1)].joined(separator: " ")
            out.append((pid, cmd, cpu))
        }
        return out
    }

    /// 阻塞采样约 1 秒；应在后台线程调用。
    public static func sample() -> [(pid: Int, command: String, cpu: Double)] {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/top")
        p.arguments = ["-l", "2", "-s", "1", "-n", "30", "-o", "cpu", "-stats", "pid,command,cpu"]
        let pipe = Pipe()
        p.standardOutput = pipe
        p.standardError = Pipe()
        do { try p.run() } catch { return [] }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        guard let text = String(data: data, encoding: .utf8) else { return [] }
        let rows = parseTop(text)
        // top 的 COMMAND 列会被截断到 15 字符，这里再用 ps 取一次完整可执行名做补全
        var fullNames: [Int: String] = [:]
        let ps = Process()
        ps.executableURL = URL(fileURLWithPath: "/bin/ps")
        ps.arguments = ["-Ao", "pid=,comm="]
        let psPipe = Pipe()
        ps.standardOutput = psPipe
        ps.standardError = Pipe()
        if (try? ps.run()) != nil {
            let psData = psPipe.fileHandleForReading.readDataToEndOfFile()
            ps.waitUntilExit()
            if let psText = String(data: psData, encoding: .utf8) {
                for line in psText.split(separator: "\n") {
                    let parts = line.split(separator: " ", maxSplits: 1, omittingEmptySubsequences: true)
                    guard parts.count == 2, let pid = Int(parts[0]) else { continue }
                    var name = (String(parts[1]).split(separator: "/").last).map(String.init) ?? String(parts[1])
                    if name.hasPrefix("(") && name.hasSuffix(")") { name = String(name.dropFirst().dropLast()) }
                    fullNames[pid] = name
                }
            }
        }
        return rows.map { (pid: $0.pid, command: fullNames[$0.pid] ?? $0.command, cpu: $0.cpu) }
    }
}

// MARK: - 系统信息

public struct SystemProfile: Codable, Equatable {
    public var model: String
    public var chip: String
    public var osVersion: String
    public var arch: String

    public static func current() -> SystemProfile {
        let v = ProcessInfo.processInfo.operatingSystemVersion
        var arch = "未知"
        var info = utsname()
        if uname(&info) == 0 {
            arch = withUnsafePointer(to: &info.machine) {
                $0.withMemoryRebound(to: CChar.self, capacity: 1) { String(cString: $0) }
            }
        }
        let chip = sysctlString("machdep.cpu.brand_string") ?? (arch == "arm64" ? "Apple Silicon" : "未知")
        return SystemProfile(model: sysctlString("hw.model") ?? "未知", chip: chip,
                             osVersion: "macOS \(v.majorVersion).\(v.minorVersion).\(v.patchVersion)", arch: arch)
    }

    public static func sysctlString(_ name: String) -> String? {
        var size = 0
        guard sysctlbyname(name, nil, &size, nil, 0) == 0, size > 0 else { return nil }
        var buf = [CChar](repeating: 0, count: size)
        guard sysctlbyname(name, &buf, &size, nil, 0) == 0 else { return nil }
        return String(cString: buf)
    }
}

// MARK: - 日志与诊断导出

public enum DiagnosticsExporter {

    /// 生成诊断包（zip）到指定目录，包含：应用日志、Helper 日志、硬件快照、机型、设置（不含作者联系方式与赞赏码）。
    public static func export(to directory: URL) -> URL? {
        let fm = FileManager.default
        let stamp = ISO8601DateFormatter().string(from: Date()).replacingOccurrences(of: ":", with: "-")
        let work = fm.temporaryDirectory.appendingPathComponent("BanlanceDiag-\(stamp)", isDirectory: true)
        try? fm.removeItem(at: work)
        try? fm.createDirectory(at: work, withIntermediateDirectories: true)

        let profile = SystemProfile.current()
        let battery = BatteryReader.read()
        let smc = SMCConnection()
        var smcOK = false
        if (try? smc.open()) != nil { smcOK = true }
        let fans = smcOK ? FanReader.read(smc) : nil
        let sensorKeys = smcOK ? SensorReader.catalog(smc) : []
        let sensors = smcOK ? SensorReader.read(smc, keys: sensorKeys) : []
        smc.close()

        let snapshot: [String: Any] = [
            "generatedAt": ISO8601DateFormatter().string(from: Date()),
            "profile": ["model": profile.model, "chip": profile.chip, "osVersion": profile.osVersion, "arch": profile.arch],
            "battery": (try? JSONSerialization.jsonObject(with: JSONEncoder().encode(battery))) ?? [:],
            "fans": (try? JSONSerialization.jsonObject(with: JSONEncoder().encode(fans ?? FanSnapshot()))) ?? [:],
            "sensors": sensors.map { ["key": $0.key, "name": $0.name, "celsius": $0.celsius, "type": $0.type] as [String: Any] },
            "smcKeyCount": smcOK ? ((try? smc.keyCount()) ?? 0) : 0,
        ]
        if let data = try? JSONSerialization.data(withJSONObject: snapshot, options: [.prettyPrinted, .sortedKeys]) {
            try? data.write(to: work.appendingPathComponent("hardware-snapshot.json"))
        }
        for (src, name) in [(AppPaths.appLog, "app.log"), (URL(fileURLWithPath: HelperConstants.logPath), "helper.log")] {
            if let d = try? Data(contentsOf: src) { try? d.write(to: work.appendingPathComponent(name)) }
        }
        // 崩溃日志：收集 macOS 报告目录中与 Banlance / banlanced 相关的 .ips / .crash / .diag（最多最近 10 份）
        var crashCount = 0
        let crashDir = work.appendingPathComponent("crash", isDirectory: true)
        let reportsDirs = [
            fm.homeDirectoryForCurrentUser.appendingPathComponent("Library/Logs/DiagnosticReports", isDirectory: true),
            URL(fileURLWithPath: "/Library/Logs/DiagnosticReports", isDirectory: true),
        ]
        for dir in reportsDirs {
            guard let items = try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: [.contentModificationDateKey], options: [.skipsHiddenFiles]) else { continue }
            let matched = items.filter { u in
                let n = u.lastPathComponent.lowercased()
                let ext = u.pathExtension.lowercased()
                return (n.contains("banlance") || n.contains("banlanced")) && ["ips", "crash", "diag"].contains(ext)
            }.sorted { a, b in
                let da = (try? a.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
                let db = (try? b.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
                return da > db
            }.prefix(10)
            for u in matched where crashCount < 10 {
                try? fm.createDirectory(at: crashDir, withIntermediateDirectories: true)
                let dst = crashDir.appendingPathComponent(u.lastPathComponent)
                if (try? fm.copyItem(at: u, to: dst)) != nil { crashCount += 1 }
            }
        }
        let readme = """
        # 衡 Banlance 诊断包
        生成时间：\(ISO8601DateFormatter().string(from: Date()))
        机型：\(profile.model)  芯片：\(profile.chip)  系统：\(profile.osVersion)  架构：\(profile.arch)
        内容：README.md、hardware-snapshot.json（硬件快照）、app.log、helper.log、crash/（与本应用相关的 macOS 崩溃报告，共 \(crashCount) 份；没有则为空）。
        本诊断包只包含本地硬件读数与日志，不包含任何作者联系方式、赞赏码、序列号或用户文件，也不会上传。
        """
        try? readme.write(to: work.appendingPathComponent("README.md"), atomically: true, encoding: .utf8)

        let zip = directory.appendingPathComponent("Banlance-诊断-\(stamp).zip")
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
        p.arguments = ["-c", "-k", "--norsrc", work.path, zip.path]
        try? p.run(); p.waitUntilExit()
        try? fm.removeItem(at: work)
        return fm.fileExists(atPath: zip.path) ? zip : nil
    }
}
