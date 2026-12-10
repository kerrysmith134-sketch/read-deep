import CoreText
import Foundation
import UIKit

/// iOS does not ship a Chinese serif on every device (and the simulator has none),
/// so the reading serif travels with the app. Noto Serif SC is OFL licensed and
/// subset to GB2312 + the app's own glyphs to stay around 4 MB per weight.
enum RDFontLoader {
    static func registerBundledFonts() {
        for name in ["NotoSerifCJKsc-Light", "NotoSerifCJKsc-Regular", "NotoSerifCJKsc-Bold"] {
            guard let url = Bundle.main.url(forResource: name, withExtension: "otf") else {
                continue
            }
            var error: Unmanaged<CFError>?
            let registered = CTFontManagerRegisterFontsForURL(url as CFURL, .process, &error)
            if !registered, let error {
                NSLog("ReadDeep font registration failed for %@: %@", name, String(describing: error.takeRetainedValue()))
            }
        }
    }
}
