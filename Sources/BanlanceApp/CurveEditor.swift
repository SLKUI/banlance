import SwiftUI
import BanlanceKit

/// 可拖拽的温度-转速曲线编辑器。双击空白处添加节点，拖动节点修改，选中后可删除。
struct CurveEditor: View {
    @Binding var points: [CurvePoint]
    var tint: Color = .bBlue
    var onChange: () -> Void = {}

    @State private var selectedID: UUID? = nil
    private let tMin: Double = 20
    private let tMax: Double = 110

    private var sorted: [CurvePoint] { points.sorted { $0.temp < $1.temp } }

    private func xFor(_ temp: Double, in plot: CGRect) -> CGFloat {
        plot.minX + CGFloat((temp - tMin) / (tMax - tMin)) * plot.width
    }
    private func yFor(_ pct: Double, in plot: CGRect) -> CGFloat {
        plot.maxY - CGFloat(max(0, min(100, pct)) / 100.0) * plot.height
    }
    private func tempFor(_ x: CGFloat, in plot: CGRect) -> Double {
        tMin + Double(max(0, min(1, (x - plot.minX) / plot.width))) * (tMax - tMin)
    }
    private func pctFor(_ y: CGFloat, in plot: CGRect) -> Double {
        Double(max(0, min(1, (plot.maxY - y) / plot.height))) * 100.0
    }

    var body: some View {
        GeometryReader { geo in
            let plot = CGRect(x: 38, y: 12, width: max(10, geo.size.width - 54), height: max(10, geo.size.height - 44))
            ZStack(alignment: .topLeading) {
                Canvas { ctx, _ in
                    // 横向网格 + 百分比刻度
                    for i in 0...4 {
                        let pct = Double(i) * 25
                        let y = yFor(pct, in: plot)
                        var line = Path()
                        line.move(to: CGPoint(x: plot.minX, y: y))
                        line.addLine(to: CGPoint(x: plot.maxX, y: y))
                        ctx.stroke(line, with: .color(Color.bOverlay(i == 0 ? 0.14 : 0.055)),
                                   style: StrokeStyle(lineWidth: 1, dash: i == 0 ? [] : [3, 4]))
                        ctx.draw(Text("\(Int(pct))%").font(.system(size: 9.5, weight: .medium, design: .rounded)).foregroundColor(Color.bText3),
                                 at: CGPoint(x: plot.minX - 16, y: y), anchor: .center)
                    }
                    // 纵向温度刻度
                    for t in stride(from: 20.0, through: 100.0, by: 20.0) {
                        let x = xFor(t, in: plot)
                        var line = Path()
                        line.move(to: CGPoint(x: x, y: plot.minY))
                        line.addLine(to: CGPoint(x: x, y: plot.maxY))
                        ctx.stroke(line, with: .color(Color.bOverlay(0.04)), style: StrokeStyle(lineWidth: 1, dash: [2, 5]))
                        ctx.draw(Text("\(Int(t))°").font(.system(size: 9.5, weight: .medium, design: .rounded)).foregroundColor(Color.bText3),
                                 at: CGPoint(x: x, y: plot.maxY + 14), anchor: .center)
                    }
                    // 曲线
                    let sortedPts = points.sorted { $0.temp < $1.temp }
                    guard sortedPts.count >= 2 else { return }
                    let preset = FanPreset(name: "", mode: .custom, points: sortedPts, builtIn: true)
                    var curve = Path()
                    var area = Path()
                    let steps = 140
                    var started = false
                    for s in 0...steps {
                        let temp = tMin + (tMax - tMin) * Double(s) / Double(steps)
                        let pt = CGPoint(x: xFor(temp, in: plot), y: yFor(preset.percent(at: temp), in: plot))
                        if s == 0 { curve.move(to: pt); area.move(to: CGPoint(x: pt.x, y: plot.maxY)); area.addLine(to: pt) }
                        else { curve.addLine(to: pt); area.addLine(to: pt) }
                        started = true
                    }
                    if started {
                        area.addLine(to: CGPoint(x: plot.maxX, y: plot.maxY))
                        area.closeSubpath()
                        ctx.fill(area, with: .linearGradient(
                            Gradient(colors: [tint.opacity(0.28), tint.opacity(0.02)]),
                            startPoint: CGPoint(x: plot.midX, y: plot.minY), endPoint: CGPoint(x: plot.midX, y: plot.maxY)))
                        ctx.stroke(curve, with: .color(tint), style: StrokeStyle(lineWidth: 2.6, lineCap: .round, lineJoin: .round))
                    }
                    // 安全线：85°C 下限 70%，95°C 全速
                    let x85 = xFor(85, in: plot), x95 = xFor(95, in: plot)
                    var safe = Path()
                    safe.move(to: CGPoint(x: x85, y: yFor(70, in: plot)))
                    safe.addLine(to: CGPoint(x: x95, y: yFor(100, in: plot)))
                    ctx.stroke(safe, with: .color(Color.bRed.opacity(0.55)), style: StrokeStyle(lineWidth: 1.2, dash: [5, 4]))
                    ctx.draw(Text(L("安全兜底 85°C≥70% · 95°C 全速")).font(.system(size: 9.5, weight: .medium))
                                .foregroundColor(Color.bRed.opacity(0.85)),
                             at: CGPoint(x: plot.maxX - 4, y: plot.minY + 8), anchor: .trailing)
                }

                // 节点
                ForEach(Array(points.enumerated()), id: \.element.id) { idx, p in
                    let pos = CGPoint(x: xFor(p.temp, in: plot), y: yFor(p.percent, in: plot))
                    let selected = selectedID == p.id
                    ZStack {
                        Circle().fill(selected ? tint : Color(hex: 0xF4F5FA))
                            .frame(width: selected ? 17 : 14, height: selected ? 17 : 14)
                            .overlay(Circle().stroke(tint, lineWidth: 3))
                            .shadow(color: .black.opacity(0.5), radius: 4, y: 2)
                    }
                    .position(pos)
                    .gesture(
                        DragGesture(minimumDistance: 0)
                            .onChanged { g in
                                selectedID = p.id
                                let sortedPts = points.sorted { $0.temp < $1.temp }
                                guard let orderIdx = sortedPts.firstIndex(where: { $0.id == p.id }),
                                      let realIdx = points.firstIndex(where: { $0.id == p.id }) else { return }
                                let lower = orderIdx > 0 ? sortedPts[orderIdx - 1].temp + 1 : tMin
                                let upper = orderIdx < sortedPts.count - 1 ? sortedPts[orderIdx + 1].temp - 1 : tMax
                                let newTemp = (tempFor(g.location.x, in: plot)).rounded()
                                let clampedTemp = max(lower, min(upper, newTemp))
                                let newPct = (pctFor(g.location.y, in: plot) * 2).rounded() / 2
                                points[realIdx].temp = clampedTemp
                                points[realIdx].percent = max(0, min(100, newPct))
                                onChange()
                            }
                    )
                }
            }
            .contentShape(Rectangle())
            .onTapGesture(count: 2, coordinateSpace: .local) { loc in
                guard plot.contains(loc), points.count < 12 else { return }
                let t = tempFor(loc.x, in: plot).rounded()
                let p = (pctFor(loc.y, in: plot) * 2).rounded() / 2
                if points.contains(where: { abs($0.temp - t) < 1.0 }) { return }
                let node = CurvePoint(temp: max(tMin, min(tMax, t)), percent: max(0, min(100, p)))
                points.append(node)
                selectedID = node.id
                onChange()
            }
            .onTapGesture(coordinateSpace: .local) { loc in
                if !plot.contains(loc) { selectedID = nil }
            }
        }
    }

    func addNodeNearCenter() {
        guard points.count < 12 else { return }
        let sortedPts = points.sorted { $0.temp < $1.temp }
        // 找最大间隔
        var bestT = 65.0, bestGap = 0.0, bestPct = 50.0
        for i in 0..<(sortedPts.count - 1) {
            let gap = sortedPts[i + 1].temp - sortedPts[i].temp
            if gap > bestGap {
                bestGap = gap
                bestT = ((sortedPts[i].temp + sortedPts[i + 1].temp) / 2).rounded()
                bestPct = ((sortedPts[i].percent + sortedPts[i + 1].percent) / 2).rounded()
            }
        }
        guard bestGap >= 2 else { return }
        let node = CurvePoint(temp: bestT, percent: bestPct)
        points.append(node)
        selectedID = node.id
        onChange()
    }

    func removeSelected() {
        guard points.count > 2, let id = selectedID, let idx = points.firstIndex(where: { $0.id == id }) else { return }
        points.remove(at: idx)
        selectedID = nil
        onChange()
    }
}
