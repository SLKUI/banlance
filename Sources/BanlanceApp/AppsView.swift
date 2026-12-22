import SwiftUI
import BanlanceKit

/// App / 进程双榜单：默认显示 Top 10，可展开全部采样结果
struct AppsView: View {
    @EnvironmentObject var model: AppModel
    @State private var showAllApps = false
    @State private var showAllProcs = false

    private var totalCPU: Double { model.powerApps.reduce(0) { $0 + $1.cpu } }

    var body: some View {
        ScrollPage {
            PageHeader(L("耗电 App 与进程"), L("按 CPU 占用估算当前耗电：应用合并榜 + 进程独立榜")) {
                HStack(spacing: 8) {
                    if let t = model.powerSampledAt {
                        Pill(text: L("上次采样 ") + t.formatted(date: .omitted, time: .standard), color: .bText2, icon: "clock")
                    }
                    Button { model.refreshPowerApps() } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "arrow.clockwise")
                            Text(L("立即采样"))
                        }
                    }
                    .buttonStyle(CapsuleButtonStyle(tint: .bBlue, filled: false, compact: true))
                }
            }

            HStack(alignment: .top, spacing: 18) {
                // 左：App 榜
                leaderboard(title: L("耗电 App"),
                            subtitle: L("按耗电量从高到低，已合并同一 App 的所有进程"),
                            icon: "app.dashed",
                            tint: .bBlue,
                            rows: model.powerApps,
                            expanded: $showAllApps,
                            empty: L("尚未采到进程数据（首次采样约需 1 秒）"),
                            showPID: false)
                .frame(maxWidth: .infinity, alignment: .leading)

                // 右：进程榜
                leaderboard(title: L("进程明细"),
                            subtitle: L("不合并，直接看是哪个进程在占用 CPU"),
                            icon: "cpu",
                            tint: .bPurple,
                            rows: model.powerProcesses,
                            expanded: $showAllProcs,
                            empty: L("尚未采到进程数据"),
                            showPID: true)
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            summaryCard
        }
    }

    // MARK: 榜单卡片

    private func leaderboard(title: String, subtitle: String, icon: String, tint: Color,
                             rows: [PowerAppRow], expanded: Binding<Bool>, empty: String,
                             showPID: Bool) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            CardTitle(title, subtitle: subtitle, icon: icon, tint: tint) {
                Pill(text: expanded.wrappedValue ? Lf("全部 %d", rows.count) : L("Top 10"), color: tint)
            }
            if rows.isEmpty {
                EmptyHint(icon: "chart.bar", text: empty)
            } else {
                let visible = expanded.wrappedValue ? rows : Array(rows.prefix(10))
                VStack(spacing: 0) {
                    ForEach(Array(visible.enumerated()), id: \.element.id) { idx, row in
                        PowerRankRow(rank: idx + 1, row: row, tint: tint, showPID: showPID)
                        if idx < visible.count - 1 {
                            Rectangle().fill(Color.bOverlay(0.05)).frame(height: 1).padding(.leading, 30)
                        }
                    }
                }
                if rows.count > 10 {
                    Button {
                        withAnimation(.smooth(duration: 0.25)) { expanded.wrappedValue.toggle() }
                    } label: {
                        HStack(spacing: 5) {
                            Text(expanded.wrappedValue ? L("收起") : L("展开全部") + " \(rows.count)")
                                .font(.bText(11.5, .medium))
                            Image(systemName: expanded.wrappedValue ? "chevron.up" : "chevron.down")
                                .font(.system(size: 9, weight: .bold))
                        }
                        .foregroundStyle(tint)
                        .frame(maxWidth: .infinity).padding(.vertical, 7)
                        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(tint.opacity(0.08)))
                    }
                    .buttonStyle(.plain)
                }
            }
            Rectangle().fill(Color.bOverlay(0.06)).frame(height: 1)
            HStack(spacing: 6) {
                Image(systemName: "info.circle.fill").font(.system(size: 10)).foregroundStyle(Color.bText3)
                Text(L("按 CPU 占用估算，不包含 GPU、磁盘 IO 与网络唤醒；数值随采样瞬间波动。"))
                    .font(.bText(10.5)).foregroundStyle(Color.bText3)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .card()
    }

    // MARK: 概览

    private func compactStat(_ label: String, _ value: String, _ color: Color) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(Lt(label)).font(.bText(12)).foregroundStyle(Color.bText2).lineLimit(1).fixedSize()
            Text(Lt(value)).font(.bNum(13, .semibold)).foregroundStyle(color).monospacedDigit()
                .lineLimit(1).fixedSize()
        }
    }

    private var summaryCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            CardTitle(L("当前功率与采样概况"), subtitle: L("与榜单同一时间段"), icon: "bolt.fill", tint: .bGreen)
            // 紧凑的「标签 + 数值」：数值不换行，空间不足时整行横向滚动而不是挤成两行
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .firstTextBaseline, spacing: 22) {
                    compactStat(L("适配器输入"), model.battery.power.available ? String(format: "%.1f W", model.battery.power.adapterIn) : L("未读到"), .bBlue)
                    compactStat(L("系统使用"), model.battery.power.available ? String(format: "%.1f W", model.battery.power.system) : L("未读到"), .bPurple)
                    compactStat(L("电池功率"), model.battery.power.available ? String(format: "%+.1f W", model.battery.power.battery) : L("未读到"), .bGreen)
                    compactStat(L("App 合计 CPU"), String(format: "%.1f%%", totalCPU), .bBlue)
                    compactStat(L("进程数"), "\(model.powerProcesses.count)", .bText)
                }
            }
        }
        .card()
    }
}

/// 榜单行：图标 + 名称 + 占比条 + CPU 百分比（进程榜附带 PID）
struct PowerRankRow: View {
    let rank: Int
    let row: PowerAppRow
    let tint: Color
    var showPID: Bool = false

    var body: some View {
        HStack(spacing: 9) {
            Text("\(rank)")
                .font(.bNum(10.5, .semibold)).monospacedDigit()
                .foregroundStyle(rank <= 3 ? tint : Color.bText3)
                .frame(width: 16, alignment: .trailing)

            Group {
                if let icon = row.icon {
                    Image(nsImage: icon).resizable().scaledToFit()
                } else {
                    Image(systemName: "gearshape.2.fill")
                        .font(.system(size: 11)).foregroundStyle(Color.bText3)
                }
            }
            .frame(width: 18, height: 18)

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 5) {
                    Text(row.name)
                        .font(.bText(11.5, .medium))
                        .foregroundStyle(Color.bText)
                        .lineLimit(1)
                    if showPID, let pid = row.pids.first {
                        Text("#\(pid)")
                            .font(.bNum(9)).foregroundStyle(Color.bText3)
                    }
                    Spacer(minLength: 4)
                    Text(String(format: "%.1f%%", row.cpu))
                        .font(.bNum(11, .semibold)).monospacedDigit()
                        .foregroundStyle(rank <= 3 ? tint : Color.bText2)
                }
                GeometryReader { g in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.bOverlay(0.06))
                        Capsule().fill(tint.opacity(rank <= 3 ? 0.8 : 0.45))
                            .frame(width: max(2, g.size.width * max(0.01, min(1, row.share))))
                    }
                }
                .frame(height: 3)
            }
        }
        .padding(.vertical, 6)
    }
}
