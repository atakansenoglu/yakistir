import SwiftUI
import SwiftData

struct WardrobeView: View {
    @Query(sort: \Garment.createdAt, order: .reverse) private var garments: [Garment]

    var body: some View {
        NavigationStack {
            ContentUnavailableView("Gardırobun boş", systemImage: "hanger",
                                   description: Text("Kıyafet ekleme burada olacak. (\(garments.count) parça)"))
                .navigationTitle("Gardırop")
        }
    }
}

struct TryOnView: View {
    var body: some View {
        NavigationStack {
            ContentUnavailableView("Dene", systemImage: "sparkles",
                                   description: Text(AppConfig.hasAppKey
                                                     ? "Sunucu: \(AppConfig.apiBaseURL.host() ?? "-")"
                                                     : "Uygulama anahtarı eksik: Secrets.xcconfig dosyasını doldur."))
                .navigationTitle("Dene")
        }
    }
}

struct HistoryView: View {
    @Query(sort: \TryOn.createdAt, order: .reverse) private var tryOns: [TryOn]

    var body: some View {
        NavigationStack {
            ContentUnavailableView("Henüz deneme yok", systemImage: "clock.arrow.circlepath",
                                   description: Text("\(tryOns.count) deneme"))
                .navigationTitle("Geçmiş")
        }
    }
}

struct ProfileView: View {
    @Query private var profiles: [Profile]

    var body: some View {
        NavigationStack {
            ContentUnavailableView("Profil", systemImage: "person.crop.circle",
                                   description: Text(profiles.isEmpty ? "Profil henüz oluşturulmadı." : "Profil kayıtlı."))
                .navigationTitle("Profil")
        }
    }
}
