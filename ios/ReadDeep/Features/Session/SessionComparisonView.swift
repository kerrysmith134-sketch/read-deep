import SwiftUI

/// Closing comparison feedback: which line helped, which one was the most
/// useless. Both picks are optional; skipping goes straight to the card draft.
struct SessionComparisonView: View {
    @Environment(AppContainer.self) private var app

    let context: SessionComparisonContext

    @State private var bestID: UUID?
    @State private var worstID: UUID?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text("这次哪一句帮到你了？")
                    .font(RDFont.pageTitle)
                    .tracking(0.6)
                    .foregroundStyle(RDColor.ink)
                    .fixedSize(horizontal: false, vertical: true)

                Text("选一句就好，也可以不选。对比比打分更有用：一条正例，一条反例。")
                    .font(RDFont.uiTiny)
                    .foregroundStyle(RDColor.muted)
                    .padding(.top, 8)
                    .fixedSize(horizontal: false, vertical: true)

                sectionTitle("真的帮到你了")
                    .padding(.top, 26)
                VStack(spacing: 8) {
                    ForEach(context.turns) { turn in
                        optionRow(
                            turn,
                            selected: bestID == turn.id,
                            identifier: "comparison.best.\(turn.id.uuidString)"
                        ) {
                            bestID = bestID == turn.id ? nil : turn.id
                        }
                    }
                }

                sectionTitle("最像废话的一句")
                    .padding(.top, 28)
                Text("这一句没接住你。可以不选。")
                    .font(RDFont.uiTiny)
                    .foregroundStyle(RDColor.faint)
                    .padding(.bottom, 8)
                VStack(spacing: 8) {
                    ForEach(context.turns) { turn in
                        optionRow(
                            turn,
                            selected: worstID == turn.id,
                            identifier: "comparison.worst.\(turn.id.uuidString)"
                        ) {
                            worstID = worstID == turn.id ? nil : turn.id
                        }
                    }
                }

                Text("选中的句子会记进反馈记录，只在本机；不会改写对话和卡片。")
                    .font(RDFont.uiTiny)
                    .foregroundStyle(RDColor.faint)
                    .padding(.top, 20)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, RDSpace.page)
            .padding(.top, 18)
            .padding(.bottom, 30)
        }
        .scrollIndicators(.hidden)
        .background(RDColor.paper.ignoresSafeArea())
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: 4) {
                RDButton(title: "记下这次对比", icon: .check, isEnabled: bestID != nil || worstID != nil) {
                    Task { await app.submitSessionComparison(bestID: bestID, worstID: worstID) }
                }
                .accessibilityIdentifier("comparison.save")

                Button {
                    RDHaptic.tap()
                    app.skipSessionComparison()
                } label: {
                    Text("这次不用")
                        .font(RDFont.uiSmallMedium)
                        .foregroundStyle(RDColor.muted)
                        .frame(minHeight: 44)
                        .frame(maxWidth: .infinity)
                        .contentShape(Rectangle())
                }
                .buttonStyle(RDPressStyle())
                .accessibilityIdentifier("comparison.skip")
            }
            .padding(.horizontal, RDSpace.page)
            .padding(.top, 10)
            .padding(.bottom, 6)
            .background(RDColor.paper)
        }
        // No container identifier here: an identifier on the ScrollView is
        // propagated to every child, which would overwrite comparison.save /
        // comparison.skip / comparison.best.* in the accessibility tree.
    }

    private func sectionTitle(_ title: String) -> some View {
        HStack(spacing: 10) {
            RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                .fill(RDColor.accent)
                .frame(width: 3, height: 16)
                .accessibilityHidden(true)
            Text(title)
                .font(RDFont.sectionTitle)
                .foregroundStyle(RDColor.ink)
        }
        .padding(.bottom, 10)
    }

    private func optionRow(
        _ turn: TurnSnapshot,
        selected: Bool,
        identifier: String,
        action: @escaping () -> Void
    ) -> some View {
        Button {
            RDHaptic.select()
            action()
        } label: {
            HStack(alignment: .top, spacing: 10) {
                ZStack {
                    Circle()
                        .strokeBorder(selected ? RDColor.accent : RDColor.lineStrong, lineWidth: 1.4)
                        .frame(width: 20, height: 20)
                    if selected {
                        Circle()
                            .fill(RDColor.accent)
                            .frame(width: 10, height: 10)
                    }
                }
                .padding(.top, 2)

                Text(turn.content)
                    .font(RDFont.serif(16, relativeTo: .body))
                    .lineSpacing(5)
                    .foregroundStyle(RDColor.ink)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)

                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(14)
            .background(RDColor.surface, in: RoundedRectangle(cornerRadius: RDRadius.md, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: RDRadius.md, style: .continuous)
                    .strokeBorder(selected ? RDColor.accent : RDColor.line.opacity(0.72), lineWidth: selected ? 1.4 : 0.8)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(RDPressStyle(scale: 0.997))
        .accessibilityIdentifier(identifier)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
