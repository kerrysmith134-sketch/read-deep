import SwiftUI
import UIKit

// MARK: - Color

extension UIColor {
    convenience init(hex: UInt32, alpha: CGFloat = 1) {
        self.init(
            red: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255,
            alpha: alpha
        )
    }
}

extension Color {
    init(hex: UInt32) {
        self.init(uiColor: UIColor(hex: hex))
    }

    /// Warm, paper-first palette. Every colour has an explicit dark companion;
    /// nothing is left to a default that could drift.
    init(light: UInt32, dark: UInt32) {
        self.init(uiColor: UIColor { traits in
            UIColor(hex: traits.userInterfaceStyle == .dark ? dark : light)
        })
    }
}

enum RDColor {
    // Surfaces
    static let paper = Color(light: 0xF4EFE4, dark: 0x15120E)
    static let surface = Color(light: 0xFCF8F0, dark: 0x1D1913)
    static let raised = Color(light: 0xFFFFFF, dark: 0x24201A)

    // Ink
    static let ink = Color(light: 0x1E1A15, dark: 0xF2ECE2)
    static let inkSecondary = Color(light: 0x3F382E, dark: 0xD6CCBC)
    static let muted = Color(light: 0x6F6657, dark: 0xA79C8B)
    static let faint = Color(light: 0x746B5C, dark: 0x9A8F7E)
    static let line = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.95, green: 0.93, blue: 0.89, alpha: 0.14)
            : UIColor(red: 0.12, green: 0.10, blue: 0.08, alpha: 0.12)
    })
    static let lineStrong = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.95, green: 0.93, blue: 0.89, alpha: 0.22)
            : UIColor(red: 0.12, green: 0.10, blue: 0.08, alpha: 0.20)
    })

    // The single accent: 朱砂. Used for the one thing that matters on a screen.
    static let accent = Color(light: 0xAE3F2A, dark: 0xDB7A5F)
    static let accentSoft = Color(light: 0xF0DDD3, dark: 0x33211B)
    static let onAccent = Color(light: 0xFFF8F0, dark: 0x1B120E)

    // Quiet secondary (the companion's voice, positive states)
    static let pine = Color(light: 0x4C5D4D, dark: 0xA9B79F)
    static let pineSoft = Color(light: 0xE6E9DF, dark: 0x242B22)

    // Solid ink button
    static let inkButton = Color(light: 0x211C16, dark: 0xF2ECE2)
    static let inkButtonLabel = Color(light: 0xFBF7EE, dark: 0x1B1712)

    // Book covers are physical objects: same colours in both themes.
    static let coverInk = Color(hex: 0x2A241C)
    static let coverVermilion = Color(hex: 0xA93E28)
    static let coverPine = Color(hex: 0x465747)
    static let coverUmber = Color(hex: 0x6B4A33)
    static let coverSlate = Color(hex: 0x3F4B5B)
    static let coverOchre = Color(hex: 0x8A6626)
    static let coverClay = Color(hex: 0x8A5B4A)
    static let coverLabel = Color(hex: 0xF7F1E5)
}

// MARK: - Spacing

enum RDSpace {
    static let xxs: CGFloat = 2
    static let xs: CGFloat = 4
    static let s: CGFloat = 8
    static let m: CGFloat = 12
    static let l: CGFloat = 16
    static let xl: CGFloat = 20
    static let xxl: CGFloat = 24
    static let xxxl: CGFloat = 32
    static let section: CGFloat = 40
    static let page: CGFloat = 22
}

enum RDRadius {
    static let xs: CGFloat = 8
    static let sm: CGFloat = 12
    static let md: CGFloat = 16
    static let lg: CGFloat = 20
    static let xl: CGFloat = 26
    static let sheet: CGFloat = 34
}

// MARK: - Shadow

struct RDShadow: ViewModifier {
    @Environment(\.colorScheme) private var scheme

    func body(content: Content) -> some View {
        content
            .shadow(color: .black.opacity(scheme == .dark ? 0.34 : 0.045), radius: 22, x: 0, y: 12)
            .shadow(color: .black.opacity(scheme == .dark ? 0.26 : 0.03), radius: 2, x: 0, y: 1)
    }
}

extension View {
    func rdShadow() -> some View { modifier(RDShadow()) }
}

// MARK: - Motion

enum RDMotion {
    /// Nothing bounces. Things settle.
    static let calm = Animation.spring(response: 0.44, dampingFraction: 0.88)
    static let quick = Animation.spring(response: 0.26, dampingFraction: 0.92)
    static let fade = Animation.easeOut(duration: 0.18)
    static let sheet = Animation.spring(response: 0.5, dampingFraction: 0.9)
}

// MARK: - Haptics

enum RDHaptic {
    static func tap() {
        let generator = UIImpactFeedbackGenerator(style: .soft)
        generator.impactOccurred(intensity: 0.65)
    }

    static func select() {
        let generator = UISelectionFeedbackGenerator()
        generator.selectionChanged()
    }

    static func success() {
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }

    static func warning() {
        UINotificationFeedbackGenerator().notificationOccurred(.warning)
    }
}

// MARK: - Keyboard

enum RDKeyboard {
    static func dismiss() {
        UIApplication.shared.sendAction(
            #selector(UIResponder.resignFirstResponder),
            to: nil, from: nil, for: nil
        )
    }
}
