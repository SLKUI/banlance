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
                    PanelLayoutMenu(page: "overview", specs: specs)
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

    private var sliderValue: Binding<Double> {
        Binding(
            get: { model.sliderDraft ?? Double(model.helperOnline ? model.helperState.chargeLimit : 80) },
            set: { model.sliderDraft = $0 }
        )
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .top, spacing: 16) {
                ZStack {
                    Circle().fill(model.statusColor.opacity(0.14)).frame(width: 50, height: 50)
                    Image(systemName: statusIcon)
                        .font(.system(size: 21, weight: .semibold))
                        .foregroundStyle(model.statusColor)
                        .opacity(model.battery.isCharging ? 1 : 0.9)
                        .animation(model.battery.isCharging ? .easeInOut(duration: 0.9).repeatForever(autoreverses: true) : .default, value: model.battery.isCharging)
                }
                VStack(alignment: .leading, spacing: 6) {
                    Text(model.statusTitle).font(.bText(25, .bold)).foregroundStyle(Color.bText)
                    HStack(spacing: 8) {
                        if model.battery.present {
                            if model.helperOnline {
                                Text(L("上限 ") + "\(model.helperState.chargeLimit)%")
                                    .font(.bText(12, .semibold))
                                    .foregroundStyle(Color.bGreen)
                                    .padding(.horizontal, 8).padding(.vertical, 3)
                                    .background(Color.bGreen.opacity(0.13), in: Capsule())
                                Text(model.chargeReasonText)
                                    .font(.bText(12)).foregroundStyle(Color.bText2)
                            } else {
                                Text(L("上限未设置"))
                                    .font(.bText(12, .semibold))
                                    .foregroundStyle(Color.bText2)
                                    .padding(.horizontal, 8).padding(.vertical, 3)
                                    .background(Color.bOverlay(0.08), in: Capsule())
                                Text(L("未连接 Helper · 仅显示读数"))
                                    .font(.bText(12)).foregroundStyle(Color.bText2)
                            }
                        } else {
                            Text(L("未检测到电池")).font(.bText(12)).foregroundStyle(Color.bText2)
                        }
                    }
                    if model.battery.present && model.battery.isPluggedIn {
                        Text((model.battery.adapter.name.isEmpty ? L("电源适配器") : model.battery.adapter.name) + L(" · 额定 ") + String(format: "%.0f W", model.battery.adapter.watts))
                            .font(.bText(11.5)).foregroundStyle(Color.bText3)
                    }
                }
                Spacer(minLength: 12)
                VStack(alignment: .trailing, spacing: 2) {
                    AnimatedNumber(value: model.battery.percent, decimals: 0, size: 68, color: .bText, suffix: "%")
                    Text(L("实时电量")).font(.bText(11.5, .medium)).foregroundStyle(Color.bText3)
                }
            }

            VStack(spacing: 4) {
                ChargeBar(percent: model.battery.percent, limit: model.helperOnline ? Double(model.helperState.chargeLimit) : nil, height: 16)
                HStack {
                    Text("0%").font(.bText(10)).foregroundStyle(Color.bText3)
                    Spacer()
                    if model.helperOnline {
                        HStack(spacing: 6) {
                            Circle().fill(Color.bGreen).frame(width: 6, height: 6)
                            Text(L("上限限位 ") + "\(model.helperState.chargeLimit)%").font(.bText(10.5, .medium)).foregroundStyle(Color.bGreen)
                        }
                    }
                    Spacer()
                    Text("100%").font(.bText(10)).foregroundStyle(Color.bText3)
                }
            }

            Rectangle().fill(Color.bOverlay(0.06)).frame(height: 1)

            HStack(alignment: .center, spacing: 24) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(model.helperOnline ? L("实时电量  vs  上限") : L("实时电量")).font(.bText(11.5, .medium)).foregroundStyle(Color.bText3)
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        AnimatedNumber(value: model.battery.percent, decimals: 0, size: 32, color: .bOrange, suffix: "%")
                        if model.helperOnline {
                            Text("/").font(.bText(18, .medium)).foregroundStyle(Color.bText3)
                            AnimatedNumber(value: Double(model.helperState.chargeLimit), decimals: 0, size: 32, color: .bGreen, suffix: "%")
                        } else {
                            Text(L("上限未设置")).font(.bText(12, .medium)).foregroundStyle(Color.bText3)
                        }
                    }
                }
                .frame(width: 190, alignment: .leading)

                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text(L("充电上限")).font(.bText(11.5, .medium)).foregroundStyle(Color.bText3)
                        Spacer()
                        if let d = model.sliderDraft, model.controlAvailable {
                            Text("\(Int(d))% · 松手生效").font(.bText(10.5, .semibold)).foregroundStyle(Color.bOrange)
                        } else {
                            Text(L("长期插电建议 80%")).font(.bText(10.5)).foregroundStyle(Color.bText3)
                        }
                    }
                    BSlider(value: sliderValue, range: 50...100, step: 1, tint: .bOrange) { editing in
                        if !editing {
                            let v = Int(model.sliderDraft ?? Double(model.helperState.chargeLimit))
                            model.sliderDraft = nil
                            model.setChargeLimit(v)
                        }
                    }
                    .disabled(!model.controlAvailable)
                    .opacity(model.controlAvailable ? 1 : 0.4)
                    HStack {
                        Text("50%").font(.bText(10)).foregroundStyle(Color.bText3)
                        Spacer()
                        Text("60    70    80    90").font(.bText(10)).foregroundStyle(Color.bText3.opacity(0.7))
                        Spacer()
                        Text("100%").font(.bText(10)).foregroundStyle(Color.bText3)
                    }
                }

                VStack(spacing: 8) {
                    Button {
                        model.setTopUp(!model.helperState.topUpActive)
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: model.helperState.topUpActive ? "stop.fill" : "arrow.up.to.line")
                            Text(model.helperState.topUpActive ? L("停止充满") : L("临时充满"))
                        }
                        .frame(width: 108)
                    }
                    .buttonStyle(CapsuleButtonStyle(tint: model.helperState.topUpActive ? .bRed : .bOrange, filled: model.helperState.topUpActive ? false : true))
                    .disabled(!model.controlAvailable || !model.battery.isPluggedIn)
                    .opacity((model.controlAvailable && model.battery.isPluggedIn) ? 1 : 0.4)
                    
                    Button {
                        model.restoreAll()
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "arrow.counterclockwise")
                            Text(L("一键恢复系统自动"))
                        }
                        .frame(width: 108)
                    }
                    .buttonStyle(CapsuleButtonStyle(tint: .bText2, filled: false))
                    .disabled(!model.helperOnline)
                    .opacity(model.helperOnline ? 1 : 0.4)
                }
            }

            if !model.battery.present {
                Text(L("未检测到电池：此 Mac 可能为台式机，或电池读数不可用。"))
                    .font(.bText(11.5)).foregroundStyle(Color.bOrange.opacity(0.9))
            }
        }
        .card(padding: 22, glow: model.statusColor)
    }

    private var statusIcon: String {
        if model.helperOnline && model.helperState.topUpActive { return "arrow.up.to.line" }
        if model.battery.isCharging { return "bolt.fill" }
        if model.battery.isPluggedIn { return "powerplug.fill" }
        return "battery.50"
    }
}

// MARK: - 实时功率分流

private struct PowerCard: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            CardTitle(L("实时功率分流"), subtitle: L("适配器输入 = 电池充入（或 − 放出）+ 系统使用"),
                      icon: "bolt.fill", tint: .bBlue) {
                if model.battery.power.available {
                    Pill(text: String(format: L("实时 %.1f W"), model.battery.power.adapterIn), color: .bBlue, icon: "waveform.path.ecg")
                }
            }
            PowerFlowView(power: model.battery.power,
                          pluggedIn: model.battery.isPluggedIn && ProcessInfo.processInfo.environment["BANLANCE_SIM_BATTERY"] != "1")
            HStack(spacing: 16) {
                legend(color: .bBlue, text: L("适配器") + "\(String(format: " %.1f V", model.battery.adapter.voltage)) × \(String(format: "%.2f A", model.battery.adapter.current))")
                legend(color: .bGreen, text: L("电池") + "\(String(format: " %+.2f A", model.battery.amperage)) @ \(String(format: "%.2f V", model.battery.voltage))")
                Spacer()
                Text(L("数据来自 AppleSmartBattery 功率遥测"))
                    .font(.bText(10)).foregroundStyle(Color.bText3)
            }
        }
        .frame(maxWidth: .infinity)
        .card()
    }

    private func legend(color: Color, text: String) -> some View {
        HStack(spacing: 5) {
            Circle().fill(color).frame(width: 7, height: 7)
            Text(text).font(.bText(11, .medium)).foregroundStyle(Color.bText2)
        }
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
        if let m = model.battery.timeToEmptyMinutes { return L("\(m / 60) 小时 \(m % 60) 分（放电）") }
        if let f = model.battery.timeToFullMinutes, model.battery.isCharging { return L("\(f) 分钟充满") }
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
            CardTitle(L("耗电 App"), subtitle: L("按 CPU 占用估算"), icon: "chart.bar.fill", tint: .bBlue) {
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
