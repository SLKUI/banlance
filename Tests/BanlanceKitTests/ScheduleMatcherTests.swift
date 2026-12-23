import Testing
import Foundation
@testable import BanlanceKit

@Suite("定时任务到期判定")
struct ScheduleMatcherTests {

    /// 固定 UTC 日历，避免测试机时区影响
    private var cal: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(secondsFromGMT: 0)!
        return c
    }

    private func date(_ y: Int, _ m: Int, _ d: Int, _ hh: Int, _ mm: Int) -> Date {
        var c = DateComponents()
        c.year = y; c.month = m; c.day = d; c.hour = hh; c.minute = mm; c.second = 0
        return cal.date(from: c)!
    }

    @Test("到点那一刻正常触发")
    func firesOnTime() {
        let plan = SchedulePlan(action: .setLimit, hour: 8, minute: 0, limit: 80)
        let now = date(2026, 12, 23, 8, 0).addingTimeInterval(2)
        let due = ScheduleMatcher.due(plans: [plan], now: now, calendar: cal)
        #expect(due.count == 1)
        #expect(due.first?.lateMinutes == 0)
    }

    @Test("睡眠跨过目标分钟，唤醒后补跑一次")
    func catchesUpAfterSleep() {
        let plan = SchedulePlan(action: .setLimit, hour: 8, minute: 0, limit: 80)
        let now = date(2026, 12, 23, 8, 5)
        let due = ScheduleMatcher.due(plans: [plan], now: now, calendar: cal)
        #expect(due.count == 1)
        #expect(due.first?.lateMinutes == 5)
        #expect(due.first?.occurrenceKey == "2026-12-23 08:00")
    }

    @Test("超过补跑窗口就不再补，避免白天突然执行陈年任务")
    func skipsWhenTooLate() {
        let plan = SchedulePlan(action: .setLimit, hour: 8, minute: 0, limit: 80)
        let now = date(2026, 12, 23, 9, 0)
        #expect(ScheduleMatcher.due(plans: [plan], now: now, calendar: cal).isEmpty)
    }

    @Test("同一次发生不会重复触发")
    func deduplicates() {
        var plan = SchedulePlan(action: .topUp, hour: 8, minute: 0)
        plan.lastFiredKey = "2026-12-23 08:00"
        let now = date(2026, 12, 23, 8, 3)
        #expect(ScheduleMatcher.due(plans: [plan], now: now, calendar: cal).isEmpty)
    }

    @Test("停用的计划不触发")
    func disabledNeverFires() {
        let plan = SchedulePlan(action: .topUp, hour: 8, minute: 0, enabled: false)
        let now = date(2026, 12, 23, 8, 1)
        #expect(ScheduleMatcher.due(plans: [plan], now: now, calendar: cal).isEmpty)
    }

    @Test("星期过滤：只勾周一，周二不会补跑周一的计划")
    func weekdayFilter() {
        // 2026-12-21 是周一，2026-12-22 是周二
        let plan = SchedulePlan(action: .fanQuiet, hour: 8, minute: 0, weekdays: [2])
        let tuesday = date(2026, 12, 22, 8, 5)
        #expect(ScheduleMatcher.due(plans: [plan], now: tuesday, calendar: cal).isEmpty)
        let monday = date(2026, 12, 21, 8, 5)
        #expect(ScheduleMatcher.due(plans: [plan], now: monday, calendar: cal).count == 1)
    }

    @Test("跨零点：00:00 的计划在 00:03 补跑")
    func acrossMidnight() {
        let plan = SchedulePlan(action: .setLimit, hour: 0, minute: 0, limit: 60)
        let now = date(2026, 12, 24, 0, 3)
        let due = ScheduleMatcher.due(plans: [plan], now: now, calendar: cal)
        #expect(due.first?.occurrenceKey == "2026-12-24 00:00")
    }
}
