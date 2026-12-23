import SwiftUI
import BanlanceKit

struct OverviewView: View {
    @EnvironmentObject var model: AppModel

    private var specs: [PanelSpec] { Self.specs }

    var body: some View {
        ScrollPage {
            PageHeader(L("总览"), L("电池与散热一屏掌握")) {
                HStack(spacing: 8) {
                    Pill(text: model.helperOnline ? L("实时控制中") : L("只读模式"),
                         color: model.helperOnline ? .bGreen : .bOrange,
                         icon: model.helperOnline ? "dot.radiowaves.left.and.right" : "eye.fill")
                    Pill(text: L("每 ") + "\(String(format: "%.1f", model.settings.refreshInterval))" + L(" 秒刷新"), color: .bText2, icon: "arrow.triangle.2.circlepath")
                }
            }
            PanelBoard(page: "overview", specs: specs)
        }
    }

    static let specs: [PanelSpec] = [
        PanelSpec(id: "hero", title: L("充电状态"), subtitle: L("实时电量、上限与临时充满"),
                  icon: "bolt.circle.fill", tint: .bOrange, defaultSpan: 2, defaultVisible: true, defaultHeight: 320) {
            AnyView(HeroChargeCard())
        },
        PanelSpec(id: "power", title: L("实时功率分流"), subtitle: L("适配器输入 = 电池充入 + 系统使用"),
                  icon: "arrow.triangle.branch", tint: .bPurple, defaultSpan: 1, defaultVisible: true, defaultHeight: 300) {
            AnyView(PowerCard())
        },
        PanelSpec(id: "metrics", title: L("关键指标"), subtitle: L("电池健康与温度"),
                  icon: "gauge.with.dots.needle.50percent", tint: .bGreen, defaultSpan: 1, defaultVisible: true, defaultHeight: 330) {
            AnyView(MetricsCard())
        },
        PanelSpec(id: "cooling", title: L("散热状态"), subtitle: L("温度与风扇实时读数"),
                  icon: "fanblades.fill", tint: .bBlue, defaultSpan: 1, defaultVisible: true, defaultHeight: 330) {
            AnyView(CoolingCard())
        },
        PanelSpec(id: "apps", title: L("耗电 App"), subtitle: L("按能耗排序")
                  , icon: "chart.bar.fill", tint: .bAmber, defaultSpan: 1, defaultVisible: true, defaultHeight: 380) {
            AnyView(OverviewAppsCard())
        },
        PanelSpec(id: "tempGlance", title: L("温度速览"), subtitle: L("CPU/GPU/电池/最热键一屏看"),
                  icon: "gauge.with.dots.needle.67percent", tint: .bTeal, defaultSpan: 1, defaultVisible: false, defaultHeight: 300) {
            AnyView(TempGlanceCard())
        },
    ]
}

// MARK: - 充电主卡

private struct HeroChargeCard: View {
    @EnvironmentObject var model: AppModel

    private var plugged: Bool {
        model.battery.isPluggedIn && ProcessInfo.processInfo.environment["BANLANCE_SIM_BATTERY"] != "1"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            // MARK: 标题行
            HStack(alignment: .center, spacing: 16) {
                ZStack {
                    Circle().fill(model.statusColor.opacity(0.14)).frame(width: 52, height: 52)
                    Image(systemName: plugged ? "powerplug.fill" : "battery.75")
                        .font(.system(size: 22, weight: .semibold))
                        .foregroundStyle(model.statusColor)
                }
                VStack(alignment: .leading, spacing: 6) {
                    Text(plugged ? L("使用适配器供电中") : L("使用电池供电中"))
                        .font(.bText(25, .bold)).foregroundStyle(Color.bText)
                        .contentTransition(.opacity)
                    HStack(spacing: 8) {
                        if let note = statusNote {
                            Text(note)
                                .font(.bText(12)).foregroundStyle(Color.bText2)
                                .lineLimit(1)
                        }
                    }
                }
                Spacer(minLength: 12)
                VStack(alignment: .trailing, spacing: 2) {
                    AnimatedNumber(value: model.battery.percent, decimals: 0, size: 68, color: .bText, suffix: "%")
                    Text(L("实时电量")).font(.bText(11.5, .medium)).foregroundStyle(Color.bText3)
                }
            }

            // MARK: 电量 + 充电上限二合一滑块
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text(L("拖动设置充电上限")).font(.bText(11.5, .medium)).foregroundStyle(Color.bText3)
                    Spacer()
                    if model.controlAvailable {
                        Text(L("当前上限 ") + "\(shownLimit)%")
                            .font(.bNum(11.5, .semibold)).foregroundStyle(Color.bOrange)
                    } else {
                        Text(L("连接 Helper 后可调")).font(.bText(11)).foregroundStyle(Color.bText3)
                    }
                }
                LimitSlider(percent: model.battery.percent,
                            limit: limitBinding,
                            tint: model.statusColor,
                            enabled: model.controlAvailable)
            }

            Rectangle().fill(Color.bOverlay(0.06)).frame(height: 1)

            // MARK: 电池控制功能
            VStack(alignment: .leading, spacing: 10) {
                Text(L("电池控制")).font(.bText(12, .semibold)).foregroundStyle(Color.bText2)
                HStack(spacing: 10) {
                    controlTile(icon: "arrow.up.to.line",
                                title: model.helperState.topUpActive ? L("停止充满") : L("临时充满"),
                                tint: .bOrange,
                                active: model.helperState.topUpActive,
                                enabled: model.controlAvailable && plugged) { model.setTopUp(!model.helperState.topUpActive) }
                    controlTile(icon: "sailboat.fill", title: L("航行模式"),
                                tint: .bGreen,
                                active: model.helperState.sailingEnabled,
                                enabled: model.controlAvailable) { model.setSailing(!model.helperState.sailingEnabled) }
                    controlTile(icon: "thermometer.sun.fill", title: L("过热保护"),
                                tint: .bRed,
                                active: model.helperState.overheatEnabled,
                                enabled: model.controlAvailable) { model.setOverheat(enabled: !model.helperState.overheatEnabled, threshold: model.helperState.overheatThreshold) }
                    controlTile(icon: "arrow.counterclockwise", title: L("恢复自动"),
                                tint: .bText2,
                                active: false,
                                enabled: model.helperOnline) { model.restoreAll() }
                }
            }

            if !model.battery.present {
                Text(L("未检测到电池：此 Mac 可能为台式机，或电池读数不可用。"))
                    .font(.bText(11.5)).foregroundStyle(Color.bOrange.opacity(0.9))
            }
        }
        .card(padding: 22, glow: model.statusColor)
    }

    /// 显示用上限：Helper 在线取真实值，否则用推荐值 80
    private var shownLimit: Int {
        model.helperOnline && model.helperState.chargeLimit > 0 ? model.helperState.chargeLimit : 80
    }

    private var limitBinding: Binding<Int> {
        Binding(get: { shownLimit }, set: { model.setChargeLimit($0) })
    }

    private var statusNote: String? {
        guard model.battery.present else { return L("未检测到电池") }
        if !plugged {
            if let m = model.battery.timeToEmptyMinutes { return L("预计可用 ") + "\(m / 60) 小时 \(m % 60) 分" }
            return nil
        }
        if let a = model.battery.adapter.name.isEmpty ? nil : model.battery.adapter.name {
            return a + " · " + String(format: "%.0f W", model.battery.adapter.watts)
        }
        return L("电源适配器 · 额定 ") + String(format: "%.0f W", model.battery.adapter.watts)
    }

    private func controlTile(icon: String, title: String, tint: Color, active: Bool,
                             enabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 7) {
                Image(systemName: icon)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(active ? Color.bOnAccent : tint)
                Text(title)
                    .font(.bText(11.5, .semibold))
                    .foregroundStyle(active ? Color.bOnAccent : Color.bText)
                    .lineLimit(1).minimumScaleFactor(0.85)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(active ? tint : Color.bOverlay(0.05))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(active ? tint : Color.bOverlay(0.08), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.55)
    }
}

// MARK: - 电量/上限二合一滑块

/// 底层是电量进度条；绿色游标是充电上限，可直接拖动。
/// 刻度：每 10% 显示数字，中间 5% 处只显示小圆点，但也能吸附到（步进 5%）。
struct LimitSlider: View {
    var percent: Double
    @Binding var limit: Int
    var tint: Color
    var enabled: Bool

    @State private var dragging: Int? = nil

    private var shownLimit: Int { dragging ?? limit }

    var body: some View {
        VStack(spacing: 6) {
            GeometryReader { g in
                let w = max(g.size.width, 1)
                let pct = CGFloat(min(max(percent, 0), 100) / 100)
                let lx = CGFloat(min(max(shownLimit, 0), 100)) / 100 * w   // 注意：必须用 CGFloat 除法，Int/Int 会整除为 0
                let thumb: CGFloat = 18
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.bTrack)
                    Capsule()
                        .fill(LinearGradient(colors: [tint.opacity(0.85), tint], startPoint: .leading, endPoint: .trailing))
                        .frame(width: max(thumb, w * pct))
                        .animation(.snappy(duration: 0.5), value: percent)
                    // 上限游标：细竖线 + 圆点，中心对准 lx
                    ZStack {
                        Capsule().fill(Color.bGreen).frame(width: 4, height: 26)
                            .shadow(color: .bGreen.opacity(0.7), radius: 5)
                        Circle().fill(Color.bCurveNode).frame(width: thumb, height: thumb)
                            .overlay(Circle().strokeBorder(Color.bGreen, lineWidth: 2.5))
                            .shadow(color: .black.opacity(0.18), radius: 3, y: 1)
                    }
                    .frame(width: thumb, height: 26)
                    .offset(x: min(max(lx - thumb / 2, 0), w - thumb))
                    .animation(.snappy(duration: 0.2), value: shownLimit)
                }
                .frame(width: w, height: 26)
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0, coordinateSpace: .local)
                        .onChanged { v in
                            guard enabled else { return }
                            let ratio = min(max(v.location.x / w, 0), 1)
                            dragging = min(max(Int((ratio * 20).rounded()) * 5, 50), 100)
                        }
                        .onEnded { _ in
                            guard enabled, let d = dragging else { return }
                            limit = d
                            dragging = nil
                        }
                )
            }
            .frame(height: 26)

            // 刻度行：每 10% 显示数字，中间 5% 只显示小圆点
            GeometryReader { g in
                let w = max(g.size.width, 1)
                ZStack(alignment: .leading) {
                    ForEach(0...20, id: \.self) { i in
                        let x = CGFloat(i) / 20 * w
                        if i % 2 == 0 {
                            Text("\(i * 5)%")
                                .font(.bText(10, .medium))
                                .foregroundStyle(Color.bText3)
                                .fixedSize()
                                .position(x: clamp(x, 12, w - 12), y: 8)
                        } else {
                            Circle().fill(Color.bText3.opacity(0.6)).frame(width: 3, height: 3)
                                .position(x: x, y: 8)
                        }
                    }
                }
                .frame(width: w, height: 16)
            }
            .frame(height: 16)
        }
        .opacity(enabled ? 1 : 0.6)
    }

    private func clamp(_ x: CGFloat, _ lo: CGFloat, _ hi: CGFloat) -> CGFloat { min(max(x, lo), hi) }
}

// MARK: - 实时功率分流

private struct PowerCard: View {
    @EnvironmentObject var model: AppModel

    /// 截图/调试用：设置环境变量 BANLANCE_SIM_POWER=1 时显示一组示例功率，便于预览流带效果
    private var simPower: PowerSplit? {
        guard ProcessInfo.processInfo.environment["BANLANCE_SIM_POWER"] == "1" else { return nil }
        var p = PowerSplit()
        let mode = ProcessInfo.processInfo.environment["BANLANCE_SIM_POWER"]
        if mode == "2" {           // 电池供电
            p.adapterIn = 0; p.system = 18.3; p.battery = -18.3; p.available = true
        } else if mode == "3" {    // 适配器不足，电池补足
            p.adapterIn = 20; p.system = 32.5; p.battery = -12.5; p.available = true
        } else {                   // 充电
            p.adapterIn = 60.0; p.system = 7.81; p.battery = 52.19; p.available = true
        }
        return p
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            CardTitle(L("实时功率分流"), subtitle: L("适配器 → 系统与电池"),
                      icon: "bolt.fill", tint: .bBlue) {
                if model.battery.power.available {
                    Pill(text: String(format: "%.1f W", model.battery.power.adapterIn), color: .bBlue, icon: "bolt.fill")
                }
            }
            PowerFlowView(power: simPower ?? model.battery.power,
                          pluggedIn: simPower != nil ? ProcessInfo.processInfo.environment["BANLANCE_SIM_POWER"] != "2" : (model.battery.isPluggedIn && ProcessInfo.processInfo.environment["BANLANCE_SIM_BATTERY"] != "1"))
            // 只保留一条电压/电流读数，去掉重复图例
            HStack(spacing: 5) {
                Image(systemName: "powerplug").font(.system(size: 9.5, weight: .semibold)).foregroundStyle(Color.bBlue)
                Text(String(format: "%.1f V · %.2f A", model.battery.adapter.voltage, model.battery.adapter.current))
                    .font(.bNum(11)).monospacedDigit().foregroundStyle(Color.bText2)
                Spacer()
                Text(L("AppleSmartBattery")).font(.bText(10)).foregroundStyle(Color.bText3)
            }
        }
        .frame(maxWidth: .infinity)
        .card()
    }

}

// MARK: - 关键指标

private struct MetricsCard: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            CardTitle(L("关键指标"), subtitle: L("电池健康与温度"), icon: "gauge.with.dots.needle.67percent", tint: .bGreen)
            LazyVGrid(columns: [GridItem(.flexible(), alignment: .leading), GridItem(.flexible(), alignment: .leading)], spacing: 18) {
                StatBlock(label: L("健康度"), value: fmt(model.battery.healthPercent, 1, L("未读到")), unit: model.battery.healthPercent == nil ? nil : "%", color: .bGreen, icon: "heart.fill")
                StatBlock(label: L("循环次数"), value: model.battery.present ? "\(model.battery.cycleCount)" : L("未读到"), unit: L("次"), color: .bPurple, icon: "arrow.2.squarepath")
                StatBlock(label: L("电池温度"), value: fmt(model.batteryTemp, 1, L("未读到")), unit: model.batteryTemp == nil ? nil : TempFmt.suffix, color: .bOrange, icon: "thermometer.medium")
                StatBlock(label: L("CPU 温度"), value: fmt(model.cpuTemp, 1, L("未读到")), unit: model.cpuTemp == nil ? nil : TempFmt.suffix, color: model.tempColor, icon: "cpu")
            }
            Rectangle().fill(Color.bOverlay(0.06)).frame(height: 1)
            VStack(alignment: .leading, spacing: 9) {
                InfoRow(label: L("剩余时间"), value: remainingText, color: .bBlue)
                InfoRow(label: L("电池容量"), value: model.battery.maxCapacity > 0 ? "\(model.battery.currentCapacity) / \(model.battery.maxCapacity) mAh" : L("未读到"), color: .bText)
                InfoRow(label: L("设计容量"), value: model.battery.designCapacity > 0 ? "\(model.battery.designCapacity) mAh" : L("未读到"), color: .bText2)
            }
        }
        .card()
    }

    private var remainingText: String {
        guard model.battery.present else { return L("未读到") }
        if let m = model.battery.timeToEmptyMinutes { return Lf("%d 小时 %d 分（放电）", m / 60, m % 60) }
        if let f = model.battery.timeToFullMinutes, model.battery.isCharging { return Lf("%d 分钟充满", f) }
        if model.battery.isPluggedIn { return L("已接电源") }
        return L("未读到")
    }

    private func fmt(_ v: Double?, _ d: Int, _ fallback: String) -> String {
        guard let v, v.isFinite else { return fallback }
        return String(format: "%.\(d)f", v)
    }
}

// MARK: - 散热卡（总览）

private struct CoolingCard: View {
    @EnvironmentObject var model: AppModel

    private var tempValues: [Double] { model.liveSamples.compactMap { $0.cpu } }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            CardTitle(L("散热状态"), subtitle: L("温度传感器与风扇转速（SMC 实时）"), icon: "fanblades.fill", tint: .bBlue) {
                Pill(text: model.helperOnline ? L("风扇：") + L(model.fanMode.title) : L("风扇：只读"), color: .bBlue, icon: "wind")
            }
            HStack(alignment: .top, spacing: 22) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(L("CPU 温度")).font(.bText(11.5, .medium)).foregroundStyle(Color.bText3)
                    AnimatedNumber(value: TempFmt.value(model.cpuTemp ?? 0), decimals: 1, size: 52, color: model.cpuTemp == nil ? .bText3 : model.tempColor, suffix: model.cpuTemp == nil ? nil : TempFmt.suffix)
                    if model.cpuTemp == nil {
                        Text(L("未读到")).font(.bText(12, .medium)).foregroundStyle(Color.bText3).offset(y: -44)
                    }
                    HStack(spacing: 14) {
                        Label(model.gpuTemp.map { "GPU " + TempFmt.text($0) } ?? L("GPU 未读到"), systemImage: "square.stack.3d.up.fill")
                        Label(model.batteryTemp.map { L("电池 ") + TempFmt.text($0) } ?? L("电池 未读到"), systemImage: "battery.50")
                    }
                    .font(.bText(11.5, .medium)).foregroundStyle(Color.bText2)
                    .lineLimit(1).fixedSize(horizontal: true, vertical: false)
                    Sparkline(values: tempValues, tint: model.tempColor, lineWidth: 2.2)
                        .frame(height: 54)
                        .padding(.top, 6)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                VStack(alignment: .leading, spacing: 14) {
                    if model.fans.fans.isEmpty {
                        EmptyHint(icon: "fanblades.slash", text: L("未读到风扇（无风扇机型或 SMC 不可用）"))
                    } else {
                        ForEach(Array(model.fans.fans.prefix(3).enumerated()), id: \.element.id) { idx, fan in
                            FanRPMBar(fan: fan, target: idx < model.helperState.lastFanTargets.count ? model.helperState.lastFanTargets[idx] : nil, compact: true)
                        }
                    }
                    BSegmented(options: [
                        (FanMode.auto, L("自动"), "gearshape.fill"),
                        (.quiet, L("安静"), "moon.fill"),
                        (.balanced, L("均衡"), "dial.medium.fill"),
                        (.performance, L("性能"), "flame.fill"),
                    ], selection: Binding(get: { model.fanMode == .custom ? .balanced : model.fanMode }, set: { model.setFanMode($0) }), tint: .bBlue)
                    .disabled(!model.fanControlAvailable)
                    .opacity(model.fanControlAvailable ? 1 : 0.45)
                }
                .frame(width: 318)
            }
            HStack(spacing: 8) {
                Image(systemName: "arrow.triangle.2.circlepath.circle.fill").font(.system(size: 11)).foregroundStyle(Color.bBlue)
                Text(coolingStatusText).font(.bText(11)).foregroundStyle(Color.bText3).lineLimit(1)
                Spacer()
                Button(L("曲线与传感器")) { model.page = .cooling }
                    .buttonStyle(CapsuleButtonStyle(tint: .bBlue, filled: false, compact: true))
            }
        }
        .frame(maxWidth: .infinity)
        .card()
    }

    private var coolingStatusText: String {
        guard model.helperOnline else { return L("只读模式：安装 Helper 后每 2.5 秒按温度重算风扇转速") }
        guard model.helperState.fanMode != .auto else { return L("风扇由 macOS 系统自动控制；切换到安静 / 均衡 / 性能后由 Helper 持续接管") }
        guard let pct = model.helperState.lastFanPercent, let t = model.cpuTemp else {
            return model.helperState.lastError ?? L("等待温度采样后接管")
        }
        let targets = model.helperState.lastFanTargets.map { String(format: "%.0f", $0) }.joined(separator: " / ")
        return String(format: L("每 2.5 秒重算：%.1f°C → 曲线 %.0f%% → 目标 %@ RPM"), t, pct, targets)
    }
}

// MARK: - 耗电 App 卡

private struct OverviewAppsCard: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            CardTitle(L("耗电 App"), subtitle: L("按耗电量从高到低"), icon: "chart.bar.fill", tint: .bBlue) {
                Button(L("全部")) { model.page = .apps }
                    .buttonStyle(CapsuleButtonStyle(tint: .bBlue, filled: false, compact: true))
            }
            if model.powerApps.isEmpty {
                EmptyHint(icon: "chart.bar", text: L("正在采样进程 CPU 占用…"))
            } else {
                ForEach(Array(model.powerApps.prefix(5).enumerated()), id: \.element.id) { idx, app in
                    PowerAppRowView(rank: idx + 1, app: app)
                }
            }
            Text(L("估算口径：进程 %CPU 占比，不含 GPU 与磁盘 IO"))
                .font(.bText(10)).foregroundStyle(Color.bText3)
        }
        .frame(maxHeight: .infinity, alignment: .top)
        .card()
    }
}
