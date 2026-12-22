import SwiftUI
import AppKit
import BanlanceKit

struct AboutView: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        ScrollPage {
            brandCard
            HStack(alignment: .top, spacing: 18) {
                AuthorCard()
                VStack(spacing: 18) {
                    UpdateCard()
                    RuntimeCard()
                }
                .frame(width: 360)
            }
            helpCard
            SponsorsCard()
            licenseCard
        }
    }

    private var brandCard: some View {
        HStack(spacing: 20) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable().interpolation(.high)
                .frame(width: 92, height: 92)
                .shadow(color: .black.opacity(0.45), radius: 14, y: 8)
            VStack(alignment: .leading, spacing: 7) {
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text(L("衡 Banlance")).font(.bText(30, .bold)).foregroundStyle(Color.bText)
                    Text(Lf("版本 %@（Build %@）", model.version, model.build))
                        .font(.bNum(12, .medium)).foregroundStyle(Color.bText2)
                        .padding(.horizontal, 9).padding(.vertical, 4)
                        .background(Color.bOverlay(0.07), in: Capsule())
                }
                Text(L("电池充电管理与风扇散热控制，一个软件管好一台长期插电的 MacBook。"))
                    .font(.bText(13)).foregroundStyle(Color.bText2)
                HStack(spacing: 8) {
                    Pill(text: L("全部功能免费"), color: .bGreen, icon: "checkmark.seal.fill")
                    Pill(text: L("无订阅"), color: .bBlue, icon: "xmark.circle.fill")
                    Pill(text: L("无内购"), color: .bPurple, icon: "bag.fill")
                    Pill(text: L("数据仅存本机"), color: .bAmber, icon: "lock.fill")
                }
                HStack(spacing: 8) {
                    Button {
                        openWindow(id: "about")
                        NSApp.activate(ignoringOtherApps: true)
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "info.circle.fill")
                            Text(L("关于窗口"))
                        }
                    }
                    .buttonStyle(CapsuleButtonStyle(tint: .bOrange, filled: false, compact: true))
                    Text(L("以独立小窗展示头像、版本与赞助入口"))
                        .font(.bText(10.5)).foregroundStyle(Color.bText3)
                }
            }
            Spacer()
        }
        .card(padding: 24)
    }

    private var helpCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            CardTitle(L("使用说明与帮助"), subtitle: L("使用说明 · 常见问题 · 机型支持表 · 卸载与恢复默认"), icon: "books.vertical.fill", tint: .bTeal)
            VStack(spacing: 8) {
                ForEach(HelpContent.sections) { sec in
                    HelpDisclosure(section: sec)
                }
            }
        }
        .card()
    }

    private var licenseCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            CardTitle(L("开源许可与致敬"), subtitle: L("本项目为自研实现，未复制任何对标软件的源码、图标、文案或商标"), icon: "doc.text.fill", tint: .bText2) {
                Button(L("查看第三方声明")) {
                    openTextFile(named: "THIRD_PARTY_NOTICES")
                }
                .buttonStyle(CapsuleButtonStyle(tint: .bText2, filled: false, compact: true))
            }
            Text(L("衡 Banlance 以 MIT 许可证发布。以下开源项目仅用于核对硬件键语义、系统版本差异与交互事实，完整许可见 THIRD_PARTY_NOTICES.md："))
                .font(.bText(11.5)).foregroundStyle(Color.bText3).fixedSize(horizontal: false, vertical: true)
            VStack(spacing: 6) {
                ForEach(LicenseInfo.entries) { e in
                    HStack(alignment: .top, spacing: 10) {
                        Text(e.name).font(.bNum(12, .semibold)).foregroundStyle(Color.bText).frame(width: 168, alignment: .leading)
                        Text(e.license).font(.bText(11, .medium)).foregroundStyle(Color.bTeal).frame(width: 108, alignment: .leading)
                        Text(e.note).font(.bText(11)).foregroundStyle(Color.bText3).frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .padding(.horizontal, 12).padding(.vertical, 7)
                    .background(Color.bOverlay(0.03), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                }
                ForEach(LicenseInfo.projectNotices) { e in
                    HStack(alignment: .top, spacing: 10) {
                        Text(e.name).font(.bNum(12, .semibold)).foregroundStyle(Color.bText).frame(width: 168, alignment: .leading)
                        Text(e.license).font(.bText(11, .medium)).foregroundStyle(Color.bTeal).frame(width: 108, alignment: .leading)
                        Text(e.note).font(.bText(11)).foregroundStyle(Color.bText3).frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .padding(.horizontal, 12).padding(.vertical, 7)
                    .background(Color.bOverlay(0.03), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                }
            }
        }
        .card()
    }

    private func openTextFile(named name: String) {
        if let url = Bundle.main.url(forResource: name, withExtension: "md") {
            NSWorkspace.shared.open(url)
        } else {
            model.showToast("未找到 \(name).md（仅打包版内嵌）", error: true)
        }
    }
}

// MARK: - 作者信息（软件内自管理）

/// 赞赏与作者渠道（只读常量，用户不可修改）
enum AuthorChannels {
    /// 上线前填入 Ko-fi 主页地址，例如 https://ko-fi.com/yuanliu
    static let kofiURL = ""
    /// 内置默认主页（author.json 里对应字段为空时使用，保证老用户也能看到入口）
    static let threadsURL = "https://www.threads.com/@badger.856855?invite=0"
    static let redditURL = "https://www.reddit.com/u/yuan_01/s/6iwhrfQhZm"
    static let xURL = "https://x.com/jacks95036?s=11"
    static let githubURL = "https://github.com/SLKUI"
    static let xhsURL = "https://xhslink.com/o/AYgjFNm3k1Y"
    static let biliURL = "https://b23.tv/QfgzN8H"
}

private struct AuthorCard: View {
    @EnvironmentObject var model: AppModel
    @State private var qrSheet: SponsorQR?
    @State private var showLetter = true

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            CardTitle(L("作者与赞赏"),
                      subtitle: L("作者资料为内置只读信息，不可编辑"),
                      icon: "person.crop.circle.fill", tint: .bOrange)
            display
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .card()
    }

    private var display: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .center, spacing: 14) {
                ZStack {
                    if let img = bundledAvatar {
                        Image(nsImage: img).resizable().interpolation(.high).scaledToFill()
                            .frame(width: 56, height: 56)
                            .clipShape(Circle())
                            .overlay(Circle().strokeBorder(Color.bOverlay(0.14), lineWidth: 1))
                    } else {
                        Circle().fill(LinearGradient(colors: [.bOrange, .bPurple], startPoint: .topLeading, endPoint: .bottomTrailing))
                            .frame(width: 52, height: 52)
                        Text(String(model.author.name.prefix(1))).font(.bText(22, .bold)).foregroundStyle(.white)
                    }
                }
                VStack(alignment: .leading, spacing: 3) {
                    Text(model.author.name).font(.bText(20, .bold)).foregroundStyle(Color.bText)
                    Text(L("衡 Banlance 作者")).font(.bText(11)).foregroundStyle(Color.bText3)
                }
                Spacer()
                if !model.author.wechat.isEmpty {
                    Pill(text: L("微信 ") + model.author.wechat, color: .bGreen, icon: "message.fill")
                }
            }

            Text(model.authorBio)
                .font(.bText(12.5))
                .foregroundStyle(Color.bText2)
                .lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)

            if !authorLinks.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text(L("关注作者："))
                        .font(.bText(11.5, .medium))
                        .foregroundStyle(Color.bText3)
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 104, maximum: 200), spacing: 9, alignment: .leading)],
                              alignment: .leading, spacing: 9) {
                        ForEach(authorLinks, id: \.self) { link in
                            Button { NSWorkspace.shared.open(link) } label: {
                                HStack(spacing: 6) {
                                    Image(systemName: linkIcon(link))
                                    Text(linkTitle(link)).lineLimit(1).fixedSize()
                                }
                                .fixedSize()
                            }
                            .buttonStyle(CapsuleButtonStyle(tint: .bOrange, filled: false, compact: true))
                        }
                    }
                }
            }

            if !model.author.thanksNote.isEmpty {
                HStack(alignment: .top, spacing: 9) {
                    Image(systemName: "cup.and.saucer.fill").font(.system(size: 12)).foregroundStyle(Color.bAmber)
                    Text(L10n.isEnglish ? model.author.thanksNote : SponsorCopy.thanksZh)
                        .font(.bText(12)).foregroundStyle(Color.bText2)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.bOverlay(0.04), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
            }

            supportLetter
            HStack(alignment: .top, spacing: 26) {
                overseasGroup
                domesticGroup
                Spacer(minLength: 0)
            }
            Text(SponsorCopy.noPressure)
                .font(.bText(11.5)).foregroundStyle(Color.bText3)
                .fixedSize(horizontal: false, vertical: true)

            sectionHeader(L("找到我"), note: L("交流群、问题反馈都在这"))
            HStack(alignment: .top, spacing: 14) {
                qrTile(kind: "wechat", title: L("加我微信"), hint: L("个人二维码"))
                qrTile(kind: "group", title: L("进交流群"), hint: L("群聊二维码"))
                Spacer()
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 2)
        .sheet(item: $qrSheet) { q in
            SponsorQRSheet(kind: q.kind, title: q.title, model: model)
        }
    }

    // MARK: - 支持项目

    private var supportLetter: some View {
        VStack(alignment: .leading, spacing: 9) {
            Text(SponsorCopy.supportTitle)
                .font(.bText(14, .bold)).foregroundStyle(Color.bText)
            VStack(alignment: .leading, spacing: 4) {
                ForEach(SponsorCopy.lines, id: \.self) { line in
                    Text(line).font(.bText(11.5)).foregroundStyle(Color.bText2)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            HStack(spacing: 14) {
                Text(SponsorCopy.globalHint).font(.bText(11)).foregroundStyle(Color.bText3)
                Text(SponsorCopy.cnHint).font(.bText(11)).foregroundStyle(Color.bText3)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.bOverlay(0.04), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
    }

    private var overseasGroup: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(L("海外 / Global")).font(.bText(10.5, .semibold)).foregroundStyle(Color.bText3)
            supportButton(icon: "cup.and.saucer.fill", title: L("Support on Ko-fi"),
                          tint: Color(red: 0.96, green: 0.30, blue: 0.40),
                          enabled: !AuthorChannels.kofiURL.isEmpty) {
                guard let u = URL(string: AuthorChannels.kofiURL) else { return }
                NSWorkspace.shared.open(u)
            }
            HStack(spacing: 6) {
                Text(L("建议金额")).font(.bText(10)).foregroundStyle(Color.bText3)
                ForEach(["$3", "$5", "$10"], id: \.self) { a in
                    Text(a).font(.bNum(10.5, .semibold)).foregroundStyle(Color.bText2)
                        .padding(.horizontal, 7).padding(.vertical, 3)
                        .background(Color.bOverlay(0.06), in: Capsule())
                }
            }
            supportButton(icon: "creditcard.fill", title: "PayPal", tint: .bBlue, enabled: false) {}
        }
        .frame(width: 236, alignment: .leading)
    }

    private var domesticGroup: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(L("国内 / China")).font(.bText(10.5, .semibold)).foregroundStyle(Color.bText3)
            supportButton(icon: "message.fill", title: L("微信赞赏"), tint: .bGreen, enabled: true) {
                qrSheet = SponsorQR(kind: "pay", title: L("微信赞赏"))
            }
            supportButton(icon: "a.circle.fill", title: L("支付宝赞赏"), tint: .bBlue, enabled: true) {
                qrSheet = SponsorQR(kind: "alipay", title: L("支付宝赞赏"))
            }
            Text(L("点击按钮弹出收款码，金额随意"))
                .font(.bText(10)).foregroundStyle(Color.bText3)
        }
        .frame(width: 236, alignment: .leading)
    }

    private func supportButton(icon: String, title: String, tint: Color, enabled: Bool,
                               action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 7) {
                Image(systemName: icon).font(.system(size: 12, weight: .semibold))
                Text(title).font(.bText(12.5, .semibold)).lineLimit(1).fixedSize()
                Spacer(minLength: 0)
                if !enabled {
                    Text(L("即将开放")).font(.bText(10)).foregroundStyle(Color.bText3)
                } else {
                    Image(systemName: "arrow.up.right").font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(Color.bText3)
                }
            }
            .foregroundStyle(enabled ? Color.white : Color.bText3)
            .padding(.horizontal, 12).padding(.vertical, 9)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(enabled ? tint.opacity(0.85) : Color.bOverlay(0.05),
                        in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(Color.bOverlay(enabled ? 0.16 : 0.07), lineWidth: 1))
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
    }

    /// 内置作者头像（随 App 打包，只读）
    private var bundledAvatar: NSImage? {
        guard let url = Bundle.main.url(forResource: "author-avatar", withExtension: "png") else { return nil }
        return NSImage(contentsOf: url)
    }

    private func sectionHeader(_ title: String, note: String) -> some View {
        HStack(spacing: 8) {
            Text(title).font(.bText(11.5, .semibold)).foregroundStyle(Color.bText3)
            Text(note).font(.bText(10.5)).foregroundStyle(Color.bText3.opacity(0.8))
            Spacer()
        }
        .padding(.top, 2)
    }

    /// Ko-fi：外链按钮，覆盖海外用户（Stripe / PayPal）
    private var kofiTile: some View {
        VStack(spacing: 7) {
            if let url = URL(string: AuthorChannels.kofiURL), !AuthorChannels.kofiURL.isEmpty {
                Button { NSWorkspace.shared.open(url) } label: {
                    VStack(spacing: 7) {
                        Text("Ko-fi").font(.bText(19, .bold)).foregroundStyle(.white)
                        Text(L("点击前往")).font(.bText(10.5)).foregroundStyle(.white.opacity(0.85))
                    }
                    .frame(width: 120, height: 120)
                    .background(LinearGradient(colors: [Color(red: 0.98, green: 0.35, blue: 0.42), Color(red: 0.95, green: 0.24, blue: 0.36)], startPoint: .topLeading, endPoint: .bottomTrailing),
                                in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                    .shadow(color: .black.opacity(0.32), radius: 8, y: 4)
                }
                .buttonStyle(.plain)
            } else {
                placeholderTile(icon: "cup.and.saucer.fill", text: L("即将开放"))
            }
            Text(L("请我喝杯咖啡")).font(.bText(10.5, .medium)).foregroundStyle(Color.bText2)
            Text("Ko-fi").font(.bText(9.5)).foregroundStyle(Color.bText3)
        }
        .frame(width: 132)
    }

    private func qrTile(kind: String, title: String, hint: String) -> some View {
        VStack(spacing: 7) {
            if let img = model.qrImage(kind: kind) {
                Image(nsImage: img).resizable().interpolation(.high).scaledToFit()
                    .frame(width: 120, height: 120)
                    .padding(6)
                    .background(Color.white, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                    .shadow(color: .black.opacity(0.32), radius: 8, y: 4)
            } else {
                placeholderTile(icon: "qrcode", text: L("待补充"))
            }
            Text(title).font(.bText(10.5, .medium)).foregroundStyle(Color.bText2)
            Text(hint).font(.bText(9.5)).foregroundStyle(Color.bText3)
        }
        .frame(width: 132)
    }

    private func placeholderTile(icon: String, text: String) -> some View {
        VStack(spacing: 6) {
            Image(systemName: icon).font(.system(size: 24, weight: .light)).foregroundStyle(Color.bText3)
            Text(text).font(.bText(10.5, .medium)).foregroundStyle(Color.bText3)
        }
        .frame(width: 120, height: 120)
        .background(Color.bOverlay(0.03), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous)
            .strokeBorder(style: StrokeStyle(lineWidth: 1, dash: [5, 4]))
            .foregroundStyle(Color.bOverlay(0.12)))
    }

    private var authorLinks: [URL] {
        let a = model.author
        func pick(_ v: String, _ d: String) -> String {
            let t = v.trimmingCharacters(in: .whitespaces)
            return t.isEmpty ? d : t
        }
        let raw = [
            pick(a.xURL, AuthorChannels.xURL),
            pick(a.githubURL, AuthorChannels.githubURL),
            pick(a.xhsURL, AuthorChannels.xhsURL),
            pick(a.biliURL, AuthorChannels.biliURL),
            pick(a.threadsURL, AuthorChannels.threadsURL),
            pick(a.redditURL, AuthorChannels.redditURL),
        ]
        var out: [URL] = []
        for r in raw where !r.trimmingCharacters(in: .whitespaces).isEmpty {
            if let u = URL(string: r.trimmingCharacters(in: .whitespaces)), !out.contains(u) { out.append(u) }
        }
        for line in model.author.contact.split(separator: "\n") {
            let t = line.trimmingCharacters(in: .whitespaces)
            if let r = t.range(of: "https?://[^ \t]+", options: .regularExpression),
               let u = URL(string: String(t[r])) {
                if !out.contains(u) { out.append(u) }
            } else if let r = t.range(of: "[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\\.[A-Za-z]{2,}", options: .regularExpression),
                      let u = URL(string: "mailto:" + String(t[r])) {
                if !out.contains(u) { out.append(u) }
            }
        }
        return Array(out.prefix(6))
    }

    private func linkTitle(_ url: URL) -> String {
        let host = (url.host ?? "").lowercased()
        if host.contains("github.com") { return "GitHub" }
        if host.contains("bilibili.com") || host.contains("b23.tv") { return "Bilibili" }
        if host.contains("xhslink.com") || host.contains("xiaohongshu.com") { return L("小红书") }
        if host.contains("threads.com") || host.contains("threads.net") { return "Threads" }
        if host.contains("reddit.com") { return "Reddit" }
        if host.contains("x.com") || host.contains("twitter.com") { return "X" }
        if url.scheme == "mailto" { return L("发邮件") }
        return L("访问主页")
    }

    private func linkIcon(_ url: URL) -> String {
        let host = (url.host ?? "").lowercased()
        if host.contains("github.com") { return "chevron.left.forwardslash.chevron.right" }
        if url.scheme == "mailto" { return "envelope.fill" }
        if host.contains("bilibili.com") || host.contains("b23.tv") || host.contains("youtube.com") { return "play.rectangle.fill" }
        if host.contains("xhslink.com") || host.contains("xiaohongshu.com") { return "book.fill" }
        if host.contains("threads.com") || host.contains("threads.net") { return "at" }
        if host.contains("reddit.com") { return "bubble.left.and.bubble.right.fill" }
        if host.contains("x.com") || host.contains("twitter.com") { return "xmark" }
        return "link"
    }
}

// MARK: - 更新

private struct UpdateCard: View {
    @EnvironmentObject var model: AppModel
    @State private var checking = false
    @State private var statusText: String? = nil
    @State private var pendingFeed: UpdateFeed? = nil
    @State private var downloadedApp: URL? = nil
    @State private var releasePageURL: URL? = nil
    @State private var downloading = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            CardTitle(L("版本与更新"), subtitle: model.settings.githubRepo.isEmpty ? L("当前为离线分发版本") : L("更新源：GitHub Releases"), icon: "arrow.down.circle.fill", tint: .bBlue)
            HStack {
                InfoRow(label: L("当前版本"), value: "\(model.version) (\(model.build))")
            }
            InfoRow(label: L("分发渠道"), value: L("本地离线安装包"), color: .bText2)
            if !model.settings.githubRepo.isEmpty {
                InfoRow(label: "GitHub", value: model.settings.githubRepo, color: .bBlue)
            }
            if let t = statusText {
                Text(t).font(.bText(11.5)).foregroundStyle(Color.bText2)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(10).frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.bOverlay(0.04), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
            HStack(spacing: 8) {
                Button {
                    check()
                } label: {
                    HStack(spacing: 6) {
                        if checking { ProgressView().controlSize(.mini) }
                        Text(checking ? L("检查中…") : L("检查更新"))
                    }
                }
                .buttonStyle(CapsuleButtonStyle(tint: .bBlue, filled: false, compact: true))
                .disabled(checking)
                if pendingFeed != nil {
                    Button {
                        download()
                    } label: {
                        HStack(spacing: 6) {
                            if downloading { ProgressView().controlSize(.mini) }
                            Text(downloading ? L("下载校验中…") : L("下载并校验"))
                        }
                    }
                    .buttonStyle(CapsuleButtonStyle(tint: .bBlue, filled: true, compact: true))
                    .disabled(downloading)
                }
                if let page = releasePageURL {
                    Button(L("打开下载页")) { NSWorkspace.shared.open(page) }
                        .buttonStyle(CapsuleButtonStyle(tint: .bBlue, filled: true, compact: true))
                }
                if let app = downloadedApp {
                    Button(L("一键安装并重启")) { install(app) }
                        .buttonStyle(CapsuleButtonStyle(tint: .bGreen, filled: true, compact: true))
                }
            }
            Text(L("更新流程：读取更新源 JSON → 版本比较 → 下载 → SHA-256 校验 → 解包后 codesign --verify --deep --strict → 管理员授权替换 /Applications 并重启。未配置更新源时如实提示，不会伪造更新。"))
                .font(.bText(10.5)).foregroundStyle(Color.bText3).fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    private func check() {
        checking = true; statusText = nil; pendingFeed = nil; downloadedApp = nil; releasePageURL = nil
        let current = model.version
        let repo = model.settings.githubRepo
        if !repo.isEmpty {
            DispatchQueue.global(qos: .userInitiated).async {
                let r = UpdateChecker.checkGitHub(repo: repo, currentVersion: current)
                DispatchQueue.main.async {
                    checking = false
                    switch r {
                    case .upToDate(let latest):
                        statusText = L("已是最新版本（GitHub 最新：") + latest + "）。"
                    case .newer(let rel):
                        statusText = L("发现新版本 ") + rel.tag + L("：") + (rel.body.isEmpty ? L("详见 GitHub Releases。") : String(rel.body.prefix(220)))
                        if let u = URL(string: rel.pageURL) { releasePageURL = u }
                    case .failed(let msg):
                        statusText = L("检查更新失败：") + msg + L("。当前仍可正常使用。")
                    }
                }
            }
            return
        }
        DispatchQueue.global(qos: .userInitiated).async {
            let r = UpdateChecker.check(currentVersion: current)
            DispatchQueue.main.async {
                checking = false
                switch r {
                case .notConfigured:
                    statusText = L("未配置更新源：当前为离线分发版本，请从发布页获取新版本安装包。")
                case .upToDate(let latest):
                    statusText = "已是最新版本（更新源最新：\(latest)）。"
                case .available(let feed):
                    statusText = "发现新版本 \(feed.version)：\(feed.notes)"
                    pendingFeed = feed
                case .failed(let msg):
                    statusText = "检查更新失败：\(msg)"
                }
            }
        }
    }

    private func download() {
        guard let feed = pendingFeed else { return }
        downloading = true
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("BanlanceUpdate", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        DispatchQueue.global(qos: .userInitiated).async {
            let r = UpdateChecker.downloadAndVerify(feed, to: dir)
            DispatchQueue.main.async {
                downloading = false
                switch r {
                case .success(let app):
                    downloadedApp = app
                    statusText = L("更新包已下载，SHA-256 与代码签名校验通过。点击「一键安装并重启」。")
                case .failure(let err):
                    statusText = "更新失败：\(err.message)"
                }
            }
        }
    }

    private func install(_ app: URL) {
        let dest = "/Applications/Banlance.app"
        let cmd = "rm -rf '\(dest)' && /usr/bin/ditto '\(app.path)' '\(dest)' && /usr/bin/xattr -dr com.apple.quarantine '\(dest)' 2>/dev/null; /usr/bin/open '\(dest)'"
        let escaped = cmd.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"")
        let apple = "do shell script \"\(escaped)\" with administrator privileges"
        DispatchQueue.global(qos: .userInitiated).async {
            let p = Process()
            p.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
            p.arguments = ["-e", apple]
            p.standardError = Pipe(); p.standardOutput = Pipe()
            do { try p.run(); p.waitUntilExit() } catch { }
            let ok = p.terminationStatus == 0
            DispatchQueue.main.async {
                if ok {
                    model.showToast(L("更新已安装，正在重启…"))
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { NSApp.terminate(nil) }
                } else {
                    model.showToast(L("安装更新失败或已取消"), error: true)
                }
            }
        }
    }
}

private struct RuntimeCard: View {
    @EnvironmentObject var model: AppModel
    var body: some View {
        VStack(alignment: .leading, spacing: 11) {
            CardTitle(L("运行环境"), subtitle: L("本机实测信息"), icon: "cpu", tint: .bTeal)
            InfoRow(label: L("机型"), value: model.profile.model, color: .bText)
            InfoRow(label: L("芯片"), value: model.profile.chip, color: .bText)
            InfoRow(label: L("系统"), value: model.profile.osVersion, color: .bText)
            InfoRow(label: L("架构"), value: model.profile.arch, color: .bText)
            InfoRow(label: "Helper",
                    value: model.helperOnline
                        ? (model.caps.helperVersion == BanlanceVersion.app
                            ? L("在线 ") + "v\(model.caps.helperVersion)"
                            : L("在线，版本 ") + "\(model.caps.helperVersion) · " + L("建议重新安装"))
                        : L("未连接"),
                    color: model.helperOnline ? (model.caps.helperVersion == BanlanceVersion.app ? .bGreen : .bAmber) : .bOrange)
            InfoRow(label: L("SMC 温度传感器"), value: model.sensors.isEmpty ? L("未读到") : Lf("%d 个", model.sensors.count), color: .bTeal)
            InfoRow(label: L("风扇"), value: model.fans.fans.isEmpty ? L("未读到") : Lf("%d 把", model.fans.fans.count), color: .bBlue)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }
}

// MARK: - 折叠帮助

private struct HelpDisclosure: View {
    let section: HelpSection
    @State private var expanded = false
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button {
                withAnimation(.snappy(duration: 0.25)) { expanded.toggle() }
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: section.icon).font(.system(size: 12, weight: .semibold)).foregroundStyle(Color.bTeal).frame(width: 20)
                    Text(section.title).font(.bText(13, .semibold)).foregroundStyle(Color.bText)
                    Spacer()
                    Image(systemName: "chevron.down").font(.system(size: 10.5, weight: .bold)).foregroundStyle(Color.bText3)
                        .rotationEffect(.degrees(expanded ? 180 : 0))
                }
                .padding(.horizontal, 13).padding(.vertical, 11)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if expanded {
                Text(section.body)
                    .font(.bText(12)).foregroundStyle(Color.bText2)
                    .lineSpacing(4)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 14).padding(.bottom, 13)
            }
        }
        .background(Color.bOverlay(0.035), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).strokeBorder(Color.bOverlay(0.05), lineWidth: 1))
    }
}

// MARK: - 许可信息数据

struct LicenseEntry: Identifiable {
    let id = UUID()
    let name: String
    let license: String
    let note: String
}

enum LicenseInfo {
    static let entries: [LicenseEntry] = [
        LicenseEntry(name: "exelban/stats", license: "MIT", note: L("只读监控指标与菜单栏信息结构参考")),
        LicenseEntry(name: "zackelia/bclm", license: "MIT", note: L("核对 BCLM / BFCL / CHWA 语义与范围")),
        LicenseEntry(name: "actuallymentor/battery (smctl)", license: "MIT", note: L("核对 Apple 芯片 CH0B/CH0C/CH0I 充电键")),
        LicenseEntry(name: "mhaeuser/Battery-Toolkit", license: "BSD-3-Clause", note: L("核对 Apple 芯片充电控制与降级思路")),
        LicenseEntry(name: "idevtim/chillmac", license: "MIT", note: L("参考风扇曲线与传感器界面组织")),
        LicenseEntry(name: "venkateshguggilla/fanctl-macos", license: "MIT", note: L("核对 Apple 芯片 Ftst 解锁与回滚顺序")),
        LicenseEntry(name: "tatsuikeda/mac-fan-assist", license: "MIT", note: L("核对 T2 机型 F%dMd / F%dTg 行为与恢复")),
        LicenseEntry(name: "hholtmann/smcFanControl", license: "GPL-2.0", note: L("仅参考行为事实，未使用其代码/图标/文案")),
    ]
    static let projectNotices: [LicenseEntry] = [
        LicenseEntry(name: L("衡 Banlance（本项目）"), license: "MIT", note: L("自研 Swift / SwiftUI + 特权 Helper，全部源码随附")),
    ]
}

// MARK: - 赞助二维码弹窗

struct SponsorQR: Identifiable {
    let kind: String
    let title: String
    var id: String { kind }
}

struct SponsorQRSheet: View {
    let kind: String
    let title: String
    let model: AppModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 16) {
            Text(title).font(.bText(18, .bold)).foregroundStyle(Color.bText)
            Text(L("自愿支持 · 金额随意")).font(.bText(12)).foregroundStyle(Color.bText2)
            if let img = model.qrImage(kind: kind) {
                Image(nsImage: img).resizable().interpolation(.high).scaledToFit()
                    .frame(width: 240, height: 240)
                    .padding(12)
                    .background(Color.white, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .shadow(color: .black.opacity(0.3), radius: 12, y: 6)
            } else {
                VStack(spacing: 8) {
                    Image(systemName: "qrcode").font(.system(size: 44, weight: .light)).foregroundStyle(Color.bText3)
                    Text(L("收款码待补充")).font(.bText(12)).foregroundStyle(Color.bText3)
                }
                .frame(width: 240, height: 240)
                .background(Color.bOverlay(0.04), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(style: StrokeStyle(lineWidth: 1, dash: [5, 4]))
                    .foregroundStyle(Color.bOverlay(0.12)))
            }
            Text(L("不打赏也能用全部功能，Star / Issue / PR 同样欢迎。"))
                .font(.bText(11)).foregroundStyle(Color.bText3)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: 300)
            Button(L("关闭")) { dismiss() }
                .buttonStyle(CapsuleButtonStyle(tint: .bText2, filled: false, compact: true))
        }
        .padding(26)
        .frame(width: 380)
        .background(Color.bBg)
    }
}

// MARK: - 感谢支持名单

private struct SponsorsCard: View {
    @State private var sponsors: [Sponsor] = Sponsors.load()

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            CardTitle(L("感谢支持"), subtitle: L("只有明确同意公开的昵称才会出现在这里"), icon: "heart.fill", tint: .bRed) {
                Pill(text: Lf("%d 位支持者", sponsors.count), color: .bRed, icon: "person.2.fill")
            }
            if sponsors.isEmpty {
                HStack(spacing: 8) {
                    Image(systemName: "cup.and.saucer.fill").font(.system(size: 12)).foregroundStyle(Color.bAmber)
                    Text(L("还没有公开的赞助者。想成为第一个？到上面的「支持项目」请作者喝杯咖啡。"))
                        .font(.bText(11.5)).foregroundStyle(Color.bText3)
                        .fixedSize(horizontal: false, vertical: true)
                }
            } else {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 200, maximum: 340), spacing: 10, alignment: .leading)],
                          alignment: .leading, spacing: 10) {
                    ForEach(sponsors) { s in
                        HStack(spacing: 10) {
                            Image(systemName: s.isAnonymous ? "eye.slash.fill" : "heart.fill")
                                .font(.system(size: 12))
                                .foregroundStyle(s.isAnonymous ? Color.bText3 : Color.bRed)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(s.name).font(.bText(12, .semibold)).foregroundStyle(Color.bText).lineLimit(1)
                                Text([s.via, s.date].filter { !$0.isEmpty && $0 != "—" }.joined(separator: " · "))
                                    .font(.bText(10)).foregroundStyle(Color.bText3).lineLimit(1)
                            }
                            Spacer(minLength: 0)
                        }
                        .padding(.horizontal, 12).padding(.vertical, 9)
                        .background(Color.bOverlay(0.04), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                }
            }
        }
        .card()
    }
}
