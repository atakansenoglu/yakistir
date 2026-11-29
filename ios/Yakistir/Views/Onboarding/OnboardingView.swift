import SwiftUI

/// One-page welcome, shown only on first launch.
struct OnboardingView: View {
    static let doneKey = "didFinishOnboarding"
    /// Optional personal line under the text; leave empty to hide it.
    static let personalNote = ""

    var onFinish: () -> Void

    var body: some View {
        VStack(spacing: 22) {
            Spacer()
            Text("Yakıştır ✨")
                .font(.largeTitle.weight(.bold))
            Text("Beğendiğin kıyafetin fotoğrafını ekle, saniyeler içinde üstünde gör.")
                .font(.title3)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            Label(PrivacyText.body, systemImage: "lock.fill")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(14)
                .background(RoundedRectangle(cornerRadius: 14).fill(Color.secondary.opacity(0.1)))
            if !Self.personalNote.isEmpty {
                Text(Self.personalNote)
                    .font(.callout.italic())
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
            Spacer()
            Button(action: onFinish) {
                Text("Başla").frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
        }
        .padding(28)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(.systemBackground).ignoresSafeArea())
    }
}

#Preview {
    OnboardingView {}
}
