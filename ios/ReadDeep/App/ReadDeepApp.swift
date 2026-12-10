import SwiftUI

@main
struct ReadDeepApp: App {
    @State private var container = AppContainer(screenshot: ScreenshotMode.current())

    init() {
        RDFontLoader.registerBundledFonts()
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(container)
                .preferredColorScheme(nil)
        }
    }
}
