import Foundation
import BanlanceKit

/// 风扇控制写入器（仅在特权 Helper 内使用）。
/// Intel：FS! 掩码（若存在，读-改-写只操作本风扇 bit）+ F%dMd + F%dTg，写入类型按 SMC 实际类型（flt/fpe2）编码。
/// Apple Silicon：F%dMd + F%dTg，M3/M4 等需 Ftst 解锁。
/// 所有写入回读校验；任何失败立即回滚系统自动。
final class FanWriter {

    let smc: SMCConnection
    private(set) var lastError: String?
    private var ftstSet = false
    private(set) var handedToSystem = true
    var logHandler: ((String) -> Void)?

    init(smc: SMCConnection) { self.smc = smc }

    func detect() -> (available: Bool, note: String) {
        let hasFans = smc.exists("F0Ac") && smc.exists("F0Md") && smc.exists("F0Tg")
        guard hasFans else {
            return (false, "此机型未暴露风扇控制键（F0Md/F0Tg），仅显示只读转速")
        }
        let ftst = smc.exists("Ftst") ? "，检测到 Ftst 解锁键" : ""
        let mask = smc.exists("FS!") ? "FS! 掩码存在（读-改-写逐位操作）" : "无 FS! 键（按机型直接写 F%dMd）"
        return (true, "风扇控制可用：F%dMd + F%dTg；\(mask)\(ftst)")
    }

    private func verifyMd(_ fan: Int, _ want: Int) throws {
        let key = "F\(fan)Md"
        let before = (try? smc.readBytes(key))?.bytes ?? []
        let out = try smc.writeBytes(key, bytes: [UInt8(want)])
        // F%dMd 的读通道有明显延迟（实测写入后首读仍为旧值），这里轮询最多 0.8 秒
        var after: [UInt8] = out
        for _ in 0..<8 {
            if Int(after.first ?? 255) == want { break }
            usleep(100_000)
            after = (try? smc.readBytes(key).bytes) ?? after
        }
        let readErr: String? = nil
        let ok = Int(after.first ?? 255) == want
        logHandler?("风扇写入：\(key) 期望 \(want)，写前 \(hex(before))，写入返回 \(hex(out))，重新回读 \(hex(after))" + (readErr.map { "，读取错误：\($0)" } ?? ""))
        guard ok else {
            throw FanWriteError("\(key) 回读校验失败（期望 \(want)，写前 \(hex(before))，写入返回 \(hex(out))，回读 \(hex(after))" + (readErr.map { "，读取错误：\($0)" } ?? ""))
        }
    }

    private func hex(_ bytes: [UInt8]) -> String {
        bytes.isEmpty ? "（空）" : bytes.map { String(format: "%02x", $0) }.joined(separator: " ")
    }

    private func verifyTarget(_ fan: Int, rpm: Double) throws {
        let key = "F\(fan)Tg"
        let info = try smc.keyInfo(key)
        guard let bytes = SMCCodec.encode(type: info.type, value: rpm, size: info.size) else {
            throw FanWriteError("无法编码 \(key)（类型 \(info.type)）")
        }
        let out = try smc.writeBytes(key, bytes: bytes)
        // 解码写后回读（writeBytes 返回的是稳定后的重新读取值，而不是写响应缓冲）
        guard out.count == bytes.count, let rb = SMCCodec.decode(type: info.type, bytes: out) else {
            throw FanWriteError("\(key) 回读失败（写入返回 \(hex(out))）")
        }
        let tolerance = max(30, rpm * 0.01)
        logHandler?("风扇写入：\(key) 目标 \(String(format: "%.0f", rpm))，写入返回 \(hex(out))，回读 \(String(format: "%.1f", rb))")
        if abs(rb - rpm) > tolerance {
            throw FanWriteError("\(key) 回读 \(String(format: "%.0f", rb)) ≠ 目标 \(String(format: "%.0f", rpm))")
        }
    }

    struct FanWriteError: Error, CustomStringConvertible {
        let message: String
        init(_ m: String) { message = m }
        var description: String { message }
    }

    /// 接管风扇并写入各风扇目标转速。任何异常都会自动回滚到系统自动后抛出。
    func apply(targets: [Int: Double], fans: [FanInfo]) throws {
        guard !fans.isEmpty else { throw FanWriteError("没有可控制的风扇") }
        lastError = nil

        // Apple Silicon / 需要 Ftst 解锁的机型：先解锁
        if smc.exists("Ftst"), !ftstSet {
            _ = try smc.writeBytes("Ftst", bytes: [1])
            guard let rb = try? smc.readDouble("Ftst"), rb == 1 else {
                let _ = restoreAuto()
                throw FanWriteError("Ftst 解锁失败（写入后回读 ≠ 1）")
            }
            ftstSet = true
        }

        do {
            for f in fans {
                guard let rpmRaw = targets[f.id] else { continue }
                let mn = f.minRPM ?? 0
                let mx = f.maxRPM ?? 0
                let rpm = max(mn, min(mx, rpmRaw))
                // 顺序：先切到手动模式，再写目标转速（与已验证的开源做法一致）
                try verifyMd(f.id, 1)
                do {
                    try verifyTarget(f.id, rpm: rpm)
                } catch {
                    // 单次回读不一致在部分机型上是写入延迟造成：间隔 250ms 重试一次，再失败才报错
                    usleep(250_000)
                    try verifyMd(f.id, 1)
                    try verifyTarget(f.id, rpm: rpm)
                }
            }
            // FS! 掩码：读-改-写，只置位本风扇的 bit，绝不清除其他风扇的位
            if smc.exists("FS!") {
                let current = UInt16(max(0, min(65535, (try? smc.readDouble("FS!")) ?? 0)))
                var want = current
                for f in fans where targets[f.id] != nil {
                    want |= (1 << UInt16(f.id))
                }
                _ = try smc.writeBytes("FS!", bytes: [UInt8(want >> 8), UInt8(want & 0xFF)])
                let rb = UInt16(max(0, min(65535, (try? smc.readDouble("FS!")) ?? 0)))
                guard rb == want else {
                    throw FanWriteError("FS! 回读不一致（写入 0x\(String(want, radix: 16))，读回 0x\(String(rb, radix: 16))）")
                }
            }
            handedToSystem = false
            return
        } catch {
            lastError = "\(error)"
            _ = restoreAuto()
            throw error
        }
    }

    /// 恢复系统自动：逐风扇清模式、FS! 只清本风扇 bit、清 Ftst。
    @discardableResult
    func restoreAuto() -> Bool {
        var ok = true
        let count = max(1, fansCount())
        if smc.exists("FS!") {
            let current = UInt16(max(0, min(65535, (try? smc.readDouble("FS!")) ?? 0)))
            var want = current
            for i in 0..<min(count, 16) { want &= ~(1 << UInt16(i)) }
            if want != current {
                do {
                    _ = try smc.writeBytes("FS!", bytes: [UInt8(want >> 8), UInt8(want & 0xFF)])
                    let rb = UInt16(max(0, min(65535, (try? smc.readDouble("FS!")) ?? 0)))
                    if rb != want { ok = false; lastError = "FS! 恢复回读不一致" }
                } catch {
                    ok = false; lastError = "FS! 恢复失败：\(error)"
                }
            }
        }
        for i in 0..<min(count, 16) {
            let key = "F\(i)Md"
            guard smc.exists(key) else { continue }
            do {
                _ = try smc.writeBytes(key, bytes: [0])
                if let rb = try? smc.readDouble(key), Int(rb.rounded()) != 0 {
                    ok = false; lastError = "\(key) 恢复自动后回读 ≠ 0"
                }
            } catch {
                ok = false; lastError = "\(key) 恢复失败：\(error)"
            }
        }
        if smc.exists("Ftst") {
            if let rb = try? smc.readDouble("Ftst"), rb == 1 {
                do {
                    _ = try smc.writeBytes("Ftst", bytes: [0])
                } catch {
                    ok = false; lastError = "Ftst 清除失败：\(error)"
                }
            }
            ftstSet = false
        }
        handedToSystem = true
        return ok
    }

    private func fansCount() -> Int {
        if let n = try? smc.readDouble("FNum") { return max(0, min(16, Int(n))) }
        var c = 0
        for i in 0..<16 where smc.exists("F\(i)Ac") { c = i + 1 }
        return c
    }
}
