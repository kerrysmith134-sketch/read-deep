import SwiftUI

/// Chapters are reader-managed metadata: rename, delete and append (up to 200).
/// The list lives here instead of bloating the book detail screen.
struct ChapterEditorView: View {
    @Environment(AppContainer.self) private var app
    @Environment(\.dismiss) private var dismiss

    let bookID: UUID

    @State private var addDraft = ""
    @State private var showAdd = false
    @State private var renameIndex: Int?
    @State private var renameDraft = ""
    @State private var deleteIndex: Int?

    private var book: BookSnapshot? { app.book(forID: bookID) }
    private var titles: [String] {
        guard let book else { return [] }
        return app.chapterTitles(for: book)
    }
    private var currentChapter: Int {
        app.entry(forBookID: bookID)?.progressChapter ?? 0
    }

    var body: some View {
        VStack(spacing: 0) {
            RDSheetHeader(
                title: "章节",
                subtitle: "\(book?.title ?? "这本书") · 共 \(titles.count) 章",
                onClose: { dismiss() }
            )

            ScrollView {
                VStack(spacing: 0) {
                    if titles.isEmpty {
                        RDEmptyState(
                            icon: .bookmark,
                            title: "还没有章节",
                            message: "先添加第一章。章名可以之后随时改。"
                        )
                    } else {
                        ForEach(Array(titles.enumerated()), id: \.offset) { index, title in
                            chapterRow(index: index, title: title)
                            if index != titles.count - 1 {
                                RDDivider(inset: 38)
                            }
                        }
                    }

                    if let book {
                        addChapterButton(book: book)
                            .padding(.top, 18)
                    }

                    Text("最多 200 章。删除章节会相应调整阅读进度；已经写下的思考卡不受影响。")
                        .font(RDFont.uiTiny)
                        .lineSpacing(4)
                        .foregroundStyle(RDColor.faint)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 14)
                        .padding(.bottom, 24)
                }
                .padding(.horizontal, RDSpace.page)
                .padding(.top, 4)
            }
            .scrollIndicators(.hidden)
        }
        .background(RDColor.paper)
        .presentationDetents([.large])
        .presentationDragIndicator(.hidden)
        .presentationCornerRadius(RDRadius.sheet)
        .presentationBackground(RDColor.paper)
        .alert("重命名章节", isPresented: Binding(
            get: { renameIndex != nil },
            set: { if !$0 { renameIndex = nil } }
        )) {
            TextField("章节名", text: $renameDraft)
            Button("保存") {
                guard let index = renameIndex, let book else { return }
                Task { _ = await app.renameChapter(in: book, at: index, to: renameDraft) }
                renameIndex = nil
            }
            Button("取消", role: .cancel) { renameIndex = nil }
        }
        .alert("添加一章", isPresented: $showAdd) {
            TextField("例如：第五章 家族", text: $addDraft)
            Button("添加") {
                guard let book else { return }
                let title = addDraft
                Task { await app.addChapter(to: book, title: title) }
                addDraft = ""
            }
            Button("取消", role: .cancel) { addDraft = "" }
        } message: {
            Text("留空会用「第 N 章」作章名。")
        }
        .confirmationDialog("删除这一章？", isPresented: Binding(
            get: { deleteIndex != nil },
            set: { if !$0 { deleteIndex = nil } }
        ), titleVisibility: .visible) {
            Button("删除「\(deleteIndex.flatMap { titles.indices.contains($0) ? titles[$0] : nil } ?? "这一章")」", role: .destructive) {
                guard let index = deleteIndex, let book else { return }
                deleteIndex = nil
                Task { await app.deleteChapter(in: book, at: index) }
            }
            Button("取消", role: .cancel) { deleteIndex = nil }
        } message: {
            Text("删除后不能恢复章节名；思考卡仍留在档案里。")
        }
    }

    private func chapterRow(index: Int, title: String) -> some View {
        let isCurrent = index == currentChapter
        return HStack(spacing: 10) {
            Text(String(format: "%02d", index + 1))
                .font(RDFont.serif(13, relativeTo: .footnote))
                .foregroundStyle(isCurrent ? RDColor.accent : RDColor.faint)
                .frame(width: 26, alignment: .leading)

            Text(title)
                .font(RDFont.serif(17, relativeTo: .body))
                .foregroundStyle(RDColor.ink)
                .lineLimit(2)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)

            if isCurrent {
                Text("在读")
                    .font(RDFont.uiTiny)
                    .foregroundStyle(RDColor.accent)
            }

            Button {
                RDHaptic.tap()
                renameDraft = title
                renameIndex = index
            } label: {
                RDIcon(name: .pencil, size: 15, lineWidth: 1.6)
                    .foregroundStyle(RDColor.muted)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(RDPressStyle())
            .accessibilityLabel("重命名第 \(index + 1) 章：\(title)")
            .accessibilityIdentifier("chapter.rename.\(index)")

            Button {
                RDHaptic.warning()
                deleteIndex = index
            } label: {
                RDIcon(name: .trash, size: 15, lineWidth: 1.6)
                    .foregroundStyle(RDColor.muted)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(RDPressStyle())
            .accessibilityLabel("删除第 \(index + 1) 章：\(title)")
            .accessibilityIdentifier("chapter.delete.\(index)")
        }
        .padding(.vertical, 2)
        .background {
            if isCurrent {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(RDColor.accentSoft.opacity(0.45))
                    .padding(.horizontal, -8)
            }
        }
    }

    private func addChapterButton(book: BookSnapshot) -> some View {
        Button {
            guard titles.count < 200 else {
                app.showToast("最多 200 章")
                return
            }
            RDHaptic.tap()
            addDraft = ""
            showAdd = true
        } label: {
            HStack(spacing: 8) {
                RDIcon(name: .plus, size: 14, lineWidth: 1.8)
                Text(titles.count >= 200 ? "已到 200 章上限" : "添加一章")
                    .font(RDFont.uiSmallMedium)
            }
            .foregroundStyle(titles.count >= 200 ? RDColor.faint : RDColor.ink)
            .frame(maxWidth: .infinity)
            .frame(minHeight: 48)
            .background(RDColor.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(RDColor.lineStrong, style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(RDPressStyle())
        .disabled(titles.count >= 200)
        .accessibilityIdentifier("chapter.add")
    }
}

#Preview {
    ChapterEditorView(bookID: UUID())
        .environment(AppContainer(screenshot: .bookDetail))
}
