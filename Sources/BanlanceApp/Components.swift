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

// MARK: - 实时功率分流图（桑基流动，玻璃质感）

struct PowerFlowView: View {
    let power: PowerSplit
    let pluggedIn: Bool
    var height: CGFloat = 214

    var body: some View {
        Group {
            if power.available {
                VStack(alignment: .leading, spacing: 8) {
                    SankeyFlow(power: power, pluggedIn: pluggedIn)
                        .frame(maxWidth: .infinity)
                        .frame(height: max(96, height - 34))
                    HStack(spacing: 6) {
                        Circle().fill(pluggedIn ? Color.bBlue : Color.bOrange).frame(width: 5, height: 5)
                        Text(pluggedIn ? L("差额为转换损耗") : L("电池供电中"))
                            .font(.bText(10.5)).foregroundStyle(Color.bText3).lineLimit(1)
                    }
                }
                .frame(height: height, alignment: .topLeading)
            } else {
                VStack(spacing: 8) {
                    Image(systemName: "bolt.slash").font(.system(size: 18, weight: .light)).foregroundStyle(Color.bText3)
                    Text(L("需要特权 Helper 才能读取实时功率")).font(.bText(11)).foregroundStyle(Color.bText3)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .frame(height: height)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.bInset))
            }
        }
    }
}

private struct SankeyFlow: View {
    let power: PowerSplit
    let pluggedIn: Bool

    var body: some View {
        GeometryReader { g in
            let w = max(240, g.size.width)
            let h = max(88, g.size.height)
            let nodeW: CGFloat = min(104, max(76, w * 0.22))
            let nodeH: CGFloat = min(70, (h - 12) / 2 - 6)
            let bandX0: CGFloat = nodeW + 10
            let bandX1: CGFloat = max(bandX0 + 20, w - nodeW - 12)
            let leftMid: CGFloat = h / 2
            let bandH: CGFloat = max(20, h - 30)
            let sysW = max(power.system, 0)
            let batW = abs(power.battery)
            let total = max(sysW + batW, 0.01)
            let sysRatio = CGFloat(sysW / total)
            let sysH = max(12, bandH * sysRatio)
            let batH = max(6, bandH - sysH)
            let topMid: CGFloat = nodeH / 2 + 2
            let bottomMid: CGFloat = h - nodeH / 2 - 2

            ZStack(alignment: .topLeading) {
                Canvas { ctx, _ in
                    func ribbon(topStart: CGFloat, height hh: CGFloat, topEnd: CGFloat, tint: Color) {
                        var path = Path()
                        let c1 = bandX0 + (bandX1 - bandX0) * 0.42
                        let c2 = bandX0 + (bandX1 - bandX0) * 0.58
                        path.move(to: CGPoint(x: bandX0, y: topStart))
                        path.addCurve(to: CGPoint(x: bandX1, y: topEnd),
                                      control1: CGPoint(x: c1, y: topStart),
                                      control2: CGPoint(x: c2, y: topEnd))
                        path.addLine(to: CGPoint(x: bandX1, y: topEnd + hh))
                        path.addCurve(to: CGPoint(x: bandX0, y: topStart + hh),
                                      control1: CGPoint(x: c2, y: topEnd + hh),
                                      control2: CGPoint(x: c1, y: topStart + hh))
                        path.closeSubpath()
                        ctx.fill(path, with: .linearGradient(
                            Gradient(colors: [tint.opacity(0.55), tint.opacity(0.18)]),
                            startPoint: CGPoint(x: bandX0, y: leftMid),
                            endPoint: CGPoint(x: bandX1, y: leftMid)))
                    }
                    ribbon(topStart: leftMid - bandH / 2, height: sysH, topEnd: topMid - sysH / 2, tint: .bPurple)
                    if batH > 8 {
                        ribbon(topStart: leftMid + bandH / 2 - batH, height: batH,
                               topEnd: bottomMid - batH / 2, tint: .bGreen)
                    }
                }

                node(width: nodeW, height: min(96, h - 16),
                     icon: pluggedIn ? "powerplug.fill" : "battery.75",
                     tint: pluggedIn ? .bBlue : .bOrange,
                     value: String(format: "%.1f W", pluggedIn ? power.adapterIn : abs(power.battery)),
                     caption: pluggedIn ? L("适配器") : L("电池供电"))
                    .frame(width: nodeW, height: min(96, h - 16))
                    .offset(y: (h - min(96, h - 16)) / 2)

                node(width: nodeW, height: nodeH, icon: "cpu", tint: .bPurple,
                     value: String(format: "%.1f W", power.system), caption: L("系统使用"))
                    .frame(width: nodeW, height: nodeH)
                    .offset(x: w - nodeW, y: 2)

                node(width: nodeW, height: nodeH,
                     icon: power.battery >= 0 ? "battery.100" : "battery.25",
                     tint: power.battery >= 0 ? .bGreen : .bOrange,
                     value: String(format: "%.1f W", abs(power.battery)),
                     caption: power.battery >= 0 ? L("电池充入") : L("电池放出"))
                    .frame(width: nodeW, height: nodeH)
                    .offset(x: w - nodeW, y: h - nodeH - 2)
            }
        }
    }

    private func node(width: CGFloat, height: CGFloat, icon: String, tint: Color,
                      value: String, caption: String) -> some View {
        VStack(spacing: 3) {
            Image(systemName: icon).font(.system(size: 11, weight: .semibold)).foregroundStyle(tint)
            Text(value).font(.bNum(13.5, .semibold)).monospacedDigit()
                .foregroundStyle(Color.bText).lineLimit(1).minimumScaleFactor(0.65)
            Text(caption).font(.bText(9.5)).foregroundStyle(Color.bText3).lineLimit(1)
        }
        .padding(.horizontal, 6).padding(.vertical, 6)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(
            RoundedRectangle(cornerRadius: 13, style: .continuous)
                .fill(.ultraThinMaterial)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 13, style: .continuous)
                .fill(tint.opacity(0.10))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 13, style: .continuous)
                .strokeBorder(Color.white.opacity(0.10), lineWidth: 1)
        )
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
