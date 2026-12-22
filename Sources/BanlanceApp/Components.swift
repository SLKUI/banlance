import SwiftUI
import BanlanceKit
import AppKit

struct PageHeader: View {
    let title: String
    let subtitle: String
    var trailing: AnyView? = nil

    init(_ title: String, _ subtitle: String) {
        self.title = title; self.subtitle = subtitle; self.trailing = nil
    }
    init<T: View>(_ title: String, _ subtitle: String, @ViewBuilder trailing: () -> T) {
        self.title = title; self.subtitle = subtitle; self.trailing = AnyView(trailing())
    }

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(Lt(title)).font(.bText(26, .bold)).foregroundStyle(Color.bText)
                Text(Lt(subtitle)).font(.bText(12.5)).foregroundStyle(Color.bText3)
            }
            Spacer()
            if let trailing { trailing }
        }
        .padding(.top, 30)
        .padding(.bottom, 18)
    }
}

struct ScrollPage<Content: View>: View {
    let content: Content
    init(@ViewBuilder content: () -> Content) { self.content = content() }
    var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 18) {
                content
            }
            .padding(.horizontal, 28)
            .padding(.bottom, 36)
            .frame(maxWidth: 1180, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

struct EmptyHint: View {
    let icon: String
    let text: String
    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: icon).font(.system(size: 22, weight: .medium)).foregroundStyle(Color.bText3)
            Text(Lt(text)).font(.bText(12.5)).foregroundStyle(Color.bText3).multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity, minHeight: 110)
    }
}

// MARK: - 风扇转速条

struct FanRPMBar: View {
    let fan: FanInfo
    var target: Double? = nil
    var compact: Bool = false

    private var mn: Double { fan.minRPM ?? 0 }
    private var mx: Double { max(fan.maxRPM ?? 1, mn + 1) }
    private var actual: Double { fan.actualRPM ?? 0 }

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Image(systemName: "fanblades.fill")
                    .font(.system(size: compact ? 11 : 12.5, weight: .semibold))
                    .foregroundStyle(Color.bBlue)
                Text(Lt(fan.name)).font(.bText(compact ? 11.5 : 12.5, .medium)).foregroundStyle(Color.bText2)
                Spacer()
                if fan.actualRPM != nil {
                    Text(String(format: "%.0f", actual))
                        .font(.bNum(compact ? 15 : 19, .bold)).foregroundStyle(Color.bText).monospacedDigit()
                        .contentTransition(.numericText())
                    Text("RPM").font(.bText(10, .medium)).foregroundStyle(Color.bText3)
                } else {
                    Text(L("未读到")).font(.bText(12, .medium)).foregroundStyle(Color.bText3)
                }
            }
            GeometryReader { geo in
                let w = geo.size.width
                let frac = CGFloat(max(0, min(1, (actual - mn) / (mx - mn))))
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.bOverlay(0.07))
                    Capsule()
                        .fill(LinearGradient(colors: [Color.bBlue.opacity(0.55), Color.bBlue], startPoint: .leading, endPoint: .trailing))
                        .frame(width: max(6, w * frac))
                        .animation(.snappy(duration: 0.45), value: actual)
                    if let target, target > 0 {
                        let tx = w * CGFloat(max(0, min(1, (target - mn) / (mx - mn))))
                        RoundedRectangle(cornerRadius: 1).fill(Color.bGreen).frame(width: 2.5, height: 16)
                            .position(x: max(2, min(w - 2, tx)), y: 6)
                            .shadow(color: .bGreen.opacity(0.8), radius: 3)
                    }
                }
            }
            .frame(height: 12)
            HStack {
                Text(String(format: L("最低 %.0f"), mn)).font(.bText(10)).foregroundStyle(Color.bText3)
                Spacer()
                if let tp = fan.targetRPM {
                    Text(String(format: L("固件目标 %.0f"), tp)).font(.bText(10)).foregroundStyle(Color.bText3)
                }
                Spacer()
                Text(String(format: L("最高 %.0f"), mx)).font(.bText(10)).foregroundStyle(Color.bText3)
            }
        }
    }
}

// MARK: - 实时功率分流图（AlDente Power Flow 复刻）

struct PowerFlowView: View {
    let power: PowerSplit
    let pluggedIn: Bool
    var height: CGFloat = 214
    var compact: Bool = false

    var body: some View {
        Group {
            if power.available {
                PowerFlowDiagram(power: power, pluggedIn: pluggedIn, compact: compact)
                    .frame(maxWidth: .infinity)
                    .frame(height: compact ? 76 : max(100, height - 34))
            } else {
                VStack(spacing: 8) {
                    Image(systemName: "bolt.slash").font(.system(size: 18, weight: .light)).foregroundStyle(Color.bText3)
                    Text(L("需要特权 Helper 才能读取实时功率")).font(.bText(11)).foregroundStyle(Color.bText3)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .frame(height: compact ? 76 : height)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.bInset))
            }
        }
    }
}

/// AlDente Power Flow 拓扑（能量持续从左向右流动，流带宽度 = 功率）：
/// 插电：[⚡ 适配器] [宽块：输入] [💻] [分叉体：上=MacBook 下=电池] [芯片][电池]
/// 电池：[🔋 电池] [宽块：放电] [💻] [直通体] [芯片]
struct PowerFlowDiagram: View {
    let power: PowerSplit
    let pluggedIn: Bool
    var compact: Bool = false

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 40.0)) { tl in
            let t = tl.date.timeIntervalSinceReferenceDate
            PowerFlowCanvas(power: power, pluggedIn: pluggedIn, compact: compact, time: t)
        }
        .frame(maxWidth: .infinity)
    }
}

private struct PowerFlowCanvas: View {
    let power: PowerSplit
    let pluggedIn: Bool
    let compact: Bool
    let time: Double

    /// AlDente 定义的 4 种供电状态
    private enum FlowMode { case passthrough, charging, battery, assisted }

    private var mode: FlowMode {
        if !pluggedIn { return .battery }
        let bat = power.battery            // 正=充入，负=放出
        if bat > 0.5 { return .charging }  // 电池在充电 → 分叉
        if bat < -0.5 { return .assisted } // 插电但电池在放电 → 适配器不足，电池补足
        return .passthrough                // 电池静置 → 直通
    }

    var body: some View {
        GeometryReader { g in
            let w = max(220, g.size.width)
            let h = max(60, g.size.height)
            let sysW = max(power.system, 0)
            let batW = abs(power.battery)
            let srcW = pluggedIn ? power.adapterIn : batW
            let total = max(sysW + batW, 0.01)
            let sysRatio = CGFloat(min(max(sysW / total, 0), 1))
            let batRatio = 1 - sysRatio

            let pad: CGFloat = compact ? 4 : 6
            let nodeW: CGFloat = compact ? 22 : 32
            let iconW: CGFloat = compact ? 22 : 30
            let gap: CGFloat = compact ? 5 : 8
            let r: CGFloat = compact ? 8 : 12
            let innerH = h - pad * 2
            let midY = h / 2

            let x0 = pad
            let x2 = x0 + nodeW + gap
            let fixed = nodeW * 2 + iconW * 2 + gap * 4 + pad * 2
            let bandW = (w - fixed) * 0.42
            let x4 = x2 + bandW + gap
            let x6 = x4 + nodeW + gap
            let forkW = w - pad - iconW - gap - x6
            let x8 = x6 + forkW + gap

            // 分叉高度：完全按功率比例，无最小高度，电池功率→0 时下段自然消失
            let sep: CGFloat = compact ? 6 : 14
            let usable = innerH - sep
            let isFork = (mode == .charging)
            let topH = isFork ? usable * sysRatio : innerH
            let botH = isFork ? usable * batRatio : 0

            ZStack(alignment: .topLeading) {
                // 1) 来源节点（插电=闪电，电池=电池）
                glassNode(CGRect(x: x0, y: pad, width: nodeW, height: innerH), radius: r)
                Image(systemName: pluggedIn ? "bolt.fill" : "battery.75")
                    .font(.system(size: compact ? 11 : 16, weight: .semibold))
                    .foregroundStyle(pluggedIn ? Color.bBlue : Color.bOrange)
                    .position(x: x0 + nodeW / 2, y: midY)

                // 2) 宽块：总功率 + 流光
                let bandRect = CGRect(x: x2, y: pad, width: bandW, height: innerH)
                ZStack {
                    RoundedRectangle(cornerRadius: r, style: .continuous)
                        .fill(LinearGradient(colors: pluggedIn
                                             ? [Color(hex: 0xD9A847), Color(hex: 0x4F80CC)]
                                             : [Color(hex: 0xE0903A), Color(hex: 0x3AAEC2)],
                                             startPoint: .leading, endPoint: .trailing))
                    FlowLightBand(phase: CGFloat((time * 0.12).truncatingRemainder(dividingBy: 1)), tint: .white, strength: 0.42)
                        .clipShape(RoundedRectangle(cornerRadius: r, style: .continuous))
                    RoundedRectangle(cornerRadius: r, style: .continuous).fill(.clear)
                        .overlay(jellyStroke(r))
                    VStack(spacing: compact ? 0 : 2) {
                        Text(String(format: "%.1f W", srcW))
                            .font(.bNum(compact ? 13 : 18, .bold)).monospacedDigit()
                            .foregroundStyle(.white)
                            .shadow(color: .black.opacity(0.35), radius: 2, y: 1)
                        if !compact {
                            Text(mode == .battery ? L("电池输出") : L("输入"))
                                .font(.bText(9.5, .medium)).foregroundStyle(.white.opacity(0.9))
                                .shadow(color: .black.opacity(0.3), radius: 1, y: 1)
                        }
                    }
                }
                .frame(width: bandRect.width, height: bandRect.height)
                .position(x: bandRect.midX, y: bandRect.midY)

                // 3) 电脑节点
                glassNode(CGRect(x: x4, y: pad, width: nodeW, height: innerH), radius: r)
                Image(systemName: "laptopcomputer")
                    .font(.system(size: compact ? 11 : 16, weight: .semibold))
                    .foregroundStyle(Color.bBlue)
                    .position(x: x4 + nodeW / 2, y: midY)

                // 4) 分叉体 / 直通体 + 右侧图标
                let bandTint = Color(hex: 0x4E86D6)
                if isFork {
                    let chipSize: CGFloat = compact ? 20 : 30
                    let topMid = pad + topH / 2
                    let botMid = pad + topH + sep + botH / 2
                    let fork = ForkBody(topH: topH, botH: botH, gap: sep, tipRatio: 0.22, endH: chipSize)
                    ZStack {
                        fork.fill(Color.bFlowBand)
                        FlowLightBand(phase: CGFloat((time * 0.12).truncatingRemainder(dividingBy: 1)), tint: bandTint)
                            .clipShape(fork)
                        fork.stroke(Color.bFlowEdge, lineWidth: 1)
                    }
                    .frame(width: forkW, height: innerH)
                    .position(x: x6 + forkW / 2, y: midY)
                    .animation(.snappy(duration: 0.6), value: topH)
                    if topH > 20 {
                        Text(String(format: "%.1f W", sysW))
                            .font(.bNum(compact ? 10.5 : 13.5, .bold)).monospacedDigit()
                            .foregroundStyle(Color.bText)
                            .position(x: x6 + forkW * 0.60, y: topMid)
                    }
                    if botH > 20 {
                        Text(String(format: "%.1f W", batW))
                            .font(.bNum(compact ? 10.5 : 13.5, .bold)).monospacedDigit()
                            .foregroundStyle(Color.bText)
                            .position(x: x6 + forkW * 0.60, y: botMid)
                    }
                    // 图标块直接贴在分叉体细颈右端（同高，无额外连接颈）
                    glassNode(CGRect(x: x8, y: topMid - chipSize / 2, width: iconW, height: chipSize), radius: r * 0.8)
                    Image(systemName: "cpu")
                        .font(.system(size: compact ? 10 : 14, weight: .semibold)).foregroundStyle(Color.bPurple)
                        .position(x: x8 + iconW / 2, y: topMid)
                    glassNode(CGRect(x: x8, y: botMid - chipSize / 2, width: iconW, height: chipSize), radius: r * 0.8)
                    Image(systemName: "battery.100")
                        .font(.system(size: compact ? 10 : 14, weight: .semibold)).foregroundStyle(Color.bGreen)
                        .position(x: x8 + iconW / 2, y: botMid)
                } else {
                    // 直通 / 电池供电：单路直达芯片
                    ZStack {
                        RoundedRectangle(cornerRadius: r, style: .continuous)
                            .fill(Color.bFlowBand)
                        FlowLightBand(phase: CGFloat((time * 0.12).truncatingRemainder(dividingBy: 1)), tint: bandTint)
                            .clipShape(RoundedRectangle(cornerRadius: r, style: .continuous))
                        RoundedRectangle(cornerRadius: r, style: .continuous)
                            .stroke(Color.bFlowEdge, lineWidth: 1)
                    }
                    .frame(width: forkW, height: innerH)
                    .position(x: x6 + forkW / 2, y: midY)
                    Text(String(format: "%.1f W", mode == .assisted ? sysW - batW : sysW))
                        .font(.bNum(compact ? 10.5 : 13.5, .bold)).monospacedDigit()
                        .foregroundStyle(Color.bText)
                        .position(x: x6 + forkW / 2, y: midY)
                    let chipSize: CGFloat = compact ? 20 : 30
                    glassNode(CGRect(x: x8, y: midY - chipSize / 2, width: iconW, height: chipSize), radius: r * 0.8)
                    Image(systemName: "cpu")
                        .font(.system(size: compact ? 10 : 14, weight: .semibold)).foregroundStyle(Color.bPurple)
                        .position(x: x8 + iconW / 2, y: midY)
                    if mode == .assisted {
                        // 适配器不足：在宽块下方标注「电池补足 xx W」
                        Text(L("电池补足 ") + String(format: "%.1f W", batW))
                            .font(.bText(compact ? 9 : 10.5, .semibold)).foregroundStyle(Color.bOrange)
                            .position(x: x2 + bandW / 2, y: h - 2)
                    }
                }
            }
            .frame(width: w, height: h, alignment: .topLeading)
        }
    }

    private func glassNode(_ rect: CGRect, radius: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: radius, style: .continuous)
            .fill(LinearGradient(colors: [.bFlowBandTop, .bFlowBandBottom], startPoint: .top, endPoint: .bottom))
            .frame(width: rect.width, height: rect.height)
            .overlay(jellyStroke(radius))
            .shadow(color: .black.opacity(0.10), radius: 3, y: 1)
            .position(x: rect.midX, y: rect.midY)
    }

    private func jellyStroke(_ r: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: r, style: .continuous)
            .strokeBorder(LinearGradient(colors: [.bFlowEdgeTop, .bFlowEdgeBottom], startPoint: .top, endPoint: .bottom), lineWidth: 1)
    }
}

// MARK: - 流光带（沿路径从左向右循环移动的一条柔和高光）

struct FlowLightBand: View {
    let phase: CGFloat
    var tint: Color = .white
    var strength: Double = 0.30

    var body: some View {
        GeometryReader { g in
            let w = g.size.width
            let sweep = w * 0.55
            let x = -sweep + (w + sweep * 2) * phase
            LinearGradient(colors: [tint.opacity(0), tint.opacity(strength), tint.opacity(0)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
                .frame(width: sweep, height: g.size.height)
                .offset(x: x)
                .blendMode(.plusLighter)
        }
        .allowsHitTesting(false)
    }
}

// MARK: - 分叉体形状（漏斗形：左端全高，右端收窄为与图标同高的细颈）

/// 上段：顶边从左上角向右下收窄到上颈顶边；内壁从上颈底边向左下弯到尖点。
/// 下段：底边从左下角向右上收窄到下颈底边；内壁从下颈顶边向左上弯到尖点。
/// 右端上下两段的细颈高度 = endH（与芯片 / 电池图标块同高），直接贴住图标，无额外连接颈。
struct ForkBody: Shape {
    var topH: CGFloat
    var botH: CGFloat
    var gap: CGFloat
    var tipRatio: CGFloat
    /// 右端细颈高度（与图标块同高）
    var endH: CGFloat = 30

    func path(in r: CGRect) -> Path {
        let w = r.width
        let minX = r.minX, maxX = r.maxX, minY = r.minY, maxY = r.maxY
        let tipX = minX + w * tipRatio

        let topMid = minY + topH / 2
        let botMid = minY + topH + gap + botH / 2
        let notchMid = minY + topH + gap / 2

        // 细颈：以上/下段的中线为中心，高度 endH，并夹在各自段的范围内
        let tNeckTop = max(minY, topMid - endH / 2)
        let tNeckBot = min(minY + topH, topMid + endH / 2)
        let bNeckTop = max(minY + topH + gap, botMid - endH / 2)
        let bNeckBot = min(maxY, botMid + endH / 2)
        let cr = min(10, min(w, endH) * 0.3, max(2, min(tNeckBot - tNeckTop, bNeckBot - bNeckTop) / 2))

        var p = Path()
        // 左上角 → 上颈顶边（顶边向右下收窄）
        p.move(to: CGPoint(x: minX + cr, y: minY))
        p.addCurve(to: CGPoint(x: maxX - cr, y: tNeckTop),
                   control1: CGPoint(x: minX + w * 0.38, y: minY),
                   control2: CGPoint(x: maxX - w * 0.22, y: tNeckTop))
        p.addQuadCurve(to: CGPoint(x: maxX, y: tNeckTop + cr), control: CGPoint(x: maxX, y: tNeckTop))
        // 上颈右边缘
        p.addLine(to: CGPoint(x: maxX, y: tNeckBot - cr))
        p.addQuadCurve(to: CGPoint(x: maxX - cr, y: tNeckBot), control: CGPoint(x: maxX, y: tNeckBot))
        // 上段内壁：向左下弯到尖点
        p.addCurve(to: CGPoint(x: tipX, y: notchMid),
                   control1: CGPoint(x: maxX - w * 0.30, y: tNeckBot),
                   control2: CGPoint(x: tipX + w * 0.08, y: notchMid))
        // 下段内壁：从尖点向右下弯到下颈顶边
        p.addCurve(to: CGPoint(x: maxX - cr, y: bNeckTop),
                   control1: CGPoint(x: tipX + w * 0.08, y: notchMid),
                   control2: CGPoint(x: maxX - w * 0.30, y: bNeckTop))
        p.addQuadCurve(to: CGPoint(x: maxX, y: bNeckTop + cr), control: CGPoint(x: maxX, y: bNeckTop))
        // 下颈右边缘
        p.addLine(to: CGPoint(x: maxX, y: bNeckBot - cr))
        p.addQuadCurve(to: CGPoint(x: maxX - cr, y: bNeckBot), control: CGPoint(x: maxX, y: bNeckBot))
        // 下颈底边 → 左下角（底边向右上收窄）
        p.addCurve(to: CGPoint(x: minX + cr, y: maxY),
                   control1: CGPoint(x: maxX - w * 0.22, y: bNeckBot),
                   control2: CGPoint(x: minX + w * 0.38, y: maxY))
        p.addQuadCurve(to: CGPoint(x: minX, y: maxY - cr), control: CGPoint(x: minX, y: maxY))
        // 左侧竖边（全高）
        p.addLine(to: CGPoint(x: minX, y: minY + cr))
        p.addQuadCurve(to: CGPoint(x: minX + cr, y: minY), control: CGPoint(x: minX, y: minY))
        p.closeSubpath()
        return p
    }
}

// MARK: - 耗电 App 行

struct PowerAppRowView: View {
    let rank: Int
    let app: PowerAppRow
    var body: some View {
        HStack(spacing: 11) {
            Text("\(rank)")
                .font(.bNum(11.5, .bold)).foregroundStyle(Color.bText3).frame(width: 16, alignment: .leading)
            Group {
                if let icon = app.icon {
                    Image(nsImage: icon).resizable().interpolation(.high)
                } else {
                    Image(systemName: "gearshape.2.fill").resizable().padding(6).foregroundStyle(Color.bText2)
                }
            }
            .frame(width: 32, height: 32)
            .background(Color.bOverlay(0.06), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))

            VStack(alignment: .leading, spacing: 5) {
                Text(app.name).font(.bText(12.5, .medium)).foregroundStyle(Color.bText).lineLimit(1)
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.bOverlay(0.06))
                        Capsule()
                            .fill(LinearGradient(colors: [Color.bBlue.opacity(0.5), Color.bBlue], startPoint: .leading, endPoint: .trailing))
                            .frame(width: max(4, geo.size.width * CGFloat(max(0.02, min(1, app.share)))))
                            .animation(.snappy(duration: 0.4), value: app.share)
                    }
                }
                .frame(height: 5)
            }
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 1) {
                Text(String(format: "%.1f%%", app.cpu)).font(.bNum(13.5, .bold)).foregroundStyle(Color.bText).monospacedDigit()
                Text(String(format: L("占比 %.0f%%"), app.share * 100)).font(.bText(10)).foregroundStyle(Color.bText3)
            }
            .frame(width: 74, alignment: .trailing)
        }
    }
}

// MARK: - 信息行

struct InfoRow: View {
    let label: String
    let value: String
    var color: Color = .bText
    /// 紧凑场景（多列网格）：数值单行，放不下时缩小字号而不是折行 / 截断
    var singleLine: Bool = false
    var body: some View {
        // 标签固定最小宽度，数值右对齐且允许换行，长路径不再溢出卡片
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(Lt(label)).font(.bText(12)).foregroundStyle(Color.bText2)
                .lineLimit(2).fixedSize(horizontal: false, vertical: true)
                .frame(minWidth: 72, alignment: .leading)
            Spacer(minLength: 8)
            if singleLine {
                Text(Lt(value)).font(.bNum(12.5, .semibold)).foregroundStyle(color).monospacedDigit()
                    .lineLimit(1).minimumScaleFactor(0.7)
                    .frame(maxWidth: .infinity, alignment: .trailing)
            } else {
                Text(Lt(value)).font(.bNum(12.5, .semibold)).foregroundStyle(color).monospacedDigit()
                    .multilineTextAlignment(.trailing)
                    .lineLimit(2).fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}
