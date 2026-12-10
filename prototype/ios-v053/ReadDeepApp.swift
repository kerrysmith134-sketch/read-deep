import SwiftUI
import UIKit

@main
struct ReadDeepApp: App {
    @State private var model = AppModel()

    init() {
        RDFontLoader.registerBundledFonts()
    }

    var body: some Scene {
        WindowGroup {
            RootView(model: model)
                .tint(RDColor.accent)
        }
    }
}
