import SwiftUI
import AppKit
import BanlanceKit

/// 独立的「关于」弹窗：居中卡片、头像、版本与版权，支持入口与赞助名单都在这里，
/// 不再把用户带进主界面的整页「关于」里（主界面保留完整文档与声明页）。
struct AboutWindowView: View {
    @EnvironmentObject var model: AppModel
    @State private var qrSheet: SponsorQR?
    @State private var sponsors: [Sponsor] = Sponsors.load()

    var body: some View {
        VStack(spacing: 0) {
            ScrollView(.vertical, showsIndicators: false) {
                VStack(spacing: 14) {
                    identity
                    supportRow
                    sponsorsBlock
                }
                .padding(.horizontal, 24)
                .padding(.top, 24)
                .padding(.bottom, 8)
            }
            footer
        }
        .frame(width: 404, height: 552)
        .background(Color.bPanel)
        .sheet(item: $qrSheet) { q in
            SponsorQRSheet(kind: q.kind, title: q.title, model: model)
        }
    }

    // MARK: 身份卡

    private var identity: some View {
        VStack(spacing: 10) {
            avatar
            Text(L("衡 Banlance"))
                .font(.bText(20, .bold)).foregroundStyle(Color.bText)
            Text(Lf("版本 %@（Build %@）", model.version, model.build))
                .font(.bNum(11.5, .medium)).foregroundStyle(Color.bText2)
                .padding(.horizontal, 9).padding(.vertical, 3)
                .background(Color.bOverlay(0.06), in: Capsule())
            Text(L("电池充电管理与风扇散热控制 · 全部功能免费、无内购、数据仅存本机"))
                .font(.bText(11)).foregroundStyle(Color.bText3)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 8)
            Text(Lf("版权所有 © 2026 %@。保留所有权利。", model.author.name))
                .font(.bText(11)).foregroundStyle(Color.bText2)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 6)
    }

    private var avatar: some View {
        ZStack {
            if let img = bundledAvatar {
                Image(nsImage: img).resizable().interpolation(.high).scaledToFill()
                    .frame(width: 92, height: 92)
                    .clipShape(Circle())
                    .overlay(Circle().strokeBorder(Color.white.opacity(0.16), lineWidth: 1))
                    .shadow(color: .black.opacity(0.22), radius: 10, y: 4)
            } else {
                Circle()
                    .fill(LinearGradient(colors: [.bOrange, .bPurple], startPoint: .topLeading, endPoint: .bottomTrailing))
                    .frame(width: 92, height: 92)
                    .shadow(color: .black.opacity(0.22), radius: 10, y: 4)
                Text("衡").font(.system(size: 38, weight: .bold, design: .rounded)).foregroundStyle(.white)
            }
        }
    }

    private var bundledAvatar: NSImage? {
        guard let url = Bundle.main.url(forResource: "author-avatar", withExtension: "png") else { return nil }
        return NSImage(contentsOf: url)
    }

    // MARK: 支持项目（简版）

    private var supportRow: some View {
        VStack(spacing: 10) {
            Rectangle().fill(Color.bOverlay(0.07)).frame(height: 1)
            HStack(spacing: 6) {
                Text(L("支持项目")).font(.bText(11, .semibold)).foregroundStyle(Color.bText2)
                Text(L("自愿 · 金额随意")).font(.bText(10)).foregroundStyle(Color.bText3)
                Spacer()
                Button {
                    model.page = .about
                    NSApp.activate(ignoringOtherApps: true)
                } label: {
                    Text(L("完整说明")).font(.bText(10.5)).foregroundStyle(Color.bBlue)
                }
                .buttonStyle(.plain)
            }
            HStack(spacing: 8) {
                supportChip(icon: "cup.and.saucer.fill", title: "Ko-fi",
                            tint: Color(red: 0.96, green: 0.30, blue: 0.40),
                            enabled: !AuthorChannels.kofiURL.isEmpty) {
                    guard let u = URL(string: AuthorChannels.kofiURL) else { return }
                    NSWorkspace.shared.open(u)
                }
                supportChip(icon: "message.fill", title: L("微信"), tint: .bGreen, enabled: true) {
                    qrSheet = SponsorQR(kind: "pay", title: L("微信赞赏"))
                }
                supportChip(icon: "a.circle.fill", title: L("支付宝"), tint: .bBlue, enabled: true) {
                    qrSheet = SponsorQR(kind: "alipay", title: L("支付宝赞赏"))
                }
            }
            Text(SponsorCopy.noPressure)
                .font(.bText(10)).foregroundStyle(Color.bText3)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func supportChip(icon: String, title: String, tint: Color, enabled: Bool,
                             action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: icon).font(.system(size: 10.5, weight: .semibold))
                Text(title).font(.bText(11.5, .semibold)).lineLimit(1)
            }
            .foregroundStyle(enabled ? Color.bText : Color.bText3)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
            .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(tint.opacity(enabled ? 0.12 : 0.05)))
            .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous)
                .strokeBorder(tint.opacity(enabled ? 0.22 : 0.08), lineWidth: 1))
        }
        .buttonStyle(.plain)
        .help(enabled ? "" : L("即将开放"))
    }

    // MARK: 感谢支持

    private var sponsorsBlock: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "heart.fill").font(.system(size: 10)).foregroundStyle(Color.bRed)
                Text(L("感谢支持")).font(.bText(11, .semibold)).foregroundStyle(Color.bText2)
                if !sponsors.isEmpty {
                    Text("\(sponsors.count)").font(.bNum(10, .semibold))
                        .padding(.horizontal, 5).padding(.vertical, 1)
                        .background(Color.bRed.opacity(0.12), in: Capsule())
                        .foregroundStyle(Color.bRed)
                }
                Spacer()
            }
            if sponsors.isEmpty {
                Text(L("还没有公开的赞助者。不打赏也完全没关系，Star / Issue / PR 同样欢迎。"))
                    .font(.bText(10.5)).foregroundStyle(Color.bText3)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                FlowLayout(spacing: 6) {
                    ForEach(sponsors) { s in
                        HStack(spacing: 4) {
                            Image(systemName: s.isAnonymous ? "eye.slash.fill" : "heart.fill")
                                .font(.system(size: 8.5))
                                .foregroundStyle(s.isAnonymous ? Color.bText3 : Color.bRed)
                            Text(s.name).font(.bText(10.5, .medium)).foregroundStyle(Color.bText2).lineLimit(1)
                        }
                        .padding(.horizontal, 8).padding(.vertical, 4)
                        .background(Color.bOverlay(0.05), in: Capsule())
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: 底部

    private var footer: some View {
        VStack(spacing: 0) {
            Rectangle().fill(Color.bOverlay(0.07)).frame(height: 1)
            HStack(spacing: 8) {
                Button {
                    if let u = URL(string: AuthorChannels.githubURL) { NSWorkspace.shared.open(u) }
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "chevron.left.forwardslash.chevron.right").font(.system(size: 10, weight: .semibold))
                        Text("GitHub").font(.bText(11.5, .medium))
                    }
                }
                .buttonStyle(CapsuleButtonStyle(tint: .bText2, filled: false, compact: true))

                Button {
                    model.page = .about
                    NSApp.activate(ignoringOtherApps: true)
                } label: {
                    Text(L("开源许可")).font(.bText(11.5, .medium))
                }
                .buttonStyle(CapsuleButtonStyle(tint: .bText2, filled: false, compact: true))

                Spacer()

                Button(L("完成")) {
                    NSApp.keyWindow?.performClose(nil)
                }
                .buttonStyle(CapsuleButtonStyle(tint: .bOrange, filled: true, compact: true))
                .keyboardShortcut(.defaultAction)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
        }
    }
}

/// 简易流式布局：让赞助者胶囊自动换行
private struct FlowLayout: Layout {
    var spacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? 360
        var x: CGFloat = 0, y: CGFloat = 0, rowH: CGFloat = 0
        for v in subviews {
            let s = v.sizeThatFits(.unspecified)
            if x + s.width > maxWidth, x > 0 {
                x = 0; y += rowH + spacing; rowH = 0
            }
            x += s.width + spacing
            rowH = max(rowH, s.height)
        }
        return CGSize(width: maxWidth, height: y + rowH)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, rowH: CGFloat = 0
        for v in subviews {
            let s = v.sizeThatFits(.unspecified)
            if x + s.width > bounds.maxX, x > bounds.minX {
                x = bounds.minX; y += rowH + spacing; rowH = 0
            }
            v.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(s))
            x += s.width + spacing
            rowH = max(rowH, s.height)
        }
    }
}
