import SwiftUI
import BanlanceKit

// MARK: - 面板规格

/// 一个可拖拽、可调宽高、可增删的仪表盘面板。
struct PanelSpec: Identifiable {
    let id: String
    let title: String
    let subtitle: String
    let icon: String
    let tint: Color
    /// 默认占几列：1 = 半宽，2 = 整行
    let defaultSpan: Int
    let defaultVisible: Bool
    let content: () -> AnyView
}

/// 单个面板在当前页的位置与尺寸。
struct PanelPlacement: Codable, Equatable {
    var id: String
    var span: Int              // 1 / 2
    var height: Double?        // 手动指定的最小高度（nil = 自适应内容）
}

struct PanelPageState: Codable {
    var placements: [PanelPlacement] = []
    var removed: [String] = []      // 用户主动移除的内置面板，不会被自动补回
}

// MARK: - 持久化

final class PanelStore: ObservableObject {
    static let shared = PanelStore()

    @Published private(set) var pages: [String: PanelPageState] = [:]

    private var loaded = false
    private let fileURL = AppPaths.appSupport.appendingPathComponent("panels.json")

    private func loadIfNeeded() {
        guard !loaded else { return }
        loaded = true
        guard let data = try? Data(contentsOf: fileURL),
              let decoded = try? JSONDecoder().decode([String: PanelPageState].self, from: data) else { return }
        pages = decoded
    }

    private func persist() {
        guard let data = try? JSONEncoder().encode(pages) else { return }
        try? FileManager.default.createDirectory(at: AppPaths.appSupport, withIntermediateDirectories: true)
        try? data.write(to: fileURL, options: .atomic)
    }

    /// 读取某页的布局，并把新增的内置面板补到末尾。
    func placements(page: String, specs: [PanelSpec]) -> [PanelPlacement] {
        loadIfNeeded()
        var st = pages[page] ?? PanelPageState(placements: [], removed: [])
        let known = Set(specs.map { $0.id })
        st.placements = st.placements.filter { known.contains($0.id) }
        for s in specs where s.defaultVisible
            && !st.removed.contains(s.id)
            && !st.placements.contains(where: { $0.id == s.id }) {
            st.placements.append(PanelPlacement(id: s.id, span: s.defaultSpan, height: nil))
        }
        // 只有当记录里没有该页时才写入默认布局，避免首次渲染就污染文件
        if pages[page] == nil {
            pages[page] = st
            persist()
        }
        return st.placements
    }

    func hidden(page: String, specs: [PanelSpec]) -> [PanelSpec] {
        let visible = placements(page: page, specs: specs).map { $0.id }
        return specs.filter { !visible.contains($0.id) }
    }

    func setSpan(page: String, id: String, span: Int) {
        loadIfNeeded()
        guard var st = pages[page], let i = st.placements.firstIndex(where: { $0.id == id }) else { return }
        st.placements[i].span = span
        pages[page] = st
        persist()
    }

    func setHeight(page: String, id: String, height: Double?) {
        loadIfNeeded()
        guard var st = pages[page], let i = st.placements.firstIndex(where: { $0.id == id }) else { return }
        st.placements[i].height = height
        pages[page] = st
        persist()
    }

    func move(page: String, from: String, to: String) {
        loadIfNeeded()
        guard var st = pages[page],
              let fromIdx = st.placements.firstIndex(where: { $0.id == from }),
              let toIdx = st.placements.firstIndex(where: { $0.id == to }), from != to else { return }
        let item = st.placements.remove(at: fromIdx)
        st.placements.insert(item, at: min(toIdx, st.placements.count))
        pages[page] = st
        persist()
    }

    func add(page: String, id: String, defaultSpan: Int) {
        loadIfNeeded()
        var st = pages[page] ?? PanelPageState(placements: [], removed: [])
        st.removed.removeAll { $0 == id }
        if !st.placements.contains(where: { $0.id == id }) {
            st.placements.append(PanelPlacement(id: id, span: defaultSpan, height: nil))
        }
        pages[page] = st
        persist()
    }

    func remove(page: String, id: String) {
        loadIfNeeded()
        guard var st = pages[page] else { return }
        st.placements.removeAll { $0.id == id }
        if !st.removed.contains(id) { st.removed.append(id) }
        pages[page] = st
        persist()
    }

    func reset(page: String, specs: [PanelSpec]) {
        loadIfNeeded()
        pages[page] = PanelPageState(
            placements: specs.filter { $0.defaultVisible }.map { PanelPlacement(id: $0.id, span: $0.defaultSpan, height: nil) },
            removed: []
        )
        persist()
    }
}

// MARK: - 关闭卡片自身底色（由面板容器统一绘制，便于整格撑满与改高）

private struct SuppressCardChromeKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    var suppressCardChrome: Bool {
        get { self[SuppressCardChromeKey.self] }
        set { self[SuppressCardChromeKey.self] = newValue }
    }
}

// MARK: - 高度测量

private struct PanelHeightKey: PreferenceKey {
    static let defaultValue: [String: CGFloat] = [:]
    static func reduce(value: inout [String: CGFloat], nextValue: () -> [String: CGFloat]) {
        value.merge(nextValue()) { _, new in new }
    }
}

// MARK: - 面板板

struct PanelBoard: View {
    let page: String
    let specs: [PanelSpec]
    /// 面板之间的间距
    var spacing: CGFloat = 18

    @ObservedObject private var store = PanelStore.shared
    @State private var measured: [String: CGFloat] = [:]

    var body: some View {
        let list = store.placements(page: page, specs: specs)
        let rows = Self.rows(list)
        VStack(spacing: spacing) {
            ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                let rowHeight = max(row.compactMap { max(measured[$0.id] ?? 0, CGFloat($0.height ?? 0)) }.max() ?? 0, 120)
                HStack(alignment: .top, spacing: spacing) {
                    ForEach(row, id: \.id) { p in
                        if let spec = specs.first(where: { $0.id == p.id }) {
                            PanelCell(page: page, spec: spec, placement: p, rowHeight: rowHeight, store: store)
                                .frame(maxWidth: .infinity)
                        }
                    }
                }
            }
        }
        .onPreferenceChange(PanelHeightKey.self) { measured = $0 }
    }

    /// 贪心排布：整行面板独占一行，两个半宽面板并排。
    static func rows(_ list: [PanelPlacement]) -> [[PanelPlacement]] {
        var out: [[PanelPlacement]] = []
        var i = 0
        while i < list.count {
            let cur = list[i]
            if cur.span >= 2 {
                out.append([cur]); i += 1
            } else if i + 1 < list.count, list[i + 1].span == 1 {
                out.append([cur, list[i + 1]]); i += 2
            } else {
                out.append([cur]); i += 1
            }
        }
        return out
    }
}

// MARK: - 单个面板

private struct PanelCell: View {
    let page: String
    let spec: PanelSpec
    let placement: PanelPlacement
    let rowHeight: CGFloat
    @ObservedObject var store: PanelStore

    @State private var hovered = false
    @State private var dragHeight: CGFloat? = nil

    private var cellHeight: CGFloat {
        max(dragHeight ?? CGFloat(placement.height ?? 0), max(rowHeight, 120))
    }

    var body: some View {
        spec.content()
            .environment(\.suppressCardChrome, true)
            .frame(maxWidth: .infinity, alignment: .topLeading)
            .background(
                GeometryReader { g in
                    Color.clear.preference(key: PanelHeightKey.self, value: [placement.id: g.size.height])
                }
            )
            .frame(height: cellHeight, alignment: .top)
            .background(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(LinearGradient(colors: [.bCardTop, .bCardBottom], startPoint: .topLeading, endPoint: .bottomTrailing))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(Color.bOverlay(hovered ? 0.16 : 0.09), lineWidth: 1)
            )
            .shadow(color: .black.opacity(0.18), radius: 16, x: 0, y: 8)
            .overlay(alignment: .bottomTrailing) { controlBar }
            .onHover { hovered = $0 }
            .animation(.easeInOut(duration: 0.15), value: hovered)
    }

    // 右下角控制条：拖动排序 / 切换宽窄 / 移除 / 拖拽改高度
    private var controlBar: some View {
        HStack(spacing: 4) {
            dragHandle
            widthToggle
            removeButton
            resizeGrip
        }
        .padding(.horizontal, 5)
        .padding(.vertical, 3)
        .background(Color.bOverlay(0.07), in: Capsule())
        .overlay(Capsule().strokeBorder(Color.bOverlay(0.09), lineWidth: 1))
        .opacity(hovered ? 1 : 0)
        .padding(10)
        .onDrop(of: [.text], delegate: PanelDropDelegate(page: page, target: placement.id, store: store))
    }

    private var dragHandle: some View {
        Image(systemName: "line.3.horizontal")
            .font(.system(size: 9.5, weight: .semibold))
            .foregroundStyle(Color.bText3)
            .frame(width: 20, height: 18)
            .contentShape(Rectangle())
            .help(L("拖动排序"))
            .onDrag { NSItemProvider(object: placement.id as NSString) }
    }

    private var widthToggle: some View {
        Button {
            store.setSpan(page: page, id: placement.id, span: placement.span == 1 ? 2 : 1)
        } label: {
            Image(systemName: placement.span == 1 ? "rectangle.split.2x1" : "rectangle.split.1x2")
                .font(.system(size: 9.5, weight: .semibold))
                .foregroundStyle(Color.bText3)
                .frame(width: 20, height: 18)
        }
        .buttonStyle(.plain)
        .help(placement.span == 1 ? L("改为整行宽度") : L("改为半宽"))
    }

    private var removeButton: some View {
        Button {
            store.remove(page: page, id: placement.id)
        } label: {
            Image(systemName: "xmark")
                .font(.system(size: 9, weight: .semibold))
                .foregroundStyle(Color.bText3)
                .frame(width: 20, height: 18)
        }
        .buttonStyle(.plain)
        .help(L("移除面板"))
    }

    // 右下角：拖拽调高度
    private var resizeGrip: some View {
        Image(systemName: "arrow.up.left.and.arrow.down.right")
            .font(.system(size: 9, weight: .semibold))
            .foregroundStyle(Color.bText3)
            .frame(width: 24, height: 20)
            .contentShape(Rectangle())
            .help(L("拖动调整高度"))
            .gesture(
                DragGesture(minimumDistance: 1)
                    .onChanged { v in
                        dragHeight = max(120, cellHeight + v.translation.height)
                    }
                    .onEnded { v in
                        let target = max(120, cellHeight + v.translation.height)
                        dragHeight = nil
                        store.setHeight(page: page, id: placement.id, height: Double(target))
                    }
            )
    }
}

// MARK: - 拖放排序

private struct PanelDropDelegate: DropDelegate {
    let page: String
    let target: String
    let store: PanelStore

    func performDrop(info: DropInfo) -> Bool {
        guard let provider = info.itemProviders(for: [.text]).first else { return false }
        provider.loadObject(ofClass: NSString.self) { object, _ in
            guard let s = object as? String else { return }
            DispatchQueue.main.async { store.move(page: page, from: s, to: target) }
        }
        return true
    }

    func dropUpdated(info: DropInfo) -> DropProposal? {
        DropProposal(operation: .move)
    }
}

// MARK: - 页面右上角的布局菜单

struct PanelLayoutMenu: View {
    let page: String
    let specs: [PanelSpec]

    @ObservedObject private var store = PanelStore.shared

    var body: some View {
        Menu {
            Section(L("悬停卡片右下角可拖动排序、切宽窄、改高度、移除")) {
                if store.hidden(page: page, specs: specs).isEmpty {
                    Text(L("已添加全部面板"))
            } else {
                ForEach(store.hidden(page: page, specs: specs)) { s in
                    Button {
                        store.add(page: page, id: s.id, defaultSpan: s.defaultSpan)
                    } label: {
                        Label(L(s.title), systemImage: s.icon)
                    }
                }
                }
            }
            Divider()
            Button(role: .destructive) {
                store.reset(page: page, specs: specs)
            } label: {
                Label(L("恢复默认布局"), systemImage: "arrow.counterclockwise")
            }
        } label: {
            HStack(spacing: 5) {
                Image(systemName: "rectangle.3.group").font(.system(size: 11, weight: .semibold))
                Text(L("面板")).font(.bText(12, .medium))
            }
            .foregroundStyle(Color.bText2)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(Color.bOverlay(0.05), in: Capsule())
            .overlay(Capsule().strokeBorder(Color.bOverlay(0.08), lineWidth: 1))
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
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
                Pill(text: L("\(model.liveSamples.count) 个采样"), color: .bBlue, icon: "waveform.path.ecg")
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
                Pill(text: values.last.map { String(format: "%.1f°C", $0) } ?? L("未读到"),
                     color: (values.last ?? 0) >= 35 ? .bRed : .bTeal, icon: "battery.75")
            }
            Sparkline(values: values, tint: .bOrange, lineWidth: 2.2)
                .frame(height: 90)
            if let mn = values.min(), let mx = values.max() {
                HStack {
                    Text(String(format: L("低 %.1f°C"), mn)).font(.bText(10.5)).foregroundStyle(Color.bText3)
                    Spacer()
                    Text(String(format: L("高 %.1f°C"), mx)).font(.bText(10.5)).foregroundStyle(Color.bText3)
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
                AnimatedNumber(value: v, decimals: 1, size: 26, color: tint, suffix: "°C")
            } else {
                Text(L("未读到")).font(.bText(13, .semibold)).foregroundStyle(Color.bText3)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
