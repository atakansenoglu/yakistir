import SwiftUI

struct RootTabView: View {
    var body: some View {
        TabView {
            WardrobeView()
                .tabItem { Label("Gardırop", systemImage: "hanger") }
            TryOnView()
                .tabItem { Label("Dene", systemImage: "sparkles") }
            HistoryView()
                .tabItem { Label("Geçmiş", systemImage: "clock.arrow.circlepath") }
            ProfileView()
                .tabItem { Label("Profil", systemImage: "person.crop.circle") }
        }
    }
}

#Preview {
    RootTabView()
        .modelContainer(for: [Profile.self, Garment.self, TryOn.self], inMemory: true)
}
