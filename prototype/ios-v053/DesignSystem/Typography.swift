import SwiftUI
import UIKit

/// Typography is the interface here: a Chinese serif for everything the reader
/// wrote or is reading, a quiet sans for chrome, and honest small caps for labels.
enum RDFont {
    private static let serifRegular = resolve([
        "NotoSerifCJKsc-Regular", "STSongti-SC-Regular", "Songti SC", "STSongti-SC-Light"
    ])
    private static let serifBold = resolve([
        "NotoSerifCJKsc-Bold", "STSongti-SC-Bold", "STSongti-SC-Black", "Songti SC"
    ])
    private static let serifLight = resolve([
        "NotoSerifCJKsc-Light", "STSongti-SC-Light", "STSongti-SC-Regular", "Songti SC"
    ])

    private static func resolve(_ names: [String]) -> String? {
        names.first { UIFont(name: $0, size: 12) != nil }
    }

    static func serif(_ size: CGFloat,
                      weight: Font.Weight = .regular,
                      relativeTo style: Font.TextStyle = .body) -> Font {
        let name: String?
        switch weight {
        case .semibold, .bold, .heavy, .black:
            name = serifBold
        case .ultraLight, .thin, .light:
            name = serifLight
        default:
            name = serifRegular
        }
        if let name {
            return .custom(name, size: size, relativeTo: style)
        }
        return .system(size: size, weight: weight, design: .serif)
    }

    static func sans(_ size: CGFloat,
                     weight: Font.Weight = .regular,
                     relativeTo style: Font.TextStyle = .body) -> Font {
        .system(size: size, weight: weight, design: .default)
    }

    // Editorial scale
    static let display = serif(34, weight: .light, relativeTo: .largeTitle)
    static let pageTitle = serif(30, weight: .regular, relativeTo: .title)
    static let sectionTitle = serif(23, weight: .regular, relativeTo: .title2)
    static let cardTitle = serif(21, weight: .regular, relativeTo: .title3)
    static let reading = serif(17, weight: .regular, relativeTo: .body)
    static let readingSmall = serif(15, weight: .regular, relativeTo: .callout)
    static let numeral = serif(27, weight: .regular, relativeTo: .title2)

    // Chrome scale
    static let uiBody = sans(15, weight: .regular, relativeTo: .subheadline)
    static let uiBodyMedium = sans(15, weight: .medium, relativeTo: .subheadline)
    static let uiSmall = sans(13, weight: .regular, relativeTo: .footnote)
    static let uiSmallMedium = sans(13, weight: .medium, relativeTo: .footnote)
    static let uiTiny = sans(11, weight: .medium, relativeTo: .caption2)
    static let uiHeading = sans(17, weight: .semibold, relativeTo: .headline)
    static let button = sans(16, weight: .medium, relativeTo: .callout)
    static let tab = sans(10, weight: .medium, relativeTo: .caption2)
}

enum RDText {
    /// Small, spaced-out label. The Chinese equivalent of small caps.
    struct Kicker: View {
        let text: String
        var color: Color = RDColor.muted
        var body: some View {
            Text(text)
                .font(RDFont.uiTiny)
                .tracking(1.5)
                .foregroundStyle(color)
                .textCase(.uppercase)
                .accessibilityAddTraits(.isHeader)
        }
    }

    /// Reading copy, with Chinese-appropriate leading and a little breathing room.
    struct Reading: View {
        let text: String
        var size: CGFloat = 17
        var color: Color = RDColor.ink
        var lineSpacing: CGFloat = 8
        var body: some View {
            Text(text)
                .font(RDFont.serif(size))
                .lineSpacing(lineSpacing)
                .tracking(0.25)
                .foregroundStyle(color)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
