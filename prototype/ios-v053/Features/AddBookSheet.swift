import SwiftUI

struct AddBookSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    @State private var query = ""
    @State private var selected: CatalogBook?
    @State private var status: ShelfStatus = .want
    @State private var isManual = false

    // Manual form
    @State private var manualTitle = ""
    @State private var manualAuthor = ""
    @State private var manualChapters = 0

    private var results: [CatalogBook] {
        guard !query.trimmingCharacters(in: .whitespaces).isEmpty else {
            return SampleData.catalog
        }
        return SampleData.catalog.filter {
            $0.title.localizedStandardContains(query) || $0.author.localizedStandardContains(query)
        }
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            sheetBody

            if let selected {
                statusChooser(selected)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                    .zIndex(4)
            }
        }
        .background(RDColor.paper)
        .presentationDetents([.large])
        .presentationDragIndicator(.hidden)
        .presentationCornerRadius(RDRadius.sheet)
        .presentationBackground(RDColor.paper)
        .animation(RDMotion.sheet, value: selected?.id)
        .animation(RDMotion.calm, value: isManual)
        .task {
            guard model.demo == "addpicker" else { return }
            try? await Task.sleep(for: .milliseconds(700))
            selected = SampleData.catalog[4]
            status = .want
        }
    }

    // MARK: Body

    @ViewBuilder
    private var sheetBody: some View {
        VStack(spacing: 0) {
            RDSheetHeader(
                title: isManual ? "手动添加" : "加一本书",
                subtitle: isManual ? "只存书目，不存全文" : "本地精编书目 · 2,000 本",
                trailing: isManual ? nil : "离线可用",
                onClose: { dismiss() }
            )

            if isManual {
                manualForm
            } else {
                searchBody
            }
        }
    }

    // MARK: Search

    private var searchBody: some View {
        VStack(spacing: 0) {
            RDSearchField(text: $query, placeholder: "书名、作者，或 ISBN", autoFocus: model.demo.isEmpty)
                .padding(.horizontal, RDSpace.page)

            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    HStack {
                        RDText.Kicker(text: query.isEmpty ? "从一本开始" : "搜索结果")
                        Spacer()
                        Text(query.isEmpty ? "本地的，不联网" : "\(results.count) 本")
                            .font(RDFont.uiTiny)
                            .foregroundStyle(RDColor.faint)
                    }
                    .padding(.top, 22)
                    .padding(.bottom, 4)

                    if results.isEmpty {
                        emptyResults
                    } else {
                        VStack(spacing: 0) {
                            ForEach(results) { book in
                                resultRow(book)
                                if book.id != results.last?.id {
                                    RDDivider(inset: 54)
                                }
                            }
                        }
                    }

                    manualEntry
                        .padding(.top, 22)
                        .padding(.bottom, 24)
                }
                .padding(.horizontal, RDSpace.page)
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.interactively)
        }
    }

    private func resultRow(_ book: CatalogBook) -> some View {
        let onShelf = model.books.contains { $0.title == book.title }

        return Button {
            RDKeyboard.dismiss()
            guard !onShelf else {
                model.showToast("《\(book.title)》已经在书架里")
                return
            }
            withAnimation(RDMotion.sheet) {
                selected = book
                status = .want
            }
        } label: {
            HStack(spacing: 14) {
                RDCover(title: book.title, tone: book.tone, width: 40)

                VStack(alignment: .leading, spacing: 3) {
                    Text(book.title)
                        .font(RDFont.serif(18, relativeTo: .headline))
                        .foregroundStyle(RDColor.ink)
                        .lineLimit(1)
                    Text("\(book.author) · \(book.year)")
                        .font(RDFont.uiTiny)
                        .foregroundStyle(RDColor.muted)
                        .lineLimit(1)
                }

                Spacer(minLength: 8)

                if onShelf {
                    Text("已在书架")
                        .font(RDFont.uiTiny)
                        .tracking(0.3)
                        .foregroundStyle(RDColor.muted)
                } else {
                    RDIcon(name: .plus, size: 13, lineWidth: 1.9)
                        .foregroundStyle(RDColor.accent)
                        .frame(width: 30, height: 30)
                        .background(RDColor.accentSoft, in: Circle())
                }
            }
            .padding(.vertical, 12)
            .contentShape(Rectangle())
        }
        .buttonStyle(RDPressStyle(scale: 0.997))
        .accessibilityLabel("\(book.title)，\(book.author)\(onShelf ? "，已在书架" : "")")
    }

    private var emptyResults: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("没找到《\(query)》")
                .font(RDFont.serif(20, relativeTo: .headline))
                .foregroundStyle(RDColor.ink)
            Text("本地书目只有 2,000 本。没收录的书，可以手动加一本，只存书名和进度。")
                .font(RDFont.serif(14, relativeTo: .subheadline))
                .lineSpacing(5)
                .foregroundStyle(RDColor.muted)
                .fixedSize(horizontal: false, vertical: true)

            RDButton(title: "手动添加", kind: .secondary, icon: .pencil) {
                withAnimation(RDMotion.calm) { isManual = true }
            }
            .padding(.top, 6)
        }
        .padding(.vertical, 28)
    }

    private var manualEntry: some View {
        Button {
            RDKeyboard.dismiss()
            withAnimation(RDMotion.calm) { isManual = true }
        } label: {
            HStack(spacing: 8) {
                RDIcon(name: .pencil, size: 14, lineWidth: 1.7)
                Text("没找到？手动添加")
                    .font(RDFont.uiSmallMedium)
            }
            .foregroundStyle(RDColor.inkSecondary)
            .frame(maxWidth: .infinity)
            .frame(height: 46)
            .background {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(RDColor.lineStrong, style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
            }
        }
        .buttonStyle(RDPressStyle())
    }

    // MARK: Status chooser

    private func statusChooser(_ book: CatalogBook) -> some View {
        ZStack(alignment: .bottom) {
            Color.black.opacity(0.22)
                .ignoresSafeArea()
                .onTapGesture {
                    withAnimation(RDMotion.sheet) { selected = nil }
                }

            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 14) {
                    RDCover(title: book.title, tone: book.tone, width: 44)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(book.title)
                            .font(RDFont.serif(21, relativeTo: .title3))
                            .foregroundStyle(RDColor.ink)
                        Text("\(book.author) · \(book.year)")
                            .font(RDFont.uiTiny)
                            .foregroundStyle(RDColor.muted)
                    }
                    Spacer()
                    Button {
                        withAnimation(RDMotion.sheet) { selected = nil }
                    } label: {
                        RDIcon(name: .close, size: 13, lineWidth: 1.8)
                            .foregroundStyle(RDColor.muted)
                            .frame(width: 36, height: 36)
                            .background(RDColor.line.opacity(0.55), in: Circle())
                            .padding(4)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(RDPressStyle())
                    .accessibilityLabel("取消")
                }
                .padding(.bottom, 22)

                Text("现在是什么状态")
                    .font(RDFont.uiTiny)
                    .tracking(1)
                    .foregroundStyle(RDColor.muted)
                    .padding(.bottom, 9)

                HStack(spacing: 6) {
                    ForEach(ShelfStatus.allCases) { option in
                        Button {
                            RDHaptic.select()
                            status = option
                        } label: {
                            Text(option.rawValue)
                                .font(RDFont.uiSmallMedium)
                                .foregroundStyle(status == option ? RDColor.inkButtonLabel : RDColor.inkSecondary)
                                .frame(maxWidth: .infinity)
                                .frame(height: 44)
                                .background {
                                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                                        .fill(status == option ? RDColor.ink : Color.clear)
                                }
                        }
                        .buttonStyle(RDPressStyle())
                        .accessibilityAddTraits(status == option ? .isSelected : [])
                    }
                }
                .padding(4)
                .background(RDColor.surface, in: RoundedRectangle(cornerRadius: 15, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 15, style: .continuous)
                        .strokeBorder(RDColor.line, lineWidth: 1)
                }
                .padding(.bottom, 16)

                RDButton(title: "加入书架") {
                    model.addBook(book, status: status)
                }
            }
            .padding(22)
            .background {
                UnevenRoundedRectangle(
                    topLeadingRadius: 26,
                    bottomLeadingRadius: 0,
                    bottomTrailingRadius: 0,
                    topTrailingRadius: 26,
                    style: .continuous
                )
                .fill(RDColor.paper)
                .shadow(color: .black.opacity(0.2), radius: 30, y: -10)
                .ignoresSafeArea(edges: .bottom)
            }
            .padding(.horizontal, 8)
            .padding(.bottom, -20)
        }
    }

    // MARK: Manual form

    private var manualForm: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                VStack(alignment: .leading, spacing: 7) {
                    Text("书名")
                        .font(RDFont.uiTiny)
                        .tracking(1)
                        .foregroundStyle(RDColor.muted)
                    TextField("在读的那本", text: $manualTitle)
                        .font(RDFont.serif(20, relativeTo: .title3))
                        .foregroundStyle(RDColor.ink)
                        .padding(.vertical, 10)
                        .overlay(alignment: .bottom) {
                            Rectangle().fill(RDColor.lineStrong).frame(height: 0.8)
                        }
                }

                VStack(alignment: .leading, spacing: 7) {
                    Text("作者 · 可选")
                        .font(RDFont.uiTiny)
                        .tracking(1)
                        .foregroundStyle(RDColor.muted)
                    TextField("作者", text: $manualAuthor)
                        .font(RDFont.serif(18, relativeTo: .body))
                        .foregroundStyle(RDColor.ink)
                        .padding(.vertical, 10)
                        .overlay(alignment: .bottom) {
                            Rectangle().fill(RDColor.lineStrong).frame(height: 0.8)
                        }
                }

                VStack(alignment: .leading, spacing: 10) {
                    Text("一共几章 · 可选")
                        .font(RDFont.uiTiny)
                        .tracking(1)
                        .foregroundStyle(RDColor.muted)

                    HStack(spacing: 16) {
                        chapterStepButton(icon: .minus, enabled: manualChapters > 0) {
                            manualChapters -= 1
                        }
                        .accessibilityLabel("减少一章")

                        Text(manualChapters == 0 ? "未分章" : "\(manualChapters) 章")
                            .font(RDFont.serif(18, relativeTo: .body))
                            .foregroundStyle(RDColor.ink)
                            .frame(minWidth: 70)
                            .contentTransition(.numericText())

                        chapterStepButton(icon: .plus, enabled: manualChapters < 200) {
                            manualChapters += 1
                        }
                        .accessibilityLabel("增加一章")
                    }
                }

                Text("只保存书名、作者和进度。读透不存非公版全文，也不会根据书名编造内容。")
                    .font(RDFont.serif(13, relativeTo: .footnote))
                    .lineSpacing(5)
                    .foregroundStyle(RDColor.muted)
                    .padding(.top, 4)

                RDButton(title: "保存到书架", isEnabled: !manualTitle.trimmingCharacters(in: .whitespaces).isEmpty) {
                    model.addManualBook(title: manualTitle, author: manualAuthor, chapterCount: manualChapters)
                }
                .padding(.top, 8)

                RDTextButton(title: "返回搜索", icon: .chevronLeft, color: RDColor.muted) {
                    withAnimation(RDMotion.calm) { isManual = false }
                }
                .frame(maxWidth: .infinity)
            }
            .padding(.horizontal, RDSpace.page)
            .padding(.top, 6)
            .padding(.bottom, 30)
        }
        .scrollIndicators(.hidden)
        .scrollDismissesKeyboard(.interactively)
    }

    private func chapterStepButton(icon: RDIconName, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button {
            RDHaptic.tap()
            action()
        } label: {
            RDIcon(name: icon, size: 13, lineWidth: 1.9)
                .foregroundStyle(enabled ? RDColor.ink : RDColor.faint)
                .frame(width: 44, height: 44)
                .background(RDColor.surface, in: Circle())
                .overlay(Circle().strokeBorder(RDColor.line, lineWidth: 1))
        }
        .buttonStyle(RDPressStyle())
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.5)
    }
}
