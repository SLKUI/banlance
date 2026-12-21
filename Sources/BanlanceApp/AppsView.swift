import SwiftUI
import BanlanceKit

struct AppsView: View {
    @EnvironmentObject var model: AppModel

    private var totalCPU: Double { model.powerApps.reduce(0) { $0 + $1.cpu } }

    var body: some View {
        ScrollPage {
            PageHeader(L("耗电 App"), L("按 CPU 占用估算当前耗电占比")) {
                HStack(spacing: 8) {
                    if let t = model.powerSampledAt {
                        Pill(text: "上次采样 \(t.formatted(date: .omitted, time: .standard))", color: .bText2, icon: "clock")
                    }
                    Button {
                        model.refreshPowerApps()
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "arrow.clockwise")
                            Text(L("立即采样"))
                        }
                    }
                    .buttonStyle(CapsuleButtonStyle(tint: .bBlue, filled: false, compact: true))
                }
            }
            HStack(alignment: .top, spacing: 18) {
                VStack(alignment: .leading, spacing: 14) {
                    CardTitle(L("耗电排行"), subtitle: L("取 `top` 第二次采样的进程 %CPU，按应用名合并后计算占比"),
                              icon: "chart.bar.fill", tint: .bBlue) {
                        Pill(text: "Top \(model.powerApps.count)", color: .bBlue)
                    }
                    if model.powerApps.isEmpty {
                        EmptyHint(icon: "chart.bar", text: L("尚未采到进程数据（首次采样约需 1 秒）"))
                    } else {
                        VStack(spacing: 13) {
                            ForEach(Array(model.powerApps.enumerated()), id: \.element.id) { idx, app in
                                PowerAppRowView(rank: idx + 1, app: app)
                            }
                        }
                    }
                    Rectangle().fill(Color.bOverlay(0.06)).frame(height: 1)
                    HStack(spacing: 6) {
                        Image(systemName: "info.circle.fill").font(.system(size: 11)).foregroundStyle(Color.bText3)
                        Text(L("这是按 CPU 占用估算的耗电排行：不读取 GPU、磁盘 IO 与网络唤醒，数值会随采样瞬间波动。"))
                            .font(.bText(11)).foregroundStyle(Color.bText3)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .card()

                VStack(alignment: .leading, spacing: 14) {
                    CardTitle(L("当前功率"), subtitle: L("与耗电排行同时段"), icon: "bolt.fill", tint: .bGreen)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(L("适配器输入")).font(.bText(11)).foregroundStyle(Color.bText3)
                        AnimatedNumber(value: model.battery.power.available ? model.battery.power.adapterIn : 0, decimals: 1, size: 40, color: .bBlue, suffix: model.battery.power.available ? "W" : nil)
                        if !model.battery.power.available {
                            Text(model.battery.isPluggedIn ? L("未读到") : L("未接电源")).font(.bText(12, .medium)).foregroundStyle(Color.bText3).offset(y: -38)
                        }
                    }
                    Rectangle().fill(Color.bOverlay(0.06)).frame(height: 1)
                    VStack(spacing: 10) {
                        InfoRow(label: L("系统使用"), value: model.battery.power.available ? String(format: "%.1f W", model.battery.power.system) : L("未读到"), color: .bPurple)
                        InfoRow(label: L("电池功率"), value: model.battery.power.available ? String(format: "%+.1f W", model.battery.power.battery) : L("未读到"), color: .bGreen)
                        InfoRow(label: L("上榜进程 CPU 合计"), value: String(format: "%.1f%%", totalCPU), color: .bBlue)
                        InfoRow(label: L("采样进程数"), value: "\(model.powerApps.reduce(0) { $0 + $1.pids.count })", color: .bText)
                    }
                    Text(L("同一应用的多个进程会合并显示。未出现在 Top 30 的小进程不参与排行。"))
                        .font(.bText(10.5)).foregroundStyle(Color.bText3).fixedSize(horizontal: false, vertical: true)
                }
                .frame(width: 316, alignment: .leading)
                .card()
            }
        }
    }
}
