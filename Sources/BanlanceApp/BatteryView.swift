import SwiftUI
import BanlanceKit

struct BatteryView: View {
    @EnvironmentObject var model: AppModel

    private var specs: [PanelSpec] { Self.specs }

    var body: some View {
        ScrollPage {
            PageHeader(L("电池"), L("充电上限、健康度与充电策略")) {
                HStack(spacing: 8) {
                    Pill(text: model.battery.isPluggedIn ? L("已接电源") : L("使用电池供电"), color: model.battery.isPluggedIn ? .bGreen : .bBlue, icon: "powerplug.fill")
                    Pill(text: model.helperOnline ? model.chargeReasonText : L("只读模式"), color: model.helperOnline ? .bOrange : .bText2, icon: "info.circle.fill")
                }
            }
            PanelBoard(page: "battery", specs: specs)
        }
    }

    static let specs: [PanelSpec] = [
        PanelSpec(id: "health", title: L("电池健康"), subtitle: L("MaxCapacity ÷ DesignCapacity"),
                  icon: "heart.fill", tint: .bGreen, defaultSpan: 1, defaultVisible: true, defaultHeight: 330) {
            AnyView(HealthCard())
        },
        PanelSpec(id: "strategy", title: L("充电策略"), subtitle: L("上限、临时充满、航行与过热保护"),
                  icon: "bolt.fill", tint: .bOrange, defaultSpan: 2, defaultVisible: true, defaultHeight: 330) {
            AnyView(ChargeStrategyCard())
        },
        PanelSpec(id: "tips", title: L("健康建议"), subtitle: L("基于本机实测读数给出的做法"),
                  icon: "lightbulb.fill", tint: .bAmber, defaultSpan: 1, defaultVisible: true, defaultHeight: 300) {
            AnyView(HealthTipsCard())
        },
        PanelSpec(id: "capability", title: L("机型能力探测"), subtitle: L("逐项标明可用 / 受系统限制"),
                  icon: "checklist", tint: .bBlue, defaultSpan: 1, defaultVisible: true, defaultHeight: 300) {
            AnyView(CapabilityCard())
        },
        PanelSpec(id: "calibration", title: L("电池校准"), subtitle: L("满充 → 放空 → 再充满"),
                  icon: "arrow.triangle.2.circlepath", tint: .bTeal, defaultSpan: 1, defaultVisible: true, defaultHeight: 260) {
            AnyView(CalibrationCard())
        },
        PanelSpec(id: "history", title: L("健康历史"), subtitle: L("容量与健康度长期趋势"),
                  icon: "chart.xyaxis.line", tint: .bGreen, defaultSpan: 2, defaultVisible: true, defaultHeight: 380) {
            AnyView(HistoryCard())
        },
        PanelSpec(id: "power", title: L("电池明细"), subtitle: L("电压、电流、功率与剩余时间"),
                  icon: "gauge.with.dots.needle.33percent", tint: .bBlue, defaultSpan: 1, defaultVisible: true, defaultHeight: 330) {
            AnyView(PowerDetailCard())
        },
        PanelSpec(id: "schedule", title: L("定时任务"), subtitle: L("按时间段切换充电上限"),
                  icon: "calendar.badge.clock", tint: .bPurple, defaultSpan: 1, defaultVisible: true, defaultHeight: 360) {
            AnyView(ScheduleCard())
        },
        PanelSpec(id: "glance", title: L("电池状态一览"), subtitle: L("AppleSmartBattery 原始读数"),
                  icon: "list.bullet.rectangle", tint: .bGreen, defaultSpan: 1, defaultVisible: false, defaultHeight: 300) {
            AnyView(BatteryGlanceCard())
        },
        PanelSpec(id: "battTrace", title: L("电池温度趋势"), subtitle: L("最近 10 分钟的电池温度"),
                  icon: "thermometer.variable", tint: .bOrange, defaultSpan: 1, defaultVisible: false, defaultHeight: 300) {
            AnyView(BatteryTempTraceCard())
        },
    ]
}

// MARK: - 健康建议（把左列补齐，避免大块留白）

private struct HealthTipsCard: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            CardTitle(L("健康建议"), subtitle: L("基于本机实测读数给出的做法"), icon: "lightbulb.fill", tint: .bAmber)
            tip("checkmark.seal.fill", L("长期插电把上限设在 80% 左右，鼓包与容量衰减都更慢。"))
            tip("thermometer.medium", L("电池温度尽量低于 35°C；超过 40°C 会自动暂停充电。"))
            tip("arrow.triangle.2.circlepath", L("每 1–2 个月做一次完整校准：满充静置 → 放电至 5% → 充回上限。"))
            if let h = model.battery.healthPercent {
                HStack(spacing: 6) {
                    Image(systemName: "info.circle.fill").font(.system(size: 11)).foregroundStyle(Color.bText3)
                    Text(model.battery.cycleCount > 300
                         ? L("循环已超过 300 次，健康度 ") + String(format: "%.1f%%", h) + L("，留意续航变化。")
                         : L("健康度 ") + String(format: "%.1f%%", h) + L("，循环 ") + "\(model.battery.cycleCount)" + L(" 次，状态正常。"))
                        .font(.bText(11)).foregroundStyle(Color.bText3).fixedSize(horizontal: false, vertical: true)
                }
                .padding(.top, 2)
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    private func tip(_ icon: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: icon).font(.system(size: 11.5)).foregroundStyle(Color.bAmber).frame(width: 15)
            Text(text).font(.bText(11.5)).foregroundStyle(Color.bText2).fixedSize(horizontal: false, vertical: true)
        }
    }
}

// MARK: - 健康度

private struct HealthCard: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            CardTitle(L("电池健康"), subtitle: "MaxCapacity ÷ DesignCapacity", icon: "heart.fill", tint: .bGreen)
            HStack(spacing: 18) {
                ZStack {
                    RingGauge(fraction: (model.battery.healthPercent ?? 0) / 100, tint: .bGreen, lineWidth: 11, size: 132)
                    VStack(spacing: 0) {
                        if let h = model.battery.healthPercent {
                            AnimatedNumber(value: h, decimals: 1, size: 27, color: .bGreen, suffix: "%")
                        } else {
                            Text(L("未读到")).font(.bText(15, .semibold)).foregroundStyle(Color.bText3)
                        }
                        Text(L("健康度")).font(.bText(10.5)).foregroundStyle(Color.bText3)
                    }
                }
                VStack(alignment: .leading, spacing: 9) {
                    InfoRow(label: L("当前容量"), value: model.battery.maxCapacity > 0 ? "\(model.battery.currentCapacity) mAh" : L("未读到"))
                    InfoRow(label: L("最大容量"), value: model.battery.maxCapacity > 0 ? "\(model.battery.maxCapacity) mAh" : L("未读到"), color: .bGreen)
                    InfoRow(label: L("设计容量"), value: model.battery.designCapacity > 0 ? "\(model.battery.designCapacity) mAh" : L("未读到"))
                    InfoRow(label: L("循环次数"), value: model.battery.present ? Lf("%d ×", model.battery.cycleCount) : L("未读到"), color: .bPurple)
                    InfoRow(label: L("电池温度"), value: model.batteryTemp.map { TempFmt.text($0) } ?? L("未读到"), color: .bOrange)
                }
            }
            HStack(spacing: 8) {
                Image(systemName: "info.circle.fill").font(.system(size: 11)).foregroundStyle(Color.bText3)
                Text(L("Apple 建议长期插电时把上限设在 80% 左右，可显著减缓鼓包与容量衰减。"))
                    .font(.bText(11)).foregroundStyle(Color.bText3)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .card()
    }
}

// MARK: - 充电上限与策略

private struct ChargeStrategyCard: View {
    @EnvironmentObject var model: AppModel
    @State private var thresholdDraft: Double? = nil

    private var sliderValue: Binding<Double> {
        Binding(get: { model.sliderDraft ?? Double(model.helperOnline ? model.helperState.chargeLimit : 80) },
                set: { model.sliderDraft = $0 })
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 15) {
            CardTitle(L("充电上限与策略"), subtitle: L("设置写入 SMC 后逐次回读校验，失败自动降级并明确提示"),
                      icon: "battery.75percent", tint: .bOrange) {
                Pill(text: model.helperOnline ? L("当前 ") + "\(model.helperState.chargeLimit)%" : L("Helper 未连接"),
                     color: model.controlAvailable ? .bOrange : .bText3, filled: false)
            }

            HStack(alignment: .center, spacing: 20) {
                // 左：大数字
                Group {
                    if model.helperOnline {
                        AnimatedNumber(value: Double(model.helperState.chargeLimit), decimals: 0, size: 46, color: .bOrange, suffix: "%")
                    } else {
                        Text(L("未设置")).font(.bText(24, .semibold)).foregroundStyle(Color.bText3)
                    }
                }
                .frame(width: 150, alignment: .leading)
                // 右：标题 → 滑轨 → 预设，纵向排列
                VStack(alignment: .leading, spacing: 9) {
                    Text(L("充电上限")).font(.bText(11.5, .medium)).foregroundStyle(Color.bText3)
                    BSlider(value: sliderValue, range: 50...100, step: 1, tint: .bOrange) { editing in
                        if !editing {
                            let v = Int(model.sliderDraft ?? Double(model.helperState.chargeLimit))
                            model.sliderDraft = nil
                            model.setChargeLimit(v)
                        }
                    }
                    .disabled(!model.controlAvailable)
                    .opacity(model.controlAvailable ? 1 : 0.4)
                    HStack(spacing: 6) {
                        ForEach([60, 70, 80, 85, 90, 100], id: \.self) { v in
                            Button("\(v)%") { model.setChargeLimit(v) }
                                .buttonStyle(CapsuleButtonStyle(tint: model.limit == v ? .bOrange : .bText2, filled: model.limit == v, compact: true))
                                .disabled(!model.controlAvailable)
                        }
                    }
                    .opacity(model.controlAvailable ? 1 : 0.4)
                }
            }

            ChargeBar(percent: model.battery.percent, limit: model.helperOnline ? Double(model.helperState.chargeLimit) : nil, height: 12)
            HStack {
                Text(String(format: L("实时电量 %.0f%%"), model.battery.percent)).font(.bText(11, .medium)).foregroundStyle(Color.bOrange)
                Spacer()
                Text(model.helperOnline ? L("上限 ") + "\(model.helperState.chargeLimit)%" : L("上限未设置")).font(.bText(11, .medium)).foregroundStyle(Color.bGreen)
            }

            Rectangle().fill(Color.bOverlay(0.06)).frame(height: 1)

            VStack(spacing: 13) {
                // 临时充满
                StrategyRow(icon: "arrow.up.to.line", tint: .bOrange, title: L("临时充满"),
                            desc: model.helperOnline ? L("一键充到 100%") + L("，完成后自动恢复上限 ") + "\(model.helperState.chargeLimit)%" + L("。适合出门前使用。") : L("一键充到 100%，完成后自动恢复原上限。适合出门前使用。"),
                            isOn: Binding(get: { model.helperState.topUpActive }, set: { model.setTopUp($0) }),
                            disabled: !model.controlAvailable || !model.battery.isPluggedIn)
                // 自动放电
                StrategyRow(icon: "arrow.down.to.line", tint: .bAmber, title: L("自动放电至上限"),
                            desc: !model.helperOnline ? L("电量高于上限时停充，并在机型支持时主动放电到上限附近；连接 Helper 后按机型探测（ACEN / CH0I）。") : (model.caps.dischargeSupported ? L("电量高于上限时停充并主动放电到上限附近，避免长期满电存放。") : L("此机型未暴露放电键（ACEN / CH0I）：仅停充，电量靠系统负载自然下降。")),
                            isOn: Binding(get: { model.helperState.dischargeRequested }, set: { model.setDischarge($0) }),
                            disabled: !model.controlAvailable || !model.battery.isPluggedIn)
                // 航行模式
                StrategyRow(icon: "sailboat.fill", tint: .bGreen, title: L("航行模式"),
                            desc: L("在上限下方 3% 区间内不充不放，减少上限附近反复微充电。"),
                            isOn: Binding(get: { model.helperState.sailingEnabled }, set: { model.setSailing($0) }),
                            disabled: !model.controlAvailable)
                // 过热保护
                VStack(alignment: .leading, spacing: 8) {
                    StrategyRow(icon: "thermometer.sun.fill", tint: .bRed, title: L("过热保护"),
                                desc: L("电池温度 ≥ ") + "\(Int(thresholdDraft ?? (model.helperOnline ? model.helperState.overheatThreshold : 40)))°C" + L(" 时暂停充电，降 2°C 后恢复。"),
                                isOn: Binding(get: { model.helperState.overheatEnabled },
                                              set: { model.setOverheat(enabled: $0, threshold: thresholdDraft ?? model.helperState.overheatThreshold) }),
                                disabled: !model.controlAvailable)
                    if model.overheatAvailable {
                        HStack(spacing: 10) {
                            Text(L("阈值")).font(.bText(11)).foregroundStyle(Color.bText3)
                            BSlider(value: Binding(get: { thresholdDraft ?? model.helperState.overheatThreshold },
                                                   set: { thresholdDraft = $0 }),
                                    range: 30...65, step: 1, tint: .bRed) { editing in
                                if !editing, let d = thresholdDraft {
                                    thresholdDraft = nil
                                    model.setOverheat(enabled: model.helperState.overheatEnabled, threshold: d)
                                }
                            }
                            Text("\(Int(thresholdDraft ?? model.helperState.overheatThreshold))°C")
                                .font(.bNum(12.5, .bold)).foregroundStyle(Color.bRed).frame(width: 44, alignment: .trailing)
                        }
                        .padding(.leading, 40)
                        .padding(.trailing, 4)
                        .disabled(!model.controlAvailable)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity)
        .card()
    }
}

private struct StrategyRow: View {
    let icon: String
    let tint: Color
    let title: String
    let desc: String
    @Binding var isOn: Bool
    var disabled: Bool = false

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(tint)
                .frame(width: 30, height: 30)
                .background(tint.opacity(0.13), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.bText(13, .semibold)).foregroundStyle(Color.bText)
                Text(desc).font(.bText(11)).foregroundStyle(Color.bText3).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            Toggle("", isOn: $isOn).labelsHidden().toggleStyle(BSwitchStyle(tint: tint))
        }
        .opacity(disabled ? 0.45 : 1)
        .disabled(disabled)
    }
}

// MARK: - 能力探测

private struct CapabilityCard: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            CardTitle(L("充电控制能力"), subtitle: L("运行时按机型 / 系统版本探测，逐项回读校验"), icon: "checklist", tint: .bTeal)
            let on = model.helperOnline
            let pills: [(String, Bool?, String)] = [
                ("BCLM", on ? model.caps.bclmAvailable : nil, L("充电上限值键")),
                ("CH0B/C", on ? model.caps.ch0bAvailable : nil, L("苹果芯片停充键")),
                ("CHWA", on ? model.caps.chwaAvailable : nil, L("充电功率/上限开关键")),
                (model.profile.arch == "arm64" ? "CH0I" : "ACEN", on ? model.caps.acenAvailable : nil, L("适配器供电开关")),
            ]
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 6) { ForEach(pills.indices, id: \.self) { i in keyPill(pills[i].0, pills[i].1) } }
                    .fixedSize(horizontal: true, vertical: false)
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 6), GridItem(.flexible(), spacing: 6)], alignment: .leading, spacing: 6) {
                    ForEach(pills.indices, id: \.self) { i in keyPill(pills[i].0, pills[i].1) }
                }
            }
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    Text(L("方案")).font(.bText(11.5, .medium)).foregroundStyle(Color.bText3).fixedSize()
                    Pill(text: kindTitle, color: kindColor, filled: false)
                    if model.helperOnline {
                        Pill(text: model.caps.probeWritable ? L("写入探测通过") : L("写入探测受限"), color: model.caps.probeWritable ? .bGreen : .bRed, icon: model.caps.probeWritable ? "checkmark" : "xmark")
                    }
                }
                Text(model.helperOnline ? Lt(model.caps.chargeNote) : L("尚未连接 Helper。安装后将执行非破坏性等值写入探测，确认本机是否真的可写。"))
                    .font(.bText(12)).foregroundStyle(Color.bText2).fixedSize(horizontal: false, vertical: true)
                if model.helperOnline {
                    Text(smcLine).font(.bText(11.5))
                        .foregroundStyle(model.caps.smcOpen == false ? Color.bRed.opacity(0.92) : Color.bText3)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if let err = model.helperState.lastError, !err.isEmpty {
                    HStack(alignment: .top, spacing: 6) {
                        Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(Color.bRed).font(.system(size: 11))
                        Text(err).font(.bText(11.5)).foregroundStyle(Color.bRed.opacity(0.92)).fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.bRed.opacity(0.09), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
            }
            Rectangle().fill(Color.bOverlay(0.06)).frame(height: 1)
            VStack(alignment: .leading, spacing: 7) {
                bullet(L("Intel：上限写入 BCLM（并同步 BFCL）。macOS 15+ 可能因 entitlement 被系统拒绝——此时本软件明确显示「受系统限制」，不会假装生效。"))
                bullet(L("Apple 芯片：旧系统走 CH0B/CH0C 停充；macOS 26.4+ 优先 CHWA 原生上限；macOS 27+ 采用 CHWA + CH0B/CH0C 组合，并逐次回读。"))
                bullet(L("没有 CH0B 的 Intel T2 机型：临时停充（过热 / 航行 / 充满完成）通过把 BCLM 压到当前电量下限实现，恢复时写回上限。"))
                bullet(L("四个键的用途不同，都是限充通道：BCLM 存上限百分比；CH0B/CH0C（苹果芯片）直接停充；CHWA 是充电功率/80% 原生上限开关；ACEN/CH0I 控制适配器是否供电（用于放电）。"))
                if !model.caps.ch0bAvailable && !model.caps.chwaAvailable {
                    if model.profile.arch == "arm64" {
                        bullet(L("本机未暴露 CH0B/CH0C 与 CHWA。若上方「SMC 自检」显示无法打开或读不到键表，说明是读取通道受限而非机型不支持。"))
                    } else {
                        bullet(L("本机未暴露 CH0B/CH0C 与 CHWA（属苹果芯片/新款机型通道），已自动跳过，不影响 BCLM 限充；检测到可用键时会自动启用。"))
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    private var smcLine: String {
        guard let open = model.caps.smcOpen else { return L("SMC 自检：当前 Helper 版本不提供该信息，重新安装 Helper 后可查看") }
        if !open {
            let err = model.caps.smcError ?? ""
            return L("SMC 自检：无法打开 AppleSMC") + (err.isEmpty ? "" : "（\(err)）")
        }
        let n = model.caps.smcKeyCount ?? 0
        if n > 0 { return L("SMC 自检：正常，可读 \(n) 个键") }
        return L("SMC 自检：已打开，但读不到键表（#KEY）")
    }

    private var kindTitle: String {
        guard model.helperOnline else { return L("待探测") }
        switch model.caps.chargeKind {
        case .bclm: return L("BCLM 上限")
        case .ch0bc: return L("CH0B/CH0C 停充")
        case .combo: return L("组合方案")
        case .native: return L("CHWA 原生上限")
        case .limited: return L("受系统限制")
        case .none: return L("不支持")
        }
    }
    private var kindColor: Color {
        guard model.helperOnline else { return .bText2 }
        switch model.caps.chargeKind {
        case .limited, .none: return .bRed
        default: return .bGreen
        }
    }
    private func keyPill(_ k: String, _ exists: Bool?) -> some View {
        let tint: Color = exists == true ? .bGreen : .bText3
        let stateText: String = exists == nil ? L("待探测") : (exists == true ? L("存在") : L("缺失"))
        let icon: String = exists == nil ? "questionmark.circle" : (exists == true ? "checkmark.circle.fill" : "minus.circle")
        return HStack(spacing: 5) {
            Image(systemName: icon).font(.system(size: 10.5, weight: .semibold))
            Text(k).font(.bNum(11.5, .semibold)).lineLimit(1).fixedSize(horizontal: true, vertical: false)
            Text(stateText).font(.bText(10.5)).opacity(0.8).lineLimit(1).fixedSize(horizontal: true, vertical: false)
        }
        .foregroundStyle(tint)
        .padding(.horizontal, 9).padding(.vertical, 5)
        .background(tint.opacity(0.1), in: Capsule())
        .fixedSize(horizontal: true, vertical: false)
    }
    private func bullet(_ s: String) -> some View {
        HStack(alignment: .top, spacing: 7) {
            Circle().fill(Color.bText3).frame(width: 4, height: 4).padding(.top, 5)
            Text(s).font(.bText(11.5)).foregroundStyle(Color.bText3).fixedSize(horizontal: false, vertical: true)
        }
    }
}

private extension AppModel {
    var overheatAvailable: Bool { helperOnline && caps.chargeKind != .none && caps.chargeKind != .limited }
}

// MARK: - 校准

private struct CalibrationCard: View {
    @EnvironmentObject var model: AppModel

    private let steps: [CalibrationStep] = [.chargeFull, .restFull, .dischargeEmpty, .restEmpty, .chargeBack]

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            CardTitle(L("电池校准"), subtitle: L("满充 → 静置 1 小时 → 放电至 5% → 静置 30 分钟 → 充回上限"),
                      icon: "arrow.triangle.2.circlepath", tint: .bPurple) {
                Pill(text: model.helperState.calibrationActive ? L("进行中") : L("空闲"),
                     color: model.helperState.calibrationActive ? .bPurple : .bText3,
                     icon: model.helperState.calibrationActive ? "play.fill" : "pause.fill")
            }
            VStack(spacing: 8) {
                ForEach(Array(steps.enumerated()), id: \.element) { idx, step in
                    let state = stepState(idx: idx, step: step)
                    HStack(spacing: 10) {
                        ZStack {
                            Circle().fill(state.color.opacity(0.16)).frame(width: 22, height: 22)
                            Image(systemName: state.icon).font(.system(size: 10, weight: .bold)).foregroundStyle(state.color)
                        }
                        Text(Lt(step.rawValue)).font(.bText(12.5, state.current ? .semibold : .regular))
                            .foregroundStyle(state.current ? Color.bText : (state.done ? Color.bText2 : Color.bText3))
                        Spacer()
                        if state.current, let note = currentNote(step) {
                            Text(Lt(note)).font(.bText(10.5, .medium)).foregroundStyle(Color.bPurple)
                        }
                    }
                    .padding(.horizontal, 10).padding(.vertical, 6)
                    .background(
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .fill(state.current ? Color.bPurple.opacity(0.12) : Color.clear)
                    )
                }
            }
            HStack(spacing: 10) {
                if model.helperState.calibrationActive {
                    Button(L("下一步")) { model.calibrate("next") }
                        .buttonStyle(CapsuleButtonStyle(tint: .bPurple, filled: false))
                    Button(L("取消校准")) { model.calibrate("cancel") }
                        .buttonStyle(CapsuleButtonStyle(tint: .bRed, filled: false))
                } else {
                    Button(L("开始校准")) { model.calibrate("start") }
                        .buttonStyle(CapsuleButtonStyle(tint: .bPurple, filled: true))
                        .disabled(!model.controlAvailable || !model.battery.isPluggedIn)
                        Text(model.battery.isPluggedIn ? L("校准期间请保持电源连接") : L("请先连接电源"))
                        .font(.bText(11)).foregroundStyle(Color.bText3)
                }
            }
        }
        .frame(maxHeight: .infinity, alignment: .top)
        .card()
    }

    private func currentNote(_ step: CalibrationStep) -> String? {
        let start = model.helperState.calibrationStepStart ?? Date()
        switch step {
        case .restFull:
            let remain = 3600 - Date().timeIntervalSince(start)
            return remain > 0 ? Lf("静置还需 %d min", Int(remain / 60)) : L("即将结束")
        case .restEmpty:
            let remain = 1800 - Date().timeIntervalSince(start)
            return remain > 0 ? Lf("静置还需 %d min", Int(remain / 60)) : L("即将结束")
        case .dischargeEmpty:
            return model.caps.dischargeSupported ? "电流 \(String(format: "%.2f", model.battery.amperage)) A" : L("此机型不支持主动放电")
        default:
            return nil
        }
    }

    private struct StepState { var current: Bool; var done: Bool; var color: Color; var icon: String }

    private func stepState(idx: Int, step: CalibrationStep) -> StepState {
        guard model.helperState.calibrationActive, let cur = model.helperState.calibrationStep,
              let curIdx = steps.firstIndex(of: cur) else {
            return StepState(current: false, done: false, color: .bText3, icon: "circle")
        }
        if idx == curIdx { return StepState(current: true, done: false, color: .bPurple, icon: "play.fill") }
        if idx < curIdx { return StepState(current: false, done: true, color: .bGreen, icon: "checkmark") }
        return StepState(current: false, done: false, color: .bText3, icon: "circle")
    }
}

// MARK: - 历史曲线

private struct HistoryCard: View {
    @EnvironmentObject var model: AppModel
    @State private var days = 30

    private func cutoff() -> Date { Date().addingTimeInterval(-Double(days) * 86400) }

    private var healthSeries: [ChartSeries] {
        let pts = model.history.filter { $0.date >= cutoff() }.compactMap { s -> (Date, Double)? in
            guard let h = s.healthPercent else { return nil }
            return (s.date, h)
        }
        return [ChartSeries(name: L("健康度"), color: .bGreen, points: pts.map { (Date: $0.0, Double($0.1)) })]
    }

    private var tempSeries: [ChartSeries] {
        let pts = model.history.filter { $0.date >= cutoff() }.compactMap { s -> (Date, Double)? in
            guard let t = s.batteryTemp else { return nil }
            return (s.date, t)
        }
        return [ChartSeries(name: L("电池温度"), color: .bOrange, points: pts.map { (Date: $0.0, Double($0.1)) })]
    }

    private var chargeSeries: [ChartSeries] {
        let pts = model.history.filter { $0.date >= cutoff() }.map { ($0.date, $0.percent) }
        return [ChartSeries(name: L("电量"), color: .bBlue, points: pts)]
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            CardTitle(L("历史曲线"), subtitle: L("本机采样 · 每 5 分钟记录 · 保留 90 天 · 不上传任何数据"), icon: "chart.xyaxis.line", tint: .bTeal) {
                BSegmented(options: [(7, L("7 天"), nil), (30, L("30 天"), nil), (90, L("90 天"), nil)], selection: $days, tint: .bTeal)
                    .frame(width: 208)
            }
            HStack(alignment: .top, spacing: 22) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(L("健康度 %")).font(.bText(11.5, .semibold)).foregroundStyle(Color.bText2)
                    TimeSeriesChart(series: healthSeries, unit: "%", yPad: 1.5, height: 150,
                                    emptyText: model.history.count < 2 ? L("采样中：运行满 5 分钟后开始形成健康度曲线") : L("所选区间内没有足够采样点"))
                }
                VStack(alignment: .leading, spacing: 6) {
                    Text(L("电池温度 ") + TempFmt.suffix).font(.bText(11.5, .semibold)).foregroundStyle(Color.bText2)
                    TimeSeriesChart(series: tempSeries, unit: TempFmt.suffix, yPad: 2, height: 150,
                                    emptyText: model.history.count < 2 ? L("采样中：需要至少两次采样") : L("所选区间内没有温度采样"))
                }
                VStack(alignment: .leading, spacing: 6) {
                    Text(L("电量 %")).font(.bText(11.5, .semibold)).foregroundStyle(Color.bText2)
                    TimeSeriesChart(series: chargeSeries, unit: "%", yPad: 3, height: 150,
                                    emptyText: L("采样中：需要至少两次采样"))
                }
            }
            HStack(spacing: 6) {
                Image(systemName: "internaldrive.fill").font(.system(size: 10)).foregroundStyle(Color.bText3)
                Text(L("已保存 ") + "\(model.history.count)" + L(" 条采样 · 路径 ") + "~/Library/Application Support/Banlance/history.jsonl")
                    .font(.bText(10.5)).foregroundStyle(Color.bText3)
            }
        }
        .card()
    }
}

// MARK: - 电源详情

private struct PowerDetailCard: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            CardTitle(L("电池与电源详情"), subtitle: L("AppleSmartBattery 实时读数"), icon: "bolt.batteryblock.fill", tint: .bBlue)
            // 适配器名称可能很长，独占一行，避免在双列网格里被截断
            InfoRow(label: L("适配器"), value: model.battery.adapter.name.isEmpty ? L("未读到") : model.battery.adapter.name)
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 24), GridItem(.flexible(), spacing: 24)], alignment: .leading, spacing: 10) {
                InfoRow(label: L("适配器额定"), value: model.battery.adapter.watts > 0 ? String(format: "%.0f W", model.battery.adapter.watts) : L("未读到"), color: .bBlue, singleLine: true)
                InfoRow(label: L("适配器输出"), value: model.battery.adapter.voltage > 0 ? String(format: "%.1f V × %.2f A", model.battery.adapter.voltage, model.battery.adapter.current) : L("未读到"), singleLine: true)
                InfoRow(label: L("适配器输入"), value: model.battery.power.available ? String(format: "%.1f W", model.battery.power.adapterIn) : L("未读到"), color: .bBlue, singleLine: true)
                InfoRow(label: L("电池电压"), value: model.battery.voltage > 0 ? String(format: "%.2f V", model.battery.voltage) : L("未读到"), singleLine: true)
                InfoRow(label: L("电池电流"), value: model.battery.present ? String(format: "%+.2f A", model.battery.amperage) : L("未读到"), color: model.battery.amperage >= 0 ? .bGreen : .bOrange, singleLine: true)
                InfoRow(label: L("电池充入功率"), value: model.battery.power.available ? String(format: "%+.1f W", model.battery.power.battery) : L("未读到"), color: .bGreen, singleLine: true)
                InfoRow(label: L("系统使用功率"), value: model.battery.power.available ? String(format: "%.1f W", model.battery.power.system) : L("未读到"), color: .bPurple, singleLine: true)
                InfoRow(label: L("充电电流"), value: model.battery.chargingCurrent.map { String(format: "%.2f A", $0) } ?? L("未读到"), singleLine: true)
                InfoRow(label: L("充电电压"), value: model.battery.chargingVoltage.map { String(format: "%.2f V", $0) } ?? L("未读到"), singleLine: true)
                InfoRow(label: L("剩余放电时间"), value: model.battery.timeToEmptyMinutes.map { Lf("%d 小时 %d 分（放电）", $0 / 60, $0 % 60) } ?? L("未读到"), singleLine: true)
                InfoRow(label: L("预计充满时间"), value: model.battery.timeToFullMinutes.map { Lf("%d min", $0) } ?? L("未读到"), singleLine: true)
                InfoRow(label: L("未充电原因码"), value: model.battery.notChargingReason.map { "\($0)" } ?? L("未读到"), singleLine: true)
                InfoRow(label: L("已充满标记"), value: model.battery.fullyCharged ? L("是") : L("否"), singleLine: true)
                InfoRow(label: L("适配器可充电"), value: model.battery.externalChargeCapable ? L("是") : L("否"), singleLine: true)
                InfoRow(label: L("电池厂商"), value: model.battery.manufacturer.isEmpty ? L("未读到") : model.battery.manufacturer)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }
}

// MARK: - 定时任务

private struct ScheduleCard: View {
    @EnvironmentObject var model: AppModel
    @State private var time = Calendar.current.date(bySettingHour: 22, minute: 0, second: 0, of: Date()) ?? Date()
    @State private var action: ScheduleAction = .topUp
    @State private var weekdays: Set<Int> = []
    @State private var limit: Int = 80

    private let weekdayNames: [(Int, String)] = [(2, L("一")), (3, L("二")), (4, L("三")), (5, L("四")), (6, L("五")), (7, L("六")), (1, L("日"))]

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            CardTitle(L("定时任务"), subtitle: L("到点由 Helper 执行，App 未打开也会生效（Helper 在线时）"), icon: "clock.badge.checkmark", tint: .bAmber) {
                Pill(text: "\(model.helperState.schedules.count) / 16", color: .bAmber)
            }

            if model.helperState.schedules.isEmpty {
                EmptyHint(icon: "calendar.badge.clock", text: L("还没有定时计划。例如：每晚 22:00 临时充满，或工作日 09:00 把上限设回 80%。"))
            } else {
                VStack(spacing: 8) {
                    ForEach(model.helperState.schedules) { plan in
                        HStack(spacing: 12) {
                            Text(plan.timeText).font(.bNum(19, .bold)).foregroundStyle(Color.bAmber).monospacedDigit()
                            VStack(alignment: .leading, spacing: 2) {
                                Text(plan.detailText).font(.bText(12.5, .semibold)).foregroundStyle(Color.bText)
                                Text(plan.weekdaysText).font(.bText(10.5)).foregroundStyle(Color.bText3)
                            }
                            Spacer()
                            Toggle("", isOn: Binding(get: { plan.enabled }, set: { v in
                                var p = plan; p.enabled = v; model.saveSchedule(p)
                            })).labelsHidden().toggleStyle(BSwitchStyle(tint: .bAmber))
                            Button {
                                model.deleteSchedule(plan)
                            } label: {
                                Image(systemName: "trash")
                            }
                            .buttonStyle(IconButtonStyle(tint: .bRed.opacity(0.85), size: 28))
                        }
                        .padding(.horizontal, 12).padding(.vertical, 9)
                        .background(Color.bOverlay(0.035), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                    }
                }
            }

            Rectangle().fill(Color.bOverlay(0.06)).frame(height: 1)

            VStack(alignment: .leading, spacing: 10) {
                Text(L("新建计划")).font(.bText(12, .semibold)).foregroundStyle(Color.bText2)
                HStack(spacing: 10) {
                    DatePicker("", selection: $time, displayedComponents: .hourAndMinute)
                        .labelsHidden()
                        .datePickerStyle(.stepperField)
                        .frame(width: 96)
                    Menu {
                        ForEach(ScheduleAction.allCases) { a in
                            Button(a.title) { action = a }
                        }
                    } label: {
                        HStack(spacing: 6) {
                            Text(action.title).font(.bText(12.5, .medium)).foregroundStyle(Color.bText)
                            Image(systemName: "chevron.up.chevron.down").font(.system(size: 9, weight: .semibold)).foregroundStyle(Color.bText3)
                        }
                        .padding(.horizontal, 11).padding(.vertical, 7)
                        .background(Color.bOverlay(0.07), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                    }
                    .menuStyle(.borderlessButton)
                    .fixedSize()
                    if action == .setLimit {
                        Stepper(value: $limit, in: 50...100, step: 5) {
                            Text("\(limit)%").font(.bNum(12.5, .bold)).foregroundStyle(Color.bOrange)
                        }
                        .fixedSize()
                    }
                    Spacer()
                }
                HStack(spacing: 6) {
                    Text(L("重复")).font(.bText(11)).foregroundStyle(Color.bText3).frame(width: 30, alignment: .leading)
                    ForEach(weekdayNames, id: \.0) { d, name in
                        let on = weekdays.contains(d)
                        Button {
                            if on { weekdays.remove(d) } else { weekdays.insert(d) }
                        } label: {
                            Text(name).font(.bText(11.5, .semibold))
                                .foregroundStyle(on ? Color.bOnAccent : Color.bText2)
                                .frame(width: 26, height: 26)
                                .background(on ? Color.bAmber : Color.bOverlay(0.07), in: Circle())
                        }
                        .buttonStyle(.plain)
                    }
                    Text(weekdays.isEmpty ? L("不选 = 每天") : "").font(.bText(10.5)).foregroundStyle(Color.bText3).padding(.leading, 4)
                }
                HStack {
                    Spacer()
                    Button(L("添加计划")) {
                        let comps = Calendar.current.dateComponents([.hour, .minute], from: time)
                        var plan = SchedulePlan(action: action, hour: comps.hour ?? 0, minute: comps.minute ?? 0,
                                                weekdays: Array(weekdays).sorted(), limit: action == .setLimit ? limit : nil)
                        plan.id = UUID()
                        model.saveSchedule(plan)
                    }
                    .buttonStyle(CapsuleButtonStyle(tint: .bAmber, filled: true, compact: true))
                }
            }
            .disabled(!model.helperOnline)
            .opacity(model.helperOnline ? 1 : 0.45)
        }
        .frame(maxHeight: .infinity, alignment: .top)
        .card()
    }
}
