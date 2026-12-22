import Foundation
import SwiftUI
import BanlanceKit

/// 赞助者名单：从打包内置的 SPONSORS.md 读取（离线可用，只读）
struct Sponsor: Identifiable, Hashable {
    var id: String { "\(name)-\(via)-\(date)" }
    let name: String
    let via: String
    let date: String
    /// 是否为匿名支持者
    var isAnonymous: Bool {
        let lower = name.lowercased()
        return lower.contains("匿名") || lower.contains("anonymous") || name.trimmingCharacters(in: .whitespaces).isEmpty
    }
}

enum Sponsors {
    /// 解析 Markdown 表格：| 昵称 | 平台 | 日期 |
    static func parse(_ markdown: String) -> [Sponsor] {
        var out: [Sponsor] = []
        for line in markdown.split(separator: "\n", omittingEmptySubsequences: false) {
            let t = line.trimmingCharacters(in: .whitespaces)
            guard t.hasPrefix("|") else { continue }
            let cells = t.split(separator: "|", omittingEmptySubsequences: false)
                .map { $0.trimmingCharacters(in: .whitespaces) }
                .filter { !$0.isEmpty }
            // 表头与分隔行跳过（表头形如「昵称 / Name」「渠道 / Via」「时间 / Date」）
            if cells.count < 2 { continue }
            let joined = cells.joined(separator: " ")
            if joined.contains("昵称") || joined.contains("Name") || joined.contains("渠道")
                || joined.contains("Via") || joined.contains("时间") || joined.contains("Date")
                || joined.contains("---") { continue }
            func clean(_ s: String) -> String {
                s.replacingOccurrences(of: "**", with: "")
                 .replacingOccurrences(of: "`", with: "")
                 .trimmingCharacters(in: .whitespaces)
            }
            let name = clean(cells[0])
            let via = cells.count > 1 ? clean(cells[1]) : ""
            let date = cells.count > 2 ? clean(cells[2]) : ""
            guard !name.isEmpty else { continue }
            out.append(Sponsor(name: name, via: via, date: date))
        }
        return out
    }

    static func load() -> [Sponsor] {
        guard let url = Bundle.main.url(forResource: "SPONSORS", withExtension: "md"),
              let text = try? String(contentsOf: url, encoding: .utf8) else { return [] }
        return parse(text)
    }
}

/// 赞赏文案（中英双版，随界面语言切换）
enum SponsorCopy {
    static var thanksZh: String {
        "这个软件免费、不打扰。如果它帮你避免了电池鼓包和风扇噪音，欢迎请我喝一杯咖啡——就一杯，不推销。我会把它花在修 Bug 上。"
    }

    static var supportTitle: String { L10n.isEnglish ? "❤️ Support this project" : "❤️ 支持这个项目" }

    static var lines: [String] {
        if L10n.isEnglish {
            return [
                "Maintained in the developer's spare time.",
                "Current status:",
                "• The project finally runs. It burned through 63.78 million tokens, and a few strands of hair staged a voluntary retreat. 😿",
                "• Finished a bucket of instant noodles, plus a sausage and a braised egg, as a reward. 🍜",
                "• The developer is way too excited about everyone's feedback to sleep. 😝",
                "If this software helped you out, consider buying me a bucket of instant noodles — or a coffee.",
                "Bugs don't fix themselves, but instant noodles can. 🤓",
            ]
        }
        return [
            "本项目由作者在业余时间维护。",
            "目前进度：",
            "• 项目终于跑通了，消耗了 6378 万 token，部分头发自愿撤离了阵地。😿",
            "• 吃掉了一桶泡面，还加了一根肠和一个卤蛋，奖励自己。🍜",
            "• 作者正因为期待大家的反馈，兴奋得睡不着觉。😝",
            "如果这个软件帮到了你，欢迎请我吃桶泡面，或者喝杯咖啡。",
            "毕竟 Bug 不会自己消失，但泡面可以。🤓",
        ]
    }

    static var cnHint: String {
        L10n.isEnglish
            ? "• 🇨🇳 WeChat / Alipay — voluntary, any amount"
            : "• 🇨🇳 微信 / 支付宝（自愿，金额随意）"
    }
    static var globalHint: String {
        L10n.isEnglish
            ? "• 🌍 Ko-fi / PayPal — coming soon, voluntary, any amount"
            : "• 🌍 海外：Ko-fi / PayPal（即将开放，自愿，金额随意）"
    }
    static var noPressure: String {
        L10n.isEnglish
            ? "No pressure. Stars, issues, and PRs are also welcome. I'll read them while eating my noodles."
            : "不打赏也完全没关系：Star、Issue、PR 都欢迎，我会边吃泡面边看。"
    }
}
