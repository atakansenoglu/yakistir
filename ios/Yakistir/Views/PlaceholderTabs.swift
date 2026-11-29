import SwiftUI
import SwiftData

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
