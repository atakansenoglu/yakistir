import SwiftUI
import SwiftData

/// "Bugün ne giysem?": weather + occasion → 3 outfits from her own wardrobe.
struct OutfitSuggestView: View {
    var onWardrobe: () -> Void

    @Environment(\.modelContext) private var context
    @Environment(\.theme) private var theme
    @Query(sort: \WardrobeItem.createdAt) private var items: [WardrobeItem]
    @Query private var profiles: [Profile]
    @Query(sort: \OutfitRecord.createdAt, order: .reverse) private var history: [OutfitRecord]
    @AppStorage(WeatherService.placeKey) private var place = "auto"
    @AppStorage("outfitOccasion") private var occasionRaw = Occasion.casual.rawValue

    @State private var tomorrow = false
    @State private var weather: WeatherService.DayWeather?
    @State private var weatherError: String?
    @State private var mood: Mood?
    @State private var note = ""
    @State private var results: [OutfitRecord] = []
    @State private var loading = false
    @State private var errorMessage: String?
    @State private var task: Task<Void, Never>?

    private var tagged: [WardrobeItem] { items.filter(\.isTagged) }
    private var byID: [String: WardrobeItem] { Dictionary(tagged.map { ($0.itemID, $0) }, uniquingKeysWith: { a, _ in a }) }
    private var occasion: Occasion { Occasion(rawValue: occasionRaw) ?? .casual }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                weatherCard
                if tagged.count < OutfitService.minimumItems {
                    notEnough
                } else {
                    form
                    ForEach(results) { record in outfitCard(record) }
                }
            }
            .padding()
        }
        .navigationTitle("Ne giysem?")
        .navigationBarTitleDisplayMode(.inline)
        .themedScreen()
        .task(id: "\(place)|\(tomorrow)") { await loadWeather() }
        .onDisappear { task?.cancel() }
        .alert("Öneri alınamadı", isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })) {
            Button("Tamam", role: .cancel) {}
        } message: {
            Text(errorMessage ?? "")
        }
    }

    // MARK: - Weather

    private var weatherCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Picker("Gün", selection: $tomorrow) {
                Text("Bugün").tag(false)
                Text("Yarın").tag(true)
            }
            .pickerStyle(.segmented)

            HStack(alignment: .top, spacing: 12) {
                if let weather {
                    Image(systemName: weather.symbol).font(.title).symbolRenderingMode(.multicolor)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(weather.summary).font(.subheadline.weight(.medium))
                        placeMenu(current: weather.place)
                    }
                } else if let weatherError {
                    Image(systemName: "exclamationmark.triangle").foregroundStyle(.orange)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(weatherError).font(.subheadline)
                        Button("Tekrar dene") { Task { await loadWeather() } }.font(.subheadline)
                    }
                } else {
                    ProgressView()
                    Text("Hava durumu alınıyor…").font(.subheadline).foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
            }
        }
        .padding()
        .background(RoundedRectangle(cornerRadius: 16).fill(theme.surface))
    }

    private func placeMenu(current: String) -> some View {
        Menu {
            Button { place = "auto" } label: { Label("Konumumu kullan", systemImage: "location") }
            ForEach(WeatherService.cities) { city in Button(city.name) { place = city.name } }
        } label: {
            Label(current, systemImage: "mappin.and.ellipse").font(.footnote)
        }
    }

    private func loadWeather() async {
        weatherError = nil
        weather = nil
        do {
            weather = try await WeatherService.load(place: place, tomorrow: tomorrow)
        } catch is CancellationError {
        } catch {
            weatherError = error.localizedDescription
        }
    }

    // MARK: - Request

    private var form: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Nereye?").font(.headline)
            FlowLayout {
                ForEach(Occasion.allCases) { o in
                    Chip(title: o.displayName, selected: occasion == o) { occasionRaw = o.rawValue }
                }
            }
            Text("Nasıl hissetmek istersin?").font(.headline)
            FlowLayout {
                ForEach(Mood.allCases) { m in
                    Chip(title: m.displayName, selected: mood == m) { mood = (mood == m ? nil : m) }
                }
            }
            TextField("Not (isteğe bağlı), ör. çok yürüyeceğim", text: $note)
                .textFieldStyle(.plain)
                .padding(12)
                .background(RoundedRectangle(cornerRadius: 12).fill(theme.surface))

            Button { suggest() } label: {
                HStack {
                    if loading { ProgressView().tint(theme.onAccent) }
                    Text(loading ? "Kombinler hazırlanıyor…" : (results.isEmpty ? "Kombin öner" : "Başka öner"))
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.primary)
            .disabled(loading || weather == nil)
        }
    }

    private var notEnough: some View {
        VStack(spacing: 12) {
            Image(systemName: "hanger").font(.system(size: 40)).foregroundStyle(.secondary)
            Text("Önce dolabını doldur").font(.headline)
            Text("Öneri yapabilmem için en az \(OutfitService.minimumItems) parça gerekiyor: birkaç üst, birkaç alt ve bir mont ya da ceket iyi bir başlangıç.")
                .font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
            Button("Dolabıma git", action: onWardrobe).buttonStyle(.primary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 30)
    }

    private func suggest() {
        guard let weather else { return }
        let req = OutfitService.request(items: items, weather: weather.weather, occasion: occasion, mood: mood,
                                        note: note, profile: profiles.first, history: history)
        let summary = weather.summary
        let occ = occasion.rawValue
        loading = true
        task = Task {
            defer { loading = false }
            do {
                let outfits = try await WardrobeAPI.outfits(req)
                // Earlier suggestions she did not react to are dropped from history.
                for r in results where r.status == "suggested" { context.delete(r) }
                results = outfits.map { o in
                    let record = OutfitRecord(itemIDs: o.itemIds, reason: o.reason, occasion: occ, weatherSummary: summary)
                    context.insert(record)
                    return record
                }
                try? context.save()
            } catch is CancellationError {
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }

    // MARK: - Results

    private func outfitCard(_ record: OutfitRecord) -> some View {
        let pieces = record.itemIDs.compactMap { byID[$0] }
        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                ForEach(pieces) { item in
                    Color.white
                        .overlay { StoredImage(path: item.imagePath, contentMode: .fit).padding(4) }
                        .frame(maxWidth: .infinity)
                        .aspectRatio(0.8, contentMode: .fit)
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                }
            }
            Text(pieces.map(\.title).joined(separator: " + "))
                .font(.caption).foregroundStyle(.secondary)
            Text(record.reason).font(.subheadline)
            HStack(spacing: 8) {
                reaction("Beğendim", "heart", "liked", record)
                reaction("Bunu giydim", "checkmark", "worn", record)
                reaction("Olmadı", "xmark", "rejected", record)
            }
        }
        .padding()
        .background(RoundedRectangle(cornerRadius: 16).fill(theme.surface))
        .opacity(record.status == "rejected" ? 0.5 : 1)
    }

    private func reaction(_ title: String, _ symbol: String, _ status: String, _ record: OutfitRecord) -> some View {
        let on = record.status == status
        return Button {
            if status == "worn" {
                if !on { OutfitService.markWorn(record, items: items, context: context) }
            } else {
                record.status = on ? "suggested" : status
                try? context.save()
            }
        } label: {
            Label(title, systemImage: on ? symbol + ".circle.fill" : symbol)
                .font(.caption.weight(on ? .semibold : .regular))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
                .background(Capsule().fill(on ? theme.accent.opacity(0.35) : theme.background))
        }
        .buttonStyle(.plain)
    }
}
