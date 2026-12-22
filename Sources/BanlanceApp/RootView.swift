import SwiftUI
import BanlanceKit
import AppKit

struct RootView: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        ZStack(alignment: .bottom) {
            HStack(spacing: 0) {
                SidebarView()
                VStack(spacing: 0) {
                    if !model.helperOnline {
                        ReadOnlyBanner()
                    }
                    Group {
                        switch model.page {
                        case .overview: OverviewView()
                        case .battery: BatteryView()
                        case .cooling: CoolingView()
                        case .apps: AppsView()
                        case .settings: SettingsView()
                        case .about: AboutView()
                        }
                    }
                    .id(model.page)
                    .transition(.opacity.combined(with: .offset(y: 6)))
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                }
                .background(
                    ZStack {
                        Color.bBg
                        RadialGradient(colors: [Color.bBlue.opacity(0.05), .clear], center: .topTrailing, startRadius: 10, endRadius: 620)
                    }
                )
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            if let toast = model.toast {
                ToastView(toast: toast)
                    .padding(.bottom, 26)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.easeInOut(duration: 0.22), value: model.page)
        .preferredColorScheme(model.preferredColorScheme)
        .environment(\.locale, Locale(identifier: L10n.localeIdentifier))
        .id(model.settings.language)
        .background(Color.bBg)
        .onAppear { model.start() }
        .sheet(isPresented: Binding(get: { model.onboardingStep != nil }, set: { if !$0 { model.onboardingStep = nil } })) {
            OnboardingView()
                .environmentObject(model)
                .preferredColorScheme(model.preferredColorScheme)
        }
    }
}

struct ToastView: View {
    let toast: ToastMessage
    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: toast.isError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                .foregroundStyle(toast.isError ? Color.bOrange : Color.bGreen)
            Text(toast.text)
                .font(.bText(13, .medium))
                .foregroundStyle(Color.bText)
                .lineLimit(2)
        }
        .padding(.horizontal, 16).padding(.vertical, 11)
        .background(.ultraThinMaterial, in: Capsule())
        .background(Capsule().fill(Color.bToastBg))
        .overlay(Capsule().strokeBorder(Color.bOverlay(0.1), lineWidth: 1))
        .shadow(color: .black.opacity(0.5), radius: 18, y: 8)
    }
}

struct SidebarView: View {
    /// 每个导航项右侧的核心指标（保持各行一致：有指标的页都给一个，避免出现空白占位）
    private func metricText(for page: AppPage) -> String? {
        switch page {
        case .battery:
            return model.battery.present ? "\(Int(model.percent))%" : nil
        case .cooling:
            guard let t = model.cpuTemp else { return nil }
            return TempFmt.text(t, 0)
        case .apps:
            return model.powerApps.isEmpty ? nil : "\(model.powerApps.count)"
        default:
            return nil
        }
    }
    @EnvironmentObject var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // 品牌区（让出红绿灯位置）
            HStack(spacing: 11) {
                Image(nsImage: NSApp.applicationIconImage)
                    .resizable().interpolation(.high)
                    .frame(width: 36, height: 36)
                    .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                VStack(alignment: .leading, spacing: 1) {
                    Text(L("衡")).font(.bText(21, .bold)).foregroundStyle(Color.bText)
                    Text("BANLANCE").font(.system(size: 9.5, weight: .semibold, design: .rounded)).tracking(2.2).foregroundStyle(Color.bText3)
                }
            }
            .padding(.top, 46)
            .padding(.horizontal, 20)
            .padding(.bottom, 26)

            Text(L("控制台"))
                .font(.bText(10.5, .semibold)).tracking(1.4)
                .foregroundStyle(Color.bText3)
                .padding(.horizontal, 24).padding(.bottom, 8)

            VStack(spacing: 4) {
                ForEach(AppPage.allCases) { p in
                    SidebarItem(page: p, selected: model.page == p, badge: metricText(for: p)) {
                        model.page = p
                    }
                }
            }
            .padding(.horizontal, 12)

            Spacer(minLength: 16)

            // 状态卡
            VStack(alignment: .leading, spacing: 9) {
                HStack(spacing: 9) {
                    ZStack {
                        Circle().fill((model.helperOnline ? Color.bGreen : Color.bOrange).opacity(0.16))
                            .frame(width: 26, height: 26)
                        Circle()
                            .fill(model.helperOnline ? Color.bGreen : Color.bOrange)
                            .frame(width: 10, height: 10)
                            .shadow(color: (model.helperOnline ? Color.bGreen : Color.bOrange).opacity(0.8), radius: 4)
                    }
                    VStack(alignment: .leading, spacing: 1) {
                        Text(model.helperOnline ? L("Helper 在线") : L("只读模式"))
                            .font(.bText(14, .semibold)).foregroundStyle(Color.bText)
                        Text("v\(model.version)")
                            .font(.bNum(11.5, .medium)).foregroundStyle(Color.bText3)
                    }
                    Spacer(minLength: 0)
                }
                Rectangle().fill(Color.bOverlay(0.06)).frame(height: 1)
                Text(model.profile.model)
                    .font(.bNum(13, .semibold)).foregroundStyle(Color.bText2)
                Text("\(model.profile.osVersion) · \(model.profile.arch)")
                    .font(.bText(11.5)).foregroundStyle(Color.bText3).lineLimit(1)
            }
            .padding(14)
            .background(RoundedRectangle(cornerRadius: 13, style: .continuous).fill(Color.bOverlay(0.045)))
            .overlay(RoundedRectangle(cornerRadius: 13, style: .continuous).strokeBorder(Color.bOverlay(0.06), lineWidth: 1))
            .padding(.horizontal, 14)
            .padding(.bottom, 16)
        }
        .frame(width: 228)
        .frame(maxHeight: .infinity)
        .background(
            ZStack {
                Color.bSidebar
                LinearGradient(colors: [Color.bBlue.opacity(0.05), .clear], startPoint: .top, endPoint: .center)
            }
        )
        .overlay(Rectangle().fill(Color.bOverlay(0.055)).frame(width: 1), alignment: .trailing)
    }
}

struct SidebarItem: View {
    let page: AppPage
    let selected: Bool
    var badge: String? = nil
    let action: () -> Void
    @State private var hover = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 11) {
                RoundedRectangle(cornerRadius: 2)
                    .fill(selected ? Color.bOrange : Color.clear)
                    .frame(width: 3, height: 18)
                Image(systemName: page.icon)
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(selected ? Color.bOrange : (hover ? Color.bText : Color.bText2))
                    .frame(width: 20)
                Text(page.title)
                    .font(.bText(13.5, selected ? .semibold : .medium))
                    .foregroundStyle(selected ? Color.bText : (hover ? Color.bText : Color.bText2))
                Spacer()
                if let badge {
                    Text(badge)
                        .font(.bNum(11.5, .semibold)).foregroundStyle(Color.bOrange.opacity(0.9))
                }
            }
            .padding(.vertical, 9)
            .padding(.trailing, 10)
            .background(
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .fill(selected ? Color.bOverlay(0.075) : (hover ? Color.bOverlay(0.04) : Color.clear))
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
    }
}

struct ReadOnlyBanner: View {
    @EnvironmentObject var model: AppModel
    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "lock.shield.fill").foregroundStyle(Color.bOrange)
            VStack(alignment: .leading, spacing: 1) {
                Text(model.helperPresent ? L("特权 Helper 未响应") : L("只读模式 · 特权 Helper 未安装"))
                    .font(.bText(13, .semibold)).foregroundStyle(Color.bText)
                Text(model.helperMessage ?? L("当前显示真实硬件读数；安装 Helper 并授权管理员后，才能写入充电上限与风扇转速。"))
                    .font(.bText(11.5)).foregroundStyle(Color.bText2).lineLimit(2)
            }
            Spacer()
            if model.helperBusy {
                ProgressView().controlSize(.small)
            } else if !model.helperPresent {
                Button(L("安装 Helper")) { model.installHelper() }
                    .buttonStyle(CapsuleButtonStyle(tint: .bOrange, filled: true, compact: true))
            } else {
                Button(L("重试连接")) { model.poll(force: true) }
                    .buttonStyle(CapsuleButtonStyle(tint: .bOrange, filled: false, compact: true))
            }
        }
        .padding(.horizontal, 26).padding(.vertical, 12)
        .background(
            LinearGradient(colors: [Color.bOrange.opacity(0.16), Color.bOrange.opacity(0.05)], startPoint: .leading, endPoint: .trailing)
        )
        .overlay(Rectangle().fill(Color.bOrange.opacity(0.25)).frame(height: 1), alignment: .bottom)
    }
}
