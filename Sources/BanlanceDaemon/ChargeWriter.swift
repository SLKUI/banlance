import Foundation
import BanlanceKit

/// 充电控制写入器（仅在特权 Helper 内使用）。
/// 所有写入都做回读校验；失败时记录能力受限原因，并在下一轮尝试安全回滚。
final class ChargeWriter {

    let smc: SMCConnection
    var caps: Capabilities = Capabilities()
    private(set) var lastError: String?
    private var lastBclmLimit = -1
    private var chwaWritten: Int?
    private var bclmFailCount = 0
    private var writeDenied = false
    var logHandler: ((String) -> Void)?

    init(smc: SMCConnection) { self.smc = smc }

    // MARK: 能力探测（只读 + 等值写入探测）

    /// 启动时调用。先只读探测键；`probeWrites` 为 true 时用"写回原值"的方式探测是否可写（非破坏性）。
    func detect(profile: SystemProfile, probeWrites: Bool) {
        var c = Capabilities()
        // SMC 自检：先确保连接打开，把失败原因留在能力里，避免「读不到」被当成「键不存在」
        if !smc.isOpen {
            do { try smc.open() } catch { c.smcError = String(describing: error); logHandler?("充电探测：SMC 打开失败 —— \(error)") }
        }
        c.smcOpen = smc.isOpen
        if c.smcOpen == true {
            if let kc = try? smc.readBytes("#KEY").bytes, kc.count == 4 {
                c.smcKeyCount = (Int(kc[0]) << 24) | (Int(kc[1]) << 16) | (Int(kc[2]) << 8) | Int(kc[3])
            }
        } else if (c.smcError ?? "").isEmpty {
            c.smcError = "AppleSMC 未打开"
        }
        c.model = profile.model
        c.chip = profile.chip
        c.osVersion = profile.osVersion
        c.arch = profile.arch
        c.bclmAvailable = smc.exists("BCLM")
        c.ch0bAvailable = smc.exists("CH0B")
        c.chwaAvailable = smc.exists("CHWA")
        c.acenAvailable = smc.exists("ACEN")

        let isAS = profile.arch == "arm64"
        // ACEN（适配器使能）在部分 Intel + macOS 26 机型上会返回 0x86（写入被拒），
        // 因此必须实测可写性，不能「键存在」就当成能控。写回原值属非破坏性探测。
        var acenWritable = false
        if c.acenAvailable, probeWrites, let cur = try? smc.readBytes("ACEN").bytes.first {
            acenWritable = ((try? smc.writeBytes("ACEN", bytes: [cur]))?.first == cur)
            logHandler?("充电探测：ACEN \(acenWritable ? "可写" : "不可写（此机型由 BCLM 直接限充）")")
        }
        c.acenWritable = acenWritable
        c.dischargeSupported = isAS ? (smc.exists("CH0I") && probeWrites) : acenWritable

        if isAS {
            let osVer = OperatingSystemVersion(majorVersion: ProcessInfo.processInfo.operatingSystemVersion.majorVersion,
                                               minorVersion: ProcessInfo.processInfo.operatingSystemVersion.minorVersion,
                                               patchVersion: 0)
            if osVer.majorVersion >= 27 {
                // macOS 27+：系统保留部分暂停充电键，采用 CHWA + CH0B/CH0C 组合方案，运行时逐项回读校验
                if c.chwaAvailable || c.ch0bAvailable {
                    c.chargeKind = .combo
                    c.chargeNote = "macOS 27+ 组合方案：CHWA 原生上限 + CH0B/CH0C 停充，逐次回读校验；若被系统拒绝将显示「系统限制」"
                } else {
                    c.chargeKind = .none
                    c.chargeNote = "此机型/系统未暴露可用的充电控制键"
                }
            } else if osVer.majorVersion == 26 && osVer.minorVersion >= 4 {
                if c.chwaAvailable {
                    c.chargeKind = .native
                    c.chargeNote = "macOS 26.4+ 原生上限（CHWA）配合 CH0B/CH0C 停充；逐次回读校验"
                } else if c.ch0bAvailable {
                    c.chargeKind = .ch0bc
                    c.chargeNote = "Apple 芯片停充键（CH0B/CH0C）"
                } else {
                    c.chargeKind = .none
                    c.chargeNote = "未检测到 CHWA / CH0B 键"
                }
            } else if osVer.majorVersion == 26 {
                if c.ch0bAvailable { c.chargeKind = .ch0bc; c.chargeNote = "Apple 芯片停充键（CH0B/CH0C），CHWA 辅助 80% 上限" }
                else if c.chwaAvailable { c.chargeKind = .native; c.chargeNote = "CHWA 仅支持 80%/100% 两档，精确上限需要 CH0B/CH0C" }
                else { c.chargeKind = .none; c.chargeNote = "未检测到可用的充电控制键" }
            } else {
                if c.ch0bAvailable { c.chargeKind = .ch0bc; c.chargeNote = "Apple 芯片停充键（CH0B/CH0C）；CHWA 用于持久化 80% 上限" }
                else if c.chwaAvailable { c.chargeKind = .native; c.chargeNote = "CHWA 仅支持 80%/100%" }
                else { c.chargeKind = .none; c.chargeNote = "未检测到可用的充电控制键" }
            }
        } else {
            // Intel
            if c.bclmAvailable && c.ch0bAvailable {
                c.chargeKind = .combo
                c.chargeNote = "Intel：BCLM 持久上限 + CH0B/CH0C 即时停充"
            } else if c.bclmAvailable {
                c.chargeKind = .bclm
                c.chargeNote = "Intel：BCLM 上限键（如 macOS 15+ 拒绝写入将显示「系统限制」并降级为只读提示）"
            } else if c.ch0bAvailable {
                c.chargeKind = .ch0bc
                c.chargeNote = "Intel：CH0B/CH0C 即时停充（无 BCLM 持久上限）"
            } else {
                c.chargeKind = .none
                c.chargeNote = "未检测到 BCLM / CH0B / CH0C 充电控制键"
            }
        }
        if c.chargeKind == .none {
            if c.smcOpen != true {
                c.chargeNote = "SMC 无法打开（\(c.smcError ?? "")），因此读不到任何限充键；这不是机型不支持，请导出诊断发作者"
            } else if (c.smcKeyCount ?? 0) > 0 {
                c.chargeNote = "SMC 正常（可读 \(c.smcKeyCount ?? 0) 个键），但本机未暴露 BCLM / CH0B / CHWA / CH0I —— 属机型或系统未开放限充通道"
            } else {
                c.chargeNote = "SMC 已打开但读不到键表（#KEY 读取失败），可能是权限或系统限制；请导出诊断发作者"
            }
        }
        self.caps = c
        self.writeDenied = false
        self.bclmFailCount = 0

        guard probeWrites, c.chargeKind != .none else { return }

        guard smc.isOpen else {
            // 关键：SMC 暂时打不开只代表「现在读不到」，不代表系统禁止写入。
            // 保持已探测到的方案，标记为「待探测」，等 SMC 就绪后补做，绝不误报为系统限制。
            caps.probeWritable = false
            caps.chargeNote = "SMC 暂未就绪，充电能力稍后自动重新探测"
            logHandler?("充电探测：SMC 未打开，跳过写入探测（稍后重试）")
            return
        }

        // 非破坏性写入探测：把键写回它当前的值，然后**重新读取**（不用写入调用的输出缓冲）并比较。
        // 任何异常或回读不一致 → 明确降级为受限，绝不假装可写。
        var failDetail = ""
        func probe(_ key: String) -> Bool {
            guard smc.exists(key) else { return true }
            do {
                let cur = try smc.readBytes(key)
                _ = try smc.writeBytes(key, bytes: cur.bytes)
                let after = try smc.readBytes(key)
                if after.bytes != cur.bytes {
                    failDetail = "\(key) 写回原值后回读不一致（原值 \(hex(cur.bytes))，回读 \(hex(after.bytes))）"
                    return false
                }
                logHandler?("充电探测：\(key) 可写（写回 \(hex(cur.bytes)) 后回读一致）")
                return true
            } catch {
                failDetail = "\(key) 写入被拒绝：\(error)"
                return false
            }
        }
        var ok = true
        for key in ["BCLM", "CHWA", "CH0B"] where ok {
            ok = probe(key)
        }
        if !ok {
            caps.probeWritable = false
            caps.chargeKind = .limited
            caps.chargeNote = "受系统限制：\(failDetail)。已降级为只读，不会假装生效。"
            writeDenied = true
            logHandler?("充电探测失败：\(failDetail)")
        } else {
            caps.probeWritable = true
            logHandler?("充电探测：可写，方案 \(caps.chargeKind.rawValue)")
        }
    }

    private func hex(_ bytes: [UInt8]) -> String {
        bytes.map { String(format: "%02x", $0) }.joined(separator: " ")
    }

    // MARK: 底层写入

    private func writeVerify(_ key: String, value: Int) throws {
        guard smc.exists(key) else { throw SMCError.unsupportedKey(key) }
        let before = try smc.readBytes(key)
        let bytes = try smc.writeBytes(key, bytes: [UInt8(max(0, min(255, value)))])
        guard let rb = SMCCodec.decode(type: before.type, bytes: bytes), Int(rb.rounded()) == value else {
            throw SMCError.invalidEncoding("\(key) 回读不一致（写入 \(value)，读回 \(bytes.map { String(format: "%02x", $0) }.joined())）")
        }
    }

    private func markLimited(_ reason: String) {
        lastError = reason
        writeDenied = true
        caps.chargeKind = .limited
        caps.chargeNote = "受系统限制：\(reason)"
        caps.probeWritable = false
        // 尝试回到安全状态：恢复充电
        try? writeVerify("CH0B", value: 0)
        if smc.exists("CH0C") { try? writeVerify("CH0C", value: 0) }
        try? writeVerify("ACEN", value: 1)
        if smc.exists("CH0I") { try? writeVerify("CH0I", value: 0) }
    }

    // MARK: 应用决策

    /// 按策略结果写入硬件。返回实际生效的说明（用于状态展示）。
    @discardableResult
    func apply(limit: Int, action: ChargeAction, currentPercent: Double, pluggedIn: Bool) -> Bool {
        guard caps.chargeKind != .none, caps.chargeKind != .limited, !writeDenied else { return false }
        guard pluggedIn else {
            // 未接电源不需要任何写入；保持状态干净
            try? adapterOff(false)
            return true
        }
        let wantInhibit = (action == .inhibit)
        let wantDischarge = (action == .discharge)
        let clampedLimit = max(50, min(100, limit))

        do {
            // 1) 主动放电：关闭适配器输入（需硬件键支持）
            if wantDischarge {
                guard caps.dischargeSupported else {
                    // 无放电键：只能停充（策略层已给出 .inhibit）
                    try setChargingInhibit(true, limit: clampedLimit, percent: currentPercent)
                    return true
                }
                try adapterOff(true)
            } else {
                try adapterOff(false)
            }

            // 2) 停充 / 放弃停充
            try setChargingInhibit(wantInhibit, limit: clampedLimit, percent: currentPercent)

            // 3) 持久上限
            if smc.exists("CHWA") && caps.arch == "arm64" {
                let want = clampedLimit <= 80 ? 1 : 0
                if chwaWritten != want {
                    try writeVerify("CHWA", value: want)
                    chwaWritten = want
                }
            }
            if smc.exists("BCLM") && caps.arch != "arm64" {
                let target: Int
                if wantInhibit && !smc.exists("CH0B") {
                    // 无 CH0B 的 Intel T2 机型：用 BCLM 压到当前电量为下限来等效停充
                    target = max(50, min(clampedLimit, Int(currentPercent.rounded(.down))))
                } else {
                    target = clampedLimit
                }
                let current = Int((try? smc.readDouble("BCLM")) ?? -1)
                if current != target || lastBclmLimit != target {
                    try writeVerify("BCLM", value: target)
                    if smc.exists("BFCL") {
                        try? writeVerify("BFCL", value: max(0, target - 5))
                    }
                    // 回读校验
                    let rb = Int((try? smc.readDouble("BCLM")) ?? -1)
                    guard rb == target else { throw SMCError.invalidEncoding("BCLM 回读 \(rb) ≠ 目标 \(target)（系统可能覆盖）") }
                    lastBclmLimit = target
                }
            }
            lastError = nil
            bclmFailCount = 0
            return true
        } catch {
            if let e = error as? SMCError, case .notPrivileged = e {
                markLimited("Helper 缺少 root 权限")
            } else {
                // 单次写入失败（例如系统瞬时占用）不立刻判死：连续 3 次才降级为「受系统限制」
                bclmFailCount += 1
                lastError = "充电控制写入失败（第 \(bclmFailCount) 次）：\(error)"
                logHandler?(lastError ?? "")
                if bclmFailCount >= 3 {
                    markLimited("\(error)")
                }
            }
            return false
        }
    }

    private func setChargingInhibit(_ on: Bool, limit: Int, percent: Double) throws {
        if smc.exists("CH0B") {
            try writeVerify("CH0B", value: on ? 2 : 0)
            if smc.exists("CH0C") { try writeVerify("CH0C", value: on ? 2 : 0) }
        }
        // 无 CH0B 的情况（Intel T2）：在 apply 中由 BCLM 等效实现；这里无需操作
    }

    private func adapterOff(_ off: Bool) throws {
        if caps.arch == "arm64" {
            if smc.exists("CH0I") { try writeVerify("CH0I", value: off ? 1 : 0) }
        } else if caps.acenWritable {
            // 只有探测确认可写时才碰 ACEN；否则完全交给 BCLM（限充仍然真实生效，只是不能主动断电放电）
            try writeVerify("ACEN", value: off ? 0 : 1)
        }
    }

    // MARK: 恢复

    /// 无条件恢复：停充键清零、适配器恢复、BCLM 恢复 100（BFCL 95）、CHWA 清零。
    func restoreAll() {
        try? writeVerify("CH0B", value: 0)
        if smc.exists("CH0C") { try? writeVerify("CH0C", value: 0) }
        if caps.acenWritable { try? writeVerify("ACEN", value: 1) }
        if smc.exists("CH0I") { try? writeVerify("CH0I", value: 0) }
        if smc.exists("CHWA"), caps.probeWritable || caps.arch != "arm64" {
            try? writeVerify("CHWA", value: 0)
            chwaWritten = 0
        }
        if smc.exists("BCLM") {
            try? writeVerify("BCLM", value: 100)
            if smc.exists("BFCL") { try? writeVerify("BFCL", value: 95) }
            lastBclmLimit = 100
        }
        lastError = nil
    }
}
