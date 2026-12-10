import SwiftUI

struct RootView: View {
    @Bindable var model: AppModel

    @State private var readPath: [ReadRoute] = []
    @State private var archivePath: [ArchiveRoute] = []
    @State private var didApplyDemo = false
    @State private var didApplyInitialDemo = false
    @AppStorage("readdeep.didOnboard") private var didOnboard = false
    @State private var demoOnboardingDone = false
    @State private var demoSheet: DemoSheet?

    var body: some View {
        Group {
            if showOnboarding {
                OnboardingView(initialStep: model.demo == "onboarding-byok" ? 2 : 0) {
                    didOnboard = true
                    demoOnboardingDone = true
                }
            } else {
                switch model.tab {
                case .read:
                    readTab
                case .archive:
                    archiveTab
                case .settings:
                    settingsTab
                }
            }
        }
        .background(RDColor.paper.ignoresSafeArea())
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if showsTabBar {
                RDTabBar(selection: $model.tab)
            }
        }
        .environment(model)
        .sheet(item: $model.sheet) { sheet in
            sheetView(sheet)
                .environment(model)
        }
        .sheet(item: $demoSheet) { sheet in
            demoSheetView(sheet)
        }
        .fullScreenCover(item: $model.cover) { cover in
            coverView(cover)
                .environment(model)
        }
        .overlay(alignment: .top) {
            if let toast = model.toast {
                RDToastView(toast: toast, undo: model.runUndo)
                    .padding(.top, 6)
                    .transition(.move(edge: .top).combined(with: .opacity))
                    .zIndex(20)
                    .onTapGesture { model.dismissToast() }
            }
        }
        .onAppear { applyInitialDemo() }
        .task { applyDelayedDemo() }
    }

    private var showOnboarding: Bool {
        if model.demo == "onboarding" || model.demo == "onboarding-byok" { return !demoOnboardingDone }
        return !didOnboard && model.demo.isEmpty
    }

    @ViewBuilder
    private func demoSheetView(_ sheet: DemoSheet) -> some View {
        switch sheet {
        case .preference:
            PreferenceProposalSheet()
        case .conflict:
            VersionConflictView()
        case .voiceOffline:
            VoiceUnavailableSheet()
        }
    }

    private var showsTabBar: Bool {
        if showOnboarding { return false }
        switch model.tab {
        case .read: return readPath.isEmpty
        case .archive: return archivePath.isEmpty
        case .settings: return true
        }
    }

    // MARK: Tabs

    private var readTab: some View {
        NavigationStack(path: $readPath) {
            ShelfView()
                .navigationDestination(for: ReadRoute.self) { route in
                    switch route {
                    case .book(let bookID):
                        BookDetailView(bookID: bookID)
                    case .card(let cardID):
                        CardDetailView(cardID: cardID)
                    }
                }
                .toolbar(.hidden, for: .tabBar)
        }
    }

    private var archiveTab: some View {
        NavigationStack(path: $archivePath) {
            ArchiveView()
                .navigationDestination(for: ArchiveRoute.self) { route in
                    switch route {
                    case .card(let cardID):
                        CardDetailView(cardID: cardID)
                    case .weekly:
                        WeeklyReviewView()
                    }
                }
                .toolbar(.hidden, for: .tabBar)
        }
    }

    private var settingsTab: some View {
        NavigationStack {
            SettingsView()
                .toolbar(.hidden, for: .tabBar)
        }
    }

    // MARK: Presentation

    @ViewBuilder
    private func sheetView(_ sheet: AppSheet) -> some View {
        switch sheet {
        case .addBook:
            AddBookSheet()
        case .cardDraft(let card):
            CardDraftView(card: card)
        case .memory:
            MemorySheet()
        }
    }

    @ViewBuilder
    private func coverView(_ cover: AppCover) -> some View {
        switch cover {
        case .session(let context):
            SessionView(context: context)
        }
    }

    // MARK: DEMO routing (screenshots / review builds)

    private func applyInitialDemo() {
        guard !didApplyInitialDemo else { return }
        didApplyInitialDemo = true
        switch model.demo {
        case "book":
            if let book = model.currentBook { readPath = [.book(book.id)] }
        case "carddetail":
            model.tab = .archive
            if let card = model.confirmedCards.first { archivePath = [.card(card.id)] }
        case "weekly":
            model.tab = .archive
            archivePath = [.weekly]
        case "archive":
            model.tab = .archive
        case "settings", "memory":
            model.tab = .settings
        default:
            break
        }
    }

    private func applyDelayedDemo() {
        guard !didApplyDemo else { return }
        didApplyDemo = true
        let demo = model.demo
        guard !demo.isEmpty else { return }

        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(700))
            switch demo {
            case "add":
                model.tab = .read
                model.sheet = .addBook
            case "addpicker":
                model.tab = .read
                model.sheet = .addBook
            case "picker":
                model.tab = .read
            case "voice":
                model.tab = .read
                if let book = model.currentBook { model.startSession(for: book) }
            case "empty":
                model.books = []
                model.cards = []
                model.draft = nil
                model.tab = .read
            case "session":
                model.tab = .read
                if let book = model.currentBook { model.startSession(for: book) }
            case "card":
                model.tab = .read
                if let book = model.currentBook {
                    let draft = model.makeDraft(book: book, expression: "就是先看跟谁亲。越亲的人，越愿意为他破例。")
                    model.sheet = .cardDraft(draft)
                }
            case "settings":
                model.tab = .settings
            case "memory":
                model.tab = .settings
                model.sheet = .memory
            case "onboarding":
                demoOnboardingDone = false
            case "preference":
                demoSheet = .preference
            case "conflict":
                demoSheet = .conflict
            case "voice-offline":
                demoSheet = .voiceOffline
            default:
                break
            }
        }
    }
}


private enum DemoSheet: String, Identifiable {
    case preference, conflict, voiceOffline
    var id: String { rawValue }
}
