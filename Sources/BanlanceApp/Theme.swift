import SwiftUI
import BanlanceKit
import AppKit

// MARK: - 设计令牌

extension Color {
    init(hex: UInt32, alpha: Double = 1) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xFF) / 255.0,
                  green: Double((hex >> 8) & 0xFF) / 255.0,
                  blue: Double(hex & 0xFF) / 255.0,
                  opacity: alpha)
    }

    /// 随系统外观（浅色 / 深色）自动切换的语义色
    static func adaptive(light: UInt32, dark: UInt32, lightAlpha: Double = 1, darkAlpha: Double = 1) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            let hex = isDark ? dark : light
            return NSColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255.0,
                           green: CGFloat((hex >> 8) & 0xFF) / 255.0,
                           blue: CGFloat(hex & 0xFF) / 255.0,
                           alpha: isDark ? darkAlpha : lightAlpha)
        })
    }

    /// 覆盖层颜色：深色模式用白色叠加，浅色模式用黑色叠加
    static func bOverlay(_ alpha: Double) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            return isDark ? NSColor(white: 1, alpha: alpha) : NSColor(white: 0, alpha: min(0.16, alpha * 0.95))
        })
    }

    static let bBg = adaptive(light: 0xF4F5F9, dark: 0x17171C)
    static let bSidebar = adaptive(light: 0xECEEF5, dark: 0x131318)
    static let bPanel = adaptive(light: 0xFFFFFF, dark: 0x1C1C24)
    static let bCardTop = adaptive(light: 0xFFFFFF, dark: 0x24242F)
    static let bCardBottom = adaptive(light: 0xF2F3F9, dark: 0x1C1C25)
    static let bInset = adaptive(light: 0xECEFF5, dark: 0x14141A)
    static let bStroke = bOverlay(0.07)
    static let bStrokeStrong = bOverlay(0.12)
    static let bText = adaptive(light: 0x1A1C23, dark: 0xF3F4F8)
    static let bText2 = adaptive(light: 0x545969, dark: 0xA2A5B4)
    static let bText3 = adaptive(light: 0x6B7182, dark: 0x8C90A3)
    // 功率分流图：半透明玻璃块（深色模式下呈现深灰玻璃，浅色模式下为浅灰白玻璃）
    static let bFlowBoard = adaptive(light: 0xFFFFFF, dark: 0x2A2A33, lightAlpha: 0.45, darkAlpha: 0.40)
    static let bFlowBandTop = adaptive(light: 0xFFFFFF, dark: 0x5A5A66, lightAlpha: 0.70, darkAlpha: 0.45)
    static let bFlowBandBottom = adaptive(light: 0xD9DDE8, dark: 0x2E2E38, lightAlpha: 0.55, darkAlpha: 0.50)
    static let bFlowBand = adaptive(light: 0xE6E9F2, dark: 0x3A3A46, lightAlpha: 0.60, darkAlpha: 0.50)
    static let bFlowEdge = adaptive(light: 0x000000, dark: 0xFFFFFF, lightAlpha: 0.10, darkAlpha: 0.22)
    static let bFlowEdgeTop = adaptive(light: 0xFFFFFF, dark: 0xFFFFFF, lightAlpha: 1.0, darkAlpha: 0.35)
    static let bFlowEdgeBottom = adaptive(light: 0x000000, dark: 0x000000, lightAlpha: 0.08, darkAlpha: 0.30)
    static let bOrange = adaptive(light: 0xC26A00, dark: 0xFF9F0A)
    static let bGreen = adaptive(light: 0x1B8A3E, dark: 0x32D74B)
    static let bBlue = adaptive(light: 0x2563D9, dark: 0x4DA3FF)
    static let bPurple = adaptive(light: 0x7C3AC7, dark: 0xBF7AF0)
    static let bRed = adaptive(light: 0xC9362C, dark: 0xFF5A4E)
    static let bTeal = adaptive(light: 0x0B7C8C, dark: 0x45D0E6)
    static let bAmber = adaptive(light: 0x946800, dark: 0xFFD60A)
    /// 强调色填充上的前景色
    static let bOnAccent = adaptive(light: 0xFFFFFF, dark: 0x000000, lightAlpha: 0.96, darkAlpha: 0.88)
    /// 强调色填充上的次级前景色（深色模式用黑色，浅色模式用白色）
    static let bOnAccentSoft = adaptive(light: 0xFFFFFF, dark: 0x000000, lightAlpha: 0.92, darkAlpha: 0.85)
    static let bToastBg = adaptive(light: 0xFFFFFF, dark: 0x101016, lightAlpha: 0.92, darkAlpha: 0.82)
    static let bTrack = adaptive(light: 0x000000, dark: 0x000000, lightAlpha: 0.10, darkAlpha: 0.35)
    static let bSwitchKnob = adaptive(light: 0xFFFFFF, dark: 0xFFFFFF)
    static let bSegmentSel = adaptive(light: 0xFFFFFF, dark: 0x474752)
    static let bCurveNode = adaptive(light: 0xFFFFFF, dark: 0xF4F5FA)
    static let bCurveGrid = bOverlay(0.055)
    static let bCurveGridStrong = bOverlay(0.14)
    static let bCurveGridSoft = bOverlay(0.04)
}

extension Font {
    static func bNum(_ size: CGFloat, _ weight: Font.Weight = .bold) -> Font {
        .system(size: size, weight: weight, design: .rounded)
    }
    static func bText(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        .system(size: size, weight: weight)
    }
}

// MARK: - 卡片

struct CardBackground: ViewModifier {
    var padding: CGFloat = 20
    var glow: Color? = nil
    @Environment(\.suppressCardChrome) private var suppressChrome

    func body(content: Content) -> some View {
        if suppressChrome {
            content.padding(padding)
        } else {
            chrome(content)
        }
    }

    @ViewBuilder
    private func chrome(_ content: Content) -> some View {
        content
            .padding(padding)
            .background(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(LinearGradient(colors: [.bCardTop, .bCardBottom], startPoint: .topLeading, endPoint: .bottomTrailing))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(
                        LinearGradient(colors: [(glow ?? Color.bOverlay(1)).opacity(glow == nil ? 0.09 : 0.35), Color.bOverlay(0.03)],
                                       startPoint: .topLeading, endPoint: .bottomTrailing),
                        lineWidth: 1)
            )
            .shadow(color: .black.opacity(0.18), radius: 16, x: 0, y: 8)
    }
}

extension View {
    func card(padding: CGFloat = 20, glow: Color? = nil) -> some View {
        modifier(CardBackground(padding: padding, glow: glow))
    }
}

// MARK: - 通用小组件

struct CardTitle: View {
    let title: String
    var subtitle: String? = nil
    var icon: String? = nil
    var tint: Color = .bText2
    var trailing: AnyView? = nil

    init(_ title: String, subtitle: String? = nil, icon: String? = nil, tint: Color = .bText2) {
        self.title = title; self.subtitle = subtitle; self.icon = icon; self.tint = tint
        self.trailing = nil
    }

    init<T: View>(_ title: String, subtitle: String? = nil, icon: String? = nil, tint: Color = .bText2, @ViewBuilder trailing: () -> T) {
        self.title = title; self.subtitle = subtitle; self.icon = icon; self.tint = tint
        self.trailing = AnyView(trailing())
    }

    var body: some View {
        HStack(alignment: .center, spacing: 10) {
            if let icon {
                Image(systemName: icon)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(tint)
                    .frame(width: 26, height: 26)
                    .background(tint.opacity(0.14), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(Lt(title)).font(.bText(15, .semibold)).foregroundStyle(Color.bText)
                if let subtitle {
                    Text(Lt(subtitle)).font(.bText(12)).foregroundStyle(Color.bText3).lineLimit(2)
                }
            }
            Spacer(minLength: 8)
            if let trailing { trailing }
        }
    }
}

struct Pill: View {
    let text: String
    var color: Color = .bGreen
    var icon: String? = nil
    var filled: Bool = false
    var body: some View {
        HStack(spacing: 5) {
            if let icon {
                Image(systemName: icon).font(.system(size: 10, weight: .bold))
            }
            Text(Lt(text)).font(.bText(11.5, .semibold))
        }
        .foregroundStyle(filled ? Color.bOnAccent : color)
        .padding(.horizontal, 9).padding(.vertical, 4.5)
        .background(filled ? color : color.opacity(0.14), in: Capsule())
    }
}

struct StatBlock: View {
    let label: String
    let value: String
    var unit: String? = nil
    var color: Color = .bText
    var icon: String? = nil
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 5) {
                if let icon { Image(systemName: icon).font(.system(size: 10.5, weight: .semibold)).foregroundStyle(color.opacity(0.9)) }
                Text(Lt(label)).font(.bText(11.5, .medium)).foregroundStyle(Color.bText2)
            }
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(Lt(value)).font(.bNum(22, .bold)).foregroundStyle(color).monospacedDigit()
                    .contentTransition(.numericText())
                if let unit { Text(unit).font(.bText(11.5, .medium)).foregroundStyle(Color.bText3) }
            }
        }
    }
}

// MARK: - 动画数字

struct AnimatedNumber: View {
    let value: Double
    var decimals: Int = 0
    var size: CGFloat = 40
    var weight: Font.Weight = .bold
    var color: Color = .bText
    var suffix: String? = nil
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 2) {
            Text(String(format: "%.\(decimals)f", value))
                .font(.bNum(size, weight))
                .foregroundStyle(color)
                .monospacedDigit()
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
                .contentTransition(.numericText())
                .animation(.snappy(duration: 0.35), value: value)
            if let suffix {
                Text(suffix).font(.bText(max(11, size * 0.34), .medium)).foregroundStyle(Color.bText3)
            }
        }
    }
}

// MARK: - 自定义滑杆

struct BSlider: View {
    @Binding var value: Double
    var range: ClosedRange<Double>
    var step: Double = 1
    var tint: Color = .bOrange
    var onEditingChanged: ((Bool) -> Void)? = nil
    @State private var dragging = false

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let frac = (value - range.lowerBound) / (range.upperBound - range.lowerBound)
            let x = max(10, min(w - 10, CGFloat(frac) * w))
            ZStack(alignment: .leading) {
                Capsule().fill(Color.bOverlay(0.08)).frame(height: 6)
                Capsule()
                    .fill(LinearGradient(colors: [tint.opacity(0.65), tint], startPoint: .leading, endPoint: .trailing))
                    .frame(width: max(6, x), height: 6)
                Circle()
                    .fill(Color(hex: 0xFAFAFC))
                    .frame(width: dragging ? 24 : 21, height: dragging ? 24 : 21)
                    .overlay(Circle().stroke(tint.opacity(0.9), lineWidth: 2).padding(2))
                    .shadow(color: .black.opacity(0.45), radius: 5, y: 2)
                    .position(x: x, y: geo.size.height / 2)
                    .animation(.snappy(duration: 0.2), value: dragging)
            }
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged { g in
                    if !dragging { dragging = true; onEditingChanged?(true) }
                    let raw = Double(max(0, min(w, g.location.x)) / w) * (range.upperBound - range.lowerBound) + range.lowerBound
                    value = (raw / step).rounded() * step
                }
                .onEnded { _ in
                    dragging = false; onEditingChanged?(false)
                })
        }
        .frame(height: 26)
    }
}

// MARK: - 自定义开关

struct BSwitchStyle: ToggleStyle {
    var tint: Color = .bOrange
    func makeBody(configuration: Configuration) -> some View {
        Button {
            withAnimation(.snappy(duration: 0.22)) { configuration.isOn.toggle() }
        } label: {
            ZStack(alignment: configuration.isOn ? .trailing : .leading) {
                Capsule()
                    .fill(configuration.isOn ? tint : Color.bOverlay(0.13))
                    .frame(width: 40, height: 24)
                Circle()
                    .fill(Color.bSwitchKnob)
                    .frame(width: 18, height: 18)
                    .padding(3)
                    .shadow(color: .black.opacity(0.3), radius: 2, y: 1)
            }
        }
        .buttonStyle(.plain)
    }
}

// MARK: - 按钮

struct CapsuleButtonStyle: ButtonStyle {
    var tint: Color = .bOrange
    var filled: Bool = true
    var compact: Bool = false
    @Environment(\.isEnabled) private var enabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.bText(compact ? 12 : 13, .semibold))
            .foregroundStyle(filled ? Color.bOnAccent : tint)
            .padding(.horizontal, compact ? 12 : 16)
            .padding(.vertical, compact ? 7 : 9)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(filled ? tint : tint.opacity(0.13))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(filled ? Color.clear : tint.opacity(0.35), lineWidth: 1)
            )
            .opacity(enabled ? (configuration.isPressed ? 0.75 : 1) : 0.55)
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

struct IconButtonStyle: ButtonStyle {
    var tint: Color = .bText2
    var size: CGFloat = 32
    @Environment(\.isEnabled) private var enabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(tint)
            .frame(width: size, height: size)
            .background(Color.bOverlay(configuration.isPressed ? 0.12 : 0.06), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
            .opacity(enabled ? 1 : 0.3)
    }
}

// MARK: - 分段选择器

struct BSegmented<T: Hashable>: View {
    let options: [(T, String, String?)]   // value, title, icon
    @Binding var selection: T
    var tint: Color = .bBlue
    @Namespace private var ns

    /// macOS 原生风格：三段等宽、选中段为凸起的中性面 + 主题色加粗文字，指示块在段间平滑滑动。
    var body: some View {
        HStack(spacing: 2) {
            ForEach(Array(options.enumerated()), id: \.offset) { _, opt in segment(opt) }
        }
        .padding(3)
        .background(Color.bOverlay(0.06), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(Color.bOverlay(0.06), lineWidth: 1)
        )
    }

    private func segment(_ opt: (T, String, String?)) -> some View {
        let selected = opt.0 == selection
        return Button {
            withAnimation(.snappy(duration: 0.25)) { selection = opt.0 }
        } label: {
            HStack(spacing: 5) {
                if let icon = opt.2 {
                    Image(systemName: icon).font(.system(size: 11, weight: .semibold))
                }
                Text(opt.1)
                    .font(.bText(12, selected ? .semibold : .medium))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .foregroundStyle(selected ? tint : Color.bText2)
            .frame(maxWidth: .infinity)
            .frame(height: 26)
            .background {
                if selected {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Color.bSegmentSel)
                        .overlay(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .strokeBorder(Color.bOverlay(0.08), lineWidth: 1)
                        )
                        .shadow(color: .black.opacity(0.12), radius: 2, y: 1)
                        .matchedGeometryEffect(id: "seg", in: ns)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

// MARK: - 电量条（带上限标记）

struct ChargeBar: View {
    var percent: Double
    var limit: Double?
    var height: CGFloat = 14
    var showLimitTag: Bool = true

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let pct = CGFloat(max(0, min(100, percent)) / 100)
            ZStack(alignment: .leading) {
                Capsule().fill(Color.bTrack)
                    .overlay(Capsule().strokeBorder(Color.bOverlay(0.06), lineWidth: 1))
                Capsule()
                    .fill(LinearGradient(colors: [Color.bOrange.opacity(0.85), Color.bOrange], startPoint: .leading, endPoint: .trailing))
                    .frame(width: max(height, w * pct))
                    .animation(.snappy(duration: 0.5), value: percent)
                if let limit, showLimitTag {
                    let lx = w * CGFloat(max(0, min(100, limit)) / 100)
                    Rectangle()
                        .fill(Color.bGreen)
                        .frame(width: 2.5, height: height + 10)
                        .position(x: lx, y: height / 2)
                        .shadow(color: .bGreen.opacity(0.7), radius: 4)
                }
            }
        }
        .frame(height: height + 10)
    }
}

// MARK: - 叶片/环形仪表

struct RingGauge: View {
    var fraction: Double
    var tint: Color
    var lineWidth: CGFloat = 12
    var size: CGFloat = 150
    var body: some View {
        ZStack {
            Circle().stroke(Color.bOverlay(0.07), lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: max(0.001, min(1, fraction)))
                .stroke(AngularGradient(colors: [tint.opacity(0.55), tint, tint.opacity(0.85)], center: .center), style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .shadow(color: tint.opacity(0.45), radius: 8)
                .animation(.snappy(duration: 0.6), value: fraction)
        }
        .frame(width: size, height: size)
    }
}

// MARK: - 迷你走势图（Sparkline）

struct Sparkline: View {
    var values: [Double]
    var tint: Color
    var lineWidth: CGFloat = 2
    var fill: Bool = true
    var body: some View {
        GeometryReader { geo in
            let pts = normalize(values, in: geo.size)
            if pts.count >= 2 {
                ZStack {
                    if fill {
                        smoothPath(pts, closedTo: geo.size.height)
                            .fill(LinearGradient(colors: [tint.opacity(0.28), tint.opacity(0.0)], startPoint: .top, endPoint: .bottom))
                    }
                    smoothPath(pts)
                        .stroke(LinearGradient(colors: [tint.opacity(0.7), tint], startPoint: .leading, endPoint: .trailing),
                                style: StrokeStyle(lineWidth: lineWidth, lineCap: .round, lineJoin: .round))
                }
            } else {
                Capsule().fill(Color.bOverlay(0.05))
            }
        }
    }

    private func normalize(_ vals: [Double], in size: CGSize) -> [CGPoint] {
        guard vals.count >= 2, size.width > 1, size.height > 1 else { return [] }
        let mn = vals.min()!, mx = vals.max()!
        let span = max(mx - mn, 0.001)
        let pad: CGFloat = 4
        return vals.enumerated().map { i, v in
            let x = CGFloat(i) / CGFloat(vals.count - 1) * size.width
            let y = size.height - pad - CGFloat((v - mn) / span) * (size.height - pad * 2)
            return CGPoint(x: x, y: y)
        }
    }

    private func smoothPath(_ pts: [CGPoint], closedTo baseY: CGFloat? = nil) -> Path {
        var p = Path()
        guard let first = pts.first else { return p }
        p.move(to: first)
        for i in 0..<(pts.count - 1) {
            let a = pts[i], b = pts[i + 1]
            let mid = CGPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2)
            p.addQuadCurve(to: mid, control: a)
            if i == pts.count - 2 { p.addLine(to: b) }
        }
        if let baseY, let last = pts.last, let firstPt = pts.first {
            p.addLine(to: CGPoint(x: last.x, y: baseY))
            p.addLine(to: CGPoint(x: firstPt.x, y: baseY))
            p.closeSubpath()
        }
        return p
    }
}

// MARK: - 多序列折线图（自绘，时间轴）

struct ChartSeries: Identifiable {
    var id = UUID()
    var name: String
    var color: Color
    var points: [(Date, Double)]
}

struct TimeSeriesChart: View {
    var series: [ChartSeries]
    var unit: String
    var yPad: Double = 0
    var height: CGFloat = 190
    var emptyText: String = L("暂无历史采样")

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if series.allSatisfy({ $0.points.count < 2 }) {
                ZStack {
                    RoundedRectangle(cornerRadius: 12).fill(Color.bInset)
                    Text(emptyText).font(.bText(12.5)).foregroundStyle(Color.bText3)
                }
                .frame(height: height)
            } else {
                GeometryReader { geo in
                    let allVals = series.flatMap { $0.points.map(\.1) }
                    let mn = (allVals.min() ?? 0) - yPad
                    let mx = (allVals.max() ?? 1) + yPad
                    let span = max(mx - mn, 0.001)
                    let allDates = series.flatMap { $0.points.map(\.0) }
                    let t0 = allDates.min() ?? Date()
                    let t1 = allDates.max() ?? Date()
                    let dt = max(t1.timeIntervalSince(t0), 1)
                    let padL: CGFloat = 38, padB: CGFloat = 20, padT: CGFloat = 8, padR: CGFloat = 8
                    let plotW = geo.size.width - padL - padR
                    let plotH = geo.size.height - padT - padB

                    ZStack(alignment: .topLeading) {
                        // 网格
                        ForEach(0..<4, id: \.self) { i in
                            let y = padT + plotH * CGFloat(i) / 3
                            Path { p in p.move(to: CGPoint(x: padL, y: y)); p.addLine(to: CGPoint(x: geo.size.width - padR, y: y)) }
                                .stroke(Color.bOverlay(0.055), style: StrokeStyle(lineWidth: 1, dash: [3, 4]))
                            let v = mx - span * Double(i) / 3
                            Text(String(format: v >= 100 ? "%.0f" : "%.1f", v))
                                .font(.system(size: 9.5, weight: .medium, design: .rounded)).foregroundStyle(Color.bText3)
                                .frame(width: padL - 6, alignment: .trailing)
                                .offset(x: 0, y: y - 6)
                        }
                        // 时间刻度
                        Text(timeLabel(t0)).font(.bText(9.5)).foregroundStyle(Color.bText3).offset(x: padL, y: geo.size.height - 14)
                        Text(timeLabel(t1)).font(.bText(9.5)).foregroundStyle(Color.bText3).frame(maxWidth: .infinity, alignment: .trailing).offset(x: -padR, y: geo.size.height - 14)
                        // 序列
                        ForEach(series) { s in
                            let pts = s.points.map { pt -> CGPoint in
                                let x = padL + CGFloat(pt.0.timeIntervalSince(t0) / dt) * plotW
                                let y = padT + plotH - CGFloat((pt.1 - mn) / span) * plotH
                                return CGPoint(x: x, y: y)
                            }
                            if pts.count >= 2 {
                                linePath(pts).stroke(s.color, style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                                areaPath(pts, base: padT + plotH).fill(LinearGradient(colors: [s.color.opacity(0.18), s.color.opacity(0)], startPoint: .top, endPoint: .bottom))
                                if let last = pts.last {
                                    Circle().fill(s.color).frame(width: 6, height: 6).position(last)
                                }
                            }
                        }
                    }
                }
                .frame(height: height)
                HStack(spacing: 14) {
                    ForEach(series) { s in
                        HStack(spacing: 5) {
                            Circle().fill(s.color).frame(width: 7, height: 7)
                            Text(s.name).font(.bText(11)).foregroundStyle(Color.bText2)
                            if let last = s.points.last {
                                Text(String(format: "%.1f%@", last.1, unit)).font(.bNum(11.5, .semibold)).foregroundStyle(s.color).monospacedDigit()
                            }
                        }
                    }
                }
            }
        }
    }

    private func linePath(_ pts: [CGPoint]) -> Path {
        var p = Path(); guard let f = pts.first else { return p }
        p.move(to: f)
        for pt in pts.dropFirst() { p.addLine(to: pt) }
        return p
    }

    private func areaPath(_ pts: [CGPoint], base: CGFloat) -> Path {
        var p = linePath(pts)
        if let last = pts.last, let first = pts.first {
            p.addLine(to: CGPoint(x: last.x, y: base))
            p.addLine(to: CGPoint(x: first.x, y: base))
            p.closeSubpath()
        }
        return p
    }

    private func timeLabel(_ d: Date) -> String {
        let f = DateFormatter()
        let cal = Calendar.current
        if cal.isDateInToday(d) { f.dateFormat = "HH:mm" } else { f.dateFormat = "M/d HH:mm" }
        return f.string(from: d)
    }
}
