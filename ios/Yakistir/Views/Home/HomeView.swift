import SwiftUI
import SwiftData

enum HomeRoute: Hashable { case profile, history, tryOn, outfits, wardrobe }

enum PrivacyText {
    static let body = "Fotoğrafların yalnızca bu telefonda saklanır. Sadece deneme anında görseli oluşturmak için şifreli bağlantıyla gönderilir; sunucumuz hiçbir şeyi kaydetmez."
    static let wardrobe = "Dolabındaki bir parçanın fotoğrafı yalnızca eklerken bir kez, etiketlenmek için gönderilir. Kombin önerisinde hiç fotoğraf gitmez; sadece parçaların etiketleri ve hava durumu gider. Konumun yalnızca hava durumu için kullanılır."
}

/// The single main screen: one big action, recent results, profile in the corner.
struct HomeView: View {
    @Query(sort: \TryOn.createdAt, order: .reverse) private var tryOns: [TryOn]
    @Binding var path: [HomeRoute]
    @State private var shown: TryOn?
    @State private var showPrivacy = false
    @Environment(\.theme) private var theme

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                VStack(alignment: .leading, spacing: 28) {
                    Button { path.append(.tryOn) } label: {
                        VStack(spacing: 10) {
                            Image(systemName: "sparkles").font(.system(size: 40))
                            Text("Kıyafet dene").font(.title2.weight(.semibold))
                        }
                        .frame(maxWidth: .infinity, minHeight: 170)
                    }
                    .buttonStyle(.primary(cornerRadius: 24))

                    HStack(spacing: 12) {
                        secondaryCard("Ne giysem?", "cloud.sun.fill") { path.append(.outfits) }
                        secondaryCard("Dolabım", "hanger") { path.append(.wardrobe) }
                    }

                    if !tryOns.isEmpty { recent }

                    Button { showPrivacy = true } label: {
                        Label("Yalnızca bu telefonda", systemImage: "lock.fill")
                            .font(.footnote.weight(.medium))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                            .background(Capsule().fill(theme.surface))
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity)
                }
                .padding()
            }
            .navigationTitle("Yakıştır")
            .themedScreen()
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { path.append(.profile) } label: {
                        Image(systemName: "person.crop.circle").font(.title3)
                    }
                    .accessibilityLabel("Profil")
                }
            }
            .navigationDestination(for: HomeRoute.self) { route in
                switch route {
                case .profile: ProfileView()
                case .outfits: OutfitSuggestView(onWardrobe: { path = [.wardrobe] })
                case .wardrobe: WardrobeView()
                case .history: HistoryView()
                case .tryOn:
                    TryFlowView(onProfile: { path = [.profile] }) { result in
                        path.removeAll()
                        Task {
                            try? await Task.sleep(for: .milliseconds(450))
                            shown = result
                        }
                    }
                }
            }
            .fullScreenCover(item: $shown) { TryOnResultView(tryOn: $0) }
            .alert("Gizlilik", isPresented: $showPrivacy) {
                Button("Tamam", role: .cancel) {}
            } message: {
                Text(PrivacyText.body)
            }
        }
    }

    private func secondaryCard(_ title: String, _ symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 8) {
                Image(systemName: symbol).font(.title2).symbolRenderingMode(.hierarchical)
                Text(title).font(.headline)
            }
            .frame(maxWidth: .infinity, minHeight: 96)
            .background(RoundedRectangle(cornerRadius: 20).fill(theme.surface))
            .overlay(RoundedRectangle(cornerRadius: 20).stroke(theme.accent.opacity(0.5), lineWidth: 1))
        }
        .buttonStyle(.plain)
    }

    private var recent: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Son denemeler").font(.headline)
                Spacer()
                Button("Tümünü gör") { path.append(.history) }.font(.subheadline)
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(tryOns.prefix(12)) { tryOn in
                        Button { shown = tryOn } label: {
                            theme.surface
                                .overlay { StoredImage(path: tryOn.resultImagePath, contentMode: .fill) }
                                .frame(width: 104, height: 138)
                                .clipShape(RoundedRectangle(cornerRadius: 14))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }
}
