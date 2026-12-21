import Foundation
import IOKit
import Darwin

// MARK: - Errors

public enum SMCError: Error, CustomStringConvertible {
    case serviceNotFound
    case openFailed(kern_return_t)
    case callFailed(kern_return_t)
    case smcResult(UInt8, String)
    case unsupportedKey(String)
    case unsupportedType(String)
    case notPrivileged
    case invalidEncoding(String)

    public var description: String {
        switch self {
        case .serviceNotFound: return "未找到 AppleSMC 服务"
        case .openFailed(let kr): return "打开 AppleSMC 失败 (0x\(String(kr, radix: 16)))"
        case .callFailed(let kr): return "SMC 调用失败 (0x\(String(kr, radix: 16)))"
        case .smcResult(let r, let k): return "SMC 返回错误 0x\(String(r, radix: 16)) (键 \(k))"
        case .unsupportedKey(let k): return "SMC 不存在键 \(k)"
        case .unsupportedType(let t): return "不支持的 SMC 数据类型 \(t)"
        case .notPrivileged: return "权限不足（写入 SMC 需要 root 特权 Helper）"
        case .invalidEncoding(let m): return "SMC 编码失败：\(m)"
        }
    }
}

// MARK: - Raw transport
//
// 重要：AppleSMC 的 80 字节 SMCKeyData_t 在 C 里有嵌套结构体尾部填充。
// Swift 结构体的布局/填充与 C 不一致时会把 80 字节算成 76 字节而被驱动拒绝。
// 因此这里完全不用嵌套 struct，只用 80 字节扁平缓冲 + 显式偏移。

public final class SMCConnection {

    // 显式偏移（与 AppleSMC 用户客户端 ABI 一致）
    public enum Offset {
        public static let key = 0          // UInt32
        public static let vers = 4         // 6 bytes
        public static let pLimitData = 12  // 16 bytes
        public static let keyInfo = 28     // dataSize u32@28, dataType u32@32, dataAttributes u8@36
        public static let keyInfoSize = 28
        public static let keyInfoDataType = 32
        public static let keyInfoAttributes = 36
        public static let result = 40      // UInt8
        public static let status = 41      // UInt8
        public static let data8 = 42       // UInt8
        public static let data32 = 44      // UInt32
        public static let bytes = 48       // 32 bytes
        public static let bufferSize = 80
    }

    // SMC 命令（写入 data8）
    public enum Command: UInt8 {
        case readKey = 5
        case writeKey = 6
        case getKeyCount = 7
        case getKeyFromIndex = 8
        case getKeyInfo = 9
    }

    private var connection: io_connect_t = 0
    private let lock = NSRecursiveLock()
    private var infoCache: [String: SMCKeyInfo] = [:]

    public private(set) var isOpen = false

    public init() {}

    deinit { close() }

    public func open() throws {
        lock.lock(); defer { lock.unlock() }
        if isOpen { return }
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSMC"))
        guard service != 0 else { throw SMCError.serviceNotFound }
        defer { IOObjectRelease(service) }
        var conn: io_connect_t = 0
        let kr = IOServiceOpen(service, mach_task_self_, 0, &conn)
        guard kr == KERN_SUCCESS else { throw SMCError.openFailed(kr) }
        connection = conn
        isOpen = true
    }

    public func close() {
        lock.lock(); defer { lock.unlock() }
        if isOpen {
            IOServiceClose(connection)
            connection = 0
            isOpen = false
            infoCache.removeAll()
        }
    }

    public func reopen() throws {
        close()
        try open()
    }

    // MARK: Buffer primitives

    @inline(__always) private func writeU32(_ buf: inout [UInt8], _ off: Int, _ v: UInt32) {
        buf[off] = UInt8(v & 0xFF)
        buf[off + 1] = UInt8((v >> 8) & 0xFF)
        buf[off + 2] = UInt8((v >> 16) & 0xFF)
        buf[off + 3] = UInt8((v >> 24) & 0xFF)
    }

    @inline(__always) private func readU32(_ buf: [UInt8], _ off: Int) -> UInt32 {
        UInt32(buf[off]) | (UInt32(buf[off + 1]) << 8) | (UInt32(buf[off + 2]) << 16) | (UInt32(buf[off + 3]) << 24)
    }

    private func fourCC(_ key: String) -> UInt32 {
        let b = Array(key.utf8)
        guard b.count == 4 else { return 0 }
        return (UInt32(b[0]) << 24) | (UInt32(b[1]) << 16) | (UInt32(b[2]) << 8) | UInt32(b[3])
    }

    @discardableResult
    private func call(input: inout [UInt8], output: inout [UInt8], key: String) throws -> [UInt8] {
        guard isOpen else { throw SMCError.openFailed(kIOReturnNotOpen) }
        var outSize = 80
        let kr: kern_return_t = input.withUnsafeMutableBytes { inPtr in
            output.withUnsafeMutableBytes { outPtr in
                IOConnectCallStructMethod(connection, 2, inPtr.baseAddress, 80, outPtr.baseAddress, &outSize)
            }
        }
        guard kr == KERN_SUCCESS else { throw SMCError.callFailed(kr) }
        let result = output[Offset.result]
        guard result == 0 else {
            if result == 0x84 || result == 0x82 { throw SMCError.unsupportedKey(key) }
            throw SMCError.smcResult(result, key)
        }
        return output
    }

    // MARK: Key info

    public func keyInfo(_ key: String) throws -> SMCKeyInfo {
        lock.lock(); defer { lock.unlock() }
        if let cached = infoCache[key] { return cached }
        var input = [UInt8](repeating: 0, count: Offset.bufferSize)
        var output = [UInt8](repeating: 0, count: Offset.bufferSize)
        writeU32(&input, Offset.key, fourCC(key))
        input[Offset.data8] = Command.getKeyInfo.rawValue
        output = try call(input: &input, output: &output, key: key)
        let size = Int(readU32(output, Offset.keyInfoSize))
        let typeRaw = readU32(output, Offset.keyInfoDataType)
        let type = String(bytes: [UInt8((typeRaw >> 24) & 0xFF), UInt8((typeRaw >> 16) & 0xFF), UInt8((typeRaw >> 8) & 0xFF), UInt8(typeRaw & 0xFF)], encoding: .ascii) ?? "????"
        let info = SMCKeyInfo(size: size, type: type, attributes: output[Offset.keyInfoAttributes])
        infoCache[key] = info
        return info
    }

    public func exists(_ key: String) -> Bool {
        (try? keyInfo(key)) != nil
    }

    // MARK: Read

    public func readBytes(_ key: String) throws -> (type: String, bytes: [UInt8]) {
        lock.lock(); defer { lock.unlock() }
        let info = try keyInfo(key)
        guard info.size > 0, info.size <= 32 else { throw SMCError.invalidEncoding("键 \(key) 大小异常 \(info.size)") }
        var input = [UInt8](repeating: 0, count: Offset.bufferSize)
        var output = [UInt8](repeating: 0, count: Offset.bufferSize)
        writeU32(&input, Offset.key, fourCC(key))
        writeU32(&input, Offset.keyInfoSize, UInt32(info.size))
        writeU32(&input, Offset.keyInfoDataType, fourCC(info.type))
        input[Offset.data8] = Command.readKey.rawValue
        output = try call(input: &input, output: &output, key: key)
        return (info.type, Array(output[Offset.bytes..<(Offset.bytes + info.size)]))
    }

    public func readDouble(_ key: String) throws -> Double {
        let (type, bytes) = try readBytes(key)
        guard let v = SMCCodec.decode(type: type, bytes: bytes) else {
            throw SMCError.unsupportedType("\(type) (\(key))")
        }
        return v
    }

    // MARK: Write (returns read-back bytes for verification by caller)

    @discardableResult
    public func writeBytes(_ key: String, bytes: [UInt8], type: String? = nil) throws -> [UInt8] {
        lock.lock(); defer { lock.unlock() }
        guard geteuid() == 0 else { throw SMCError.notPrivileged }
        let info = try keyInfo(key)
        guard bytes.count <= info.size else { throw SMCError.invalidEncoding("写入 \(key) 长度 \(bytes.count) 超过 \(info.size)") }
        var data = bytes
        while data.count < info.size { data.append(0) }
        var input = [UInt8](repeating: 0, count: Offset.bufferSize)
        var output = [UInt8](repeating: 0, count: Offset.bufferSize)
        writeU32(&input, Offset.key, fourCC(key))
        writeU32(&input, Offset.keyInfoSize, UInt32(info.size))
        // 注意：写入请求只填 key / keyInfo.dataSize / bytes（与 smcFanControl、bclm、fanctl 的已验证做法一致）。
        // 实测在 macOS 26 + T2 上附带 keyInfo.dataType 会导致写入不被固件接受（写入返回成功但回读仍是旧值）。
        _ = type
        input[Offset.data8] = Command.writeKey.rawValue
        for (i, b) in data.enumerated() where Offset.bytes + i < Offset.bufferSize {
            input[Offset.bytes + i] = b
        }
        output = try call(input: &input, output: &output, key: key)

        // 关键：写响应里的 bytes 不可靠（实测恒为 0），必须重新读取。
        // 且固件把新值反映到读通道有延迟（实测约 150ms 内仍读到旧值），因此等一小段时间后
        // 连续读两次，两次一致才认为已经稳定；不稳定就继续等（最多约 0.6 秒）。
        usleep(120_000)
        var last = try readBytesUnlocked(key).bytes
        for _ in 0..<5 {
            usleep(70_000)
            let again = (try? readBytesUnlocked(key).bytes) ?? last
            if again == last { break }
            last = again
        }
        return last
    }

    /// 不加锁的读取（供已持锁的写入路径复用，避免递归重入）
    private func readBytesUnlocked(_ key: String) throws -> (type: String, bytes: [UInt8]) {
        let info = try keyInfo(key)
        var input = [UInt8](repeating: 0, count: Offset.bufferSize)
        var output = [UInt8](repeating: 0, count: Offset.bufferSize)
        writeU32(&input, Offset.key, fourCC(key))
        writeU32(&input, Offset.keyInfoSize, UInt32(info.size))
        writeU32(&input, Offset.keyInfoDataType, fourCC(info.type))
        input[Offset.data8] = Command.readKey.rawValue
        output = try call(input: &input, output: &output, key: key)
        return (info.type, Array(output[Offset.bytes..<(Offset.bytes + info.size)]))
    }

    public func writeDouble(_ key: String, value: Double) throws {
        let info = try keyInfo(key)
        guard let bytes = SMCCodec.encode(type: info.type, value: value, size: info.size) else {
            throw SMCError.unsupportedType("\(info.type) (\(key))")
        }
        try writeBytes(key, bytes: bytes)
    }

    // MARK: Enumeration

    public func keyCount() throws -> Int {
        lock.lock(); defer { lock.unlock() }
        var input = [UInt8](repeating: 0, count: Offset.bufferSize)
        var output = [UInt8](repeating: 0, count: Offset.bufferSize)
        input[Offset.data8] = Command.getKeyCount.rawValue
        output = try call(input: &input, output: &output, key: "#KEY")
        return Int(readU32(output, Offset.data32))
    }

    public func key(at index: Int) throws -> String? {
        lock.lock(); defer { lock.unlock() }
        var input = [UInt8](repeating: 0, count: Offset.bufferSize)
        var output = [UInt8](repeating: 0, count: Offset.bufferSize)
        input[Offset.data8] = Command.getKeyFromIndex.rawValue
        writeU32(&input, Offset.data32, UInt32(index))
        output = try call(input: &input, output: &output, key: "#KEY")
        let raw = readU32(output, Offset.key)
        let bytes: [UInt8] = [UInt8((raw >> 24) & 0xFF), UInt8((raw >> 16) & 0xFF), UInt8((raw >> 8) & 0xFF), UInt8(raw & 0xFF)]
        guard let s = String(bytes: bytes, encoding: .ascii), !s.isEmpty else { return nil }
        // 过滤不可打印
        guard bytes.allSatisfy({ $0 >= 0x20 && $0 < 0x7F }) else { return nil }
        return s
    }

    public func allKeys() throws -> [String] {
        let n = try keyCount()
        var keys: [String] = []
        keys.reserveCapacity(n)
        for i in 0..<min(n, 4096) {
            if let k = try? key(at: i) { keys.append(k) }
        }
        return keys
    }
}

public struct SMCKeyInfo {
    public let size: Int
    public let type: String
    public let attributes: UInt8
}

// MARK: - Codec

public enum SMCCodec {

    public static func decode(type: String, bytes: [UInt8]) -> Double? {
        switch type {
        case "ui8 ", "ui8":
            guard bytes.count >= 1 else { return nil }
            return Double(bytes[0])
        case "flag":
            guard bytes.count >= 1 else { return nil }
            return bytes[0] != 0 ? 1 : 0
        case "ui16":
            guard bytes.count >= 2 else { return nil }
            return Double(UInt16(bytes[0]) << 8 | UInt16(bytes[1]))
        case "ui32":
            guard bytes.count >= 4 else { return nil }
            return Double(UInt32(bytes[0]) << 24 | UInt32(bytes[1]) << 16 | UInt32(bytes[2]) << 8 | UInt32(bytes[3]))
        case "si8 ":
            guard bytes.count >= 1 else { return nil }
            return Double(Int8(bitPattern: bytes[0]))
        case "si16":
            guard bytes.count >= 2 else { return nil }
            return Double(Int16(bitPattern: UInt16(bytes[0]) << 8 | UInt16(bytes[1])))
        case "sp78":
            guard bytes.count >= 2 else { return nil }
            return Double(Int16(bitPattern: UInt16(bytes[0]) << 8 | UInt16(bytes[1]))) / 256.0
        case "sp87":
            guard bytes.count >= 2 else { return nil }
            return Double(Int16(bitPattern: UInt16(bytes[0]) << 8 | UInt16(bytes[1]))) / 128.0
        case "sp5a":
            guard bytes.count >= 2 else { return nil }
            return Double(Int16(bitPattern: UInt16(bytes[0]) << 8 | UInt16(bytes[1]))) / 1024.0
        case "fpe2":
            guard bytes.count >= 2 else { return nil }
            return Double(UInt16(bytes[0]) << 8 | UInt16(bytes[1])) / 4.0
        case "flt ":
            guard bytes.count >= 4 else { return nil }
            let bits = UInt32(bytes[0]) | UInt32(bytes[1]) << 8 | UInt32(bytes[2]) << 16 | UInt32(bytes[3]) << 24
            let f = Float(bitPattern: bits)
            return f.isFinite ? Double(f) : nil
        case "ch8*":
            return nil
        default:
            return nil
        }
    }

    public static func encode(type: String, value: Double, size: Int) -> [UInt8]? {
        switch type {
        case "ui8 ", "ui8":
            guard value >= 0, value <= 255 else { return nil }
            return [UInt8(value.rounded())]
        case "flag":
            return [value != 0 ? 1 : 0]
        case "ui16":
            let v = UInt16(max(0, min(65535, value.rounded())))
            return [UInt8(v >> 8), UInt8(v & 0xFF)]
        case "ui32":
            let v = UInt32(max(0, min(Double(UInt32.max), value.rounded())))
            return [UInt8(v >> 24), UInt8((v >> 16) & 0xFF), UInt8((v >> 8) & 0xFF), UInt8(v & 0xFF)]
        case "sp78":
            let raw = Int16(max(-32768, min(32767, (value * 256.0).rounded())))
            let u = UInt16(bitPattern: raw)
            return [UInt8(u >> 8), UInt8(u & 0xFF)]
        case "fpe2":
            let raw = UInt16(max(0, min(65535, (value * 4.0).rounded())))
            return [UInt8(raw >> 8), UInt8(raw & 0xFF)]
        case "flt ":
            let bits = Float(value).bitPattern
            return [UInt8(bits & 0xFF), UInt8((bits >> 8) & 0xFF), UInt8((bits >> 16) & 0xFF), UInt8((bits >> 24) & 0xFF)]
        default:
            return nil
        }
    }

    public static func string(type: String, bytes: [UInt8]) -> String? {
        guard type == "ch8*" else { return nil }
        let trimmed = bytes.prefix { $0 != 0 }
        return String(bytes: trimmed, encoding: .ascii)
    }
}
