import SwiftUI

/// v0.2 shell. The frontend agent replaces this with the real RootView
/// (onboarding → shelf → session → cards → review → settings).
struct RootView: View {
    var body: some View {
        NavigationStack {
            VStack(spacing: 12) {
                Text("读透 ReadDeep")
                    .font(.largeTitle.weight(.semibold))
                Text("AI 不替你读书，只陪你想。")
                    .foregroundStyle(.secondary)
            }
            .padding()
        }
    }
}

#Preview {
    RootView()
}
