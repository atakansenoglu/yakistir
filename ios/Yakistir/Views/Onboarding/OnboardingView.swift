import SwiftUI

/// Short first-launch introduction.
struct OnboardingView: View {
    static let doneKey = "didFinishOnboarding"
    var onFinish: () -> Void

    @State private var page = 0

    private struct Page {
        let symbol: String
        let title: String
        let text: String
    }

    private let pages = [
        Page(symbol: "sparkles", title: "Yakıştır'a hoş geldin",
             text: "Beğendiğin kıyafetleri almadan önce üzerinde nasıl duracağını gör."),
        Page(symbol: "figure.stand", title: "Nasıl çalışır?",
             text: "1. Profil'e önden, tam boy bir fotoğrafını ekle.\n2. Gardırop'a kıyafet ekle: fotoğraf, ekran görüntüsü ya da panodan.\n3. Dene'ye bas, yaklaşık 15–30 saniyede sonucu gör."),
        Page(symbol: "lock.shield", title: "Fotoğrafların sende kalır",
             text: "Fotoğrafların ve ölçülerin yalnızca bu telefonda saklanır. Bir deneme yaptığında görseller işlenmek üzere sunucumuz aracılığıyla Google'ın Gemini modeline gönderilir; Yakıştır sunucusu bunları saklamaz ve kaydetmez."),
    ]

    var body: some View {
        VStack(spacing: 0) {
            TabView(selection: $page) {
                ForEach(pages.indices, id: \.self) { i in
                    VStack(spacing: 20) {
                        Spacer()
                        Image(systemName: pages[i].symbol)
                            .font(.system(size: 64))
                            .foregroundStyle(.tint)
                        Text(pages[i].title)
                            .font(.title2.weight(.bold))
                            .multilineTextAlignment(.center)
                        Text(pages[i].text)
                            .font(.body)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(i == 1 ? .leading : .center)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer()
                    }
                    .padding(.horizontal, 32)
                    .tag(i)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .always))
            .indexViewStyle(.page(backgroundDisplayMode: .always))

            Button {
                if page < pages.count - 1 {
                    withAnimation { page += 1 }
                } else {
                    onFinish()
                }
            } label: {
                Text(page < pages.count - 1 ? "Devam" : "Başla").frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .padding(.horizontal, 24)
            .padding(.bottom, 24)
        }
        .background(Color(.systemBackground).ignoresSafeArea())
    }
}

#Preview {
    OnboardingView {}
}
