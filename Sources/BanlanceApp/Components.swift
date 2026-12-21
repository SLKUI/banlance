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

// MARK: - 实时功率分流图

struct PowerFlowView: View {
    let power: PowerSplit
    let pluggedIn: Bool
    var height: CGFloat = 214

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            let midY = h / 2
            let boxW: CGFloat = min(168, w * 0.27)
            let boxH: CGFloat = 56
            let leftRect = CGRect(x: 0, y: midY - boxH / 2, width: boxW, height: boxH)
            let rightX = w - boxW
            let sysRect = CGRect(x: rightX, y: midY - 74, width: boxW, height: boxH)
            let batRect = CGRect(x: rightX, y: midY + 18, width: boxW, height: boxH)

            if power.available && !pluggedIn {
                // 未接电源：电池 → 电脑供电
                TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: false)) { timeline in
                    let phase = timeline.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 1.0)
                    let ctx = BatteryFlowContext(left: leftRect, sys: CGRect(x: rightX, y: midY - boxH / 2, width: boxW, height: boxH), phase: phase, watts: abs(power.battery))
                    Canvas { context, _ in ctx.draw(in: &context) }
                }
                .overlay(alignment: .topLeading) {
                    boxLabel(caption: L("电池供电"), watts: abs(power.battery), tint: .bOrange,
                             note: String(format: "−%.1f W", abs(power.battery)))
                        .frame(width: boxW, height: boxH)
                        .position(x: boxW / 2, y: midY)
                    boxLabel(caption: L("系统使用"), watts: power.system, tint: .bPurple,
                             note: String(format: "%.1f W", power.system))
                        .frame(width: boxW, height: boxH)
                        .position(x: rightX + boxW / 2, y: midY)
                    Text(L("使用电池供电：电池 → 电脑"))
                        .font(.bText(10.5)).foregroundStyle(Color.bText3)
                        .position(x: w / 2, y: midY - boxH / 2 - 22)
                }
            } else if power.available && pluggedIn {
                TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: false)) { timeline in
                    let phase = timeline.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 1.0)
                    let ctx = FlowContext(left: leftRect, sys: sysRect, bat: batRect, phase: phase, power: power)
                    Canvas { context, _ in ctx.draw(in: &context) }
                }
                .overlay(alignment: .topLeading) {
                    labels(boxW: boxW, boxH: boxH, midY: midY, rightX: rightX, w: w)
                }
            } else {
                EmptyHint(icon: "bolt.slash", text: pluggedIn ? L("未读到功率遥测数据") : L("当前使用电池供电，未检测到适配器输入"))
            }
        }
        .frame(height: height)
    }

    @ViewBuilder
    private func labels(boxW: CGFloat, boxH: CGFloat, midY: CGFloat, rightX: CGFloat, w: CGFloat) -> some View {
        // 适配器
        boxLabel(caption: L("适配器输入"), watts: power.adapterIn, tint: .bBlue, note: String(format: "%.1f W", power.adapterIn))
            .frame(width: boxW, height: boxH)
            .position(x: boxW / 2, y: midY)
        // 系统
        boxLabel(caption: L("系统使用"), watts: power.system, tint: .bPurple, note: String(format: "%.1f W", power.system))
            .frame(width: boxW, height: boxH)
            .position(x: rightX + boxW / 2, y: midY - 46)
        // 电池
        let battCharging = power.battery >= 0
        boxLabel(caption: battCharging ? L("电池充入") : L("电池放出"), watts: abs(power.battery),
                 tint: battCharging ? .bGreen : .bOrange,
                 note: String(format: "%@%.1f W", battCharging ? "+" : "−", abs(power.battery)))
            .frame(width: boxW, height: boxH)
            .position(x: rightX + boxW / 2, y: midY + 46)
    }

    private func boxLabel(caption: String, watts: Double, tint: Color, note: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(caption).font(.bText(10.5, .medium)).foregroundStyle(Color.bText3)
            Text(note).font(.bNum(19, .bold)).foregroundStyle(tint).monospacedDigit()
                .contentTransition(.numericText())
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .padding(.horizontal, 13)
        .background(
            RoundedRectangle(cornerRadius: 13, style: .continuous)
                .fill(tint.opacity(0.10))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 13, style: .continuous)
                .strokeBorder(tint.opacity(0.35), lineWidth: 1)
        )
    }
}

/// 未接电源时的单向流量：电池 → 系统
private struct BatteryFlowContext {
    let left: CGRect
    let sys: CGRect
    let phase: Double
    let watts: Double

    func draw(in ctx: inout GraphicsContext) {
        let a = CGPoint(x: left.maxX, y: left.midY)
        let b = CGPoint(x: sys.minX, y: sys.midY)
        let width: CGFloat = 2.5 + 5.5 * min(1, watts / 60)
        let dx = b.x - a.x
        var p = Path()
        p.move(to: a)
        p.addCurve(to: b,
                   control1: CGPoint(x: a.x + dx * 0.45, y: a.y),
                   control2: CGPoint(x: b.x - dx * 0.35, y: b.y))
        ctx.stroke(p, with: .color(Color.bOrange.opacity(0.16)), style: StrokeStyle(lineWidth: width + 5, lineCap: .round))
        let start = CGFloat(phase * 0.5)
        let seg1 = p.trimmedPath(from: start, to: min(1.0, start + 0.5))
        let seg2 = p.trimmedPath(from: 0, to: min(1.0, start))
        ctx.stroke(seg1, with: .color(.bOrange), style: StrokeStyle(lineWidth: width, lineCap: .round, dash: [7, 11]))
        ctx.stroke(seg2, with: .color(.bOrange), style: StrokeStyle(lineWidth: width, lineCap: .round, dash: [7, 11]))
        // 箭头
        var head = Path()
        let tip = b
        head.move(to: CGPoint(x: tip.x - 11, y: tip.y - 7))
        head.addLine(to: tip)
        head.addLine(to: CGPoint(x: tip.x - 11, y: tip.y + 7))
        ctx.stroke(head, with: .color(.bOrange), style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
    }
}

private struct FlowContext {
    let left: CGRect
    let sys: CGRect
    let bat: CGRect
    let phase: Double
    let power: PowerSplit

    func draw(in ctx: inout GraphicsContext) {
        let start = CGPoint(x: left.maxX, y: left.midY)
        let sysEnd = CGPoint(x: sys.minX, y: sys.midY)
        let batEnd = CGPoint(x: bat.minX, y: bat.midY)
        let total = max(abs(power.adapterIn), 1)
        let sysW = 2.5 + 5.5 * min(1, abs(power.system) / total)
        let batW = 1.8 + 5.5 * min(1, abs(power.battery) / total)
        let batColor: Color = power.battery >= 0 ? .bGreen : .bOrange

        curve(&ctx, from: start, to: sysEnd, color: .bPurple, width: sysW)
        if abs(power.battery) > 0.2 {
            curve(&ctx, from: start, to: batEnd, color: batColor, width: batW)
        } else {
            // 电池无功率流动：画一条静止的虚线
            var p = Path()
            p.move(to: start)
            p.addCurve(to: batEnd, control1: CGPoint(x: start.x + (batEnd.x - start.x) * 0.45, y: start.y),
                       control2: CGPoint(x: batEnd.x - (batEnd.x - start.x) * 0.35, y: batEnd.y))
            ctx.stroke(p, with: .color(batColor.opacity(0.22)), style: StrokeStyle(lineWidth: 2, lineCap: .round, dash: [3, 7]))
        }
    }

    private func curve(_ ctx: inout GraphicsContext, from a: CGPoint, to b: CGPoint, color: Color, width: CGFloat) {
        let dx = b.x - a.x
        let c1 = CGPoint(x: a.x + dx * 0.45, y: a.y)
        let c2 = CGPoint(x: b.x - dx * 0.35, y: b.y)
        var p = Path()
        p.move(to: a)
        p.addCurve(to: b, control1: c1, control2: c2)

        // 底轨
        ctx.stroke(p, with: .color(color.opacity(0.16)), style: StrokeStyle(lineWidth: width + 5, lineCap: .round))
        // 流动虚线（用 trim 实现相位流动）
        let trimStart = phase * 0.5
        let trimmed = p.trimmedPath(from: CGFloat(trimStart), to: CGFloat(min(1.0, trimStart + 0.5)))
        let trimmed2 = p.trimmedPath(from: 0, to: CGFloat(min(1.0, trimStart)))
        ctx.stroke(trimmed, with: .color(color), style: StrokeStyle(lineWidth: width, lineCap: .round, dash: [7, 11]))
        ctx.stroke(trimmed2, with: .color(color), style: StrokeStyle(lineWidth: width, lineCap: .round, dash: [7, 11]))

        // 箭头
        let dx2 = b.x - a.x
        let dir = CGVector(dx: dx2 >= 0 ? 1 : -1, dy: 0.12)
        let len: CGFloat = 9
        var arrow = Path()
        let base = CGPoint(x: b.x - dir.dx * 2, y: b.y - 1)
        arrow.move(to: CGPoint(x: base.x - len * dir.dx, y: base.y - len * 0.55))
        arrow.addLine(to: base)
        arrow.addLine(to: CGPoint(x: base.x - len * dir.dx, y: base.y + len * 0.55))
        ctx.stroke(arrow, with: .color(color), style: StrokeStyle(lineWidth: 2.4, lineCap: .round, lineJoin: .round))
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
    var body: some View {
        HStack {
            Text(Lt(label)).font(.bText(12)).foregroundStyle(Color.bText2).lineLimit(2).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 10)
            Text(Lt(value)).font(.bNum(12.5, .semibold)).foregroundStyle(color).monospacedDigit()
                .lineLimit(1).fixedSize(horizontal: true, vertical: false).multilineTextAlignment(.trailing)
        }
    }
}
