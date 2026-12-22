import SwiftUI
import UIKit

/// 陪读：goal line → stage capsule → reader input → streamed coach reply →
/// four-way feedback → finish → card draft.
struct SessionView: View {
    @Environment(AppContainer.self) private var app
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize

    let session: ActiveSession

    @State private var input = ""
    @State private var goalInput = ""
    @State private var showEndConfirm = false
    @State private var showLeaveConfirm = false
    @State private var showScope = false
    @FocusState private var composerFocused: Bool
    /// Drives the frozen `VoiceCaptureMachine`. Speech never sends on its own:
    /// the review sheet's 「发送」 reuses `send()` below.
    @State private var voice = VoiceCaptureModel()

    private var book: BookSnapshot { session.book }
    private var chapterIndex: Int {
        app.entry(forBookID: book.id)?.progressChapter ?? 0
    }

    private var canSend: Bool {
        !input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && !app.isThinking
            && !isSafetyStop
    }

    /// After a safety stop the coach must not invite another turn: the composer
    /// is disabled (the model also refuses server-side) and ending the session
    /// is described as ending, not as generating a card.
    private var isSafetyStop: Bool { app.safetySignal != nil }

    var body: some View {
        VStack(spacing: 0) {
            header
            scopeStrip
            stageBar
            conversation
        }
        .background(RDColor.paper.ignoresSafeArea())
        .safeAreaInset(edge: .bottom, spacing: 0) { composerArea }
        .confirmationDialog(isSafetyStop ? "结束这次会话？" : "结束这次聊聊？", isPresented: $showEndConfirm, titleVisibility: .visible) {
            Button(isSafetyStop ? "结束" : "结束，生成思考卡") {
                Task { await app.endSession() }
            }
            Button("继续聊", role: .cancel) {}
        } message: {
            Text(isSafetyStop ? "这次不会生成卡片。先照顾好自己。" : "会生成一张草稿。你确认之后，才进档案。")
        }
        .confirmationDialog("先聊到这儿？", isPresented: $showLeaveConfirm, titleVisibility: .visible) {
            Button(isSafetyStop ? "结束会话" : "生成思考卡") {
                Task { await app.endSession() }
            }
            Button("直接离开", role: .destructive) {
                Task { await app.abandonSession() }
            }
            Button("继续聊", role: .cancel) {}
        } message: {
            Text("这次没有说完的话，不会留下。")
        }
        .sheet(isPresented: $showScope) {
            DataScopeSheet()
        }
        .sheet(isPresented: reviewBinding) {
            VoiceReviewSheet(
                text: Binding(get: { voice.reviewText }, set: { voice.reviewText = $0 }),
                usedOnDevice: voice.usedOnDevice,
                elapsed: voice.elapsed,
                onSend: { sendVoiceReview() },
                onCancel: { Task { await voice.dismissReview() } }
            )
        }
        .alert("端上模型未安装，改用在线识别？", isPresented: consentBinding) {
            Button("允许") { Task { await voice.allowOnline() } }
            Button("取消", role: .cancel) { Task { await voice.denyOnline() } }
        } message: {
            Text("这次会把你说的话交给 Apple 的在线识别。装好离线模型后可以完全在本机识别。")
        }
        .task {
            await prepareVoice()
            if app.screenshot == .scope {
                showScope = true
            }
        }
    }

    // MARK: Header

    private var header: some View {
        VStack(spacing: 0) {
            HStack {
                Button {
                    RDHaptic.tap()
                    showLeaveConfirm = true
                } label: {
                    RDIcon(name: .chevronLeft, size: 19, lineWidth: 1.7)
                        .foregroundStyle(RDColor.ink)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(RDPressStyle())
                .accessibilityLabel("返回")
                .accessibilityIdentifier("session.back")

                Spacer(minLength: 8)

                VStack(spacing: 2) {
                    Text("陪读")
                        .font(RDFont.uiHeading)
                        .foregroundStyle(RDColor.ink)
                    Text("\(book.title) · 第 \(chapterIndex + 1) 章")
                        .font(RDFont.uiTiny)
                        .tracking(0.4)
                        .foregroundStyle(RDColor.muted)
                        .lineLimit(2)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }
                // Chrome, not reading copy: capping keeps the back / title /
                // end row intact instead of letting 结束 collide with the
                // chapter subtitle.
                .dynamicTypeSize(...DynamicTypeSize.accessibility2)

                Spacer(minLength: 8)

                Button {
                    RDHaptic.tap()
                    showEndConfirm = true
                } label: {
                    Text("结束")
                        .font(RDFont.uiSmallMedium)
                        .foregroundStyle(RDColor.muted)
                        .fixedSize(horizontal: true, vertical: false)
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(Rectangle())
                        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
                }
                .buttonStyle(RDPressStyle())
                .accessibilityLabel("结束这次陪读")
                .accessibilityIdentifier("session.end")
            }
            .padding(.horizontal, 10)
            .padding(.top, 2)

            RDDivider()
        }
        .background(RDColor.paper)
    }

    private var scopeStrip: some View {
        Button {
            RDHaptic.tap()
            showScope = true
        } label: {
            HStack(spacing: 8) {
                Text("本次发送：你的输入 + \(app.sessionMemoryCards.count) 张旧卡 + \(app.preferencesEnabled ? min(app.enabledNotes.count, 3) : 0) 条偏好")
                    .font(RDFont.uiTiny)
                    // A privacy strip, not reading copy: let it stay compact so
                    // the conversation keeps the screen.
                    .dynamicTypeSize(...DynamicTypeSize.accessibility2)
                    .tracking(0.3)
                    .foregroundStyle(RDColor.muted)
                    .lineLimit(3)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 4)
                RDIcon(name: .chevronRight, size: 11, lineWidth: 1.8)
                    .foregroundStyle(RDColor.faint)
            }
            .padding(.horizontal, RDSpace.page)
            .padding(.vertical, 8)
            .frame(minHeight: 32)
            .background(RDColor.accentSoft.opacity(0.55))
            .contentShape(Rectangle())
        }
        .buttonStyle(RDPressStyle(scale: 0.997))
        .accessibilityLabel("查看本次发送的数据范围")
        .accessibilityIdentifier("session.scope")
    }

    // MARK: Conversation

    private var conversation: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(spacing: 0) {
                    if showsGoalPrompt {
                        goalCard
                            .padding(.bottom, 22)
                    }

                    ForEach(app.sessionTurns) { turn in
                        messageRow(turn)
                            .id(turn.id)
                            .padding(.bottom, turn.role == .assistant ? 22 : 20)
                    }

                    if app.isThinking {
                        streamingRow
                            .padding(.bottom, 20)
                    }

                    if showsFeedbackRow {
                        feedbackRow
                            .padding(.bottom, 20)
                    }

                    if let proposal = app.preferenceProposal {
                        preferenceProposalCard(proposal)
                            .padding(.bottom, 20)
                    }

                    Color.clear
                        .frame(height: 1)
                        .id("bottom")
                }
                .padding(.horizontal, RDSpace.page)
                .padding(.top, 18)
                .padding(.bottom, 8)
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.interactively)
            .onAppear {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
                    proxy.scrollTo("bottom", anchor: .bottom)
                }
            }
            .onChange(of: app.sessionTurns.count) { _, _ in
                withAnimation(reduceMotion ? nil : RDMotion.calm) {
                    proxy.scrollTo("bottom", anchor: .bottom)
                }
            }
            .onChange(of: app.isThinking) { _, _ in
                withAnimation(RDMotion.fade) {
                    proxy.scrollTo("bottom", anchor: .bottom)
                }
            }
            .onChange(of: app.preferenceProposal?.id) { _, _ in
                // A proposal can appear after the third same reaction, when the
                // view is already scrolled to the previous bottom. Bring it
                // into view instead of letting it appear below the fold.
                withAnimation(reduceMotion ? nil : RDMotion.calm) {
                    proxy.scrollTo("bottom", anchor: .bottom)
                }
            }
            .onChange(of: app.streamingText) { _, _ in
                proxy.scrollTo("bottom", anchor: .bottom)
            }
            .onChange(of: composerFocused) { _, focused in
                if focused { proxy.scrollTo("bottom", anchor: .bottom) }
            }
        }
    }

    private var stageBar: some View {
        Group {
            if typeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 6) {
                    stagePill
                    stageChapter
                }
            } else {
                HStack(spacing: 10) {
                    stagePill
                    stageChapter
                    Spacer(minLength: 0)
                }
            }
        }
        .padding(.horizontal, RDSpace.page)
        .padding(.top, 12)
        .padding(.bottom, 2)
    }

    private var stagePill: some View {
        RDPill(
            text: "这一步 · \(app.sessionStage.displayName)",
            tint: RDColor.muted,
            soft: RDColor.line.opacity(0.5),
            icon: .spark
        )
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityIdentifier("session.stage")
    }

    private var stageChapter: some View {
        Text(app.chapterTitle(for: book, at: chapterIndex))
            .font(RDFont.uiTiny)
            .tracking(0.8)
            .foregroundStyle(RDColor.faint)
            .lineLimit(2)
            .fixedSize(horizontal: false, vertical: true)
    }

    private var showsGoalPrompt: Bool {
        app.sessionTurns.count <= 1
            && !app.goalSkipped
            && app.activeSession?.goal.isEmpty == true
    }

    private var goalCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("这次想弄明白什么？（可跳过）")
                .font(RDFont.serif(16, relativeTo: .body))
                .foregroundStyle(RDColor.ink)
            TextField("一句话就够", text: $goalInput, axis: .vertical)
                .font(RDFont.sans(14, relativeTo: .subheadline))
                .foregroundStyle(RDColor.ink)
                .lineLimit(1...3)
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .background(RDColor.paper, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(RDColor.line, lineWidth: 1)
                }
                .accessibilityIdentifier("session.goal")

            HStack(spacing: 12) {
                Button {
                    RDHaptic.tap()
                    let text = goalInput
                    goalInput = ""
                    Task { await app.setGoal(text) }
                } label: {
                    Text("就这么读")
                        .font(RDFont.uiSmallMedium)
                        .foregroundStyle(RDColor.accent)
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                }
                .accessibilityIdentifier("session.goalConfirm")

                Spacer()

                Button {
                    RDHaptic.tap()
                    app.skipGoal()
                } label: {
                    Text("跳过")
                        .font(RDFont.uiSmall)
                        .foregroundStyle(RDColor.muted)
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                }
                .accessibilityIdentifier("session.goalSkip")
            }
        }
        .padding(16)
        .background(RDColor.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .rdShadow()
    }

    @ViewBuilder
    private func messageRow(_ turn: TurnSnapshot) -> some View {
        switch turn.role {
        case .assistant:
            HStack(alignment: .top, spacing: 10) {
                RDSeal(size: 24)
                    .padding(.top, 1)
                Text(turn.content)
                    .font(RDFont.serif(17, relativeTo: .body))
                    .lineSpacing(8)
                    .tracking(0.2)
                    .foregroundStyle(RDColor.ink)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 22)
            }
        case .user:
            HStack(alignment: .bottom) {
                Spacer(minLength: 54)
                Text(turn.content)
                    .font(RDFont.sans(15, weight: .regular, relativeTo: .subheadline))
                    .lineSpacing(4)
                    .foregroundStyle(RDColor.inkButtonLabel)
                    .padding(.horizontal, 15)
                    .padding(.vertical, 11)
                    .background {
                        UnevenRoundedRectangle(
                            topLeadingRadius: 18,
                            bottomLeadingRadius: 18,
                            bottomTrailingRadius: 6,
                            topTrailingRadius: 18,
                            style: .continuous
                        )
                        .fill(RDColor.ink)
                    }
            }
        }
    }

    private var streamingRow: some View {
        HStack(alignment: .top, spacing: 10) {
            RDSeal(size: 24)
                .padding(.top, 1)

            VStack(alignment: .leading, spacing: 8) {
                if app.streamingText.isEmpty {
                    TypingDots()
                } else {
                    Text(app.streamingText)
                        .font(RDFont.serif(17, relativeTo: .body))
                        .lineSpacing(8)
                        .tracking(0.2)
                        .foregroundStyle(RDColor.ink)
                        .fixedSize(horizontal: false, vertical: true)
                    TypingDots()
                }
            }
            Spacer(minLength: 22)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("透正在想")
    }

    private var showsFeedbackRow: Bool {
        guard app.safetySignal == nil else { return false }
        guard !app.isThinking, app.lastFeedback == nil else { return false }
        return app.sessionTurns.last?.role == .assistant
            && app.sessionTurns.count > 1
    }

    // MARK: Preference proposal (L2)

    private func preferenceProposalCard(_ proposal: PreferenceProposal) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            RDText.Kicker(text: "要记下这个偏好吗？", color: RDColor.accent)

            Text(proposal.text)
                .font(RDFont.serif(17, relativeTo: .body))
                .lineSpacing(5)
                .foregroundStyle(RDColor.ink)
                .fixedSize(horizontal: false, vertical: true)

            Text("来自你连续 \(proposal.evidenceIDs.count) 次的反馈。记下后，下次陪读会带上；你可以在「我的 → 陪读偏好」里改。")
                .font(RDFont.uiTiny)
                .foregroundStyle(RDColor.faint)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 10) {
                Button {
                    RDHaptic.success()
                    Task { await app.acceptPreferenceProposal() }
                } label: {
                    Text("加入")
                        .font(RDFont.uiSmallMedium)
                        .foregroundStyle(RDColor.inkButtonLabel)
                        .padding(.horizontal, 18)
                        .frame(minHeight: 44)
                        .background(RDColor.inkButton, in: Capsule(style: .continuous))
                        .contentShape(Rectangle())
                }
                .buttonStyle(RDPressStyle())
                .accessibilityIdentifier("session.preferenceAccept")

                Button {
                    RDHaptic.select()
                    app.dismissPreferenceProposal()
                } label: {
                    Text("这次不用")
                        .font(RDFont.uiSmallMedium)
                        .foregroundStyle(RDColor.muted)
                        .padding(.horizontal, 14)
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(RDPressStyle())
                .accessibilityIdentifier("session.preferenceDismiss")

                Spacer(minLength: 0)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(RDColor.surface, in: RoundedRectangle(cornerRadius: RDRadius.md, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: RDRadius.md, style: .continuous)
                .strokeBorder(RDColor.line.opacity(0.72), lineWidth: 0.8)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("session.preferenceProposal")
    }

    private var feedbackRow: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("这一问接住了吗？")
                .font(RDFont.uiTiny)
                .tracking(0.6)
                .foregroundStyle(RDColor.faint)
                .fixedSize(horizontal: false, vertical: true)

            feedbackButtons
        }
        .padding(.leading, 34)
    }

    /// Four capsules fit one row at normal sizes; at accessibility sizes they
    /// get a 2×2 grid so no chip is clipped.
    @ViewBuilder
    private var feedbackButtons: some View {
        let feedbackCases = Array(SessionFeedback.allCases)
        if typeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: 6) {
                ForEach(0..<2, id: \.self) { row in
                    HStack(spacing: 6) {
                        ForEach(0..<2, id: \.self) { column in
                            let index = row * 2 + column
                            if index < feedbackCases.count {
                                feedbackChip(feedbackCases[index])
                            }
                        }
                    }
                }
            }
        } else {
            HStack(spacing: 6) {
                ForEach(feedbackCases) { feedback in
                    feedbackChip(feedback)
                }
                Spacer(minLength: 0)
            }
        }
    }

    private func feedbackChip(_ feedback: SessionFeedback) -> some View {
        Button {
            RDHaptic.select()
            app.recordFeedback(feedback)
        } label: {
            Text(feedback.rawValue)
                .font(RDFont.sans(11, weight: .medium, relativeTo: .caption2))
                .foregroundStyle(RDColor.inkSecondary)
                .padding(.horizontal, 9)
                .frame(minHeight: 32)
                .background(RDColor.surface, in: Capsule(style: .continuous))
                .overlay {
                    Capsule(style: .continuous)
                        .strokeBorder(RDColor.line, lineWidth: 1)
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(RDPressStyle())
        .accessibilityIdentifier("session.feedback.\(feedback.identifier)")
    }

    // MARK: Composer

    private var composerArea: some View {
        VStack(spacing: 10) {
            if canShowChips {
                ScrollView(.horizontal) {
                    HStack(spacing: 8) {
                        chip("我举个例子") {
                            input = "我举个例子："
                            composerFocused = true
                        }
                        chip("说慢一点") {
                            input = "我还没想清楚，先说说我看到的。"
                            composerFocused = true
                        }
                    }
                    .padding(.horizontal, RDSpace.page)
                }
                .scrollIndicators(.hidden)
                .transition(.opacity.combined(with: .move(edge: .bottom)))
            }

            if case .requestingPermission = voice.phase {
                voicePendingRow
            }

            if voice.phase == .listening {
                VoiceRecordingBar(
                    elapsed: voice.elapsed,
                    maxDuration: voice.policy.maxDuration,
                    text: voice.text,
                    usedOnDevice: voice.usedOnDevice,
                    onStop: { Task { await voice.stop() } },
                    onCancel: { Task { await voice.cancel() } }
                )
            }

            if voice.isMicrophoneDenied {
                VoicePermissionHint {
                    openSystemSettings()
                }
            }

            HStack(alignment: .bottom, spacing: 9) {
                Button {
                    RDHaptic.tap()
                    Task {
                        if voice.phase == .listening {
                            await voice.stop()
                        } else {
                            await voice.start()
                        }
                    }
                } label: {
                    RDIcon(name: .mic, size: 18, lineWidth: 1.7)
                        .foregroundStyle(voice.isCapturing ? RDColor.onAccent : RDColor.muted)
                        .frame(width: 46, height: 46)
                        .background(
                            voice.isCapturing ? RDColor.accent : RDColor.line.opacity(0.4),
                            in: Circle()
                        )
                }
                .buttonStyle(RDPressStyle())
                .disabled(isSafetyStop)
                .accessibilityLabel(voice.isCapturing ? "停止语音输入" : "用说的")
                .accessibilityIdentifier("session.mic")

                HStack(alignment: .bottom, spacing: 6) {
                    TextField(isSafetyStop ? "这次先停在这里" : "用你自己的话讲…", text: $input, axis: .vertical)
                        .font(RDFont.sans(16, weight: .regular, relativeTo: .body))
                        .foregroundStyle(RDColor.ink)
                        .lineLimit(1...4)
                        .focused($composerFocused)
                        .disabled(isSafetyStop)
                        .padding(.leading, 14)
                        .padding(.vertical, 12)
                        .accessibilityIdentifier("session.input")
                }
                .background(RDColor.surface, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .strokeBorder(composerFocused ? RDColor.accent.opacity(0.4) : RDColor.line, lineWidth: 1)
                }

                Button {
                    send()
                } label: {
                    RDIcon(name: .arrowRight, size: 18, lineWidth: 1.8)
                        .foregroundStyle(canSend ? RDColor.inkButtonLabel : RDColor.faint)
                        .frame(width: 46, height: 46)
                        .background(canSend ? RDColor.ink : RDColor.line.opacity(0.55), in: Circle())
                }
                .buttonStyle(RDPressStyle())
                .disabled(!canSend)
                .accessibilityLabel("发送")
                .accessibilityIdentifier("session.send")
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 12)
            .padding(.top, 2)
        }
        .padding(.top, 6)
        .background {
            ZStack {
                Rectangle().fill(.ultraThinMaterial)
                RDColor.paper.opacity(0.72)
            }
            .overlay(alignment: .top) {
                Rectangle().fill(RDColor.line).frame(height: 0.5)
            }
            .ignoresSafeArea(edges: .bottom)
        }
        .animation(RDMotion.quick, value: canShowChips)
    }

    private var canShowChips: Bool {
        guard app.safetySignal == nil else { return false }
        guard !app.isThinking, !composerFocused, !voice.isCapturing else { return false }
        return app.sessionTurns.last?.role == .assistant
    }

    private func chip(_ title: String, action: @escaping () -> Void) -> some View {
        Button {
            RDHaptic.select()
            action()
        } label: {
            Text(title)
                .font(RDFont.uiSmall)
                .foregroundStyle(RDColor.inkSecondary)
                .padding(.horizontal, 13)
                .frame(minHeight: 34)
                .background(RDColor.surface, in: Capsule(style: .continuous))
                .overlay {
                    Capsule(style: .continuous)
                        .strokeBorder(RDColor.line, lineWidth: 1)
                }
                .padding(.vertical, 5)
                .contentShape(Rectangle())
        }
        .buttonStyle(RDPressStyle())
    }

    // MARK: Voice capture (SPEC v0.4 §4)

    private var reviewBinding: Binding<Bool> {
        Binding(
            get: { voice.isReviewPresented },
            set: { presented in
                guard !presented else { return }
                Task { await voice.dismissReview() }
            }
        )
    }

    private var consentBinding: Binding<Bool> {
        Binding(get: { voice.isConsentPresented }, set: { _ in })
    }

    private var voicePendingRow: some View {
        HStack(spacing: 10) {
            ProgressView()
                .tint(RDColor.muted)
            Text("等系统确认麦克风权限…")
                .font(RDFont.uiSmall)
                .foregroundStyle(RDColor.muted)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 16)
        .frame(minHeight: 36)
        .accessibilityIdentifier("voice.requesting")
    }

    /// Injects the recogniser (real or demo) and, on the screenshot routes,
    /// starts capture so the state machine is visible without a tap.
    private func prepareVoice() async {
        voice.attach(app.speech)
        voice.onFailure = { error in
            app.showToast(Self.toastText(for: error))
        }
        voice.onAnnounce = { message in
            app.showToast(message)
        }
        guard app.screenshot == .voice || app.screenshot == .voiceReview else { return }
        await voice.start()
    }

    /// The review sheet's 「发送」: reuses the composer's single send path, so
    /// `app.sendTurn` still has exactly one call site in this view.
    private func sendVoiceReview() {
        Task {
            guard let text = await voice.takeReviewText() else { return }
            input = text
            send()
        }
    }

    private func openSystemSettings() {
        guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
        UIApplication.shared.open(url)
    }

    private static func toastText(for error: VoiceError) -> String {
        switch error {
        case .permissionDenied:
            "麦克风或语音识别没有授权，可以点「去设置」打开，也可以直接打字。"
        case .unsupportedDevice(let reason):
            reason
        case .onDeviceModelMissing:
            "端上模型还没装好，这次没听清。可以继续打字，或者下次改用在线识别。"
        case .recognitionFailed(let reason):
            reason
        case .tooLong(let seconds):
            "超过 \(Int(seconds)) 秒了，先把这段发出去吧。"
        case .cancelled:
            "这次语音取消了。"
        }
    }

    private func send() {
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !app.isThinking else { return }
        input = ""
        RDHaptic.tap()
        Task { await app.sendTurn(text) }
    }
}

// MARK: - Typing dots

struct TypingDots: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var animating = false

    var body: some View {
        HStack(spacing: 4) {
            ForEach(0..<3, id: \.self) { index in
                Circle()
                    .fill(RDColor.muted.opacity(0.55))
                    .frame(width: 5, height: 5)
                    .scaleEffect(animating ? 1 : 0.55)
                    .animation(
                        reduceMotion
                        ? nil
                        : .easeInOut(duration: 0.62).repeatForever().delay(Double(index) * 0.14),
                        value: animating
                    )
            }
        }
        .onAppear { animating = true }
        .frame(height: 24)
        .accessibilityHidden(true)
    }
}

// MARK: - Data scope sheet

struct DataScopeSheet: View {
    @Environment(AppContainer.self) private var app
    @Environment(\.dismiss) private var dismiss

    @State private var limitHint = false

    var body: some View {
        VStack(spacing: 0) {
            RDSheetHeader(
                title: "本次发送",
                subtitle: "只有这些会离开这台 iPhone",
                onClose: { dismiss() }
            )

            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    row(icon: .pencil, title: "你的输入", detail: "刚才打的字，原样发送。")
                    cardSection
                    noteSection
                    row(icon: .spark, title: "供应商", detail: "\(app.currentProvider.displayName) · \(app.modelName)")

                    RDDivider()

                    Text("不带书名、作者、章节、原文或页码。读透看不到你的书，只看到你讲的话。")
                        .font(RDFont.serif(14, relativeTo: .subheadline))
                        .lineSpacing(5)
                        .foregroundStyle(RDColor.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.horizontal, RDSpace.page)
                .padding(.top, 4)
                .padding(.bottom, 24)
            }
            .scrollIndicators(.hidden)
        }
        .background(RDColor.paper)
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .presentationCornerRadius(RDRadius.sheet)
        .presentationBackground(RDColor.paper)
    }

    // MARK: Cards

    private var cardSection: some View {
        VStack(alignment: .leading, spacing: 9) {
            sectionHeader(
                "旧卡",
                trailing: "\(app.sessionMemoryCards.count) / \(MemoryScope.maxCardCount)"
            )
            Text("只带标题与判断。默认最近确认的 2 张；取消后，这张不发送。")
                .font(RDFont.uiTiny)
                .lineSpacing(3)
                .foregroundStyle(RDColor.muted)
                .fixedSize(horizontal: false, vertical: true)

            if app.memoryEligibleCards.isEmpty {
                Text("没有可用的旧卡（可能已在「我的 → AI 记得什么」里全部关掉）。")
                    .font(RDFont.uiSmall)
                    .foregroundStyle(RDColor.muted)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.vertical, 4)
            } else {
                ForEach(app.memoryEligibleCards) { card in
                    cardRow(card)
                }
            }

            if limitHint {
                Text("最多带 3 张。先取消一张，再选下一张。")
                    .font(RDFont.uiTiny)
                    .foregroundStyle(RDColor.accent)
                    .transition(.opacity)
            }
        }
        .animation(RDMotion.fade, value: limitHint)
    }

    private func cardRow(_ card: CardSnapshot) -> some View {
        let selected = app.sessionMemoryCardIDs.contains(card.id)
        let meta = app.meta(for: card.id)
        let title = card.judgment.isEmpty ? card.title : card.judgment

        return Button {
            if app.toggleSessionMemory(for: card.id) {
                limitHint = false
            } else {
                limitHint = true
            }
        } label: {
            HStack(alignment: .top, spacing: 10) {
                checkMark(selected)
                VStack(alignment: .leading, spacing: 3) {
                    Text(title.isEmpty ? "未命名的思考卡" : title)
                        .font(RDFont.serif(15, relativeTo: .subheadline))
                        .lineSpacing(3)
                        .foregroundStyle(RDColor.ink)
                        .multilineTextAlignment(.leading)
                        .lineLimit(2)
                    if !meta.chapterTitle.isEmpty {
                        Text(RDDate.short(meta.createdAt) + " · " + meta.chapterTitle)
                            .font(RDFont.uiTiny)
                            .foregroundStyle(RDColor.faint)
                            .lineLimit(1)
                    }
                }
                Spacer(minLength: 4)
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(selected ? RDColor.accentSoft.opacity(0.55) : RDColor.surface)
            }
            .overlay {
                if !selected {
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(RDColor.line, lineWidth: 1)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(RDPressStyle(scale: 0.995))
        .accessibilityLabel("\(title)，\(selected ? "本次会发送" : "本次不发送")")
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier("scope.card.\(card.id.uuidString)")
    }

    // MARK: Notes

    private var noteSection: some View {
        VStack(alignment: .leading, spacing: 9) {
            sectionHeader(
                "陪读偏好",
                trailing: "\(app.preferencesEnabled ? min(app.enabledNotes.count, MemoryScope.maxCardCount) : 0) / \(MemoryScope.maxCardCount)"
            )

            if !app.preferencesEnabled {
                Text("陪读偏好在设置里已关闭，本次不会发送。")
                    .font(RDFont.uiSmall)
                    .foregroundStyle(RDColor.muted)
                    .fixedSize(horizontal: false, vertical: true)
            } else if app.enabledNotes.isEmpty {
                Text("没有开启的陪读偏好。可在「我的」里开启。")
                    .font(RDFont.uiSmall)
                    .foregroundStyle(RDColor.muted)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                ForEach(app.enabledNotes.prefix(MemoryScope.maxCardCount)) { note in
                    noteRow(note)
                }
                Text("最多带入 3 条；点一下取消这一条。其余偏好仍在「我的」里。")
                    .font(RDFont.uiTiny)
                    .lineSpacing(3)
                    .foregroundStyle(RDColor.faint)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func noteRow(_ note: CoachNoteSnapshot) -> some View {
        Button {
            Task { await app.toggleNote(note) }
        } label: {
            HStack(alignment: .top, spacing: 10) {
                checkMark(true)
                Text(note.text)
                    .font(RDFont.uiSmall)
                    .lineSpacing(3)
                    .foregroundStyle(RDColor.ink)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 4)
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RDColor.surface,
                in: RoundedRectangle(cornerRadius: 14, style: .continuous)
            )
            .overlay {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(RDColor.line, lineWidth: 1)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(RDPressStyle(scale: 0.995))
        .accessibilityLabel("取消这条陪读偏好：\(note.text)")
        .accessibilityIdentifier("scope.note.\(note.id.uuidString)")
    }

    // MARK: Shared

    private func sectionHeader(_ title: String, trailing: String) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title)
                .font(RDFont.uiSmallMedium)
                .foregroundStyle(RDColor.ink)
            Spacer()
            Text(trailing)
                .font(RDFont.uiTiny)
                .foregroundStyle(RDColor.muted)
        }
    }

    private func checkMark(_ selected: Bool) -> some View {
        ZStack {
            Circle()
                .fill(selected ? RDColor.accent : Color.clear)
                .frame(width: 20, height: 20)
            if !selected {
                Circle()
                    .strokeBorder(RDColor.lineStrong, lineWidth: 1.4)
                    .frame(width: 20, height: 20)
            }
            if selected {
                RDIcon(name: .check, size: 10, lineWidth: 2.2)
                    .foregroundStyle(RDColor.onAccent)
            }
        }
        .padding(.top, 1)
    }

    private func row(icon: RDIconName, title: String, detail: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            RDIcon(name: icon, size: 15, lineWidth: 1.6)
                .foregroundStyle(RDColor.muted)
                .frame(width: 30, height: 30)
                .background(RDColor.line.opacity(0.45), in: Circle())
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(RDFont.uiSmallMedium)
                    .foregroundStyle(RDColor.ink)
                Text(detail)
                    .font(RDFont.uiSmall)
                    .lineSpacing(3)
                    .foregroundStyle(RDColor.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
    }
}

#Preview {
    SessionView(session: ActiveSession(
        snapshot: SessionSnapshot(bookID: UUID(), profile: ProfileContext(genre: .practical)),
        book: BookSnapshot(title: "乡土中国", author: "费孝通", genre: .practical),
        goal: ""
    ))
    .environment(AppContainer(screenshot: .session))
}
