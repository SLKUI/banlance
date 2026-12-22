import SwiftUI
import BanlanceKit

struct CoolingView: View {
    @EnvironmentObject var model: AppModel

    /// 页面键固定为 "cooling"：无论是否读到风扇，都沿用同一份布局，避免加载完成后布局被重置
    private let pageKey = "cooling"
    private var specs: [PanelSpec] { Self.specs(hasFans: model.hasFans) }

    var body: some View {
        ScrollPage {
            PageHeader(L("散热"), L("风扇曲线、温度传感器与预设")) {
                HStack(spacing: 8) {
                    Pill(text: model.fanMode.title, color: model.fanMode == .auto ? .bText2 : .bBlue, icon: "fanblades.fill")
                    Pill(text: model.smcAvailable ? Lf("%d 个温度传感器", model.sensors.count) : L("SMC 未读到"), color: model.smcAvailable ? .bGreen : .bRed, icon: "thermometer.medium")
                    Pill(text: model.helperOnline ? L("2.5 秒循环执行") : L("只读模式"), color: model.helperOnline ? .bBlue : .bOrange, icon: "timer")
                }
            }
            PanelBoard(page: pageKey, specs: specs)
        }
    }

    static func specs(hasFans: Bool) -> [PanelSpec] {
        var out: [PanelSpec] = [
            PanelSpec(id: "temp", title: L("核心温度"), subtitle: L("CPU/GPU/电池大字温度与走势"),
                      icon: "thermometer.high", tint: .bAmber, defaultSpan: 1, defaultVisible: true, defaultHeight: 380) {
                AnyView(TemperatureCard())
            },
            PanelSpec(id: "sensors", title: L("关键部件"), subtitle: L("CPU 近端、GPU 近端、电池、掌托"),
                      icon: "square.stack.3d.up.fill", tint: .bTeal, defaultSpan: 2, defaultVisible: true, defaultHeight: 360) {
                AnyView(KeySensorsCard())
            },
        ]
        if hasFans {
            out += [
                PanelSpec(id: "fans", title: L("风扇状态"), subtitle: L("转速、单独钉速与模式"),
                          icon: "fanblades.fill", tint: .bBlue, defaultSpan: 2, defaultVisible: true, defaultHeight: 320) {
                    AnyView(FanStatusCard())
                },
                PanelSpec(id: "curve", title: L("风扇曲线"), subtitle: L("按温度传感器自动调速"),
                          icon: "point.topleft.down.to.point.bottomright.curvepath", tint: .bPurple, defaultSpan: 2, defaultVisible: true, defaultHeight: 400) {
                    AnyView(CurveCard())
                },
                PanelSpec(id: "fanTrace", title: L("风扇转速趋势"), subtitle: L("最近 10 分钟的转速曲线"),
                          icon: "wind", tint: .bBlue, defaultSpan: 1, defaultVisible: false, defaultHeight: 320) {
                    AnyView(FanTraceCard())
                },
            ]
        } else {
            out.append(
                PanelSpec(id: "nofan", title: L("无风扇机型说明"), subtitle: L("被动散热机型只保留温度监控"),
                          icon: "fanblades.slash", tint: .bText2, defaultSpan: 2, defaultVisible: true, defaultHeight: 320) {
                    AnyView(NoFanCard())
                }
            )
        }
        out += [
            PanelSpec(id: "sensorList", title: L("全部温度传感器"), subtitle: L("按温度排序，可展开查看全部键值"),
                      icon: "list.bullet", tint: .bText2, defaultSpan: 2, defaultVisible: true, defaultHeight: 320) {
                AnyView(SensorListCard())
            },
            PanelSpec(id: "matrix", title: L("温度传感器矩阵"), subtitle: L("全部温度键按温度上色"),
                      icon: "square.grid.3x3.fill", tint: .bAmber, defaultSpan: 1, defaultVisible: false, defaultHeight: 320) {
                AnyView(SensorMatrixCard())
            },
        ]
        return out
    }
}

// MARK: - 无风扇机型说明

private struct NoFanCard: View {
    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            Image(systemName: "fanblades.slash")
                .font(.system(size: 15, weight: .semibold)).foregroundStyle(Color.bText3)
                .frame(width: 34, height: 34)
                .background(Color.bOverlay(0.05), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            VStack(alignment: .leading, spacing: 3) {
                Text(L("此机型没有可控风扇")).font(.bText(13, .semibold)).foregroundStyle(Color.bText)
                Text(L("已自动隐藏风扇曲线与调速面板，只保留温度监控。被动散热机型无需调速，温度读数照常可用。"))
                    .font(.bText(11.5)).foregroundStyle(Color.bText3).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }
}

// MARK: - 温度卡

private struct TemperatureCard: View {
    @EnvironmentObject var model: AppModel

    private var cpuSeries: [Double] { model.liveSamples.compactMap { $0.cpu } }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            CardTitle(L("核心温度"), subtitle: L("大字体显示 CPU / GPU / 电池温度，曲线取最近 10 分钟实时采样"),
                      icon: "thermometer.high", tint: model.tempColor) {
                if let hot = model.sensors.first {
                    Pill(text: L("最热 ") + hot.key + " " + TempFmt.text(hot.celsius), color: tempHue(hot.celsius), icon: "flame.fill")
                } else {
                    Pill(text: L("未读到"), color: .bText3, icon: "questionmark")
                }
            }
            HStack(alignment: .top, spacing: 26) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(L("CPU 温度")).font(.bText(12, .medium)).foregroundStyle(Color.bText3)
                    if let t = model.cpuTemp {
                        AnimatedNumber(value: TempFmt.value(t), decimals: 1, size: 52, color: tempHue(t), suffix: TempFmt.suffix)
                    } else {
                        Text(L("未读到")).font(.bNum(40, .bold)).foregroundStyle(Color.bText3)
                    }
                    Text(model.cpuTemp == nil ? L("未读到温度传感器") : thermalHint(model.cpuTemp ?? 0))
                        .font(.bText(11.5, .medium)).foregroundStyle(tempHue(model.cpuTemp ?? 0).opacity(0.9))
                    // 标注取自哪个传感器，解释"大字温度"与下方"关键部件"数值可能不同
                    if let src = model.cpuTempSource {
                        HStack(spacing: 4) {
                            Image(systemName: "sensor.tag.radiowaves.forward").font(.system(size: 9, weight: .semibold))
                            Text(L("取自 ") + src.name + (src.key.map { " · \($0)" } ?? ""))
                                .font(.bText(10)).lineLimit(1)
                        }
                        .foregroundStyle(Color.bText3.opacity(0.9))
                        .help(L("CPU 代表温度优先取 CPU 近端传感器 TC0P，读不到时依次回退到封装 / 二极管 / 核心最高值"))
                    }
                }
                VStack(alignment: .leading, spacing: 12) {
                    miniTemp("GPU", model.gpuTemp, tint: .bPurple, source: model.gpuTempSource)
                    miniTemp(L("电池"), model.batteryTemp, tint: .bOrange, source: model.batteryTempSource)
                }
                .frame(width: 150)
                VStack(alignment: .leading, spacing: 4) {
                    Text(L("CPU 温度走势")).font(.bText(11, .medium)).foregroundStyle(Color.bText3)
                    Sparkline(values: cpuSeries, tint: tempHue(model.cpuTemp ?? 60), lineWidth: 2.4)
                        .frame(maxHeight: .infinity)
                        .frame(minHeight: 78)
                    if let mn = cpuSeries.min(), let mx = cpuSeries.max() {
                        HStack {
                            Text(L("低 ") + TempFmt.text(mn)).font(.bText(10)).foregroundStyle(Color.bText3)
                            Spacer()
                            Text(L("高 ") + TempFmt.text(mx)).font(.bText(10)).foregroundStyle(Color.bText3)
                        }
                    } else {
                        Text(L("采样中…")).font(.bText(10)).foregroundStyle(Color.bText3)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .frame(maxHeight: .infinity)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .card()
    }

    private func miniTemp(_ name: String, _ v: Double?, tint: Color, source: SensorReader.Picked?) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(name).font(.bText(10.5, .medium)).foregroundStyle(Color.bText3)
            if let v {
                AnimatedNumber(value: TempFmt.value(v), decimals: 1, size: 22, color: tint, suffix: TempFmt.suffix)
                if let key = source?.key {
                    Text(key).font(.bNum(9, .medium)).foregroundStyle(Color.bText3.opacity(0.85))
                }
            } else {
                Text(L("未读到")).font(.bText(14, .semibold)).foregroundStyle(Color.bText3)
            }
        }
    }

    private func tempHue(_ t: Double) -> Color {
        if t >= 90 { return .bRed }
        if t >= 75 { return .bOrange }
        if t >= 55 { return .bAmber }
        return .bTeal
    }

    private func thermalHint(_ t: Double) -> String {
        if t >= 95 { return L("≥ ") + TempFmt.threshold(95) + L("：已触发无条件全速兜底") }
        if t >= 85 { return L("≥ ") + TempFmt.threshold(85) + L("：安全兜底要求风扇 ≥ 70%") }
        if t >= 75 { return L("偏热，建议提高风扇档位或检查散热") }
        if t >= 55 { return L("温度正常偏高，负载运行中") }
        return L("温度正常")
    }
}

// MARK: - 关键部件温度（把左侧栏补齐，避免大块空白）

private struct KeySensorsCard: View {
    @EnvironmentObject var model: AppModel

    /// 固定挑几个用户真正关心的部位；找不到就跳过，不编造数值
    private var rows: [(String, TemperatureSensor?)] {
        let keys: [(String, String)] = [
            (L("CPU 近端"), "TC0P"), (L("GPU 近端"), "TG0P"),
            (L("CPU 核心峰值"), "TC0C"), (L("散热片"), "TH0x"), (L("电池"), "TB0T"), (L("掌托"), "Ts0P"),
        ]
        var out: [(String, TemperatureSensor?)] = []
        for (label, key) in keys {
            if let s = model.sensors.first(where: { $0.key == key }) { out.append((label, s)) }
        }
        if out.count < 4 {
            for s in model.sensors.prefix(4 - out.count) { out.append((s.name, s)) }
        }
        return Array(out.prefix(5))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            CardTitle(L("关键部件"), subtitle: L("从全部温度传感器中挑出常用部位，读不到的键不显示"),
                      icon: "square.stack.3d.up.fill", tint: .bTeal)
            if rows.isEmpty {
                EmptyHint(icon: "thermometer.slash", text: L("未读到温度传感器"))
            } else {
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 26), GridItem(.flexible(), spacing: 26)], spacing: 10) {
                    ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                        HStack(spacing: 12) {
                            Text(L(row.0)).font(.bText(12, .medium)).foregroundStyle(Color.bText2)
                                .frame(width: 92, alignment: .leading)
                            Text(row.1?.key ?? "").font(.bNum(11.5, .semibold)).foregroundStyle(Color.bText3)
                                .frame(width: 52, alignment: .leading)
                            if let t = row.1?.celsius {
                                GeometryReader { geo in
                                    ZStack(alignment: .leading) {
                                        Capsule().fill(Color.bOverlay(0.06))
                                        Capsule().fill(tintFor(t).opacity(0.85))
                                            .frame(width: max(4, geo.size.width * CGFloat(min(1, max(0, t) / 100))))
                                    }
                                }
                                .frame(height: 5)
                                Text(TempFmt.text(t)).font(.bNum(12.5, .semibold))
                                    .foregroundStyle(tintFor(t)).monospacedDigit()
                                    .frame(width: 62, alignment: .trailing)
                            } else {
                                Text(L("未读到")).font(.bText(11)).foregroundStyle(Color.bText3)
                            }
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    private func tintFor(_ t: Double) -> Color {
        if t >= 90 { return .bRed }
        if t >= 75 { return .bOrange }
        if t >= 55 { return .bAmber }
        return .bTeal
    }
}

// MARK: - 风扇状态卡

private struct FanStatusCard: View {
    @EnvironmentObject var model: AppModel
    /// 每把风扇的手动转速草稿（拖动后点「固定」才下发，避免滑块每动一下就写 SMC）
    @State private var drafts: [Int: Double] = [:]
    /// 已点「固定」、等待 Helper 确认的风扇（期间按钮显示为已固定，避免「点了没反应」）
    @State private var pendingFix: Set<Int> = []

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            CardTitle(L("风扇状态"), subtitle: L("转速 / 最小 / 最大 / 目标"), icon: "fanblades.fill", tint: .bBlue) {
                Pill(text: Lf("%d 把风扇", model.fans.fans.count), color: .bBlue)
            }
            if model.fans.fans.isEmpty {
                EmptyHint(icon: "fanblades.slash", text: model.smcAvailable ? L("此机型未暴露风扇键（无风扇或 SMC 只读）") : L("未读到风扇"))
            } else {
                ForEach(Array(model.fans.fans.enumerated()), id: \.element.id) { idx, fan in
                    FanRPMBar(fan: fan,
                              target: idx < model.helperState.lastFanTargets.count ? model.helperState.lastFanTargets[idx] : nil)
                    if idx < model.fans.fans.count - 1 {
                        Rectangle().fill(Color.bOverlay(0.05)).frame(height: 1)
                    }
                }
            }
            if !model.fans.fans.isEmpty {
                VStack(alignment: .leading, spacing: 9) {
                    HStack(spacing: 6) {
                        Text(L("单独控制每把风扇")).font(.bText(11.5, .medium)).foregroundStyle(Color.bText3)
                        Spacer()
                        Text(L("固定转速，或在下方按温度自动调速"))
                            .font(.bText(9.5)).foregroundStyle(Color.bText3)
                    }
                    ForEach(Array(model.fans.fans.enumerated()), id: \.element.id) { idx, fan in
                        perFanRow(idx: idx, fan: fan)
                    }
                }
                .padding(11)
                .background(Color.bOverlay(0.035), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                .opacity(model.fanControlAvailable ? 1 : 0.5)
            }
            VStack(alignment: .leading, spacing: 7) {
                Text(L("风扇模式")).font(.bText(11.5, .medium)).foregroundStyle(Color.bText3)
                BSegmented(options: [
                    (FanMode.auto, L("自动"), nil),
                    (.quiet, L("安静"), nil),
                    (.balanced, L("均衡"), nil),
                    (.performance, L("性能"), nil),
                    (.custom, L("自定义"), nil),
                ], selection: Binding(get: { model.fanMode }, set: { m in
                    if m == .custom { model.applyFanCurve() } else { model.setFanMode(m) }
                }), tint: .bBlue)
                .disabled(!model.fanControlAvailable)
                .opacity(model.fanControlAvailable ? 1 : 0.45)
            }
            HStack(spacing: 8) {
                Image(systemName: model.helperState.lastError == nil ? "checkmark.seal.fill" : "exclamationmark.triangle.fill")
                    .font(.system(size: 11.5))
                    .foregroundStyle(model.helperState.lastError == nil ? Color.bGreen : Color.bRed)
                Text(fanStatusText)
                    .font(.bText(11)).foregroundStyle(model.helperState.lastError == nil ? Color.bText3 : Color.bRed.opacity(0.9))
                    .lineLimit(2).fixedSize(horizontal: false, vertical: true)
            }
            Button {
                model.setFanMode(.auto)
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "arrow.counterclockwise")
                    Text(L("一键恢复系统自动")).lineLimit(1).fixedSize(horizontal: true, vertical: false)
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(CapsuleButtonStyle(tint: .bText2, filled: false))
            .disabled(!model.fanControlAvailable || (model.fanMode == .auto && model.fans.fans.allSatisfy { $0.mode == 0 }))
            .opacity(model.fanControlAvailable ? 1 : 0.4)
        }
        .frame(maxHeight: .infinity, alignment: .top)
        .card()
    }

    @ViewBuilder
    private func perFanRow(idx: Int, fan: FanInfo) -> some View {
        let mn = fan.minRPM ?? 1500
        let mx = fan.maxRPM ?? 5500
        let manual = model.fanOverride(for: idx)
        let fixed = manual != nil || pendingFix.contains(idx)
        let cur = drafts[idx] ?? manual ?? fan.actualRPM ?? mn
        HStack(spacing: 9) {
            Text(L(fan.name)).font(.bText(11.5, .medium)).foregroundStyle(Color.bText2).frame(width: 62, alignment: .leading).lineLimit(1)
            Slider(value: Binding(get: { min(max(cur, mn), mx) }, set: { drafts[idx] = $0 }), in: mn...mx)
                .controlSize(.mini)
                .disabled(!model.fanControlAvailable)
            Text("\(Int(cur))").font(.bNum(11, .semibold))
                .foregroundStyle(fixed ? Color.bOrange : Color.bText3)
                .frame(width: 42, alignment: .trailing).monospacedDigit()
            Button(fixed ? L("固定中") : L("固定")) {
                let rpm = Int(cur)
                drafts[idx] = cur
                pendingFix.insert(idx)
                model.setFanTarget(index: idx, rpm: rpm) { _ in
                    Task { @MainActor in
                        pendingFix.remove(idx)
                        drafts[idx] = nil   // 成功：以 Helper 回传的固定值为准；失败：回到实时转速
                    }
                }
            }
            .buttonStyle(CapsuleButtonStyle(tint: .bOrange, filled: fixed, compact: true))
            .disabled(!model.fanControlAvailable)
            Button(L("跟随曲线")) {
                drafts[idx] = nil
                pendingFix.remove(idx)
                model.setFanTarget(index: idx, rpm: 0)
            }
            .buttonStyle(CapsuleButtonStyle(tint: .bText2, filled: false, compact: true))
            .disabled(!model.fanControlAvailable || !fixed)
        }
    }

    private var fanStatusText: String {
        if let e = model.helperState.lastError, !e.isEmpty { return Lt(e) }
        guard model.helperOnline else { return L("只读模式：安装 Helper 并由其作为唯一写入进程控制风扇") }
        guard model.fanMode != .auto else {
            let m = model.fans.fans.compactMap { $0.mode }
            return L("系统自动控制中") + " (\(m.map(String.init).joined(separator: " / ")))"
        }
        guard let pct = model.helperState.lastFanPercent else { return L("已接管，等待温度采样后写入目标转速") }
        let tg = model.helperState.lastFanTargets.map { String(format: "%.0f", $0) }.joined(separator: " / ")
        return String(format: L("Helper 每 2.5 秒按温度重算：当前曲线 %.0f%% → 目标 %@ RPM"), pct, tg)
    }
}

// MARK: - 曲线编辑卡

private struct CurveCard: View {
    @EnvironmentObject var model: AppModel
    @State private var newPresetName = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            CardTitle(L("风扇曲线"), subtitle: L("双击空白添加节点 · 拖动节点调整 · 应用后由 Helper 每 2.5 秒按温度重算写入"),
                      icon: "point.topleft.down.curvedto.point.bottomright.up", tint: .bBlue) {
                HStack(spacing: 8) {
                    Pill(text: L("编辑：") + L(model.editingPreset.name), color: .bBlue, icon: "pencil")
                    sensorSourceMenu
                }
            }
            HStack(alignment: .top, spacing: 20) {
                CurveEditor(points: $model.editingPreset.points, tint: .bBlue)
                    .frame(height: 268)
                    .padding(10)
                    .background(Color.bInset, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Color.bOverlay(0.05), lineWidth: 1))
                    .frame(maxWidth: .infinity)

                VStack(alignment: .leading, spacing: 10) {
                    Text(L("预设方案")).font(.bText(12, .semibold)).foregroundStyle(Color.bText2)
                    ScrollView(.vertical, showsIndicators: false) {
                        VStack(spacing: 6) {
                            ForEach(model.presets) { preset in
                                presetRow(preset)
                            }
                        }
                    }
                    .frame(maxHeight: 128)

                    HStack(spacing: 6) {
                        TextField(L("新预设名称"), text: $newPresetName)
                            .textFieldStyle(.plain)
                            .font(.bText(12))
                            .foregroundStyle(Color.bText)
                            .padding(.horizontal, 10).padding(.vertical, 7)
                            .background(Color.bInset, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Color.bOverlay(0.07), lineWidth: 1))
                        Button(L("另存为")) {
                            model.saveEditorAsNewPreset(named: newPresetName.isEmpty ? L("自定义方案") : newPresetName)
                            newPresetName = ""
                        }
                        .buttonStyle(CapsuleButtonStyle(tint: .bTeal, filled: false, compact: true))
                    }
                    HStack(spacing: 8) {
                        Button(L("应用当前曲线")) { model.applyFanCurve() }
                            .buttonStyle(CapsuleButtonStyle(tint: .bBlue, filled: true, compact: true))
                        Button(L("一键恢复系统自动")) { model.setFanMode(.auto) }
                            .buttonStyle(CapsuleButtonStyle(tint: .bText2, filled: false, compact: true))
                    }
                    .disabled(!model.fanControlAvailable)
                    .opacity(model.fanControlAvailable ? 1 : 0.45)
                    Text(L("安静 / 均衡 / 性能为内置曲线，修改后点击「应用当前曲线」会另存为自定义预设。安全兜底优先于任何曲线：85°C 以上不低于 70%，95°C 无条件全速。"))
                        .font(.bText(10.5)).foregroundStyle(Color.bText3).fixedSize(horizontal: false, vertical: true)
                }
                .frame(width: 292)
            }
        }
        .card()
    }

    private var sensorSourceMenu: some View {
        Menu {
            Button(L("CPU（自动）")) { model.setTempSource(nil) }
            Divider()
            ForEach(model.sensors.prefix(18)) { s in
                Button("\(s.key) · \(s.name)  \(TempFmt.text(s.celsius))") { model.setTempSource(s.key) }
            }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "sensor.fill").font(.system(size: 11, weight: .semibold))
                Text(L("调速依据：") + (model.helperState.tempSourceKey ?? "CPU")).font(.bText(11.5, .semibold))
                Image(systemName: "chevron.down").font(.system(size: 9, weight: .bold))
            }
            .foregroundStyle(Color.bText)
            .padding(.horizontal, 10).padding(.vertical, 6)
            .background(Color.bOverlay(0.07), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
        .disabled(!model.fanControlAvailable)
        .opacity(model.fanControlAvailable ? 1 : 0.45)
    }

    private func presetRow(_ preset: FanPreset) -> some View {
        let isEditing = model.editingPreset.id == preset.id
        let isActive: Bool = {
            if preset.builtIn { return model.fanMode == preset.mode && !isEditing || (model.fanMode == preset.mode && model.editingPreset.id == preset.id) }
            return model.fanMode == .custom && model.helperState.customCurve.map({ $0.name == preset.name }) == true
        }()
        return HStack(spacing: 8) {
            Button {
                model.selectPreset(preset)
            } label: {
                HStack(spacing: 7) {
                    Image(systemName: preset.builtIn ? "lock.fill" : "slider.horizontal.3")
                        .font(.system(size: 9.5, weight: .bold))
                        .foregroundStyle(preset.builtIn ? Color.bText3 : Color.bTeal)
                    Text(Lt(preset.name)).font(.bText(12.5, .medium)).foregroundStyle(Color.bText).lineLimit(1)
                    Spacer()
                    if isActive { Pill(text: L("生效中"), color: .bGreen, filled: false) }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if !preset.builtIn {
                Button {
                    model.deletePreset(preset)
                } label: {
                    Image(systemName: "xmark").font(.system(size: 9, weight: .bold))
                }
                .buttonStyle(IconButtonStyle(tint: .bText3, size: 22))
            }
        }
        .padding(.horizontal, 9).padding(.vertical, 6)
        .background(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(isEditing ? Color.bBlue.opacity(0.16) : Color.bOverlay(0.035))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .strokeBorder(isEditing ? Color.bBlue.opacity(0.45) : Color.clear, lineWidth: 1)
        )
    }
}

// MARK: - 全部温度传感器

private struct SensorListCard: View {
    @EnvironmentObject var model: AppModel
    @State private var query = ""

    private var filtered: [TemperatureSensor] {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        guard !q.isEmpty else { return model.sensors }
        return model.sensors.filter { $0.key.lowercased().contains(q) || $0.name.lowercased().contains(q) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            CardTitle(L("全部温度传感器"), subtitle: L("逐一枚举 SMC 温度键（sp78 / flt / fpe2），按温度从高到低排序，读不到的键不会显示"),
                      icon: "list.bullet.indent", tint: .bTeal) {
                HStack(spacing: 8) {
                    HStack(spacing: 6) {
                        Image(systemName: "magnifyingglass").font(.system(size: 10.5, weight: .semibold)).foregroundStyle(Color.bText3)
                        TextField(L("搜索名称或键"), text: $query)
                            .textFieldStyle(.plain).font(.bText(12)).foregroundStyle(Color.bText)
                            .frame(width: 116)
                    }
                    .padding(.horizontal, 9).padding(.vertical, 6)
                    .background(Color.bInset, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    Pill(text: "\(filtered.count) / \(model.sensors.count)", color: .bTeal)
                }
            }
            if model.sensors.isEmpty {
                EmptyHint(icon: "thermometer.slash", text: L("未读到任何温度传感器"))
            } else {
                VStack(spacing: 0) {
                    HStack {
                        Text(L("名称")).frame(width: 132, alignment: .leading)
                        Text(L("SMC 键")).frame(width: 62, alignment: .leading)
                        Text(L("类型")).frame(width: 50, alignment: .leading)
                        Text(L("相对热度")).frame(maxWidth: .infinity, alignment: .leading)
                        Text(L("温度")).frame(width: 70, alignment: .trailing)
                    }
                    .font(.bText(10.5, .semibold)).foregroundStyle(Color.bText3)
                    .padding(.horizontal, 12).padding(.bottom, 7)
                    ScrollView(.vertical, showsIndicators: true) {
                        LazyVStack(spacing: 2) {
                            ForEach(filtered) { s in
                                sensorRow(s)
                            }
                        }
                    }
                    .frame(height: min(320, CGFloat(max(48, filtered.count * 33))))
                }
                .padding(.top, 12)
                .padding(.bottom, 4)
                .background(Color.bInset.opacity(0.65), in: RoundedRectangle(cornerRadius: 13, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 13, style: .continuous).strokeBorder(Color.bOverlay(0.05), lineWidth: 1))
            }
        }
        .card()
    }

    private func sensorRow(_ s: TemperatureSensor) -> some View {
        let isSource = model.helperState.tempSourceKey == s.key
        let tint = s.celsius >= 90 ? Color.bRed : (s.celsius >= 75 ? .bOrange : (s.celsius >= 55 ? .bAmber : .bTeal))
        return HStack {
            HStack(spacing: 5) {
                if isSource { Image(systemName: "scope").font(.system(size: 9.5, weight: .bold)).foregroundStyle(Color.bBlue) }
                Text(s.name).font(.bText(12, isSource ? .semibold : .regular)).foregroundStyle(Color.bText).lineLimit(1)
            }
            .frame(width: 132, alignment: .leading)
            Text(s.key).font(.bNum(12, .semibold)).foregroundStyle(Color.bText2).frame(width: 62, alignment: .leading)
            Text(s.type.trimmingCharacters(in: .whitespaces)).font(.bText(10.5)).foregroundStyle(Color.bText3).frame(width: 50, alignment: .leading)
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.bOverlay(0.055))
                    Capsule().fill(tint.opacity(0.85)).frame(width: max(4, geo.size.width * CGFloat(min(1, max(0, s.celsius) / 100))))
                }
            }
            .frame(height: 5)
            .padding(.trailing, 14)
            .frame(maxWidth: .infinity)
            Text(TempFmt.text(s.celsius)).font(.bNum(12.5, .semibold)).foregroundStyle(tint).monospacedDigit()
                .frame(width: 70, alignment: .trailing)
        }
        .padding(.horizontal, 12).padding(.vertical, 7)
        .background(isSource ? Color.bBlue.opacity(0.08) : Color.clear)
    }
}
