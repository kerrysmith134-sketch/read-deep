import SwiftUI

/// "最近删除" — soft-deleted cards are restorable for 30 days, then the
/// retention pass removes them with their versions and review history.
struct TrashView: View {
    @Environment(AppContainer.self) private var app

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text("最近删除")
                    .font(RDFont.pageTitle)
                    .tracking(1)
                    .foregroundStyle(RDColor.ink)

                Text("删掉的思考卡会在这里保留 30 天；过期后连同版本与回看记录一起彻底删除。")
                    .font(RDFont.serif(15, relativeTo: .subheadline))
                    .lineSpacing(5)
                    .foregroundStyle(RDColor.muted)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 8)

                if app.deletedCards.isEmpty {
                    RDEmptyState(
                        icon: .trash,
                        title: "没有最近删除的卡",
                        message: "在卡片详情底部删除的思考卡会先来到这里。"
                    )
                    .padding(.top, 28)
                } else {
                    VStack(spacing: 0) {
                        ForEach(Array(app.deletedCards.enumerated()), id: \.element.id) { index, record in
                            trashRow(record)
                            if index != app.deletedCards.count - 1 {
                                RDDivider()
                            }
                        }
                    }
                    .padding(.top, 22)

                    Text("恢复后，卡片会回到档案；下次本地清理时只删除超过 30 天的卡。")
                        .font(RDFont.uiTiny)
                        .lineSpacing(4)
                        .foregroundStyle(RDColor.faint)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 16)
                }
            }
            .padding(.horizontal, RDSpace.page)
            .padding(.top, 10)
            .padding(.bottom, 40)
        }
        .scrollIndicators(.hidden)
        .background(RDColor.paper)
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(.hidden, for: .navigationBar)
        .task { await app.refreshAll() }
        .accessibilityIdentifier("trash.root")
    }

    private func trashRow(_ record: DeletedCardRecord) -> some View {
        let meta = app.meta(for: record.id)
        let title = record.card.judgment.isEmpty
            ? record.card.displayTitle
            : record.card.judgment

        return HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 5) {
                Text(title.isEmpty ? "未命名的思考卡" : title)
                    .font(RDFont.serif(16, relativeTo: .body))
                    .lineSpacing(4)
                    .foregroundStyle(RDColor.ink)
                    .multilineTextAlignment(.leading)
                    .lineLimit(3)
                    .fixedSize(horizontal: false, vertical: true)

                if !meta.bookTitle.isEmpty {
                    Text(meta.chapterTitle.isEmpty
                         ? meta.bookTitle
                         : "\(meta.bookTitle) · \(meta.chapterTitle)")
                        .font(RDFont.uiTiny)
                        .foregroundStyle(RDColor.faint)
                        .lineLimit(2)
                }

                Text("删除于 \(RDDate.short(record.deletedAt)) · \(daysLeft(record))")
                    .font(RDFont.uiTiny)
                    .foregroundStyle(RDColor.muted)
            }
            Spacer(minLength: 6)
            Button {
                Task { await app.restoreCard(record.id) }
            } label: {
                Text("恢复")
                    .font(RDFont.uiSmallMedium)
                    .foregroundStyle(RDColor.accent)
                    .frame(minWidth: 58, minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(RDPressStyle())
            .accessibilityLabel("恢复这张卡")
            .accessibilityIdentifier("trash.restore.\(record.id.uuidString)")
        }
        .padding(.vertical, 14)
    }

    private func daysLeft(_ record: DeletedCardRecord) -> String {
        let days = Calendar.current.dateComponents([.day], from: record.deletedAt, to: .now).day ?? 0
        let total = Int(RetentionPolicy.default.deletedCardRetention / 86_400)
        let left = max(0, total - days)
        return left == 0 ? "今天到期" : "还剩 \(left) 天"
    }
}

#Preview {
    NavigationStack {
        TrashView()
            .environment(AppContainer(screenshot: .trash))
    }
}
