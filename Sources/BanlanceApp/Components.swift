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
        Group {
            if power.available {
                content
            } else {
                VStack(spacing: 8) {
                    Image(systemName: "bolt.slash")
                        .font(.system(size: 18, weight: .light))
                        .foregroundStyle(Color.bText3)
                    Text(L("需要特权 Helper 才能读取实时功率"))
                        .font(.bText(11)).foregroundStyle(Color.bText3)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.bInset))
            }
        }
        .frame(height: height)
    }

    // MARK: 主视图

    private var content: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 8) {
                if pluggedIn {
                    metric(title: L("适配器输入"), watts: power.adapterIn, tint: .bBlue, glyph: "powerplug")
                    chevron
                    metric(title: L("系统使用"), watts: power.system, tint: .bPurple, glyph: "cpu")
                    chevron
                    metric(title: power.battery >= 0 ? L("电池充入") : L("电池放出"),
                           watts: abs(power.battery),
                           tint: power.battery >= 0 ? .bGreen : .bOrange,
                           glyph: "battery.100")
                } else {
                    metric(title: L("电池供电"), watts: abs(power.battery), tint: .bOrange, glyph: "battery.75")
                    chevron
                    metric(title: L("系统使用"), watts: power.system, tint: .bPurple, glyph: "cpu")
                    Spacer(minLength: 0)
                    Text(L("未接电源"))
                        .font(.bText(10.5, .medium))
                        .foregroundStyle(Color.bText3)
                        .padding(.horizontal, 8).padding(.vertical, 4)
                        .background(Capsule().fill(Color.bInset))
                }
            }

            balanceBar

            HStack(spacing: 6) {
                Circle().fill(power.battery >= 0 ? Color.bGreen : Color.bOrange).frame(width: 5, height: 5)
                Text(pluggedIn
                     ? L("适配器功率 = 系统消耗 + 电池充入，差额来自转换损耗")
                     : L("电池正在为整机供电，接上电源可降低循环损耗"))
                    .font(.bText(10.5))
                    .foregroundStyle(Color.bText3)
                    .lineLimit(1)
                Spacer(minLength: 0)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Color.bPanel)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(Color.white.opacity(0.06), lineWidth: 1)
        )
    }

    private var chevron: some View {
        Image(systemName: "chevron.right")
            .font(.system(size: 9, weight: .bold))
            .foregroundStyle(Color.bText3.opacity(0.7))
    }

    private func metric(title: String, watts: Double, tint: Color, glyph: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 4) {
                Image(systemName: glyph)
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(tint.opacity(0.9))
                Text(title)
                    .font(.bText(10.5, .medium))
                    .foregroundStyle(Color.bText3)
                    .lineLimit(1)
            }
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(String(format: "%.1f", watts))
                    .font(.system(size: watts >= 100 ? 22 : 24, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(Color.bText)
                    .contentTransition(.numericText())
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Text("W")
                    .font(.bText(10, .semibold))
                    .foregroundStyle(Color.bText3)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(tint.opacity(0.10))
        )
        .overlay(alignment: .leading) {
            RoundedRectangle(cornerRadius: 2)
                .fill(tint)
                .frame(width: 2.5)
                .padding(.vertical, 10)
                .padding(.leading, 6)
        }
        .animation(.easeOut(duration: 0.25), value: watts)
    }

    /// 一条极简分割条：紫=系统，绿/橙=电池，灰=损耗
    private var balanceBar: some View {
        let total = max(power.system + abs(power.battery), 0.1)
        let sysFrac = min(1, max(0, power.system / total))
        let battFrac = min(1, max(0, abs(power.battery) / total))
        let tint: Color = power.battery >= 0 ? .bGreen : .bOrange
        return VStack(spacing: 6) {
            GeometryReader { geo in
                let w = geo.size.width
                HStack(spacing: 2) {
                    Capsule().fill(Color.bPurple.opacity(power.system > 0.2 ? 0.85 : 0.12))
                        .frame(width: max(2, w * sysFrac - 1))
                    Capsule().fill(tint.opacity(abs(power.battery) > 0.2 ? 0.85 : 0.12))
                }
            }
            .frame(height: 7)
            .background(Capsule().fill(Color.bInset))

            HStack(spacing: 12) {
                legendDot(color: .bPurple, text: String(format: L("系统 %.0f%%"), sysFrac * 100))
                legendDot(color: tint, text: String(format: L("电池 %.0f%%"), battFrac * 100))
                Spacer(minLength: 0)
                Text(L("实时估算"))
                    .font(.bText(9.5))
                    .foregroundStyle(Color.bText3.opacity(0.7))
            }
        }
        .animation(.easeOut(duration: 0.35), value: power.system)
        .animation(.easeOut(duration: 0.35), value: power.battery)
    }

    private func legendDot(color: Color, text: String) -> some View {
        HStack(spacing: 5) {
            Circle().fill(color.opacity(0.9)).frame(width: 5, height: 5)
            Text(text).font(.bText(10)).foregroundStyle(Color.bText3)
        }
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
