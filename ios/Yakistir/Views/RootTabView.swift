import SwiftUI

enum AppTab: Hashable { case wardrobe, tryOn, history, profile }

struct RootTabView: View {
    @State private var tab: AppTab = .wardrobe

    var body: some View {
        TabView(selection: $tab) {
            WardrobeView()
                .tabItem { Label("Gardırop", systemImage: "hanger") }
                .tag(AppTab.wardrobe)
            TryOnView(tab: $tab)
                .tabItem { Label("Dene", systemImage: "sparkles") }
                .tag(AppTab.tryOn)
            HistoryView()
                .tabItem { Label("Geçmiş", systemImage: "clock.arrow.circlepath") }
                .tag(AppTab.history)
            ProfileView()
                .tabItem { Label("Profil", systemImage: "person.crop.circle") }
                .tag(AppTab.profile)
        }
    }
}

#Preview {
    RootTabView()
        .modelContainer(for: [Profile.self, Garment.self, TryOn.self], inMemory: true)
}
