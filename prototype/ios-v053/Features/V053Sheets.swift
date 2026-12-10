import SwiftUI

// MARK: - Data scope

struct DataScopeSheet: View {
    @Environment(\.dismiss) private var dismiss
    var cardCount: Int = 2
    var preferenceCount: Int = 0

    var body: some View {
        VStack(spacing: 0) {
            RDSheetHeader(title: "这次发送什么", subtitle: "只有下面这些会离开这台 iPhone", onClose: { dismiss() })

            VStack(alignment: .leading, spacing: 0) {
                row("你的输入", "这一轮你写下或说出的内容", true)
                row("\(cardCount) 张旧卡", "你允许带入的思考卡", true)
                row("\(preferenceCount) 条陪读偏好", "默认关闭；你开启才会带入", preferenceCount > 0)
                row("体裁 / 模式", "如：小说 · 看人物；不含书名和章节", true)
                row("供应商", "你配置的模型供应商", true)

                Text("不会发送：书名、作者、章节标题、书籍全文。你主动在对话里提到的书名或引用，会作为你的输入发送。")
                    .font(RDFont.uiTiny)
                    .lineSpacing(5)
                    .foregroundStyle(RDColor.faint)
                    .padding(.top, 18)
            }
            .padding(.horizontal, RDSpace.page)
            .padding(.top, 8)

            Spacer(minLength: 20)
            RDButton(title: "知道了", icon: nil) { dismiss() }
                .padding(.horizontal, RDSpace.page)
                .padding(.bottom, 16)
        }
        .background(RDColor.paper)
        .presentationDetents([.height(520)])
        .presentationDragIndicator(.visible)
        .presentationCornerRadius(RDRadius.sheet)
        .presentationBackground(RDColor.paper)
    }

    private func row(_ title: String, _ detail: String, _ on: Bool) -> some View {
        HStack(alignment: .top, spacing: 10) {
            RDIcon(name: on ? .check : .close, size: 12, lineWidth: 1.8)
                .foregroundStyle(on ? RDColor.pine : RDColor.faint)
                .padding(.top, 2)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(RDFont.uiSmallMedium)
                    .foregroundStyle(RDColor.ink)
                Text(detail)
                    .font(RDFont.uiTiny)
                    .lineSpacing(4)
                    .foregroundStyle(RDColor.muted)
            }
            Spacer()
        }
        .padding(.vertical, 12)
        .overlay(alignment: .bottom) { RDDivider() }
    }
}

// MARK: - Preference proposal

struct PreferenceProposalSheet: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            RDSheetHeader(title: "这次聊完", subtitle: "一条陪读偏好建议", onClose: { dismiss() })

            VStack(spacing: 16) {
                RDSeal(size: 38)
                Text("你更喜欢先讨论具体例子，\n再讨论抽象概念。")
                    .font(RDFont.serif(23, relativeTo: .title2))
                    .multilineTextAlignment(.center)
                    .lineSpacing(5)
                    .foregroundStyle(RDColor.ink)
                Text("来源：最近 3 次会话中，你主动要求“举个例子”。")
                    .font(RDFont.uiTiny)
                    .foregroundStyle(RDColor.muted)

                VStack(alignment: .leading, spacing: 6) {
                    Text("加入后")
                        .font(RDFont.uiTiny)
                        .tracking(1)
                        .foregroundStyle(RDColor.faint)
                    Text("下一次陪读，我会先问一个具体场景，再问抽象判断。你随时可以关掉或删掉。")
                        .font(RDFont.readingSmall)
                        .lineSpacing(6)
                        .foregroundStyle(RDColor.inkSecondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(16)
                .background(RDColor.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))

                Text("只观察阅读方式；不推断人格、心理、宗教、政治。拒绝后不反复建议。")
                    .font(RDFont.uiTiny)
                    .lineSpacing(4)
                    .foregroundStyle(RDColor.faint)
            }
            .padding(.horizontal, RDSpace.page)
            .padding(.top, 8)

            Spacer(minLength: 20)

            VStack(spacing: 10) {
                RDButton(title: "加入偏好", icon: .check) { dismiss() }
                RDButton(title: "暂不记录", kind: .secondary, icon: nil) { dismiss() }
            }
            .padding(.horizontal, RDSpace.page)
            .padding(.bottom, 16)
        }
        .background(RDColor.paper)
        .presentationDetents([.height(600)])
        .presentationDragIndicator(.visible)
        .presentationCornerRadius(RDRadius.sheet)
        .presentationBackground(RDColor.paper)
    }
}

// MARK: - Version conflict

struct VersionConflictView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            RDSheetHeader(title: "版本冲突", subtitle: "这台 iPhone 与另一台都有新版本", onClose: { dismiss() })

            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Text("关系比规则更能解释合作方式。")
                        .font(RDFont.serif(23, relativeTo: .title2))
                        .lineSpacing(4)
                        .foregroundStyle(RDColor.ink)
                    Text("两台设备都从第 1 版开始编辑；读透没有覆盖任何一方。")
                        .font(RDFont.uiSmall)
                        .lineSpacing(5)
                        .foregroundStyle(RDColor.muted)

                    versionCard("版本 A · 这台 iPhone", "16:04", "依据：家里办事先找熟人；疑问：城市里还成立吗？")
                    versionCard("版本 B · 另一台 iPhone", "16:06", "依据：爸妈和哥在最里圈；疑问：规则在什么情况下更管用？")

                    RDButton(title: "手动合并", icon: nil) { dismiss() }
                        .padding(.top, 6)
                    Text("两个版本都会保留；回看记录绑定不可变 versionID，不会指错版本。")
                        .font(RDFont.uiTiny)
                        .lineSpacing(4)
                        .foregroundStyle(RDColor.faint)
                        .padding(.top, 2)
                }
                .padding(.horizontal, RDSpace.page)
                .padding(.top, 8)
                .padding(.bottom, 24)
            }
        }
        .background(RDColor.paper)
        .presentationDetents([.height(560)])
        .presentationDragIndicator(.visible)
        .presentationCornerRadius(RDRadius.sheet)
        .presentationBackground(RDColor.paper)
    }

    private func versionCard(_ title: String, _ time: String, _ body: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(title)
                    .font(RDFont.uiTiny)
                    .tracking(0.6)
                    .foregroundStyle(RDColor.muted)
                Spacer()
                Text(time)
                    .font(RDFont.uiTiny)
                    .foregroundStyle(RDColor.faint)
            }
            Text(body)
                .font(RDFont.readingSmall)
                .lineSpacing(6)
                .foregroundStyle(RDColor.inkSecondary)
            RDButton(title: "选这个版本", kind: .secondary, icon: nil) { dismiss() }
        }
        .padding(16)
        .background(RDColor.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }
}

// MARK: - Voice unavailable

struct VoiceUnavailableSheet: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            RDSheetHeader(title: "语音", subtitle: "先检查这台设备", onClose: { dismiss() })

            VStack(alignment: .leading, spacing: 16) {
                Text("这台设备暂时\n不能离线识别")
                    .font(RDFont.serif(30, weight: .light, relativeTo: .largeTitle))
                    .lineSpacing(5)
                    .foregroundStyle(RDColor.ink)
                Text("中文离线模型还没下载，或这台设备不支持端上识别。你可以继续用键盘，或允许在线识别。")
                    .font(RDFont.readingSmall)
                    .lineSpacing(7)
                    .foregroundStyle(RDColor.inkSecondary)

                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text("在线识别")
                            .font(RDFont.uiSmallMedium)
                            .foregroundStyle(RDColor.ink)
                        Spacer()
                        Text("需确认")
                            .font(RDFont.uiTiny)
                            .foregroundStyle(RDColor.accent)
                    }
                    Text("音频会发送给 Apple / 服务商；不静默切换。")
                        .font(RDFont.uiTiny)
                        .lineSpacing(4)
                        .foregroundStyle(RDColor.muted)
                }
                .padding(16)
                .background(RDColor.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))

                Text("iOS 18–25 用 SFSpeechRecognizer；先判断 supportsOnDeviceRecognition。iOS 26+ 再评估 SpeechAnalyzer。")
                    .font(RDFont.uiTiny)
                    .lineSpacing(4)
                    .foregroundStyle(RDColor.faint)
            }
            .padding(.horizontal, RDSpace.page)
            .padding(.top, 14)

            Spacer(minLength: 20)

            VStack(spacing: 10) {
                RDButton(title: "用键盘输入", icon: nil) { dismiss() }
                RDButton(title: "允许在线识别", kind: .secondary, icon: nil) { dismiss() }
            }
            .padding(.horizontal, RDSpace.page)
            .padding(.bottom, 16)
        }
        .background(RDColor.paper)
        .presentationDetents([.height(560)])
        .presentationDragIndicator(.visible)
        .presentationCornerRadius(RDRadius.sheet)
        .presentationBackground(RDColor.paper)
    }
}
