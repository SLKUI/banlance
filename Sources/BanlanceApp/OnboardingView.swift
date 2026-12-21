import SwiftUI
import BanlanceKit

/// 首次启动引导：① 明确询问是否同意匿名数据收集；② 一键安装特权 Helper（需管理员密码）。
struct OnboardingView: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        ZStack {
            Color.bBg.ignoresSafeArea()
            switch model.onboardingStep {
            case .consent:
                consentStep
            case .helper:
                helperStep
            case .none:
                EmptyView()
            }
        }
        .frame(width: 620)
        .preferredColorScheme(model.preferredColorScheme)
    }

    // MARK: - 第一步：数据授权

    private var consentStep: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 14) {
                Image(systemName: "hand.raised.fill")
                    .font(.system(size: 24, weight: .semibold))
                    .foregroundStyle(Color.bBlue)
                    .frame(width: 50, height: 50)
                    .background(Color.bBlue.opacity(0.14), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                VStack(alignment: .leading, spacing: 3) {
                    Text(L("欢迎使用 衡 Banlance"))
                        .font(.bText(21, .bold)).foregroundStyle(Color.bText)
                    Text(L("开始前，请先决定是否同意分享匿名兼容性数据"))
                        .font(.bText(12.5)).foregroundStyle(Color.bText2)
                }
            }

            Text(L("我们希望你明确选择：是否同意收集匿名兼容性数据，用于改进后续版本更新。"))
                .font(.bText(13)).foregroundStyle(Color.bText).fixedSize(horizontal: false, vertical: true)

            VStack(alignment: .leading, spacing: 12) {
                consentRow(icon: "checkmark.circle.fill", tint: .bGreen,
                           title: L("同意后会收集（仅匿名兼容性信息）"),
                           body: L("Mac 机型、芯片架构、macOS 版本、电池健康度与循环次数、风扇数量、SMC 充电/风扇能力探测结果、应用版本与界面语言。"))
                consentRow(icon: "xmark.shield.fill", tint: .bRed,
                           title: L("绝不会收集"),
                           body: L("序列号、Apple ID、文件名或文档内容、作者联系方式、赞赏码、浏览记录或任何可识别个人身份的信息；不用于广告或追踪。"))
                consentRow(icon: "internaldrive.fill", tint: .bAmber,
                           title: L("数据去向"),
                           body: L("只有你同意后才生成报告。当前版本未配置接收服务器，报告仅保存在本机（设置 → 数据授权可查看或删除），不会上传；未来若配置接收地址，会在设置页明确说明。"))
            }
            .padding(16)
            .background(Color.bCardTop, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Color.bOverlay(0.08), lineWidth: 1))

            Text(L("你可以随时在「设置 → 数据授权」中更改选择或撤回同意并删除本机报告。"))
                .font(.bText(11)).foregroundStyle(Color.bText3)

            HStack(spacing: 10) {
                Spacer()
                Button(L("不同意，仅使用只读功能")) {
                    model.setDataConsent(.denied, advanceOnboarding: true)
                }
                .buttonStyle(CapsuleButtonStyle(tint: .bText2, filled: false))

                Button(L("同意并继续")) {
                    model.setDataConsent(.granted, advanceOnboarding: true)
                }
                .buttonStyle(CapsuleButtonStyle(tint: .bBlue, filled: true))
            }
        }
        .padding(28)
    }

    private func consentRow(icon: String, tint: Color, title: String, body: String) -> some View {
        HStack(alignment: .top, spacing: 11) {
            Image(systemName: icon).font(.system(size: 14, weight: .semibold)).foregroundStyle(tint).frame(width: 20)
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.bText(12.5, .semibold)).foregroundStyle(Color.bText)
                Text(body).font(.bText(11.5)).foregroundStyle(Color.bText2).fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    // MARK: - 第二步：安装 Helper

    private var helperStep: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 14) {
                Image(systemName: "lock.shield.fill")
                    .font(.system(size: 24, weight: .semibold))
                    .foregroundStyle(Color.bOrange)
                    .frame(width: 50, height: 50)
                    .background(Color.bOrange.opacity(0.14), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                VStack(alignment: .leading, spacing: 3) {
                    Text(L("最后一步：启用完整控制"))
                        .font(.bText(21, .bold)).foregroundStyle(Color.bText)
                    Text(L("安装特权 Helper 后即可设置充电上限与风扇转速"))
                        .font(.bText(12.5)).foregroundStyle(Color.bText2)
                }
            }

            Text(L("macOS 的安全机制要求：任何能写入 SMC 的后台服务都必须由管理员明确授权安装，应用无法在下载后绕过密码直接写入系统。点击下方按钮后，系统会弹出一次管理员授权窗口。"))
                .font(.bText(13)).foregroundStyle(Color.bText).fixedSize(horizontal: false, vertical: true)

            VStack(alignment: .leading, spacing: 10) {
                helperRow(L("唯一写入进程"), L("Helper 是唯一能写 SMC 的进程，只接受白名单命令并校验参数。"))
                helperRow(L("随时可恢复"), L("退出应用、Helper 崩溃或卸载时自动恢复：风扇交还系统、充电上限回到 100%。"))
                helperRow(L("也可稍后安装"), L("不安装也能查看全部真实读数，只是无法修改充电上限和风扇。"))
            }
            .padding(16)
            .background(Color.bCardTop, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Color.bOverlay(0.08), lineWidth: 1))

            if let msg = model.helperMessage {
                Text(msg).font(.bText(11.5)).foregroundStyle(Color.bText2)
                    .fixedSize(horizontal: false, vertical: true)
            }

            HStack(spacing: 10) {
                Button(L("暂不安装，仅查看读数")) {
                    model.onboardingStep = nil
                }
                .buttonStyle(CapsuleButtonStyle(tint: .bText2, filled: false))
                .disabled(model.helperBusy)

                Spacer()

                if model.helperBusy {
                    ProgressView().controlSize(.small)
                    Text(L("等待管理员授权…")).font(.bText(12)).foregroundStyle(Color.bText2)
                } else {
                    Button(L("安装 Helper（需要管理员密码）")) {
                        model.installHelper()
                    }
                    .buttonStyle(CapsuleButtonStyle(tint: .bOrange, filled: true))
                }
            }
        }
        .padding(28)
        .onChange(of: model.helperOnline) { online in
            if online, model.onboardingStep == .helper { model.onboardingStep = nil }
        }
    }

    private func helperRow(_ title: String, _ body: String) -> some View {
        HStack(alignment: .top, spacing: 9) {
            Image(systemName: "checkmark.circle.fill").font(.system(size: 12, weight: .semibold)).foregroundStyle(Color.bGreen).padding(.top, 1)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.bText(12.5, .semibold)).foregroundStyle(Color.bText)
                Text(body).font(.bText(11.5)).foregroundStyle(Color.bText2).fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}
