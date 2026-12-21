import Testing
import Foundation
@testable import BanlanceKit

// 说明：本机仅有 Command Line Tools（无 Xcode.app），未附带 XCTest.framework；
// 因此单元测试使用 Swift 6 工具链自带的 Swift Testing（`swift test` 可直接运行）。

private func expectFailure<T>(_ r: Result<T, HelperValidation.ValidationError>, _ message: String = #function,
                              sourceLocation: SourceLocation = #_sourceLocation) {
    if case .success = r {
        Issue.record("期望校验失败，但通过了：\(message)", sourceLocation: sourceLocation)
    }
}

private func expectSuccess<T>(_ r: Result<T, HelperValidation.ValidationError>, _ message: String = #function,
                              sourceLocation: SourceLocation = #_sourceLocation) {
    if case .failure(let e) = r {
        Issue.record("期望校验通过，但失败：\(message) — \(e.message)", sourceLocation: sourceLocation)
    }
}

@Suite("SMC 编解码")
struct SMCCodecTests {

    @Test("整数类型 decode/encode")
    func integers() {
        #expect(SMCCodec.decode(type: "ui8 ", bytes: [0x4C]) == 76)
        #expect(SMCCodec.encode(type: "ui8 ", value: 80, size: 1) == [80])
        #expect(SMCCodec.encode(type: "ui8 ", value: 300, size: 1) == nil)
        #expect(SMCCodec.decode(type: "flag", bytes: [1]) == 1)
        #expect(SMCCodec.decode(type: "flag", bytes: [0]) == 0)
        #expect(SMCCodec.decode(type: "ui16", bytes: [0x01, 0x2C]) == 300)
        #expect(SMCCodec.decode(type: "ui32", bytes: [0x00, 0x01, 0x00, 0x00]) == 65536)
        #expect(SMCCodec.decode(type: "si8 ", bytes: [0xFF]) == -1)
        #expect(SMCCodec.decode(type: "si16", bytes: [0xFF, 0xFE]) == -2)
    }

    @Test("定点与浮点类型")
    func fixedAndFloat() throws {
        // sp78：带符号 8.8 定点，0x1E64 = 7780 / 256 = 30.390625
        let sp = try #require(SMCCodec.decode(type: "sp78", bytes: [0x1E, 0x64]))
        #expect(abs(sp - 30.390625) < 0.0001)
        // fpe2：5000 RPM => 5000*4 = 20000 = 0x4E20
        #expect(SMCCodec.decode(type: "fpe2", bytes: [0x4E, 0x20]) == 5000)
        // fpe2 编码 5616 => 22464 = 0x57C0
        #expect(SMCCodec.encode(type: "fpe2", value: 5616, size: 2) == [0x57, 0xC0])
        // flt：小端 IEEE-754，5616.0f = 0x45AF8000
        let flt = try #require(SMCCodec.decode(type: "flt ", bytes: [0x00, 0x80, 0xAF, 0x45]))
        #expect(abs(flt - 5616.0) < 0.01)
        // ch8* 字符串类型不当作数字
        #expect(SMCCodec.decode(type: "ch8*", bytes: [0x41, 0x42]) == nil)
        // 字节数不足返回 nil，不越界
        #expect(SMCCodec.decode(type: "sp78", bytes: [0x1E]) == nil)
        #expect(SMCCodec.decode(type: "flt ", bytes: [0x00, 0x00]) == nil)
    }

    @Test("编码再解码往返一致")
    func roundTrip() throws {
        for v in [0.0, 1.0, 50.0, 76.0, 80.0, 100.0] {
            let b = try #require(SMCCodec.encode(type: "ui8 ", value: v, size: 1))
            #expect(SMCCodec.decode(type: "ui8 ", bytes: b) == v)
        }
        for v in [30.0, 40.0, 65.0] {
            let b = try #require(SMCCodec.encode(type: "flt ", value: v, size: 4))
            let d = try #require(SMCCodec.decode(type: "flt ", bytes: b))
            #expect(abs(d - v) < 0.0001)
        }
        for v in [1836.0, 4000.0, 5616.0] {
            let b = try #require(SMCCodec.encode(type: "fpe2", value: v, size: 2))
            let d = try #require(SMCCodec.decode(type: "fpe2", bytes: b))
            #expect(abs(d - v) <= 0.25)
        }
    }
}

@Suite("风扇曲线与安全兜底")
struct FanPolicyTests {

    @Test("分段线性插值")
    func interpolation() {
        let p = FanPreset.balanced
        #expect(p.percent(at: 0) == 0)
        #expect(p.percent(at: 35) == 0)
        #expect(abs(p.percent(at: 50) - 25) < 0.0001)
        #expect(abs(p.percent(at: 57.5) - 37.5) < 0.0001)
        #expect(abs(p.percent(at: 65) - 50) < 0.0001)
        #expect(abs(p.percent(at: 90) - 95) < 0.0001)
        #expect(p.percent(at: 100) == 100)
        #expect(p.percent(at: 150) == 100)
        // 节点乱序输入也应按温度排序插值
        var shuffled = p
        shuffled.points.reverse()
        #expect(abs(shuffled.percent(at: 57.5) - 37.5) < 0.0001)
        // 无节点时返回 0，不崩溃
        #expect(FanPreset(name: "空", mode: .custom, points: []).percent(at: 60) == 0)
    }

    @Test("sanitized 排序 / 夹紧 / 去重 / 保底")
    func sanitized() {
        let dirty = FanPreset(name: "dirty", mode: .custom, points: [
            CurvePoint(temp: 120, percent: 140),
            CurvePoint(temp: 10, percent: -20),
            CurvePoint(temp: 60, percent: 50),
            CurvePoint(temp: 60.4, percent: 55),   // 与 60 相隔 <1°C 会被去重
            CurvePoint(temp: 80, percent: 80),
        ])
        let s = dirty.sanitized()
        #expect(s.points.map(\.temp) == [20, 60.4, 80, 110])
        #expect(s.points.first?.percent == 0)
        #expect(s.points.last?.percent == 100)
        #expect(s.points[1].percent == 55)
        #expect(s.points == s.points.sorted { $0.temp < $1.temp })
        // 少于 2 个节点时给出安全默认曲线
        let single = FanPreset(name: "one", mode: .custom, points: [CurvePoint(temp: 50, percent: 50)]).sanitized()
        #expect(single.points.count == 2)
        // 超过 12 个节点只保留前 12 个
        let many = FanPreset(name: "many", mode: .custom,
                             points: (0..<20).map { CurvePoint(temp: 20 + Double($0) * 3, percent: Double($0) * 5) }).sanitized()
        #expect(many.points.count == 12)
    }

    @Test("安全红线：95°C 全速、85°C 以上 ≥70%、温度读不到回落自动")
    func safetyClamp() {
        #expect(FanSafety.clamp(percent: 0, cpuTemp: 95) == 100)
        #expect(FanSafety.clamp(percent: 12, cpuTemp: 101) == 100)
        #expect(FanSafety.clamp(percent: 20, cpuTemp: 85) == 70)
        #expect(FanSafety.clamp(percent: 20, cpuTemp: 90) == 70)
        #expect(FanSafety.clamp(percent: 88, cpuTemp: 90) == 88)
        #expect(FanSafety.clamp(percent: 20, cpuTemp: 84.9) == 20)
        #expect(FanSafety.clamp(percent: 50, cpuTemp: nil) == nil)
        #expect(FanSafety.clamp(percent: 50, cpuTemp: .nan) == nil)
        #expect(FanSafety.clamp(percent: 50, cpuTemp: 200) == nil)
        #expect(FanSafety.clamp(percent: -5, cpuTemp: 50) == 0)
        #expect(FanSafety.clamp(percent: 250, cpuTemp: 50) == 100)
    }

    @Test("目标转速映射并夹在 [min, max]")
    func targetRPM() {
        let mn = 1836.0, mx = 5616.0
        let lo = FanSafety.targetRPM(percent: 0, min: mn, max: mx)
        let hi = FanSafety.targetRPM(percent: 100, min: mn, max: mx)
        let mid = FanSafety.targetRPM(percent: 50, min: mn, max: mx)
        #expect(lo >= mn && lo <= mn + 10)
        #expect(hi <= mx && hi >= mx - 10)
        #expect(mid > lo && mid < hi)
        // 结果按 10 RPM 取整
        #expect(Int(mid) % 10 == 0)
        // 100% 时向上取整不得突破 max
        #expect(FanSafety.targetRPM(percent: 100, min: 1000, max: 5555) <= 5555)
        #expect(FanSafety.targetRPM(percent: 50, min: 5000, max: 4000) == 0)
    }

    @Test("紧急阈值判断")
    func emergency() {
        #expect(FanSafety.isEmergency(cpuTemp: 95))
        #expect(FanSafety.isEmergency(cpuTemp: 99.9))
        #expect(!FanSafety.isEmergency(cpuTemp: 94.9))
        #expect(!FanSafety.isEmergency(cpuTemp: nil))
    }
}

@Suite("充电策略状态机")
struct ChargeGovernorTests {

    private func input(_ mutate: (inout ChargeInput) -> Void = { _ in }) -> ChargeInput {
        var i = ChargeInput(percent: 60, pluggedIn: true, batteryTemp: 30, limit: 80)
        mutate(&i)
        return i
    }

    @Test("未插电 / 无电池 / 无控制能力")
    func basics() {
        #expect(ChargeGovernor.evaluate(input { $0.batteryPresent = false }).reason == .noBattery)
        #expect(ChargeGovernor.evaluate(input { $0.pluggedIn = false }).reason == .unplugged)
        #expect(ChargeGovernor.evaluate(input { $0.controlSupported = false }) == ChargeDecision(.unsupported, .limited))
        #expect(ChargeGovernor.evaluate(input()) == ChargeDecision(.allow, .normal))
    }

    @Test("上限与航行区间")
    func limitAndSailing() {
        #expect(ChargeGovernor.evaluate(input { $0.percent = 76.9 }).action == .allow)
        #expect(ChargeGovernor.evaluate(input { $0.percent = 76.9 }).reason == .normal)
        #expect(ChargeGovernor.evaluate(input { $0.percent = 78 }).reason == .sailing)
        #expect(ChargeGovernor.evaluate(input { $0.percent = 78 }).action == .inhibit)
        #expect(ChargeGovernor.evaluate(input { $0.percent = 79.6 }).action == .inhibit)
        #expect(ChargeGovernor.evaluate(input { $0.percent = 78; $0.sailingEnabled = false }).action == .allow)
        #expect(ChargeGovernor.evaluate(input { $0.percent = 79.6; $0.sailingEnabled = false }).reason == .atLimit)
        // 上限越界被夹紧到 50...100
        #expect(ChargeGovernor.evaluate(input { $0.limit = 20; $0.percent = 60 }).action == .inhibit)
        #expect(ChargeGovernor.evaluate(input { $0.limit = 120; $0.percent = 90 }).action == .allow)
    }

    @Test("临时充满：充满后停止并自动清除标记")
    func topUp() {
        let a = ChargeGovernor.evaluate(input { $0.percent = 60; $0.topUpActive = true; $0.limit = 80 })
        #expect(a == ChargeDecision(.allow, .topUp))
        let b = ChargeGovernor.evaluate(input { $0.percent = 99.6; $0.topUpActive = true; $0.limit = 80 })
        #expect(b.action == .inhibit)
        #expect(b.reason == .topUpDone)
        #expect(b.clearTopUp)
    }

    @Test("主动放电：支持时放电，不支持时仅停充")
    func discharge() {
        let d = ChargeGovernor.evaluate(input { $0.percent = 90; $0.dischargeRequested = true; $0.dischargeSupported = true })
        #expect(d.action == .discharge)
        #expect(d.reason == .discharging)
        let un = ChargeGovernor.evaluate(input { $0.percent = 90; $0.dischargeRequested = true; $0.dischargeSupported = false })
        #expect(un.action == .inhibit)
        #expect(un.reason == .discharging)
        let done = ChargeGovernor.evaluate(input { $0.percent = 80.2; $0.dischargeRequested = true; $0.dischargeSupported = true })
        #expect(done.action != .discharge)
    }

    @Test("过热保护 2°C 滞回与锁存")
    func overheat() {
        #expect(ChargeGovernor.evaluate(input { $0.batteryTemp = 40; $0.overheatThreshold = 40 }).reason == .overheat)
        #expect(ChargeGovernor.evaluate(input { $0.batteryTemp = 39; $0.overheatThreshold = 40 }, overheatLatched: true).reason == .overheat)
        let r = ChargeGovernor.evaluate(input { $0.batteryTemp = 38; $0.overheatThreshold = 40 }, overheatLatched: true)
        #expect(r.action == .allow)
        #expect(r.reason == .overheatRecover)

        var gov = ChargeGovernor()
        #expect(gov.decide(input { $0.batteryTemp = 41 }).reason == .overheat)
        #expect(gov.decide(input { $0.batteryTemp = 39 }).reason == .overheat)
        #expect(gov.decide(input { $0.batteryTemp = 38.5; $0.percent = 78 }).reason == .overheat)
        #expect(gov.decide(input { $0.batteryTemp = 37.9; $0.percent = 60 }).reason == .overheatRecover)
        #expect(gov.decide(input { $0.batteryTemp = 30; $0.percent = 78 }).reason == .sailing)
        #expect(gov.decide(input { $0.batteryTemp = 30; $0.percent = 60 }).reason == .normal)
        #expect(ChargeGovernor.evaluate(input { $0.batteryTemp = 55; $0.overheatEnabled = false; $0.percent = 50 }).action == .allow)
    }

    @Test("校准流程，且安全保护（过热）优先于校准步骤")
    func calibration() {
        func cal(_ step: CalibrationStep, discharge: Bool = false, temp: Double = 30) -> ChargeDecision {
            ChargeGovernor.evaluate(ChargeInput(percent: 50, pluggedIn: true, batteryTemp: temp, limit: 80,
                                                overheatEnabled: true, overheatThreshold: 40,
                                                dischargeSupported: discharge, calibrationStep: step))
        }
        #expect(cal(.chargeFull).action == .allow)
        #expect(cal(.restFull).action == .inhibit)
        #expect(cal(.dischargeEmpty, discharge: true).action == .discharge)
        #expect(cal(.dischargeEmpty, discharge: false).action == .inhibit)
        #expect(cal(.restEmpty).action == .inhibit)
        #expect(cal(.chargeBack).action == .allow)
        #expect(cal(.done).action == .allow)
        #expect(cal(.chargeFull, temp: 45).reason == .overheat)
        #expect(cal(.chargeFull, temp: 45).action == .inhibit)
    }
}

@Suite("Helper 白名单与参数校验")
struct HelperValidationTests {

    private func req(_ cmd: String) -> HelperRequest { HelperRequest(token: "t", command: cmd) }

    @Test("命令白名单")
    func whitelist() {
        expectFailure(HelperValidation.validate(req("rm -rf")))
        expectFailure(HelperValidation.validate(req("setFanRaw")))
        for ok in ["snapshot", "ping", "heartbeat", "restoreAll", "quitApp"] {
            expectSuccess(HelperValidation.validate(req(ok)), ok)
        }
    }

    @Test("充电上限 50...100")
    func setLimitRange() {
        var r = req("setLimit"); r.limit = 49
        expectFailure(HelperValidation.validate(r))
        r.limit = 101
        expectFailure(HelperValidation.validate(r))
        r.limit = 50
        expectSuccess(HelperValidation.validate(r))
        r.limit = 100
        expectSuccess(HelperValidation.validate(r))
        r.limit = nil
        expectFailure(HelperValidation.validate(r))
    }

    @Test("过热阈值 30...65 且拒绝 NaN")
    func overheatRange() {
        var r = req("setOverheat"); r.enabled = true; r.threshold = 29.9
        expectFailure(HelperValidation.validate(r))
        r.threshold = 65.1
        expectFailure(HelperValidation.validate(r))
        r.threshold = 40
        expectSuccess(HelperValidation.validate(r))
        r.threshold = .nan
        expectFailure(HelperValidation.validate(r))
        r.threshold = nil; r.enabled = nil
        expectFailure(HelperValidation.validate(r))
    }

    @Test("风扇曲线：节点数 2–12、范围、相邻温差 ≥1°C、名称长度")
    func fanCurve() {
        var r = req("setFanCurve")
        r.points = [CurvePoint(temp: 50, percent: 30)]
        expectFailure(HelperValidation.validate(r))
        r.points = (0..<13).map { CurvePoint(temp: 20 + Double($0) * 5, percent: 50) }
        expectFailure(HelperValidation.validate(r))
        r.points = [CurvePoint(temp: 19, percent: 50), CurvePoint(temp: 80, percent: 90)]
        expectFailure(HelperValidation.validate(r))
        r.points = [CurvePoint(temp: 50, percent: 101), CurvePoint(temp: 80, percent: 90)]
        expectFailure(HelperValidation.validate(r))
        r.points = [CurvePoint(temp: 50, percent: 50), CurvePoint(temp: 50.5, percent: 60)]
        expectFailure(HelperValidation.validate(r))
        r.points = [CurvePoint(temp: 50, percent: 30), CurvePoint(temp: 80, percent: 90)]
        r.presetName = String(repeating: "长", count: 25)
        expectFailure(HelperValidation.validate(r))
        r.presetName = "游戏模式"
        expectSuccess(HelperValidation.validate(r))
    }

    @Test("风扇模式与温度源键注入防护")
    func fanModeAndTempSource() {
        var r = req("setFanMode"); r.mode = "turbo"
        expectFailure(HelperValidation.validate(r))
        r.mode = "quiet"
        expectSuccess(HelperValidation.validate(r))
        r.mode = "custom"
        expectSuccess(HelperValidation.validate(r))

        var t = req("setTempSource"); t.key = "auto"
        if case .success(let p) = HelperValidation.validate(t) { #expect(p.key == nil) } else { Issue.record("auto 应通过") }
        t.key = "TC0P"
        expectSuccess(HelperValidation.validate(t))
        t.key = "TC0P; rm -rf /"
        expectFailure(HelperValidation.validate(t))
        t.key = "XXXX"
        expectFailure(HelperValidation.validate(t))
        t.key = nil
        expectFailure(HelperValidation.validate(t))
    }

    @Test("校准动作白名单")
    func calibrationAction() {
        var r = req("calibrate"); r.action = "reset"
        expectFailure(HelperValidation.validate(r))
        for a in ["start", "cancel", "next"] {
            r.action = a
            expectSuccess(HelperValidation.validate(r), a)
        }
    }

    @Test("定时任务：时间、星期、上限范围")
    func schedule() {
        var r = req("saveSchedule")
        var p = SchedulePlan(action: .setLimit, hour: 9, minute: 0, weekdays: [1, 2, 7], limit: 80)
        r.schedule = p
        expectSuccess(HelperValidation.validate(r))
        p.hour = 24
        r.schedule = p
        expectFailure(HelperValidation.validate(r))
        p.hour = 9; p.minute = 60
        r.schedule = p
        expectFailure(HelperValidation.validate(r))
        p.minute = 0; p.weekdays = [0, 8]
        r.schedule = p
        expectFailure(HelperValidation.validate(r))
        p.weekdays = []; p.limit = 49
        r.schedule = p
        expectFailure(HelperValidation.validate(r))
        r.schedule = nil
        expectFailure(HelperValidation.validate(r))
        expectFailure(HelperValidation.validate(req("deleteSchedule")))
    }

    @Test("协议 JSON 往返与缺失可选字段兼容")
    func codable() throws {
        var req = HelperRequest(token: "tok", command: "setFanCurve")
        req.points = [CurvePoint(temp: 50, percent: 25), CurvePoint(temp: 85, percent: 90)]
        req.presetName = "均衡·改"
        let data = try JSONEncoder().encode(req)
        let back = try JSONDecoder().decode(HelperRequest.self, from: data)
        #expect(back.command == "setFanCurve")
        #expect(back.points?.count == 2)
        #expect(back.presetName == "均衡·改")
        let json = #"{"token":"t","command":"snapshot"}"#
        let r2 = try JSONDecoder().decode(HelperRequest.self, from: Data(json.utf8))
        #expect(r2.command == "snapshot")
        #expect(r2.schedule == nil)
    }
}

@Suite("支撑模块")
struct SupportTests {

    @Test("top 输出解析：只取最后一次采样")
    func parseTop() {
        let top = """
Processes: 500 total, 2 running, 498 sleeping, 3000 threads
PID    COMMAND      %CPU
100    WindowServer 12.5
200    Safari       8.0

Processes: 500 total, 2 running, 498 sleeping, 3000 threads
PID    COMMAND      %CPU
101    WindowServer 15.5
201    Safari Web Content 22.0
202    Safari        3.0
203    kernel_task   4.5
"""
        let parsed = PowerAppSampler.parseTop(top)
        #expect(parsed.count == 4)
        #expect(parsed.map(\.pid) == [101, 201, 202, 203])
        #expect(parsed[1].command == "Safari Web Content")
        #expect(parsed[1].cpu == 22.0)
        #expect(parsed[3].cpu == 4.5)
        #expect(PowerAppSampler.parseTop("").isEmpty)
        #expect(PowerAppSampler.parseTop("garbage line without header").isEmpty)
    }

    @Test("版本号比较")
    func versionCompare() {
        #expect(UpdateChecker.compare("1.0.0", "1.0.0") == 0)
        #expect(UpdateChecker.compare("1.0.1", "1.0.0") == 1)
        #expect(UpdateChecker.compare("1.0.0", "1.0.1") == -1)
        #expect(UpdateChecker.compare("1.10.0", "1.9.9") == 1)
        #expect(UpdateChecker.compare("2.0", "2.0.0") == 0)
        #expect(UpdateChecker.compare("1.0.0", "1.0.0.1") == -1)
    }

    @Test("未配置更新源时如实返回 notConfigured")
    func notConfiguredCheck() {
        if UpdateChecker.feedURL() == nil {
            #expect(UpdateChecker.check(currentVersion: "1.0.0") == .notConfigured)
        }
    }

    @Test("本机数据目录位于用户 Home 下")
    func appPaths() {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        #expect(AppPaths.appSupport.path.hasPrefix(home))
        #expect(AppPaths.appLog.path.hasPrefix(home))
        #expect(AppPaths.appSupport.path.contains("Application Support/Banlance"))
        #expect(AppPaths.appLog.path.contains("Logs/Banlance"))
    }
}
