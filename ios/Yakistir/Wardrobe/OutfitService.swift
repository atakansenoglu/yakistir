import Foundation
import SwiftData

@MainActor
enum OutfitService {
    /// Minimum tagged items before suggestions make sense.
    static let minimumItems = 4

    static func request(items: [WardrobeItem], weather: WardrobeAPI.Weather, occasion: Occasion, mood: Mood?,
                        note: String, profile: Profile?, history: [OutfitRecord], now: Date = .now) -> WardrobeAPI.OutfitsRequest {
        let apiItems = items.filter(\.isTagged).map { item in
            WardrobeAPI.Item(id: item.itemID, tags: item.tags,
                             wornDaysAgo: item.lastWornAt.map { Calendar.current.dateComponents([.day], from: $0, to: now).day ?? 0 })
        }
        let card = WardrobeAPI.StyleCard(
            likedColors: profile?.likedColors ?? [],
            dislikedColors: profile?.dislikedColors ?? [],
            styles: Array((profile?.styleTags ?? []).prefix(3)),
            avoid: (profile?.avoidNote ?? "").split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty },
            undertone: profile?.undertoneRaw)
        let known = Set(apiItems.map(\.id))
        let recent = history.sorted { $0.createdAt > $1.createdAt }
        func ids(_ statuses: Set<String>) -> [[String]] {
            Array(recent.filter { statuses.contains($0.status) && $0.itemIDs.allSatisfy(known.contains) }.prefix(5).map(\.itemIDs))
        }
        let trimmed = note.trimmingCharacters(in: .whitespacesAndNewlines)
        return WardrobeAPI.OutfitsRequest(items: apiItems, weather: weather, occasion: occasion.rawValue, mood: mood?.rawValue,
                                          note: trimmed.isEmpty ? nil : String(trimmed.prefix(120)), styleCard: card,
                                          liked: ids(["liked", "worn"]), rejected: ids(["rejected"]))
    }

    static func markWorn(_ record: OutfitRecord, items: [WardrobeItem], context: ModelContext) {
        record.status = "worn"
        for item in items where record.itemIDs.contains(item.itemID) {
            item.lastWornAt = .now
            item.wornCount += 1
        }
        try? context.save()
    }
}
