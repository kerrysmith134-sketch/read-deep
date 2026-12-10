import SwiftUI

struct CardDraftView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    @State private var card: ThoughtCard
    @FocusState private var focusedField: CardField?

    init(card: ThoughtCard) {
        _card = State(initialValue: card)
    }

    var body: some View {
        VStack(spacing: 0) {
            RDSheetHeader(
                title: "思考卡",
                subtitle: "确认后才入档",
                trailing: "草稿",
                onClose: { model.keepDraftForLater(card) }
            )

            ScrollView {
                VStack(spacing: 16) {
                    paper
                }
                .padding(.horizontal, RDSpace.page)
                .padding(.top, 4)
                .padding(.bottom, 24)
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.interactively)

            footer
        }
        .background(RDColor.paper)
        .presentationDetents([.large])
        .presentationDragIndicator(.hidden)
        .presentationCornerRadius(RDRadius.sheet)
        .presentationBackground(RDColor.paper)
        .interactiveDismissDisabled()
    }

    // MARK: Paper

    private var paper: some View {
        VStack(alignment: .leading, spacing: 0) {
            RDText.Kicker(text: "我的思考", color: RDColor.accent)
                .padding(.bottom, 12)

            Text(card.bookTitle)
                .font(RDFont.serif(27, relativeTo: .title))
                .tracking(0.5)
                .foregroundStyle(RDColor.ink)

            Text("\(RDDate.short(card.createdAt)) · \(card.chapterTitle)")
                .font(RDFont.uiTiny)
                .tracking(0.5)
                .foregroundStyle(RDColor.muted)
                .padding(.top, 5)

            RDDivider()
                .padding(.vertical, 20)

            VStack(spacing: 0) {
                ForEach(CardField.allCases) { field in
                    fieldEditor(field)
                    if field != CardField.allCases.last {
                        RDDivider()
                            .padding(.vertical, 18)
                    }
                }
            }

            HStack(alignment: .top, spacing: 7) {
                RDIcon(name: .spark, size: 12, lineWidth: 1.5)
                    .foregroundStyle(RDColor.faint)
                    .padding(.top, 2)
                Text("AI 只整理，没有改你的意思。每一句都可以改，也可以空着。")
                    .font(RDFont.serif(12, relativeTo: .caption))
                    .lineSpacing(4)
                    .foregroundStyle(RDColor.faint)
            }
            .padding(.top, 20)
        }
        .padding(22)
        .background {
            RoundedRectangle(cornerRadius: RDRadius.lg, style: .continuous)
                .fill(RDColor.surface)
        }
        .rdShadow()
    }

    private func fieldEditor(_ field: CardField) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 8) {
                Text(field.label)
                    .font(RDFont.uiTiny)
                    .tracking(1.1)
                    .foregroundStyle(RDColor.muted)

                if let source = card.sources[field] {
                    sourceTag(source)
                }

                Spacer()

            }

            TextField(
                field.hint,
                text: Binding(
                    get: { card.value(for: field) },
                    set: { card.setValue($0, for: field) }
                ),
                axis: .vertical
            )
            .font(field == .judgment
                  ? RDFont.serif(21, relativeTo: .title3)
                  : RDFont.serif(18, relativeTo: .body))
            .lineSpacing(field == .judgment ? 6 : 5)
            .foregroundStyle(RDColor.ink)
            .tint(RDColor.accent)
            .focused($focusedField, equals: field)
            .textFieldStyle(.plain)
            .lineLimit(1...8)
        }
    }

    private func sourceTag(_ source: CardSource) -> some View {
        Text(source.rawValue)
            .font(RDFont.sans(9, weight: .medium, relativeTo: .caption2))
            .tracking(0.3)
            .foregroundStyle(source == .ai ? RDColor.accent : RDColor.muted)
            .padding(.horizontal, 6)
            .padding(.vertical, 2.5)
            .background(
                source == .ai ? RDColor.accentSoft.opacity(0.7) : RDColor.line.opacity(0.55),
                in: Capsule(style: .continuous)
            )
    }

    // MARK: Footer

    private var footer: some View {
        VStack(spacing: 0) {
            RDDivider()
            HStack(spacing: 10) {
                RDButton(title: "暂不保存", kind: .secondary, icon: nil) {
                    model.keepDraftForLater(card)
                }

                RDButton(title: "确认入档", icon: .check, isEnabled: canSave) {
                    var trimmed = card
                    trimmed.judgment = trimmed.judgment.trimmingCharacters(in: .whitespacesAndNewlines)
                    model.confirmCard(trimmed)
                }
            }
            .padding(.horizontal, RDSpace.page)
            .padding(.top, 12)
            .padding(.bottom, 10)
        }
        .background(RDColor.paper)
    }

    private var canSave: Bool {
        !card.judgment.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
}
