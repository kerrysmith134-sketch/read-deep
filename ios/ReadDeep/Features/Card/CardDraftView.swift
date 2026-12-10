import SwiftUI

/// 思考卡草稿：five fields, per-field source, edit allowed, confirm to archive.
struct CardDraftView: View {
    @Environment(AppContainer.self) private var app

    let bundle: DraftBundle

    @State private var card: CardSnapshot
    @State private var meta: DemoCardMeta
    @FocusState private var focusedField: CardFieldKey?

    init(bundle: DraftBundle) {
        self.bundle = bundle
        _card = State(initialValue: bundle.card)
        _meta = State(initialValue: bundle.meta)
    }

    var body: some View {
        VStack(spacing: 0) {
            RDSheetHeader(
                title: "思考卡",
                subtitle: "确认后才入档",
                trailing: "草稿",
                onClose: {
                    Task { await app.deferDraft(card) }
                }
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
    }

    // MARK: Paper

    private var paper: some View {
        VStack(alignment: .leading, spacing: 0) {
            RDText.Kicker(text: "我的思考", color: RDColor.accent)
                .padding(.bottom, 12)

            Text(meta.bookTitle)
                .font(RDFont.serif(27, relativeTo: .title))
                .tracking(0.5)
                .foregroundStyle(RDColor.ink)

            Text("\(RDDate.short(meta.createdAt)) · \(meta.chapterTitle)")
                .font(RDFont.uiTiny)
                .tracking(0.5)
                .foregroundStyle(RDColor.muted)
                .padding(.top, 5)

            RDDivider()
                .padding(.vertical, 20)

            VStack(spacing: 0) {
                ForEach(CardFieldKey.allCases, id: \.self) { key in
                    fieldEditor(key)
                    if key != CardFieldKey.allCases.last {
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
                    .fixedSize(horizontal: false, vertical: true)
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

    private func fieldEditor(_ key: CardFieldKey) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 8) {
                Text(key.label)
                    .font(RDFont.uiTiny)
                    .tracking(1.1)
                    .foregroundStyle(RDColor.muted)

                if let source = meta.sources[key] {
                    sourceTag(source)
                }

                Spacer()
            }

            TextField(
                key.hint,
                text: Binding(
                    get: { card.value(for: key) },
                    set: { newValue in card.setValue(newValue, for: key) }
                ),
                axis: .vertical
            )
            .font(key == .judgment
                  ? RDFont.serif(21, relativeTo: .title3)
                  : RDFont.serif(18, relativeTo: .body))
            .lineSpacing(key == .judgment ? 6 : 5)
            .foregroundStyle(RDColor.ink)
            .tint(RDColor.accent)
            .focused($focusedField, equals: key)
            .textFieldStyle(.plain)
            .lineLimit(1...8)
            .accessibilityIdentifier("card.field.\(key.rawValue)")
        }
    }

    private func sourceTag(_ source: CardSourceKind) -> some View {
        Text(source.rawValue)
            .font(RDFont.sans(9, weight: .medium, relativeTo: .caption2))
            .tracking(0.3)
            .foregroundStyle(source.isMachine ? RDColor.accent : RDColor.muted)
            .padding(.horizontal, 6)
            .padding(.vertical, 2.5)
            .background(
                source.isMachine ? RDColor.accentSoft.opacity(0.7) : RDColor.line.opacity(0.55),
                in: Capsule(style: .continuous)
            )
    }

    // MARK: Footer

    private var footer: some View {
        VStack(spacing: 0) {
            RDDivider()
            HStack(spacing: 10) {
                RDButton(title: "暂不保存", kind: .secondary, icon: nil) {
                    Task { await app.deferDraft(card) }
                }
                .accessibilityIdentifier("card.defer")

                RDButton(title: "确认入档", icon: .check, isEnabled: !card.isBlank) {
                    RDHaptic.success()
                    Task { _ = await app.confirmDraft(card) }
                }
                .accessibilityIdentifier("card.confirm")
            }
            .padding(.horizontal, RDSpace.page)
            .padding(.top, 12)
            .padding(.bottom, 10)
        }
        .background(RDColor.paper)
    }
}

#Preview {
    CardDraftView(bundle: DraftBundle(
        card: CardSnapshot(expression: "先说说我看到的。", judgment: "关系是一圈圈推出去的。"),
        meta: DemoCardMeta(
            bookID: nil,
            bookTitle: "乡土中国",
            chapterTitle: "差序格局",
            createdAt: .now,
            sources: [.expression: .user, .judgment: .ai],
            stance: nil,
            reviewNote: nil,
            lastReviewedAt: nil
        )
    ))
    .environment(AppContainer(screenshot: .card))
}
