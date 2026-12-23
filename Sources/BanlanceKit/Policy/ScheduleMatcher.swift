import Foundation

/// 定时任务的「到期判定」。
///
/// 3.0.5 及更早的实现只在「当前小时/分钟恰好等于计划时间」的那一刻触发：
/// Mac 一旦在那一分钟处于睡眠（笔记本合盖最常见），醒来后永远补不上，任务等于没设。
/// 这里改为按「最近一次本应发生的时间点」判定，允许在唤醒后补跑一个有上限的窗口。
public enum ScheduleMatcher {

    /// 补跑窗口（分钟）。醒来太晚就不再补，避免白天开机时突然执行一堆陈年任务。
    public static let defaultMaxLateMinutes = 30

    public struct Due: Equatable {
        public let index: Int
        /// "yyyy-MM-dd HH:mm"，写回 `SchedulePlan.lastFiredKey` 用于跨唤醒去重
        public let occurrenceKey: String
        public let lateMinutes: Int

        public init(index: Int, occurrenceKey: String, lateMinutes: Int) {
            self.index = index; self.occurrenceKey = occurrenceKey; self.lateMinutes = lateMinutes
        }
    }

    /// 该计划「最近一次本应发生」的时刻（不超过 now）。已停用或参数非法时返回 nil。
    public static func lastOccurrence(of plan: SchedulePlan, now: Date, calendar: Calendar = .current) -> Date? {
        guard plan.enabled else { return nil }
        let hour = min(max(plan.hour, 0), 23)
        let minute = min(max(plan.minute, 0), 59)
        guard var candidate = calendar.date(bySettingHour: hour, minute: minute, second: 0, of: now) else { return nil }
        if candidate > now {
            guard let back = calendar.date(byAdding: .day, value: -1, to: candidate) else { return nil }
            candidate = back
        }
        // 星期过滤：往回最多找 8 天，覆盖「只勾周一」这类配置
        guard !plan.weekdays.isEmpty else { return candidate }
        for _ in 0..<8 {
            let weekday = calendar.component(.weekday, from: candidate)
            if plan.weekdays.contains(weekday) { return candidate }
            guard let back = calendar.date(byAdding: .day, value: -1, to: candidate) else { return nil }
            candidate = back
        }
        return nil
    }

    /// 在 `now` 这一刻应触发的计划。`maxLateMinutes` 之外的视为过期，不再补跑。
    public static func due(plans: [SchedulePlan],
                           now: Date,
                           calendar: Calendar = .current,
                           maxLateMinutes: Int = defaultMaxLateMinutes) -> [Due] {
        var out: [Due] = []
        for (index, plan) in plans.enumerated() {
            guard let occurrence = lastOccurrence(of: plan, now: now, calendar: calendar) else { continue }
            let late = Int(now.timeIntervalSince(occurrence) / 60)
            guard late >= 0, late <= maxLateMinutes else { continue }
            let key = key(for: occurrence, calendar: calendar)
            guard plan.lastFiredKey != key else { continue }
            out.append(Due(index: index, occurrenceKey: key, lateMinutes: late))
        }
        return out
    }

    public static func key(for date: Date, calendar: Calendar = .current) -> String {
        let c = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: date)
        return String(format: "%04d-%02d-%02d %02d:%02d",
                      c.year ?? 0, c.month ?? 0, c.day ?? 0, c.hour ?? 0, c.minute ?? 0)
    }
}
