import SwiftUI
import UIKit

// MARK: - Press feedback

struct RDPressStyle: ButtonStyle {
    var scale: CGFloat = 0.982
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? scale : 1)
            .opacity(configuration.isPressed ? 0.9 : 1)
            .animation(RDMotion.quick, value: configuration.isPressed)
    }
}

// MARK: - Buttons

enum RDButtonKind {
    case primary
    case secondary
}

struct RDButton: View {
    let title: String
    var kind: RDButtonKind = .primary
    var icon: RDIconName? = .arrowRight
    var isEnabled: Bool = true
    let action: () -> Void

    var body: some View {
        Button {
            guard isEnabled else { return }
            RDHaptic.tap()
            action()
        } label: {
            HStack(spacing: 10) {
                Text(title)
                    .font(RDFont.button)
                if let icon {
                    RDIcon(name: icon, size: 17, lineWidth: 1.7)
                }
            }
            .foregroundStyle(kind == .primary ? RDColor.inkButtonLabel : RDColor.ink)
            .frame(maxWidth: .infinity, minHeight: 56)
            .background {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(kind == .primary ? RDColor.inkButton : RDColor.surface)
            }
            .overlay {
                if kind == .secondary {
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .strokeBorder(RDColor.line, lineWidth: 1)
                } else {
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .strokeBorder(RDColor.inkButtonLabel.opacity(0.08), lineWidth: 0.8)
                }
            }
            .shadow(
                color: .black.opacity(kind == .primary ? 0.12 : 0),
                radius: 12,
                x: 0,
                y: 6
            )
        }
        .buttonStyle(RDPressStyle())
        .disabled(!isEnabled)
        .opacity(isEnabled ? 1 : 0.38)
    }
}

struct RDTextButton: View {
    let title: String
    var icon: RDIconName? = nil
    var iconLeading: Bool = false
    var color: Color = RDColor.muted
    var size: CGFloat = 14
    let action: () -> Void

    var body: some View {
        Button {
            RDHaptic.tap()
            action()
        } label: {
            HStack(spacing: 6) {
                if let icon, iconLeading { RDIcon(name: icon, size: 14, lineWidth: 1.7) }
                Text(title).font(RDFont.sans(size, weight: .medium, relativeTo: .callout))
                if let icon, !iconLeading { RDIcon(name: icon, size: 14, lineWidth: 1.7) }
            }
            .foregroundStyle(color)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(RDPressStyle(scale: 0.99))
    }
}

// MARK: - Chips

struct RDChip: View {
    let title: String
    var selected: Bool = false
    var accent: Bool = false
    let action: () -> Void

    var body: some View {
        Button {
            RDHaptic.select()
            action()
        } label: {
            Text(title)
                .font(RDFont.uiSmallMedium)
                .foregroundStyle(labelColor)
                .padding(.horizontal, 14)
                .frame(minHeight: 36)
                .background {
                    Capsule(style: .continuous)
                        .fill(selected ? RDColor.ink : (accent ? RDColor.accentSoft : RDColor.surface))
                }
                .overlay {
                    if !selected {
                        Capsule(style: .continuous)
                            .strokeBorder(accent ? RDColor.accent.opacity(0.25) : RDColor.line, lineWidth: 1)
                    }
                }
                .padding(.vertical, 4)
                .contentShape(Rectangle())
        }
        .buttonStyle(RDPressStyle())
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private var labelColor: Color {
        if selected { return RDColor.inkButtonLabel }
        return accent ? RDColor.accent : RDColor.inkSecondary
    }
}

// MARK: - Progress

struct RDProgressDashes: View {
    var total: Int = 12
    var filled: Int
    var height: CGFloat = 3

    var body: some View {
        HStack(spacing: 4) {
            ForEach(0..<max(total, 1), id: \.self) { index in
                Capsule(style: .continuous)
                    .fill(index < filled ? RDColor.accent : RDColor.lineStrong)
                    .frame(maxWidth: .infinity)
                    .frame(height: height)
            }
        }
        .animation(RDMotion.calm, value: filled)
        .accessibilityElement()
        .accessibilityLabel("阅读进度")
        .accessibilityValue("第 \(filled) 章，共 \(total) 章")
    }
}

// MARK: - Book cover

struct RDCover: View {
    let title: String
    var tone: CoverTone = .ink
    var width: CGFloat = 62
    var maxCharacters: Int = 6

    private var height: CGFloat { width * 1.46 }
    private var characters: [String] {
        var chars = Array(title).map(String.init)
        if chars.count > maxCharacters {
            chars = Array(chars.prefix(max(maxCharacters - 1, 1))) + ["…"]
        }
        return chars
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            tone.color

            HStack(spacing: 0) {
                Color.black.opacity(0.18)
                    .frame(width: max(width * 0.055, 2))
                Color.white.opacity(0.06)
                    .frame(width: 0.75)
                Spacer(minLength: 0)
            }

            RoundedRectangle(cornerRadius: 2, style: .continuous)
                .strokeBorder(RDColor.coverLabel.opacity(0.20), lineWidth: 0.7)
                .padding(.vertical, 5)
                .padding(.leading, width * 0.16)
                .padding(.trailing, 5)

            VStack(spacing: 0) {
                Capsule()
                    .fill(RDColor.coverLabel.opacity(0.35))
                    .frame(width: width * 0.15, height: 0.8)
                    .padding(.bottom, width * 0.06)

                VStack(spacing: 0.5) {
                    ForEach(Array(characters.enumerated()), id: \.offset) { _, char in
                        Text(char)
                            .font(RDFont.serif(width * 0.175, relativeTo: .caption))
                            .foregroundStyle(RDColor.coverLabel)
                    }
                }

                Spacer(minLength: width * 0.05)
            }
            .frame(maxWidth: .infinity)
            .padding(.top, width * 0.13)
            .padding(.bottom, width * 0.07)
            .padding(.leading, width * 0.06)
        }
        .frame(width: width, height: height)
        .clipShape(RoundedRectangle(cornerRadius: 3.5, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 3.5, style: .continuous)
                .strokeBorder(Color.black.opacity(0.10), lineWidth: 0.8)
        }
        .shadow(color: .black.opacity(0.13), radius: width * 0.09, x: 0, y: width * 0.06)
        .dynamicTypeSize(.large)
        .accessibilityElement()
        .accessibilityLabel("《\(title)》书封")
    }
}

// MARK: - Seal

struct RDSeal: View {
    var size: CGFloat = 28

    var body: some View {
        Text("透")
            .font(RDFont.serif(size * 0.56, weight: .medium, relativeTo: .caption))
            .foregroundStyle(RDColor.accent)
            .frame(width: size, height: size)
            .background(RDColor.accentSoft, in: Circle())
            .overlay {
                Circle().strokeBorder(RDColor.accent.opacity(0.20), lineWidth: 0.8)
            }
            // A decorative glyph inside a fixed circle: scaling it would clip
            // the 透. Keep it on the default ramp so it stays a marker.
            .dynamicTypeSize(.large)
            .accessibilityHidden(true)
    }
}

// MARK: - Surfaces

struct RDCard<Content: View>: View {
    var padding: CGFloat = RDSpace.xl
    var radius: CGFloat = RDRadius.lg
    @ViewBuilder var content: Content

    var body: some View {
        content
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(padding)
            .background {
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .fill(RDColor.surface)
            }
            .overlay {
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .strokeBorder(RDColor.line.opacity(0.72), lineWidth: 0.8)
            }
            .rdShadow()
    }
}

struct RDDivider: View {
    var inset: CGFloat = 0

    var body: some View {
        Rectangle()
            .fill(RDColor.line)
            .frame(height: 0.5)
            .padding(.leading, inset)
            .accessibilityHidden(true)
    }
}

// MARK: - Section header

struct RDSectionHeader: View {
    let title: String
    var detail: String? = nil
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        Group {
            if typeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 4) {
                    titleRow
                    if let detail {
                        detailText(detail)
                    }
                }
            } else {
                HStack(alignment: .center) {
                    titleRow
                    Spacer(minLength: 12)
                    if let detail {
                        detailText(detail)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.bottom, 10)
    }

    /// A short vermilion tick turns every section into a printed chapter
    /// heading; it echoes the「透」seal without adding colour noise.
    private var titleRow: some View {
        HStack(spacing: 8) {
            RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                .fill(RDColor.accent)
                .frame(width: 3, height: 11)
                .accessibilityHidden(true)
            RDText.Kicker(text: title)
        }
    }

    private func detailText(_ text: String) -> some View {
        Text(text)
            .font(RDFont.uiTiny)
            .tracking(0.6)
            .foregroundStyle(RDColor.faint)
            .fixedSize(horizontal: false, vertical: true)
    }
}

// MARK: - Pills

struct RDPill: View {
    let text: String
    var tint: Color = RDColor.muted
    var soft: Color = RDColor.line.opacity(0.5)
    var icon: RDIconName? = nil

    var body: some View {
        HStack(spacing: 4) {
            if let icon { RDIcon(name: icon, size: 10, lineWidth: 1.9) }
            Text(text).font(RDFont.uiTiny).tracking(0.4)
        }
        .foregroundStyle(tint)
        .padding(.horizontal, 9)
        .padding(.vertical, 4.5)
        .background(soft, in: Capsule(style: .continuous))
    }
}

/// A reader-tappable switch with a full 44pt hit height. The native iOS
/// `Toggle` switch element reports its 51×31 visual bounds to accessibility
/// audits even when the surrounding row is large, so Settings uses this button
/// with explicit label/value semantics instead.
struct RDSwitch: View {
    var isOn: Bool
    var accessibilityLabel: String
    var accessibilityIdentifier: String
    var onToggle: () -> Void

    var body: some View {
        Button {
            RDHaptic.select()
            onToggle()
        } label: {
            ZStack(alignment: isOn ? .trailing : .leading) {
                Capsule(style: .continuous)
                    .fill(isOn ? RDColor.accent : RDColor.lineStrong)
                    .frame(width: 51, height: 31)
                Circle()
                    .fill(RDColor.surface)
                    .frame(width: 27, height: 27)
                    .padding(2)
                    .shadow(color: .black.opacity(0.14), radius: 2, y: 1)
            }
            .frame(width: 51, height: 44)
            .contentShape(Rectangle())
            .animation(RDMotion.quick, value: isOn)
        }
        .buttonStyle(RDPressStyle(scale: 0.97))
        .accessibilityLabel(accessibilityLabel)
        .accessibilityValue(isOn ? "已开启" : "已关闭")
        .accessibilityAddTraits(isOn ? .isSelected : [])
        .accessibilityIdentifier(accessibilityIdentifier)
    }
}

struct RDStatusPill: View {
    let status: ShelfStatus

    var body: some View {
        RDPill(text: status.displayName, tint: status.tint, soft: status.soft)
    }
}

struct RDStancePill: View {
    let stance: ReviewStance

    var body: some View {
        RDPill(text: stance.displayName, tint: RDColor.pine, soft: RDColor.pineSoft)
    }
}

// MARK: - Search field

struct RDSearchField: View {
    @Binding var text: String
    var placeholder: String
    var autoFocus: Bool = false
    var onSubmit: () -> Void = {}

    @FocusState private var focused: Bool

    var body: some View {
        HStack(spacing: 10) {
            RDIcon(name: .search, size: 18, lineWidth: 1.7)
                .foregroundStyle(focused ? RDColor.ink : RDColor.muted)

            TextField(placeholder, text: $text)
                .font(RDFont.uiBody)
                .foregroundStyle(RDColor.ink)
                .focused($focused)
                .submitLabel(.search)
                .onSubmit(onSubmit)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)

            if !text.isEmpty {
                Button {
                    text = ""
                    RDHaptic.tap()
                } label: {
                    RDIcon(name: .close, size: 13, lineWidth: 1.8)
                        .foregroundStyle(RDColor.muted)
                        .frame(width: 28, height: 28)
                        .background(RDColor.line.opacity(0.6), in: Circle())
                        .padding(8)
                        .contentShape(Rectangle())
                }
                .buttonStyle(RDPressStyle())
                .accessibilityLabel("清空搜索")
            }
        }
        .padding(.horizontal, 14)
        .frame(minHeight: 50)
        .background(RDColor.surface, in: RoundedRectangle(cornerRadius: 15, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 15, style: .continuous)
                .strokeBorder(focused ? RDColor.accent.opacity(0.55) : RDColor.line, lineWidth: 1)
        }
        .onAppear {
            guard autoFocus else { return }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) {
                focused = true
            }
        }
    }
}

// MARK: - Sheet header

struct RDSheetHeader: View {
    let title: String
    var subtitle: String? = nil
    var trailing: String? = nil
    var onClose: () -> Void

    var body: some View {
        ZStack {
            VStack(spacing: 3) {
                Text(title)
                    .font(RDFont.serif(19, relativeTo: .headline))
                    .foregroundStyle(RDColor.ink)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                    // A single centered header line would slide under the
                    // close/trailing controls at accessibility sizes.
                    .dynamicTypeSize(...DynamicTypeSize.accessibility3)
                if let subtitle {
                    Text(subtitle)
                        .font(RDFont.uiTiny)
                        .tracking(0.6)
                        .foregroundStyle(RDColor.muted)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(.horizontal, 52)
            .frame(maxWidth: .infinity)

            HStack {
                Button(action: onClose) {
                    RDIcon(name: .close, size: 15, lineWidth: 1.8)
                        .foregroundStyle(RDColor.inkSecondary)
                        .frame(width: 44, height: 44)
                        .background(RDColor.line.opacity(0.55), in: Circle())
                }
                .buttonStyle(RDPressStyle())
                .accessibilityLabel("关闭")

                Spacer()

                if let trailing {
                    Text(trailing)
                        .font(RDFont.uiTiny)
                        .tracking(0.5)
                        .foregroundStyle(RDColor.muted)
                        .frame(minWidth: 44, alignment: .trailing)
                }
            }
        }
        .padding(.horizontal, RDSpace.page)
        .padding(.top, 10)
        .padding(.bottom, 12)
    }
}

// MARK: - Toast

struct RDToastView: View {
    let toast: ToastMessage
    var undo: () -> Void = {}

    var body: some View {
        HStack(spacing: 10) {
            RDIcon(name: .check, size: 13, lineWidth: 2)
                .foregroundStyle(RDColor.accent)
                .frame(width: 20, height: 20)
                .background(RDColor.accentSoft, in: Circle())

            Text(toast.text)
                .font(RDFont.uiSmall)
                .foregroundStyle(RDColor.paper)
                .lineLimit(2)

            if let undoTitle = toast.undoTitle {
                Button(undoTitle) {
                    undo()
                }
                .font(RDFont.uiSmallMedium)
                .foregroundStyle(RDColor.accent)
                .padding(.leading, 4)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
        .background {
            Capsule(style: .continuous)
                .fill(RDColor.ink)
                .shadow(color: .black.opacity(0.18), radius: 16, y: 8)
        }
        .padding(.horizontal, RDSpace.page)
    }
}

// MARK: - Empty state

struct RDEmptyState: View {
    let icon: RDIconName
    let title: String
    let message: String
    var actionTitle: String? = nil
    var actionIdentifier: String? = nil
    var action: () -> Void = {}

    var body: some View {
        VStack(spacing: 0) {
            RDIcon(name: icon, size: 30, lineWidth: 1.3)
                .foregroundStyle(RDColor.muted)
                .frame(width: 64, height: 64)
                .background(RDColor.line.opacity(0.45), in: Circle())
                .padding(.bottom, 22)

            Text(title)
                .font(RDFont.sectionTitle)
                .foregroundStyle(RDColor.ink)
                .multilineTextAlignment(.center)
                .padding(.bottom, 8)

            Text(message)
                .font(RDFont.uiBody)
                .foregroundStyle(RDColor.muted)
                .multilineTextAlignment(.center)
                .lineSpacing(4)
                .frame(maxWidth: 260)

            if let actionTitle {
                RDTextButton(title: actionTitle, color: RDColor.accent, action: action)
                    .padding(.top, 12)
                    .accessibilityIdentifier(actionIdentifier ?? "")
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 56)
        .padding(.horizontal, RDSpace.page)
    }
}

// MARK: - Tab bar

struct RDTabBar: View {
    @Binding var selection: AppTab
    @Namespace private var activePill

    var body: some View {
        HStack(spacing: 6) {
            item(.read, label: "读", icon: .book)
            item(.archive, label: "档案", icon: .archive)
            item(.settings, label: "我的", icon: .person)
        }
        .padding(.horizontal, 18)
        .padding(.top, 7)
        .padding(.bottom, 5)
        .background {
            RDColor.paper
                .overlay(alignment: .top) {
                    Rectangle()
                        .fill(RDColor.line)
                        .frame(height: 0.5)
                }
                .ignoresSafeArea(edges: .bottom)
        }
    }

    private func item(_ tab: AppTab, label: String, icon: RDIconName) -> some View {
        let active = selection == tab
        return Button {
            guard selection != tab else { return }
            RDHaptic.select()
            withAnimation(RDMotion.calm) { selection = tab }
        } label: {
            VStack(spacing: 4) {
                RDIcon(name: icon, size: 22, lineWidth: active ? 1.75 : 1.55)
                Text(label)
                    .font(RDFont.tab)
                    .tracking(0.5)
                    .lineLimit(1)
                    // Icons stay at 22pt, so letting the labels grow to AX5 just
                    // made the bar ~20% of the screen. Cap them; the bar's
                    // structure and icon positions are unchanged.
                    .dynamicTypeSize(...DynamicTypeSize.accessibility1)
            }
            .foregroundStyle(active ? RDColor.accent : RDColor.muted)
            .frame(maxWidth: .infinity)
            .frame(minHeight: 44)
            .background {
                if active {
                    Capsule(style: .continuous)
                        .fill(RDColor.accentSoft)
                        .matchedGeometryEffect(id: "tab.active", in: activePill)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(RDPressStyle(scale: 0.96))
        .accessibilityLabel(label == "读" ? "书架" : (label == "档案" ? "思考档案" : "我的"))
        .accessibilityAddTraits(active ? .isSelected : [])
        .accessibilityIdentifier("tab.\(tab.identifier)")
    }
}
