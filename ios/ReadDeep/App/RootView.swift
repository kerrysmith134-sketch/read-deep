import SwiftUI

/// Demo shell: Onboarding → 书架 / 档案 / 我的, with full-screen 陪读 and
/// 思考卡 routes. Screenshot mode (`-screen …`) jumps straight to one screen.
struct RootView: View {
    @Environment(AppContainer.self) private var app

    var body: some View {
        Group {
            if showOnboarding {
                OnboardingView()
            } else if let session = app.activeSession {
                SessionView(session: session)
            } else if let comparison = app.pendingComparison {
                SessionComparisonView(context: comparison)
            } else if let draft = app.presentedDraft {
                CardDraftView(bundle: draft)
            } else {
                tabs
            }
        }
        .background(RDColor.paper.ignoresSafeArea())
        .overlay(alignment: .top) {
            if let toast = app.toast {
                RDToastView(toast: toast)
                    .padding(.top, 6)
                    .transition(.move(edge: .top).combined(with: .opacity))
                    .zIndex(20)
                    .onTapGesture {
                        withAnimation(RDMotion.fade) { app.toast = nil }
                    }
                    .accessibilityIdentifier("toast")
            }
        }
        .task { await app.bootstrap() }
    }

    private var showOnboarding: Bool {
        if app.screenshot == .onboarding || app.screenshot == .onboardingByok { return true }
        if app.screenshot != nil { return false }
        return !app.didOnboard
    }

    /// Screenshot/QA support, next to the app's `-screen` routes: start each
    /// tab scrolled to its last row so the bar clearance can be photographed.
    private var qaBottom: Bool {
        ProcessInfo.processInfo.arguments.contains("-qaBottom")
    }

    /// Attach the bar to the tab root *inside* its NavigationStack: a
    /// `safeAreaInset` applied outside a NavigationStack never reaches the
    /// stack's ScrollView (verified on iOS 27: the stack's content keeps only
    /// the 34pt home-indicator inset), which is why the bar used to cover the
    /// last row of every tab. Inside the stack the inset reaches the scroll
    /// view, so content still scrolls under the bar visually but can be
    /// scrolled fully clear of it. When the bar is hidden the inset is empty,
    /// so session / card / onboarding get the full height back.
    private func withTabBar<Content: View>(_ content: Content) -> some View {
        content.safeAreaInset(edge: .bottom, spacing: 0) {
            if showsTabBar {
                RDTabBar(selection: Binding(get: { app.tab }, set: { app.tab = $0 }))
            }
        }
    }

    private var showsTabBar: Bool {
        if showOnboarding { return false }
        if app.activeSession != nil || app.presentedDraft != nil || app.pendingComparison != nil { return false }
        switch app.tab {
        case .read: return app.readPath.isEmpty
        case .archive: return app.archivePath.isEmpty
        case .settings: return true
        }
    }

    private var tabs: some View {
        Group {
            switch app.tab {
            case .read:
                NavigationStack(path: Binding(get: { app.readPath }, set: { app.readPath = $0 })) {
                    withTabBar(ShelfView().defaultScrollAnchor(qaBottom ? .bottom : nil))
                        .navigationDestination(for: AppRoute.self) { route in
                            destination(route)
                        }
                }
            case .archive:
                NavigationStack(path: Binding(get: { app.archivePath }, set: { app.archivePath = $0 })) {
                    withTabBar(ArchiveView().defaultScrollAnchor(qaBottom ? .bottom : nil))
                        .navigationDestination(for: AppRoute.self) { route in
                            destination(route)
                        }
                }
            case .settings:
                NavigationStack(path: Binding(get: { app.settingsPath }, set: { app.settingsPath = $0 })) {
                    withTabBar(SettingsView().defaultScrollAnchor(qaBottom ? .bottom : nil))
                        .navigationDestination(for: AppRoute.self) { route in
                            destination(route)
                        }
                }
            }
        }
    }

    @ViewBuilder
    private func destination(_ route: AppRoute) -> some View {
        switch route {
        case .book(let bookID):
            BookDetailView(bookID: bookID)
        case .card(let cardID):
            CardDetailView(cardID: cardID)
        case .weekly:
            WeeklyReviewView(document: app.weeklyReviewDocument())
        case .trash:
            TrashView()
        case .readerCases:
            ReaderCaseListView()
        }
    }
}

#Preview {
    RootView()
        .environment(AppContainer(screenshot: .shelf))
}
