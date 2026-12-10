import SwiftUI

struct SessionView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let context: SessionContext

    @State private var messages: [SessionMessage] = []
    @State private var input = ""
    @State private var isThinking = false
    @State private var showEndConfirm = false
    @State private var showLeaveConfirm = false
    @State private var showVoice = false
    @State private var showScope = false
    @State private var followUpIndex = 0
    @State private var thinkingTask: Task<Void, Never>?
    @FocusState private var composerFocused: Bool

    private var book: Book? { model.book(id: context.bookID) }

    var body: some View {
        VStack(spacing: 0) {
            header
            scopeStrip
            conversation
        }
        .background(RDColor.paper.ignoresSafeArea())
        .safeAreaInset(edge: .bottom, spacing: 0) { composerArea }
        .onAppear(perform: bootstrap)
        .task {
            guard model.demo == "voice" else { return }
            try? await Task.sleep(for: .milliseconds(900))
            showVoice = true
        }
        .onDisappear { thinkingTask?.cancel() }
        .confirmationDialog("结束这次聊聊？", isPresented: $showEndConfirm, titleVisibility: .visible) {
            Button("结束，生成思考卡") { endSession() }
            Button("继续聊", role: .cancel) {}
        } message: {
            Text("会生成一张草稿。你确认之后，才进档案。")
        }
        .confirmationDialog("先聊到这儿？", isPresented: $showLeaveConfirm, titleVisibility: .visible) {
            Button("生成思考卡") { endSession() }
            Button("直接离开", role: .destructive) { dismiss() }
            Button("继续聊", role: .cancel) {}
        } message: {
            Text("这次没有说完的话，不会留下。")
        }
        .sheet(isPresented: $showVoice) {
            VoiceSheet { transcript in
                input = transcript
                composerFocused = true
            }
            .environment(model)
        }
        .sheet(isPresented: $showScope) {
            DataScopeSheet(cardCount: model.memoryCards.count, preferenceCount: 0)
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

                Spacer(minLength: 8)

                VStack(spacing: 2) {
                    Text("陪读")
                        .font(RDFont.uiHeading)
                        .foregroundStyle(RDColor.ink)
                    Text("\(book?.title ?? "这本书") · 第 \(book?.displayChapter ?? 1) 章")
                        .font(RDFont.uiTiny)
                        .tracking(0.4)
                        .foregroundStyle(RDColor.muted)
                }

                Spacer(minLength: 8)

                Button {
                    RDHaptic.tap()
                    showEndConfirm = true
                } label: {
                    Text("结束")
                        .font(RDFont.uiSmallMedium)
                        .foregroundStyle(RDColor.muted)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(RDPressStyle())
                .accessibilityLabel("结束这次陪读")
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
                Text("本次发送：你的输入 + \(model.memoryCards.count) 张旧卡 + 0 条陪读偏好")
                    .font(RDFont.uiTiny)
                    .tracking(0.3)
                    .foregroundStyle(RDColor.muted)
                    .lineLimit(1)
                Spacer(minLength: 4)
                RDIcon(name: .chevronRight, size: 11, lineWidth: 1.8)
                    .foregroundStyle(RDColor.faint)
            }
            .padding(.horizontal, RDSpace.page)
            .frame(height: 32)
            .background(RDColor.accentSoft.opacity(0.55))
            .contentShape(Rectangle())
        }
        .buttonStyle(RDPressStyle(scale: 0.997))
        .accessibilityLabel("查看本次发送的数据范围")
    }

    // MARK: Conversation

    private var conversation: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(spacing: 0) {
                    intro
                        .padding(.bottom, 28)

                    ForEach(messages) { message in
                        messageRow(message)
                            .id(message.id)
                            .padding(.bottom, message.role == .note ? 18 : 24)
                    }

                    if isThinking {
                        thinkingRow
                            .padding(.bottom, 24)
                            .transition(.opacity)
                    }

                    Color.clear
                        .frame(height: 1)
                        .id("bottom")
                }
                .padding(.horizontal, RDSpace.page)
                .padding(.top, 24)
                .padding(.bottom, 8)
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.interactively)
            .onChange(of: messages.count) { _, _ in scrollToBottom(proxy) }
            .onChange(of: isThinking) { _, _ in scrollToBottom(proxy) }
            .onChange(of: composerFocused) { _, focused in
                if focused { scrollToBottom(proxy) }
            }
        }
    }

    private var intro: some View {
        VStack(spacing: 6) {
            Text(book?.title ?? "")
                .font(RDFont.serif(15, relativeTo: .subheadline))
                .foregroundStyle(RDColor.inkSecondary)
            Text(
                book?.chapters.isEmpty == false
                ? "第 \(book?.displayChapter ?? 1) 章 · \(book?.chapterTitle ?? "")"
                : "随心聊，没有章节也可以"
            )
            .font(RDFont.uiTiny)
            .tracking(0.8)
            .foregroundStyle(RDColor.faint)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 10)
        .padding(.bottom, 6)
    }

    @ViewBuilder
    private func messageRow(_ message: SessionMessage) -> some View {
        switch message.role {
        case .companion:
            HStack(alignment: .top, spacing: 10) {
                RDSeal(size: 24)
                    .padding(.top, 1)
                Text(message.text)
                    .font(RDFont.serif(17, relativeTo: .body))
                    .lineSpacing(8)
                    .tracking(0.2)
                    .foregroundStyle(RDColor.ink)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 22)
            }

        case .reader:
            HStack(alignment: .bottom) {
                Spacer(minLength: 54)
                Text(message.text)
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

        case .note:
            Text(message.text)
                .font(RDFont.uiTiny)
                .tracking(0.5)
                .foregroundStyle(RDColor.faint)
                .frame(maxWidth: .infinity)
        }
    }

    private var thinkingRow: some View {
        HStack(alignment: .center, spacing: 10) {
            RDSeal(size: 24)
            TypingDots()
            Spacer(minLength: 8)
            Button("停止") {
                RDHaptic.tap()
                thinkingTask?.cancel()
                withAnimation(RDMotion.fade) {
                    isThinking = false
                    messages.append(SessionMessage(role: .note, text: "已停下。你可以接着说，或换个问法。"))
                }
            }
            .font(RDFont.uiTiny)
            .foregroundStyle(RDColor.muted)
            .frame(minHeight: 44)
            .accessibilityLabel("停止生成")
        }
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
                        chip("换个问法") { alternateQuestion() }
                        chip("先跳过") { skipQuestion() }
                    }
                    .padding(.horizontal, RDSpace.page)
                }
                .scrollIndicators(.hidden)
                .transition(.opacity.combined(with: .move(edge: .bottom)))
            }

            HStack(alignment: .bottom, spacing: 9) {
                HStack(alignment: .bottom, spacing: 6) {
                    TextField("用你自己的话讲…", text: $input, axis: .vertical)
                        .font(RDFont.sans(16, weight: .regular, relativeTo: .body))
                        .foregroundStyle(RDColor.ink)
                        .lineLimit(1...4)
                        .focused($composerFocused)
                        .padding(.leading, 14)
                        .padding(.vertical, 12)

                    Button {
                        RDKeyboard.dismiss()
                        RDHaptic.tap()
                        showVoice = true
                    } label: {
                        RDIcon(name: .mic, size: 19, lineWidth: 1.6)
                            .foregroundStyle(RDColor.muted)
                            .frame(width: 44, height: 44)
                            .contentShape(Circle())
                    }
                    .buttonStyle(RDPressStyle())
                    .accessibilityLabel("用语音说")
                }
                .background(RDColor.surface, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .strokeBorder(composerFocused ? RDColor.accent.opacity(0.4) : RDColor.line, lineWidth: 1)
                }

                Button(action: send) {
                    RDIcon(name: .arrowRight, size: 18, lineWidth: 1.8)
                        .foregroundStyle(canSend ? RDColor.inkButtonLabel : RDColor.faint)
                        .frame(width: 46, height: 46)
                        .background(canSend ? RDColor.ink : RDColor.line.opacity(0.55), in: Circle())
                }
                .buttonStyle(RDPressStyle())
                .disabled(!canSend)
                .accessibilityLabel("发送")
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

    private func chip(_ title: String, action: @escaping () -> Void) -> some View {
        Button {
            RDHaptic.select()
            action()
        } label: {
            Text(title)
                .font(RDFont.uiSmall)
                .foregroundStyle(RDColor.inkSecondary)
                .padding(.horizontal, 13)
                .frame(height: 34)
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

    // MARK: State helpers

    private var canSend: Bool {
        !input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !isThinking
    }

    private var canShowChips: Bool {
        guard !isThinking, composerFocused == false else { return false }
        return messages.last?.role == .companion
    }

    // MARK: Actions

    private func bootstrap() {
        guard messages.isEmpty else { return }
        messages = SampleData.sessionOpening
        if let book, book.id != SampleData.xiangtu.id {
            messages = [
                SessionMessage(role: .companion, text: "这次读到什么，让你想停下来？")
            ]
        }
        // Warm the keyboard-free state; the composer only focuses on tap.
    }

    private func send() {
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !isThinking else { return }

        withAnimation(RDMotion.calm) {
            messages.append(SessionMessage(role: .reader, text: text))
            input = ""
            isThinking = true
        }
        RDHaptic.tap()
        composerFocused = true
        scheduleFollowUp()
    }

    private func scheduleFollowUp() {
        thinkingTask?.cancel()
        let index = followUpIndex
        followUpIndex += 1
        thinkingTask = Task {
            try? await Task.sleep(for: .milliseconds(reduceMotion ? 500 : 1_250))
            guard !Task.isCancelled else { return }
            let reply = SampleData.followUps[index % SampleData.followUps.count]
            withAnimation(RDMotion.calm) {
                isThinking = false
                messages.append(SessionMessage(role: .companion, text: reply))
            }
        }
    }

    private func alternateQuestion() {
        guard !isThinking else { return }
        withAnimation(RDMotion.calm) {
            if let index = messages.lastIndex(where: { $0.role == .companion }) {
                let current = messages[index].text
                let next = SampleData.followUps.first { $0 != current } ?? SampleData.followUps[0]
                messages[index] = SessionMessage(id: messages[index].id, role: .companion, text: next)
            }
        }
        model.showToast("换了一种问法")
    }

    private func skipQuestion() {
        guard !isThinking else { return }
        withAnimation(RDMotion.calm) {
            messages.append(SessionMessage(role: .note, text: "跳过了这个问题"))
            isThinking = true
        }
        scheduleFollowUp()
    }

    private func scrollToBottom(_ proxy: ScrollViewProxy) {
        withAnimation(RDMotion.calm) {
            proxy.scrollTo("bottom", anchor: .bottom)
        }
    }

    private func endSession() {
        guard let book else {
            dismiss()
            return
        }
        let expression = messages.last(where: { $0.role == .reader })?.text ?? ""
        let draft = model.makeDraft(book: book, expression: expression)
        RDHaptic.success()
        model.presentDraft(draft)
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
        .accessibilityLabel("透正在想")
    }
}

// MARK: - Voice sheet

struct VoiceSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var onUse: (String) -> Void

    @State private var isListening = true
    @State private var transcript = ""

    private let sample = "就是先看跟谁亲。越亲的人，越愿意为他破例。"

    var body: some View {
        VStack(spacing: 0) {
            RDSheetHeader(
                title: isListening ? "正在听" : "转写好了",
                subtitle: isListening ? "松手就停" : "确认之后才发送",
                onClose: { dismiss() }
            )

            Waveform(active: isListening)
                .frame(height: 56)
                .padding(.top, 14)
                .padding(.horizontal, 40)
                .accessibilityHidden(true)

            if isListening {
                Text("把刚才想到的，说出来就好。")
                    .font(RDFont.serif(15, relativeTo: .subheadline))
                    .foregroundStyle(RDColor.muted)
                    .padding(.top, 20)
            } else {
                VStack(alignment: .leading, spacing: 8) {
                    Text("转写")
                        .font(RDFont.uiTiny)
                        .tracking(1)
                        .foregroundStyle(RDColor.muted)
                    Text(transcript)
                        .font(RDFont.serif(19, relativeTo: .body))
                        .lineSpacing(6)
                        .foregroundStyle(RDColor.ink)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(18)
                .background(RDColor.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .strokeBorder(RDColor.line, lineWidth: 1)
                }
                .padding(.horizontal, RDSpace.page)
                .padding(.top, 22)
                .transition(.opacity.combined(with: .move(edge: .bottom)))
            }

            Spacer(minLength: 12)

            HStack(spacing: 10) {
                if isListening {
                    RDButton(title: "我在听", kind: .secondary, icon: nil, isEnabled: false) {}
                } else {
                    RDButton(title: "重说", kind: .secondary, icon: nil) {
                        withAnimation(RDMotion.calm) {
                            isListening = true
                            transcript = ""
                        }
                        startListening()
                    }
                    .frame(width: 120)

                    RDButton(title: "用这段文字", icon: .check) {
                        RDHaptic.success()
                        onUse(transcript)
                        dismiss()
                    }
                }
            }
            .padding(.horizontal, RDSpace.page)
            .padding(.bottom, 14)
        }
        .background(RDColor.paper)
        .presentationDetents([.height(430)])
        .presentationDragIndicator(.visible)
        .presentationCornerRadius(RDRadius.sheet)
        .presentationBackground(RDColor.paper)
        .task { startListening() }
    }

    private func startListening() {
        Task {
            try? await Task.sleep(for: .milliseconds(reduceMotion ? 600 : 1_500))
            guard isListening else { return }
            withAnimation(RDMotion.calm) {
                transcript = sample
                isListening = false
            }
        }
    }
}

struct Waveform: View {
    var active: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        if reduceMotion {
            bars(at: 0)
        } else {
            TimelineView(.animation(minimumInterval: 1 / 30)) { timeline in
                bars(at: timeline.date.timeIntervalSinceReferenceDate)
            }
        }
    }

    private func bars(at time: TimeInterval) -> some View {
        HStack(spacing: 4) {
            ForEach(0..<26, id: \.self) { index in
                let wave = abs(sin(time * 2.4 + Double(index) * 0.55))
                let height = active ? 10 + 34 * wave : 8 + 6 * wave
                Capsule(style: .continuous)
                    .fill(index % 4 == 0 ? RDColor.accent.opacity(0.85) : RDColor.muted.opacity(0.45))
                    .frame(width: 3, height: height)
            }
        }
        .frame(maxWidth: .infinity)
    }
}
