import SwiftUI
import BanlanceKit

// MARK: - 面板规格

/// 一个可自由拖拽、自由缩放的仪表盘面板。
struct PanelSpec: Identifiable {
    let id: String
    let title: String
    let subtitle: String
    let icon: String
    let tint: Color
    /// 兼容旧字段：1 = 半宽，2 = 整行（仅用于首次默认摆放）
    let defaultSpan: Int
    let defaultVisible: Bool
    var defaultHeight: CGFloat = 300
    let content: () -> AnyView
}

/// 面板在画布上的绝对位置与尺寸（单位：point，x/y 为左上角）
struct PanelPlacement: Codable, Equatable, Identifiable {
    var id: String
    var x: Double
    var y: Double
    var w: Double
    var h: Double
    /// 高度是否仍由内容自动决定（用户手动拉过右下角后变为 false）
    var auto: Bool = true

    init(id: String, x: Double = 0, y: Double = 0, w: Double = 0, h: Double = 0) {
        self.id = id; self.x = x; self.y = y; self.w = w; self.h = h
        self.auto = true
    }

    // 兼容旧版 panels.json（span / height / 没有坐标）
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        x = (try? c.decode(Double.self, forKey: .x)) ?? -1
        y = (try? c.decode(Double.self, forKey: .y)) ?? -1
        w = (try? c.decode(Double.self, forKey: .w)) ?? 0
        h = (try? c.decode(Double.self, forKey: .h)) ?? 0
        auto = (try? c.decode(Bool.self, forKey: .auto)) ?? true
    }

    var isPlaced: Bool { x >= 0 && y >= 0 && w > 0 && h > 0 }
}

struct PanelPageState: Codable {
    var placements: [PanelPlacement] = []
    var removed: [String] = []
    /// 记录布局时的画布宽度，窗口变化时按比例适配
    var canvasWidth: Double = 0
}

// MARK: - 持久化

final class PanelStore: ObservableObject {
    static let shared = PanelStore()

    @Published private(set) var pages: [String: PanelPageState] = [:]

    private var loaded = false
    private var persistWork: DispatchWorkItem?
    private let fileURL = AppPaths.appSupport.appendingPathComponent("panels.json")

    private func loadIfNeeded() {
        guard !loaded else { return }
        loaded = true
        guard let data = try? Data(contentsOf: fileURL),
              let decoded = try? JSONDecoder().decode([String: PanelPageState].self, from: data) else { return }
        pages = decoded
    }

    /// 拖拽时高频调用：合并写盘，避免每次鼠标移动都落盘
    private func schedulePersist() {
        persistWork?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.persistNow() }
        persistWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5, execute: work)
    }

    private func persistNow() {
        guard let data = try? JSONEncoder().encode(pages) else { return }
        try? FileManager.default.createDirectory(at: AppPaths.appSupport, withIntermediateDirectories: true)
        try? data.write(to: fileURL, options: .atomic)
    }

    // MARK: 读取

    /// 读取某页布局；首次使用或新增面板时，按两列流式排布生成初始坐标。
    @discardableResult
    func ensure(page: String, specs: [PanelSpec], canvasWidth: CGFloat) -> [PanelPlacement] {
        loadIfNeeded()
        var st = pages[page] ?? PanelPageState(placements: [], removed: [])
        let known = Set(specs.map { $0.id })
        st.placements = st.placements.filter { known.contains($0.id) }
        // 旧布局如果没记录画布宽度，用当前宽度
        if st.canvasWidth <= 0 { st.canvasWidth = Double(max(320, canvasWidth)) }

        let usableWidth = CGFloat(max(320, canvasWidth))
        let gap: CGFloat = 18
        let halfW = (usableWidth - gap) / 2

        // 已有坐标的面板按比例缩放到当前宽度
        if st.canvasWidth > 0, abs(CGFloat(st.canvasWidth) - usableWidth) > 1 {
            let scale = usableWidth / CGFloat(st.canvasWidth)
            for i in st.placements.indices where st.placements[i].isPlaced {
                st.placements[i].x *= Double(scale)
                st.placements[i].w *= Double(scale)
            }
            st.canvasWidth = Double(usableWidth)
        }

        for s in specs where s.defaultVisible
            && !st.removed.contains(s.id)
            && !st.placements.contains(where: { $0.id == s.id }) {
            st.placements.append(PanelPlacement(id: s.id))
        }

        // 给未摆放的面板安排位置：两列瀑布堆叠，避免相互遮挡
        var placedBottom: [CGFloat] = [0, 0]
        for p in st.placements where p.isPlaced {
            let bottom = CGFloat(p.y + p.h)
            let col = CGFloat(p.x) >= halfW ? 1 : 0
            placedBottom[col] = max(placedBottom[col], bottom)
        }
        for i in st.placements.indices where !st.placements[i].isPlaced {
            let spec = specs.first(where: { $0.id == st.placements[i].id })
            let spanLegacy = spec?.defaultSpan ?? 1
            let height = Double(spec?.defaultHeight ?? 300)
            let width = spanLegacy >= 2 ? Double(usableWidth) : Double(halfW)
            let col = spanLegacy >= 2 ? 0 : (placedBottom[0] <= placedBottom[1] ? 0 : 1)
            let y = spanLegacy >= 2 ? max(placedBottom[0], placedBottom[1]) : placedBottom[col]
            let x = spanLegacy >= 2 ? 0 : (col == 0 ? 0 : Double(halfW + gap))
            st.placements[i].x = Double(x)
            st.placements[i].y = Double(y)
            st.placements[i].w = width
            st.placements[i].h = height
            if spanLegacy >= 2 {
                placedBottom[0] = y + height + gap
                placedBottom[1] = y + height + gap
            } else {
                placedBottom[col] = y + height + gap
            }
        }

        if pages[page] == nil || pages[page]!.placements != st.placements {
            pages[page] = st
            schedulePersist()
        }
        return st.placements
    }

    func hidden(page: String, specs: [PanelSpec]) -> [PanelSpec] {
        loadIfNeeded()
        let st = pages[page] ?? PanelPageState()
        let visible = st.placements.map { $0.id }
        return specs.filter { !visible.contains($0.id) && !st.removed.contains($0.id) }
    }

    // MARK: 编辑

    /// 提交新的位置与尺寸（拖拽结束时调用）
    func setFrame(page: String, id: String, x: CGFloat, y: CGFloat, w: CGFloat, h: CGFloat) {
        loadIfNeeded()
        guard var st = pages[page], let i = st.placements.firstIndex(where: { $0.id == id }) else { return }
        st.placements[i].x = Double(max(0, x))
        st.placements[i].y = Double(max(0, y))
        // 用户手动摆过（移动或缩放）就不再自动改它的位置和高度
        st.placements[i].auto = false
        st.placements[i].w = Double(w)
        st.placements[i].h = Double(h)
        pages[page] = st
        schedulePersist()
    }

    /// 紧凑排布：卡片高度变化后把下方卡片向上收，避免出现一大块空白
    func compact(page: String) {
        loadIfNeeded()
        guard var st = pages[page] else { return }
        var obstacles: [PanelPlacement] = []
        let sorted = st.placements.filter { $0.isPlaced }.sorted { $0.y < $1.y }
        var changed = false
        for p in sorted {
            var y: Double = 0
            for q in obstacles {
                let overlapX = p.x < q.x + q.w && q.x < p.x + p.w
                guard overlapX else { continue }
                if q.y <= y + p.h && q.y + q.h > y {
                    y = q.y + q.h
                }
            }
            // 限制移动量，避免卡片乱跳
            y = min(y, p.y)
            if abs(y - p.y) > 0.5, let i = st.placements.firstIndex(where: { $0.id == p.id }) {
                st.placements[i].y = y
                changed = true
                obstacles.append(st.placements[i])
            } else {
                obstacles.append(p)
            }
        }
        if changed {
            pages[page] = st
            schedulePersist()
        }
    }

    /// 两张卡片互换位置（各自保留尺寸，只交换坐标）
    func swap(page: String, a: String, b: String) {
        loadIfNeeded()
        guard var st = pages[page],
              let i = st.placements.firstIndex(where: { $0.id == a }),
              let j = st.placements.firstIndex(where: { $0.id == b }) else { return }
        let fa = st.placements[i], fb = st.placements[j]
        st.placements[i].x = fb.x
        st.placements[i].y = fb.y
        st.placements[j].x = fa.x
        st.placements[j].y = fa.y
        pages[page] = st
        schedulePersist()
    }

    /// 内容自适应高度（只在 auto 状态下生效，避免覆盖用户手动拉的尺寸）
    func setHeight(page: String, id: String, h: CGFloat) {
        loadIfNeeded()
        guard var st = pages[page], let i = st.placements.firstIndex(where: { $0.id == id }),
              st.placements[i].auto else { return }
        let target = Double(max(120, h))
        guard abs(st.placements[i].h - target) > 12 else { return }
        st.placements[i].h = target
        pages[page] = st
        schedulePersist()
    }

    func add(page: String, id: String) {
        loadIfNeeded()
        var st = pages[page] ?? PanelPageState()
        st.removed.removeAll { $0 == id }
        if !st.placements.contains(where: { $0.id == id }) {
            st.placements.append(PanelPlacement(id: id))
        }
        pages[page] = st
        schedulePersist()
    }

    func remove(page: String, id: String) {
        loadIfNeeded()
        guard var st = pages[page] else { return }
        st.placements.removeAll { $0.id == id }
        if !st.removed.contains(id) { st.removed.append(id) }
        pages[page] = st
        schedulePersist()
    }

    func reset(page: String, specs: [PanelSpec], canvasWidth: CGFloat) {
        loadIfNeeded()
        pages[page] = PanelPageState(placements: [], removed: [], canvasWidth: Double(max(320, canvasWidth)))
        _ = ensure(page: page, specs: specs, canvasWidth: canvasWidth)
    }
}

// MARK: - 关闭卡片自身底色（由面板容器统一绘制，效果更整）

private struct SuppressCardChromeKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    var suppressCardChrome: Bool {
        get { self[SuppressCardChromeKey.self] }
        set { self[SuppressCardChromeKey.self] = newValue }
    }
}

// MARK: - 固定网格布局（整齐对齐，不可拖动 / 缩放）

struct PanelBoard: View {
    let page: String
    let specs: [PanelSpec]
    var gap: CGFloat = 18

    var body: some View {
        let visible = specs.filter { $0.defaultVisible }
        let rows = Self.rows(for: visible)
        VStack(alignment: .leading, spacing: gap) {
            ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                if row.count == 1 {
                    let spec = row[0]
                    PanelCard(spec: spec)
                        .frame(maxWidth: .infinity)
                } else {
                    HStack(alignment: .top, spacing: gap) {
                        ForEach(row) { spec in
                            PanelCard(spec: spec)
                                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                        }
                    }
                    .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    /// 整行卡独占一行；半行卡两两成对，奇数时最后一张独占一行
    static func rows(for specs: [PanelSpec]) -> [[PanelSpec]] {
        var out: [[PanelSpec]] = []
        var pending: PanelSpec? = nil
        for s in specs {
            if s.defaultSpan >= 2 {
                if let p = pending { out.append([p]); pending = nil }
                out.append([s])
            } else if let p = pending {
                out.append([p, s]); pending = nil
            } else {
                pending = s
            }
        }
        if let p = pending { out.append([p]) }
        return out
    }
}

/// 单张卡片：实色底、固定圆角与阴影；内容按卡片自身宽度排版，不缩放
private struct PanelCard: View {
    let spec: PanelSpec

    var body: some View {
        spec.content()
            .environment(\.suppressCardChrome, true)
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .topLeading)
            .background(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(LinearGradient(colors: [.bCardTop, .bCardBottom], startPoint: .topLeading, endPoint: .bottomTrailing))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(Color.bOverlay(0.08), lineWidth: 1)
            )
            .shadow(color: .black.opacity(0.10), radius: 12, x: 0, y: 5)
    }
}

// MARK: - 新面板：温度传感器矩阵

struct SensorMatrixCard: View {
    @EnvironmentObject var model: AppModel

    private var sorted: [TemperatureSensor] { model.sensors.sorted { $0.celsius > $1.celsius } }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            CardTitle(L("温度传感器矩阵"), subtitle: L("全部温度键按温度上色，越红越热"), icon: "square.grid.3x3.fill", tint: .bAmber) {
                Pill(text: Lf("%d 个传感器", sorted.count), color: .bAmber, icon: "thermometer.medium")
            }
            if sorted.isEmpty {
                EmptyHint(icon: "thermometer.slash", text: L("未读到温度传感器"))
            } else {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 6), spacing: 6) {
                    ForEach(sorted.prefix(36)) { s in
                        VStack(spacing: 1) {
                            Text(s.key).font(.system(size: 9, weight: .semibold, design: .monospaced))
                                .foregroundStyle(Color.bText2)
                            Text(String(format: "%.0f", s.celsius))
                                .font(.system(size: 11, weight: .bold, design: .rounded))
                                .foregroundStyle(hue(s.celsius))
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 4)
                        .background(hue(s.celsius).opacity(0.13), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    private func hue(_ t: Double) -> Color {
        if t >= 90 { return .bRed }
        if t >= 75 { return .bOrange }
        if t >= 55 { return .bAmber }
        return .bTeal
    }
}

// MARK: - 新面板：风扇转速趋势

struct FanTraceCard: View {
    @EnvironmentObject var model: AppModel

    private var f0: [Double] { model.liveSamples.compactMap { $0.fan0 } }
    private var f1: [Double] { model.liveSamples.compactMap { $0.fan1 } }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            CardTitle(L("风扇转速趋势"), subtitle: L("左右风扇最近 10 分钟的实际转速"), icon: "wind", tint: .bBlue) {
                Pill(text: Lf("%d 个采样", model.liveSamples.count), color: .bBlue, icon: "waveform.path.ecg")
            }
            if f0.isEmpty && f1.isEmpty {
                EmptyHint(icon: "fanblades.slash", text: L("采样中，稍等几秒"))
            } else {
                VStack(spacing: 10) {
                    traceRow(L("左风扇"), f0, .bBlue)
                    traceRow(L("右风扇"), f1, .bPurple)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    private func traceRow(_ name: String, _ values: [Double], _ tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack {
                Text(name).font(.bText(11, .semibold)).foregroundStyle(Color.bText2)
                Spacer()
                Text(values.last.map { String(format: "%.0f RPM", $0) } ?? L("未读到"))
                    .font(.bNum(11, .semibold)).foregroundStyle(tint)
            }
            Sparkline(values: values, tint: tint, lineWidth: 2)
                .frame(height: 46)
        }
    }
}

// MARK: - 新面板：电池温度趋势

struct BatteryTempTraceCard: View {
    @EnvironmentObject var model: AppModel

    private var values: [Double] { model.liveSamples.compactMap { $0.batt } }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            CardTitle(L("电池温度趋势"), subtitle: L("高于 35°C 建议改善通风"), icon: "thermometer.variable", tint: .bOrange) {
                Pill(text: values.last.map { TempFmt.text($0) } ?? L("未读到"),
                     color: (values.last ?? 0) >= 35 ? .bRed : .bTeal, icon: "battery.75")
            }
            Sparkline(values: values, tint: .bOrange, lineWidth: 2.2)
                .frame(height: 90)
            if let mn = values.min(), let mx = values.max() {
                HStack {
                    Text(L("低 ") + TempFmt.text(mn)).font(.bText(10.5)).foregroundStyle(Color.bText3)
                    Spacer()
                    Text(L("高 ") + TempFmt.text(mx)).font(.bText(10.5)).foregroundStyle(Color.bText3)
                }
            } else {
                Text(L("采样中…")).font(.bText(10.5)).foregroundStyle(Color.bText3)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }
}

// MARK: - 新面板：电池状态一览

struct BatteryGlanceCard: View {
    @EnvironmentObject var model: AppModel

    private var rows: [(String, String, String)] {
        let b = model.battery
        let power = abs(b.amperage * b.voltage)
        return [
            (L("电压"), String(format: "%.2f V", b.voltage), L("电池")),
            (L("电流"), String(format: "%.2f A", b.amperage), L("负值为放电")),
            (L("瞬时功率"), String(format: "%.1f W", power), L("电压 × 电流")),
            (L("循环次数"), "\(b.cycleCount)", L("次")),
            (L("健康度"), b.healthPercent.map { String(format: "%.1f%%", $0) } ?? L("未读到"), L("Max ÷ Design")),
            (L("满容量"), "\(b.maxCapacity) mAh", L("设计 ") + "\(b.designCapacity) mAh"),
        ]
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            CardTitle(L("电池状态一览"), subtitle: L("来自 AppleSmartBattery 的原始读数"), icon: "list.bullet.rectangle", tint: .bGreen)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 3), spacing: 10) {
                ForEach(Array(rows.enumerated()), id: \.offset) { _, r in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(r.0).font(.bText(10.5)).foregroundStyle(Color.bText3)
                        Text(r.1).font(.bNum(15, .semibold)).foregroundStyle(Color.bText)
                        Text(r.2).font(.bText(9.5)).foregroundStyle(Color.bText3).lineLimit(1)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(10)
                    .background(Color.bOverlay(0.04), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }
}

// MARK: - 新面板：总览温度速览

struct TempGlanceCard: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            CardTitle(L("温度速览"), subtitle: L("CPU / GPU / 电池与最热传感器"), icon: "gauge.with.dots.needle.67percent", tint: .bTeal)
            HStack(spacing: 18) {
                glance(L("CPU"), model.cpuTemp, .bAmber)
                glance(L("GPU"), model.gpuTemp, .bPurple)
                glance(L("电池"), model.batteryTemp, .bOrange)
                glance(L("最热键"), model.sensors.first?.celsius, .bRed)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    private func glance(_ name: String, _ v: Double?, _ tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(name).font(.bText(10.5)).foregroundStyle(Color.bText3)
            if let v {
                AnimatedNumber(value: TempFmt.value(v), decimals: 1, size: 26, color: tint, suffix: TempFmt.suffix)
            } else {
                Text(L("未读到")).font(.bText(13, .semibold)).foregroundStyle(Color.bText3)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
