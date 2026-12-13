import SwiftUI

/// Local feedback ledger: what the reader said about each coaching turn.
/// Never uploaded; deleting a row is immediate, and "delete all data" clears it.
struct FeedbackListView: View {
    @Environment(AppContainer.self) private var app

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text("反馈记录")
                    .font(RDFont.pageTitle)
                    .tracking(1)
                    .foregroundStyle(RDColor.ink)

                Text("你对每一轮陪读的四选一反馈，只在这台设备上。")
                    .font(RDFont.uiTiny)
                    .foregroundStyle(RDColor.muted)
                    .padding(.top, 6)
                    .fixedSize(horizontal: false, vertical: true)

                if app.feedbackRecords.isEmpty {
                    Text("还没有反馈。陪读时点「帮到了 / 没接住」就会记在这里。")
                        .font(RDFont.serif(16, relativeTo: .body))
                        .foregroundStyle(RDColor.inkSecondary)
                        .padding(.top, 34)
                } else {
                    VStack(spacing: 0) {
                        ForEach(app.feedbackRecords) { record in
                            row(record)
                            if record.id != app.feedbackRecords.last?.id {
                                RDDivider(inset: 0)
                            }
                        }
                    }
                    .background(RDColor.surface, in: RoundedRectangle(cornerRadius: RDRadius.md, style: .continuous))
                    .padding(.top, 22)
                }

                Text("这些记录不会自动发送给读透；删除全部数据时会一起删掉。")
                    .font(RDFont.uiTiny)
                    .lineSpacing(4)
                    .foregroundStyle(RDColor.faint)
                    .padding(.top, 24)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, RDSpace.page)
            .padding(.top, 14)
            .padding(.bottom, 40)
        }
        .scrollIndicators(.hidden)
        .background(RDColor.paper)
        .navigationTitle("反馈记录")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(.hidden, for: .navigationBar)
        .accessibilityIdentifier("feedback.root")
    }

    private func row(_ record: FeedbackRecord) -> some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(label(record.signal))
                    .font(RDFont.uiBody)
                    .foregroundStyle(RDColor.ink)
                HStack(spacing: 8) {
                    Text(RDDate.short(record.createdAt))
                    if let model = record.model, !model.isEmpty {
                        Text("· \(model)")
                    }
                    if let move = record.moveID, !move.isEmpty {
                        Text("· \(move)")
                    }
                }
                .font(RDFont.uiTiny)
                .foregroundStyle(RDColor.faint)
            }
            Spacer(minLength: 8)
            Button {
                RDHaptic.warning()
                Task { await app.deleteFeedback(id: record.id) }
            } label: {
                RDIcon(name: .trash, size: 14, lineWidth: 1.6)
                    .foregroundStyle(RDColor.faint)
                    .frame(width: 44, height: 44)
                    // A stroked Shape only hit-tests its strokes; without a
                    // content shape the centre of the trash is a dead zone.
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("删除这条反馈")
            .accessibilityIdentifier("feedback.delete")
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
}
