import SwiftUI

/// What the reader's own case library remembers: the situation they were in,
/// the move that was used, and how they reacted. Readable and deletable.
struct ReaderCaseListView: View {
    @Environment(AppContainer.self) private var app

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text("本读者案例")
                    .font(RDFont.pageTitle)
                    .tracking(1)
                    .foregroundStyle(RDColor.ink)

                Text("你点过反馈后，读透把那一轮的「你说的话 → 我用的问法 → 你的反应」记在这里。")
                    .font(RDFont.uiTiny)
                    .foregroundStyle(RDColor.muted)
                    .padding(.top, 6)
                    .fixedSize(horizontal: false, vertical: true)

                toggleCard
                    .padding(.top, 20)

                if app.readerCases.isEmpty {
                    Text("还没有案例。陪读时点「帮到了 / 没接住 / 太像讲课」，这里就会多一条。")
                        .font(RDFont.serif(16, relativeTo: .body))
                        .foregroundStyle(RDColor.inkSecondary)
                        .padding(.top, 26)
                        .fixedSize(horizontal: false, vertical: true)
                } else {
                    VStack(spacing: 0) {
                        ForEach(app.readerCases) { record in
                            row(record)
                            if record.id != app.readerCases.last?.id {
                                RDDivider(inset: 0)
                            }
                        }
                    }
                    .background(RDColor.surface, in: RoundedRectangle(cornerRadius: RDRadius.md, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: RDRadius.md, style: .continuous)
                            .strokeBorder(RDColor.line.opacity(0.72), lineWidth: 0.8)
                    }
                    .padding(.top, 20)
                }

                Text("最多保留最近 200 条；删除全部数据时会一起删掉。关掉开关后，这些案例不会再进入陪读。")
                    .font(RDFont.uiTiny)
                    .lineSpacing(4)
                    .foregroundStyle(RDColor.faint)
                    .padding(.top, 22)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, RDSpace.page)
            .padding(.top, 14)
            .padding(.bottom, 40)
        }
        .scrollIndicators(.hidden)
        .background(RDColor.paper)
        .navigationTitle("本读者案例")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(.hidden, for: .navigationBar)
        .accessibilityIdentifier("readerCases.root")
    }

    private var toggleCard: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text("用过去的反馈帮助陪读")
                    .font(RDFont.uiBody)
                    .foregroundStyle(RDColor.ink)
                Text("关掉后，下一轮不再检索并把案例带进 prompt。")
                    .font(RDFont.uiTiny)
                    .foregroundStyle(RDColor.faint)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            RDSwitch(
                isOn: app.readerCasesEnabled,
                accessibilityLabel: "用过去的反馈帮助陪读",
                accessibilityIdentifier: "readerCases.toggle"
            ) {
                Task { await app.setReaderCasesEnabled(!app.readerCasesEnabled) }
            }
        }
        .padding(16)
        .background(RDColor.surface, in: RoundedRectangle(cornerRadius: RDRadius.md, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: RDRadius.md, style: .continuous)
                .strokeBorder(RDColor.line.opacity(0.72), lineWidth: 0.8)
        }
    }

    private func row(_ record: ReaderCase) -> some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 5) {
                Text(label(record.signal))
                    .font(RDFont.uiSmallMedium)
                    .foregroundStyle(color(record.signal))
                Text(record.situation)
                    .font(RDFont.serif(16, relativeTo: .body))
                    .lineSpacing(4)
                    .foregroundStyle(RDColor.ink)
                    .fixedSize(horizontal: false, vertical: true)
                Text("\(RDDate.short(record.createdAt)) · \(record.stage.displayName) · \(record.moveID)")
                    .font(RDFont.uiTiny)
                    .foregroundStyle(RDColor.faint)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            Button {
                RDHaptic.warning()
                Task { await app.deleteReaderCase(id: record.id) }
            } label: {
                RDIcon(name: .trash, size: 14, lineWidth: 1.6)
                    .foregroundStyle(RDColor.faint)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("删除这条案例")
            .accessibilityIdentifier("readerCases.delete")
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
    }

    private func label(_ signal: FeedbackSignal) -> String {
        switch signal {
        case .helped: "帮到了"
        case .missed: "没接住"
        case .lecture: "太像讲课"
        case .skipped: "跳过"
        }
    }

    private func color(_ signal: FeedbackSignal) -> Color {
        switch signal {
        case .helped: RDColor.pine
        case .missed, .lecture: RDColor.accent
        case .skipped: RDColor.muted
        }
    }
}
