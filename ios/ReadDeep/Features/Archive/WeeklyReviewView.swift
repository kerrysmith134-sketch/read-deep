import SwiftUI

/// P1 weekly review: re-reads cards the reader already confirmed and reviewed
/// in the last seven days. No model call, no scores.
struct WeeklyReviewView: View {
    @Environment(AppContainer.self) private var app
    let document: WeeklyReviewDocument

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text("本周回看")
                    .font(RDFont.pageTitle)
                    .tracking(1)
                    .foregroundStyle(RDColor.ink)

                Text(document.periodLabel)
                    .font(RDFont.uiTiny)
                    .tracking(0.4)
                    .foregroundStyle(RDColor.muted)
                    .padding(.top, 6)

                stats
                    .padding(.top, 22)

                if !document.feedback.isEmpty {
                    feedbackLine
                        .padding(.top, 10)
                }

                if !document.cards.isEmpty {
                    section("这周的卡")
                    cardRows
                }

                section("下周可以接着问")
                questions

                if !document.enabledNotes.isEmpty {
                    section("正在生效的陪读偏好")
                    noteRows
                }

                Text("只根据你确认过的卡片生成，没有调用模型，也没有打分。")
                    .font(RDFont.uiTiny)
                    .lineSpacing(4)
                    .foregroundStyle(RDColor.faint)
                    .padding(.top, 34)
                    .padding(.bottom, 40)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, RDSpace.page)
            .padding(.top, 14)
        }
        .scrollIndicators(.hidden)
        .background(RDColor.paper)
        .navigationTitle("本周回看")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(.hidden, for: .navigationBar)
        .accessibilityIdentifier("weekly.root")
    }

    private var stats: some View {
        HStack(spacing: 0) {
            stat("\(document.cards.count)", "入档")
            divider
            stat("\(document.bookTitles.count)", "本书")
            divider
            stat("\(document.changedCount)", "改看法")
        }
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity)
        .background(RDColor.surface, in: RoundedRectangle(cornerRadius: RDRadius.md, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: RDRadius.md, style: .continuous)
                .strokeBorder(RDColor.line.opacity(0.72), lineWidth: 0.8)
        )
    }

    private func stat(_ value: String, _ label: String) -> some View {
        VStack(spacing: 4) {
            Text(value)
                .font(RDFont.numeral)
                .foregroundStyle(RDColor.ink)
            Text(label)
                .font(RDFont.uiTiny)
                .tracking(0.4)
                .foregroundStyle(RDColor.muted)
        }
        .frame(maxWidth: .infinity)
    }

    private var feedbackLine: some View {
        HStack(spacing: 8) {
            Text("这周反馈")
                .font(RDFont.uiTiny)
                .foregroundStyle(RDColor.faint)
            Text("帮到了 \(document.helpedCount)")
                .font(RDFont.uiTiny)
                .foregroundStyle(RDColor.pine)
            Text("没接住 \(document.missedCount)")
                .font(RDFont.uiTiny)
                .foregroundStyle(RDColor.accent)
            if document.lectureCount > 0 {
                Text("太像讲课 \(document.lectureCount)")
                    .font(RDFont.uiTiny)
                    .foregroundStyle(RDColor.muted)
            }
        }
    }

    private var divider: some View {
        Rectangle()
            .fill(RDColor.line)
            .frame(width: 1, height: 28)
    }

    private func section(_ title: String) -> some View {
        HStack(spacing: 10) {
            RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                .fill(RDColor.accent)
                .frame(width: 3, height: 18)
                .accessibilityHidden(true)
            Text(title)
                .font(RDFont.sectionTitle)
                .foregroundStyle(RDColor.ink)
        }
        .padding(.top, 30)
        .padding(.bottom, 12)
    }

    private var cardRows: some View {
        VStack(spacing: 10) {
            ForEach(document.cards) { entry in
                HStack(alignment: .top, spacing: 10) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(displayTitle(entry.card))
                            .font(RDFont.serif(16, relativeTo: .body))
                            .foregroundStyle(RDColor.ink)
                            .lineLimit(2)
                        if !entry.bookTitle.isEmpty {
                            Text(entry.bookTitle)
                                .font(RDFont.uiTiny)
                                .foregroundStyle(RDColor.faint)
                        }
                    }
                    Spacer(minLength: 8)
                    if let stance = entry.stance {
                        Text(stance.displayName)
                            .font(RDFont.uiTiny)
                            .foregroundStyle(RDColor.accent)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(RDColor.accentSoft, in: Capsule())
                    }
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RDColor.surface, in: RoundedRectangle(cornerRadius: RDRadius.sm, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: RDRadius.sm, style: .continuous)
                        .strokeBorder(RDColor.line.opacity(0.72), lineWidth: 0.8)
                )
            }
        }
    }

    private var questions: some View {
        VStack(alignment: .leading, spacing: 14) {
            ForEach(Array(document.questions.enumerated()), id: \.offset) { index, question in
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text("\(index + 1)")
                        .font(RDFont.uiTiny)
                        .foregroundStyle(RDColor.accent)
                        .frame(width: 16, alignment: .leading)
                    Text(question)
                        .font(RDFont.serif(17, relativeTo: .body))
                        .lineSpacing(5)
                        .foregroundStyle(RDColor.inkSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityIdentifier("weekly.question.\(index)")
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RDColor.surface, in: RoundedRectangle(cornerRadius: RDRadius.md, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: RDRadius.md, style: .continuous)
                .strokeBorder(RDColor.line.opacity(0.72), lineWidth: 0.8)
        )
    }

    private var noteRows: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(document.enabledNotes) { note in
                Text("· \(note.text)")
                    .font(RDFont.serif(15, relativeTo: .body))
                    .foregroundStyle(RDColor.inkSecondary)
            }
        }
    }

    private func displayTitle(_ card: CardSnapshot) -> String {
        let title = card.title.trimmingCharacters(in: .whitespacesAndNewlines)
        if !title.isEmpty { return title }
        let expression = card.expression.trimmingCharacters(in: .whitespacesAndNewlines)
        return expression.isEmpty ? "一张还没有标题的卡" : expression
    }
}

#Preview {
    NavigationStack {
        WeeklyReviewView(
            document: WeeklyReviewBuilder().build(
                cards: [],
                periodStart: .now.addingTimeInterval(-7 * 86_400),
                periodEnd: .now,
                periodLabel: "12 月 6 日 – 12 月 12 日"
            )
        )
        .environment(AppContainer(screenshot: .archive))
    }
}
