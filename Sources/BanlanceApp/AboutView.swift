import SwiftUI
import AppKit
import BanlanceKit

struct AboutView: View {
    @EnvironmentObject var model: AppModel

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

private struct AuthorCard: View {
    @EnvironmentObject var model: AppModel
    @State private var editing = false
    @State private var draftName = ""
    @State private var draftContact = ""
    @State private var draftNote = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            CardTitle(L("联系作者"), subtitle: L("作者名、联系方式、赞赏说明与赞赏码均可在本机编辑，软件不内置任何个人信息"),
                      icon: "person.crop.circle.fill", tint: .bOrange) {
                Button(editing ? L("收起") : (model.author.isConfigured ? L("编辑") : L("填写作者信息"))) {
                    if !editing {
                        draftName = model.author.name
                        draftContact = model.author.contact
                        draftNote = model.author.thanksNote
                    }
                    withAnimation(.snappy(duration: 0.25)) { editing.toggle() }
                }
                .buttonStyle(CapsuleButtonStyle(tint: .bOrange, filled: !editing, compact: true))
            }

            if editing {
                editor
            } else {
                display
            }
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .card()
    }

    private var display: some View {
        VStack(alignment: .leading, spacing: 16) {
            // 头像 + 昵称 + 微信
            HStack(alignment: .center, spacing: 14) {
                ZStack {
                    Circle().fill(LinearGradient(colors: [.bOrange, .bPurple], startPoint: .topLeading, endPoint: .bottomTrailing))
                        .frame(width: 52, height: 52)
                    Text(String(model.author.name.prefix(1))).font(.bText(22, .bold)).foregroundStyle(.white)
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

            // 双语简介
            Text(model.authorBio)
                .font(.bText(12.5))
                .foregroundStyle(Color.bText2)
                .lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)

            // 关注平台
            HStack(spacing: 9) {
                ForEach(authorLinks, id: \.self) { link in
                    Button { NSWorkspace.shared.open(link) } label: {
                        HStack(spacing: 6) {
                            Image(systemName: linkIcon(link))
                            Text(linkTitle(link))
                        }
                    }
                    .buttonStyle(CapsuleButtonStyle(tint: .bOrange, filled: false, compact: true))
                }
                Spacer()
            }
            .opacity(authorLinks.isEmpty ? 0 : 1)

            // 赞赏说明
            if !model.author.thanksNote.isEmpty {
                HStack(alignment: .top, spacing: 9) {
                    Image(systemName: "cup.and.saucer.fill").font(.system(size: 12)).foregroundStyle(Color.bAmber)
                    Text(model.author.thanksNote)
                        .font(.bText(12)).foregroundStyle(Color.bText2)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.bOverlay(0.04), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
            }

            // 三张二维码：收款 / 加好友 / 交流群
            HStack(alignment: .top, spacing: 14) {
                qrTile(kind: "pay", title: L("扫码请我喝咖啡"), hint: L("收款码"))
                qrTile(kind: "wechat", title: L("扫码加我微信"), hint: L("加好友码"))
                qrTile(kind: "group", title: L("扫码进交流群"), hint: L("群聊码"))
                Spacer()
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 2)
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
                Button { model.importQRCode(kind: kind, title: title) } label: {
                    VStack(spacing: 6) {
                        Image(systemName: "qrcode").font(.system(size: 26, weight: .light)).foregroundStyle(Color.bText3)
                        Text(L("点击导入")).font(.bText(10.5, .medium)).foregroundStyle(Color.bText3)
                    }
                    .frame(width: 120, height: 120)
                    .background(Color.bOverlay(0.03), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .strokeBorder(style: StrokeStyle(lineWidth: 1, dash: [5, 4]))
                        .foregroundStyle(Color.bOverlay(0.12)))
                }
                .buttonStyle(.plain)
            }
            Text(title).font(.bText(10.5, .medium)).foregroundStyle(Color.bText2)
            Text(hint).font(.bText(9.5)).foregroundStyle(Color.bText3)
        }
        .frame(width: 132)
    }

    /// 从联系方式里识别可点击的链接（GitHub / 网站 / mailto），用于「关注作者」
    private var authorLinks: [URL] {
        let raw = [model.author.xURL, model.author.githubURL, model.author.xhsURL, model.author.biliURL]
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
        return Array(out.prefix(5))
    }

    private func linkTitle(_ url: URL) -> String {
        let host = (url.host ?? "").lowercased()
        if host.contains("github.com") { return "GitHub" }
        if host.contains("bilibili.com") || host.contains("b23.tv") { return "Bilibili" }
        if host.contains("xhslink.com") || host.contains("xiaohongshu.com") { return L("小红书") }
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
        if host.contains("x.com") || host.contains("twitter.com") { return "xmark" }
        return "link"
    }

    private var editor: some View {
        VStack(alignment: .leading, spacing: 12) {
            field(L("作者名"), text: $draftName, placeholder: L("例如：张三（留空则显示占位）"))
            VStack(alignment: .leading, spacing: 5) {
                Text(L("联系方式（每行一条：微信 / 邮箱 / GitHub / 网站）")).font(.bText(11, .medium)).foregroundStyle(Color.bText3)
                TextEditor(text: $draftContact)
                    .font(.bText(12.5)).foregroundStyle(Color.bText)
                    .scrollContentBackground(.hidden)
                    .padding(8)
                    .frame(height: 86)
                    .background(Color.bInset, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Color.bOverlay(0.07), lineWidth: 1))
            }
            VStack(alignment: .leading, spacing: 5) {
                Text(L("赞赏说明")).font(.bText(11, .medium)).foregroundStyle(Color.bText3)
                TextEditor(text: $draftNote)
                    .font(.bText(12.5)).foregroundStyle(Color.bText)
                    .scrollContentBackground(.hidden)
                    .padding(8)
                    .frame(height: 68)
                    .background(Color.bInset, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Color.bOverlay(0.07), lineWidth: 1))
            }
            HStack(spacing: 12) {
                if let img = model.qrImage() {
                    Image(nsImage: img).resizable().interpolation(.high).scaledToFit()
                        .frame(width: 62, height: 62)
                        .padding(4).background(Color.white, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                }
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 8) {
                        Button(model.author.hasQR ? L("更换赞赏码图片") : L("导入赞赏码图片")) { model.importQRCode() }
                            .buttonStyle(CapsuleButtonStyle(tint: .bTeal, filled: false, compact: true))
                        if model.author.hasQR {
                            Button(L("移除")) { model.removeQRCode() }
                                .buttonStyle(CapsuleButtonStyle(tint: .bRed, filled: false, compact: true))
                        }
                    }
                    Text(L("支持 PNG / JPG / HEIC，保存到本机应用数据目录。"))
                        .font(.bText(10.5)).foregroundStyle(Color.bText3)
                }
            }
            HStack {
                Spacer()
                Button(L("恢复为空白")) { model.resetAuthor(); draftName = ""; draftContact = ""; draftNote = "" }
                    .buttonStyle(CapsuleButtonStyle(tint: .bText2, filled: false, compact: true))
                Button(L("保存")) {
                    model.saveAuthor(name: draftName, contact: draftContact, note: draftNote)
                    withAnimation(.snappy(duration: 0.25)) { editing = false }
                }
                .buttonStyle(CapsuleButtonStyle(tint: .bOrange, filled: true, compact: true))
            }
        }
    }

    private func field(_ label: String, text: Binding<String>, placeholder: String) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(label).font(.bText(11, .medium)).foregroundStyle(Color.bText3)
            TextField(placeholder, text: text)
                .textFieldStyle(.plain)
                .font(.bText(12.5)).foregroundStyle(Color.bText)
                .padding(.horizontal, 11).padding(.vertical, 9)
                .background(Color.bInset, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Color.bOverlay(0.07), lineWidth: 1))
        }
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
            InfoRow(label: L("分发渠道"), value: L("离线安装包（ad-hoc 签名）"), color: .bText2)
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
            InfoRow(label: "Helper", value: model.helperOnline ? L("在线 ") + "v\(model.caps.helperVersion)" : L("未连接"), color: model.helperOnline ? .bGreen : .bOrange)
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
