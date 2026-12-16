import SwiftUI

/// "AI 记得什么" — the reader's per-card consent list.
///
/// A switch here is a persistent permission, not a one-off: turning a card off
/// keeps it in the archive but removes it from every future coach context. The
/// session's "本次发送" sheet can still fine-tune the smaller, per-session
/// selection.
struct MemoryView: View {
    @Environment(AppContainer.self) private var app

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text("AI 记得什么")
                    .font(RDFont.pageTitle)
                    .tracking(1)
                    .foregroundStyle(RDColor.ink)

                Text("只有你允许的旧卡，才会被带进新会话。关掉后，这张卡不再进入后续上下文，档案里仍保留。")
                    .font(RDFont.serif(15, relativeTo: .subheadline))
                    .lineSpacing(5)
                    .foregroundStyle(RDColor.muted)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 8)

                if app.confirmedCards.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("还没有已确认的思考卡。")
                            .font(RDFont.serif(18, relativeTo: .headline))
                            .foregroundStyle(RDColor.ink)
                        Text("读完一章、聊几句并确认入档之后，它会出现在这里。")
                            .font(RDFont.uiSmall)
                            .lineSpacing(4)
                            .foregroundStyle(RDColor.muted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.top, 28)
                } else {
                    VStack(spacing: 0) {
                        ForEach(app.confirmedCards) { card in
                            memoryRow(card)
                            if card.id != app.confirmedCards.last?.id {
                                RDDivider(inset: 0)
                            }
                        }
                    }
                    .background(
                        RDColor.surface,
                        in: RoundedRectangle(cornerRadius: RDRadius.md, style: .continuous)
                    )
                    .padding(.top, 26)
                }

                Text("新会话默认带入最近确认的 2 张，最多 3 张。每次开始陪读后，还可以在顶部的「本次发送」里逐张取消。")
                    .font(RDFont.uiTiny)
                    .lineSpacing(4)
                    .foregroundStyle(RDColor.faint)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 14)

                Text("这里关闭的是长期许可；不会删除卡片，也不会改动已经发送过的对话。")
                    .font(RDFont.uiTiny)
                    .lineSpacing(4)
                    .foregroundStyle(RDColor.faint)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 6)
                    .padding(.bottom, 28)
            }
            .padding(.horizontal, RDSpace.page)
            .padding(.top, 10)
        }
        .scrollIndicators(.hidden)
        .background(RDColor.paper)
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(.hidden, for: .navigationBar)
        .accessibilityIdentifier("memory.root")
    }

    private func memoryRow(_ card: CardSnapshot) -> some View {
        let meta = app.meta(for: card.id)
        let title = card.judgment.isEmpty ? card.title : card.judgment

        return Toggle(
            isOn: Binding(
                get: { app.isRemembered(card.id) },
                set: { app.setRemembered(card.id, $0) }
            )
        ) {
            VStack(alignment: .leading, spacing: 4) {
                Text(title.isEmpty ? "未命名的思考卡" : title)
                    .font(RDFont.serif(16, relativeTo: .body))
                    .lineSpacing(4)
                    .foregroundStyle(RDColor.ink)
                    .multilineTextAlignment(.leading)
                    .lineLimit(3)
                    .fixedSize(horizontal: false, vertical: true)
                if !meta.bookTitle.isEmpty || !meta.chapterTitle.isEmpty {
                    Text([meta.bookTitle, meta.chapterTitle].filter { !$0.isEmpty }.joined(separator: " · "))
                        .font(RDFont.uiTiny)
                        .foregroundStyle(RDColor.faint)
                        .lineLimit(2)
                }
            }
        }
        .tint(RDColor.accent)
        .frame(minHeight: 44)
        .padding(.horizontal, 12)
        .padding(.vertical, 14)
        .frame(minHeight: 62)
        .accessibilityIdentifier("memory.card.\(card.id.uuidString)")
    }
}

#Preview {
    NavigationStack {
        MemoryView()
            .environment(AppContainer(screenshot: .settings))
    }
}
