import SwiftUI

/// The recording bar that sits above the composer while the machine is
/// listening: elapsed / 60 s, the live partial transcript, and two ways out.
struct VoiceRecordingBar: View {
    let elapsed: TimeInterval
    let maxDuration: TimeInterval
    let text: String
    let usedOnDevice: Bool
    let onStop: () -> Void
    let onCancel: () -> Void

    private var progress: CGFloat {
        guard maxDuration > 0 else { return 0 }
        return min(max(CGFloat(elapsed / maxDuration), 0), 1)
    }

    private var timerText: String {
        "\(Self.clock(elapsed)) / \(Self.clock(maxDuration))"
    }

    private static func clock(_ seconds: TimeInterval) -> String {
        let total = max(Int(seconds.rounded(.down)), 0)
        return String(format: "%d:%02d", total / 60, total % 60)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Circle()
                    .fill(RDColor.accent)
                    .frame(width: 7, height: 7)
                Text("正在听")
                    .font(RDFont.uiSmallMedium)
                    .foregroundStyle(RDColor.ink)
                RDPill(
                    text: usedOnDevice ? "端上识别" : "在线识别",
                    tint: usedOnDevice ? RDColor.pine : RDColor.muted,
                    soft: usedOnDevice ? RDColor.pineSoft : RDColor.line.opacity(0.5)
                )
                Spacer(minLength: 4)
                Text(timerText)
                    .font(RDFont.uiTiny)
                    .monospacedDigit()
                    .tracking(0.4)
                    .foregroundStyle(RDColor.muted)
                    .accessibilityIdentifier("voice.timer")
            }

            GeometryReader { geometry in
                ZStack(alignment: .leading) {
                    Capsule(style: .continuous)
                        .fill(RDColor.line.opacity(0.55))
                    Capsule(style: .continuous)
                        .fill(RDColor.accent)
                        .frame(width: max(geometry.size.width * progress, 3))
                }
            }
            .frame(height: 3)
            .accessibilityHidden(true)

            HStack(alignment: .center, spacing: 10) {
                Text(text.isEmpty ? "听着呢…" : text)
                    .font(RDFont.serif(15, relativeTo: .subheadline))
                    .lineSpacing(4)
                    .foregroundStyle(text.isEmpty ? RDColor.faint : RDColor.ink)
                    .lineLimit(2)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityIdentifier("voice.partial")

                Button {
                    RDHaptic.tap()
                    onCancel()
                } label: {
                    Text("取消")
                        .font(RDFont.uiSmall)
                        .foregroundStyle(RDColor.muted)
                        .padding(.horizontal, 10)
                        .frame(height: 36)
                        .contentShape(Rectangle())
                }
                .buttonStyle(RDPressStyle())
                .accessibilityLabel("取消这次语音输入")
                .accessibilityIdentifier("voice.cancel")

                Button {
                    RDHaptic.tap()
                    onStop()
                } label: {
                    RDIcon(name: .stop, size: 15, lineWidth: 1.9)
                        .foregroundStyle(RDColor.inkButtonLabel)
                        .frame(width: 40, height: 40)
                        .background(RDColor.ink, in: Circle())
                }
                .buttonStyle(RDPressStyle())
                .accessibilityLabel("停止录音")
                .accessibilityIdentifier("voice.stop")
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .background(RDColor.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(RDColor.accent.opacity(0.22), lineWidth: 1)
        }
        .rdShadow()
        .padding(.horizontal, 16)
        .transition(.opacity.combined(with: .move(edge: .bottom)))
        .accessibilityElement(children: .contain)
        .accessibilityLabel("录音中，已录 \(Self.clock(elapsed))")
    }
}

/// Review is a gate: the reader edits the transcript and only 「发送」 moves it
/// into the session. Nothing here calls the coach.
struct VoiceReviewSheet: View {
    @Binding var text: String
    let usedOnDevice: Bool
    let elapsed: TimeInterval
    let onSend: () -> Void
    let onCancel: () -> Void

    @FocusState private var editorFocused: Bool

    private var trimmed: String {
        text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var body: some View {
        VStack(spacing: 0) {
            RDSheetHeader(
                title: "确认这段文字",
                subtitle: "改好再发送 · 语音不会自己发出去",
                onClose: onCancel
            )

            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    TextEditor(text: $text)
                        .font(RDFont.serif(16, relativeTo: .body))
                        .lineSpacing(6)
                        .foregroundStyle(RDColor.ink)
                        .scrollContentBackground(.hidden)
                        .focused($editorFocused)
                        .frame(minHeight: 168)
                        .padding(10)
                        .background(RDColor.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .overlay {
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .strokeBorder(editorFocused ? RDColor.accent.opacity(0.4) : RDColor.line, lineWidth: 1)
                        }
                        .accessibilityLabel("语音转写全文，可编辑")
                        .accessibilityIdentifier("voice.review.text")

                    HStack(spacing: 8) {
                        RDPill(
                            text: usedOnDevice ? "端上识别" : "在线识别",
                            tint: usedOnDevice ? RDColor.pine : RDColor.muted,
                            soft: usedOnDevice ? RDColor.pineSoft : RDColor.line.opacity(0.5)
                        )
                        if elapsed > 0 {
                            Text("录了 \(Int(elapsed.rounded(.down))) 秒")
                                .font(RDFont.uiTiny)
                                .tracking(0.3)
                                .foregroundStyle(RDColor.faint)
                        }
                        Spacer(minLength: 4)
                        Text("\(trimmed.count) 字")
                            .font(RDFont.uiTiny)
                            .monospacedDigit()
                            .foregroundStyle(RDColor.faint)
                    }

                    Text("发送后，这段字会原样进入陪读；不发送就什么都不发生。")
                        .font(RDFont.serif(13, relativeTo: .footnote))
                        .lineSpacing(4)
                        .foregroundStyle(RDColor.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.horizontal, RDSpace.page)
                .padding(.bottom, 18)
            }
            .scrollIndicators(.hidden)

            VStack(spacing: 8) {
                RDButton(
                    title: "发送",
                    icon: .arrowRight,
                    isEnabled: !trimmed.isEmpty,
                    action: onSend
                )
                .accessibilityIdentifier("voice.review.send")

                RDTextButton(title: "取消", color: RDColor.muted, action: onCancel)
                    .accessibilityIdentifier("voice.review.cancel")
            }
            .padding(.horizontal, RDSpace.page)
            .padding(.top, 8)
            .padding(.bottom, 10)
        }
        .background(RDColor.paper)
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .presentationCornerRadius(RDRadius.sheet)
        .presentationBackground(RDColor.paper)
        .onAppear { editorFocused = true }
    }
}

/// Shown after `.failed(.permissionDenied)`: the text field keeps working, and
/// this row is the one way to fix the permission.
struct VoicePermissionHint: View {
    let onOpenSettings: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            RDIcon(name: .lock, size: 14, lineWidth: 1.7)
                .foregroundStyle(RDColor.accent)
                .frame(width: 28, height: 28)
                .background(RDColor.accentSoft, in: Circle())

            Text("麦克风和语音识别没有授权。打开就能用语音，现在也可以直接打字。")
                .font(RDFont.uiSmall)
                .lineSpacing(3)
                .foregroundStyle(RDColor.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)

            Spacer(minLength: 4)

            Button {
                RDHaptic.tap()
                onOpenSettings()
            } label: {
                Text("去设置")
                    .font(RDFont.uiSmallMedium)
                    .foregroundStyle(RDColor.accent)
                    .padding(.horizontal, 10)
                    .frame(height: 36)
                    .contentShape(Rectangle())
            }
            .buttonStyle(RDPressStyle())
            .accessibilityLabel("打开系统设置，允许麦克风与语音识别")
            .accessibilityIdentifier("voice.settings")
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(RDColor.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(RDColor.line, lineWidth: 1)
        }
        .padding(.horizontal, 16)
    }
}
