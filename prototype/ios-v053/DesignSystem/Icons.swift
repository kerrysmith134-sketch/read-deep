import SwiftUI

/// A hand-drawn line set on a 24pt grid, 1.6pt stroke, round caps.
/// Kept deliberately small: only the marks this app actually needs.
enum RDIconName: String {
    case book, archive, person
    case plus, minus, search, arrowRight, chevronLeft, chevronRight, chevronDown
    case check, pencil, mic, close, bookmark, sliders, share, lock, stop, spark, trash
}

struct RDIcon: View {
    var name: RDIconName
    var size: CGFloat = 22
    var lineWidth: CGFloat = 1.6

    var body: some View {
        RDIconShape(name: name)
            .stroke(style: StrokeStyle(lineWidth: lineWidth, lineCap: .round, lineJoin: .round))
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}

struct RDIconShape: Shape {
    let name: RDIconName

    func path(in rect: CGRect) -> Path {
        var path = name.path
        let scale = min(rect.width, rect.height) / 24
        path = path.applying(CGAffineTransform(scaleX: scale, y: scale))
        path = path.applying(CGAffineTransform(
            translationX: rect.midX - 12 * scale,
            y: rect.midY - 12 * scale
        ))
        return path
    }
}

private extension RDIconName {
    var path: Path {
        var p = Path()
        switch self {
        case .book:
            p.move(to: CGPoint(x: 3.4, y: 6.4))
            p.addCurve(to: CGPoint(x: 12, y: 7.7),
                       control1: CGPoint(x: 6.2, y: 5.0),
                       control2: CGPoint(x: 9.3, y: 5.4))
            p.addCurve(to: CGPoint(x: 20.6, y: 6.4),
                       control1: CGPoint(x: 14.7, y: 5.4),
                       control2: CGPoint(x: 17.8, y: 5.0))
            p.addLine(to: CGPoint(x: 20.6, y: 18.2))
            p.addCurve(to: CGPoint(x: 12, y: 19.4),
                       control1: CGPoint(x: 17.8, y: 17.2),
                       control2: CGPoint(x: 14.7, y: 17.5))
            p.addCurve(to: CGPoint(x: 3.4, y: 18.2),
                       control1: CGPoint(x: 9.3, y: 17.5),
                       control2: CGPoint(x: 6.2, y: 17.2))
            p.closeSubpath()
            p.move(to: CGPoint(x: 12, y: 7.7))
            p.addLine(to: CGPoint(x: 12, y: 19.4))

        case .archive:
            p.move(to: CGPoint(x: 7.4, y: 4.4))
            p.addLine(to: CGPoint(x: 15.9, y: 4.4))
            p.addQuadCurve(to: CGPoint(x: 19.6, y: 8.1),
                           control: CGPoint(x: 19.6, y: 4.4))
            p.addLine(to: CGPoint(x: 19.6, y: 14.6))
            p.addRoundedRect(in: CGRect(x: 4.4, y: 7.4, width: 12.8, height: 12.2),
                             cornerSize: CGSize(width: 2.4, height: 2.4))
            p.move(to: CGPoint(x: 7.8, y: 11.6))
            p.addLine(to: CGPoint(x: 13.8, y: 11.6))
            p.move(to: CGPoint(x: 7.8, y: 15.0))
            p.addLine(to: CGPoint(x: 12.2, y: 15.0))

        case .person:
            p.addEllipse(in: CGRect(x: 8.9, y: 4.4, width: 6.2, height: 6.2))
            p.move(to: CGPoint(x: 4.9, y: 19.8))
            p.addCurve(to: CGPoint(x: 12, y: 13.8),
                       control1: CGPoint(x: 6.3, y: 15.5),
                       control2: CGPoint(x: 8.9, y: 13.8))
            p.addCurve(to: CGPoint(x: 19.1, y: 19.8),
                       control1: CGPoint(x: 15.1, y: 13.8),
                       control2: CGPoint(x: 17.7, y: 15.5))

        case .plus:
            p.move(to: CGPoint(x: 12, y: 5))
            p.addLine(to: CGPoint(x: 12, y: 19))
            p.move(to: CGPoint(x: 5, y: 12))
            p.addLine(to: CGPoint(x: 19, y: 12))

        case .minus:
            p.move(to: CGPoint(x: 5, y: 12))
            p.addLine(to: CGPoint(x: 19, y: 12))

        case .search:
            p.addEllipse(in: CGRect(x: 4.2, y: 4.2, width: 12.6, height: 12.6))
            p.move(to: CGPoint(x: 15.1, y: 15.1))
            p.addLine(to: CGPoint(x: 20.0, y: 20.0))

        case .arrowRight:
            p.move(to: CGPoint(x: 4.2, y: 12))
            p.addLine(to: CGPoint(x: 19.4, y: 12))
            p.move(to: CGPoint(x: 13.4, y: 6.2))
            p.addLine(to: CGPoint(x: 19.4, y: 12))
            p.addLine(to: CGPoint(x: 13.4, y: 17.8))

        case .chevronLeft:
            p.move(to: CGPoint(x: 15.0, y: 4.8))
            p.addLine(to: CGPoint(x: 7.8, y: 12))
            p.addLine(to: CGPoint(x: 15.0, y: 19.2))

        case .chevronRight:
            p.move(to: CGPoint(x: 9.0, y: 4.8))
            p.addLine(to: CGPoint(x: 16.2, y: 12))
            p.addLine(to: CGPoint(x: 9.0, y: 19.2))

        case .chevronDown:
            p.move(to: CGPoint(x: 5.0, y: 9.0))
            p.addLine(to: CGPoint(x: 12, y: 16))
            p.addLine(to: CGPoint(x: 19, y: 9.0))

        case .check:
            p.move(to: CGPoint(x: 4.8, y: 12.6))
            p.addLine(to: CGPoint(x: 9.6, y: 17.4))
            p.addLine(to: CGPoint(x: 19.2, y: 7.2))

        case .pencil:
            p.move(to: CGPoint(x: 4.4, y: 19.6))
            p.addLine(to: CGPoint(x: 5.6, y: 15.2))
            p.addLine(to: CGPoint(x: 15.9, y: 4.9))
            p.addCurve(to: CGPoint(x: 17.6, y: 6.6),
                       control1: CGPoint(x: 16.8, y: 4.0),
                       control2: CGPoint(x: 18.5, y: 5.7))
            p.addLine(to: CGPoint(x: 7.3, y: 16.9))
            p.closeSubpath()
            p.move(to: CGPoint(x: 14.6, y: 6.2))
            p.addLine(to: CGPoint(x: 16.3, y: 7.9))

        case .mic:
            p.addRoundedRect(in: CGRect(x: 9.0, y: 3.2, width: 6.0, height: 10.6),
                             cornerSize: CGSize(width: 3, height: 3))
            p.move(to: CGPoint(x: 6.2, y: 11.6))
            p.addCurve(to: CGPoint(x: 12, y: 17.6),
                       control1: CGPoint(x: 6.2, y: 14.9),
                       control2: CGPoint(x: 8.8, y: 17.6))
            p.addCurve(to: CGPoint(x: 17.8, y: 11.6),
                       control1: CGPoint(x: 15.2, y: 17.6),
                       control2: CGPoint(x: 17.8, y: 14.9))
            p.move(to: CGPoint(x: 12, y: 17.6))
            p.addLine(to: CGPoint(x: 12, y: 21.0))
            p.move(to: CGPoint(x: 8.4, y: 21.0))
            p.addLine(to: CGPoint(x: 15.6, y: 21.0))

        case .close:
            p.move(to: CGPoint(x: 6.2, y: 6.2))
            p.addLine(to: CGPoint(x: 17.8, y: 17.8))
            p.move(to: CGPoint(x: 17.8, y: 6.2))
            p.addLine(to: CGPoint(x: 6.2, y: 17.8))

        case .bookmark:
            p.move(to: CGPoint(x: 7.0, y: 4.0))
            p.addLine(to: CGPoint(x: 17.0, y: 4.0))
            p.addLine(to: CGPoint(x: 17.0, y: 20.4))
            p.addLine(to: CGPoint(x: 12.0, y: 16.1))
            p.addLine(to: CGPoint(x: 7.0, y: 20.4))
            p.closeSubpath()

        case .sliders:
            p.move(to: CGPoint(x: 4.2, y: 7.0))
            p.addLine(to: CGPoint(x: 19.8, y: 7.0))
            p.move(to: CGPoint(x: 4.2, y: 12.0))
            p.addLine(to: CGPoint(x: 19.8, y: 12.0))
            p.move(to: CGPoint(x: 4.2, y: 17.0))
            p.addLine(to: CGPoint(x: 19.8, y: 17.0))
            p.addEllipse(in: CGRect(x: 7.6, y: 5.0, width: 4.0, height: 4.0))
            p.addEllipse(in: CGRect(x: 13.4, y: 10.0, width: 4.0, height: 4.0))
            p.addEllipse(in: CGRect(x: 6.4, y: 15.0, width: 4.0, height: 4.0))

        case .share:
            p.move(to: CGPoint(x: 12, y: 15.0))
            p.addLine(to: CGPoint(x: 12, y: 4.4))
            p.move(to: CGPoint(x: 8.4, y: 8.0))
            p.addLine(to: CGPoint(x: 12, y: 4.4))
            p.addLine(to: CGPoint(x: 15.6, y: 8.0))
            p.move(to: CGPoint(x: 5.4, y: 12.4))
            p.addLine(to: CGPoint(x: 5.4, y: 18.6))
            p.addQuadCurve(to: CGPoint(x: 7.8, y: 21.0),
                           control: CGPoint(x: 5.4, y: 21.0))
            p.addLine(to: CGPoint(x: 16.2, y: 21.0))
            p.addQuadCurve(to: CGPoint(x: 18.6, y: 18.6),
                           control: CGPoint(x: 18.6, y: 21.0))
            p.addLine(to: CGPoint(x: 18.6, y: 12.4))

        case .lock:
            p.addRoundedRect(in: CGRect(x: 4.8, y: 10.2, width: 14.4, height: 10.4),
                             cornerSize: CGSize(width: 2.6, height: 2.6))
            p.move(to: CGPoint(x: 8.2, y: 10.2))
            p.addLine(to: CGPoint(x: 8.2, y: 7.8))
            p.addCurve(to: CGPoint(x: 15.8, y: 7.8),
                       control1: CGPoint(x: 8.2, y: 3.6),
                       control2: CGPoint(x: 15.8, y: 3.6))
            p.addLine(to: CGPoint(x: 15.8, y: 10.2))

        case .stop:
            p.addRoundedRect(in: CGRect(x: 7.0, y: 7.0, width: 10.0, height: 10.0),
                             cornerSize: CGSize(width: 2.4, height: 2.4))

        case .trash:
            p.move(to: CGPoint(x: 4.6, y: 6.8))
            p.addLine(to: CGPoint(x: 19.4, y: 6.8))
            p.move(to: CGPoint(x: 9.2, y: 6.8))
            p.addLine(to: CGPoint(x: 9.2, y: 4.4))
            p.addQuadCurve(to: CGPoint(x: 10.8, y: 3.2),
                           control: CGPoint(x: 9.2, y: 3.2))
            p.addLine(to: CGPoint(x: 13.2, y: 3.2))
            p.addQuadCurve(to: CGPoint(x: 14.8, y: 4.4),
                           control: CGPoint(x: 14.8, y: 3.2))
            p.addLine(to: CGPoint(x: 14.8, y: 6.8))
            p.move(to: CGPoint(x: 6.6, y: 6.8))
            p.addLine(to: CGPoint(x: 7.6, y: 19.6))
            p.addQuadCurve(to: CGPoint(x: 9.6, y: 21.0),
                           control: CGPoint(x: 7.7, y: 21.0))
            p.addLine(to: CGPoint(x: 14.4, y: 21.0))
            p.addQuadCurve(to: CGPoint(x: 16.4, y: 19.6),
                           control: CGPoint(x: 16.3, y: 21.0))
            p.addLine(to: CGPoint(x: 17.4, y: 6.8))
            p.move(to: CGPoint(x: 10.4, y: 10.2))
            p.addLine(to: CGPoint(x: 10.7, y: 17.4))
            p.move(to: CGPoint(x: 13.6, y: 10.2))
            p.addLine(to: CGPoint(x: 13.3, y: 17.4))

        case .spark:
            p.move(to: CGPoint(x: 12, y: 3.2))
            p.addCurve(to: CGPoint(x: 20.8, y: 12),
                       control1: CGPoint(x: 12.9, y: 8.2),
                       control2: CGPoint(x: 15.8, y: 11.1))
            p.addCurve(to: CGPoint(x: 12, y: 20.8),
                       control1: CGPoint(x: 15.8, y: 12.9),
                       control2: CGPoint(x: 12.9, y: 15.8))
            p.addCurve(to: CGPoint(x: 3.2, y: 12),
                       control1: CGPoint(x: 11.1, y: 15.8),
                       control2: CGPoint(x: 8.2, y: 12.9))
            p.addCurve(to: CGPoint(x: 12, y: 3.2),
                       control1: CGPoint(x: 8.2, y: 11.1),
                       control2: CGPoint(x: 11.1, y: 8.2))
        }
        return p
    }
}
