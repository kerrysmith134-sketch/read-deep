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
            } else if let draft = app.presentedDraft {
                CardDraftView(bundle: draft)
            } else {
                tabs
            }
        }
        .background(RDColor.paper.ignoresSafeArea())
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if showsTabBar {
                RDTabBar(selection: Binding(get: { app.tab }, set: { app.tab = $0 }))
            }
        }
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

    private var showsTabBar: Bool {
        if showOnboarding { return false }
        if app.activeSession != nil || app.presentedDraft != nil { return false }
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
                    ShelfView()
                        .navigationDestination(for: AppRoute.self) { route in
                            destination(route)
                        }
                }
            case .archive:
                NavigationStack(path: Binding(get: { app.archivePath }, set: { app.archivePath = $0 })) {
                    ArchiveView()
                        .navigationDestination(for: AppRoute.self) { route in
                            destination(route)
                        }
                }
            case .settings:
                NavigationStack {
                    SettingsView()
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
        }
    }
}

#Preview {
    RootView()
        .environment(AppContainer(screenshot: .shelf))
}
