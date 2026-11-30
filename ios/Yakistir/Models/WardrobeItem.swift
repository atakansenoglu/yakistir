import Foundation
import SwiftData

/// A piece of clothing she owns (different from `Garment`, which is something she wants to try on).
/// Tags come from POST /api/tag once, when the item is added; she can correct them.
@Model
final class WardrobeItem {
    /// Short id sent to the server in outfit requests. The server never stores it.
    var itemID: String
    /// Path relative to ImageStore's root directory (background removed, ~768 px).
    var imagePath: String
    var createdAt: Date
    /// "pending" (waiting to be tagged), "done", "failed".
    var tagStatus: String = "pending"

    var typeRaw: String = "tshirt"
    var colors: [String] = []
    var undertone: String = "neutral"
    var pattern: String = "solid"
    var patternScale: String = "none"
    var fabric: String = "other"
    var fit: String = "regular"
    var length: String = "regular"
    var formality: Int = 3
    var warmth: Int = 3
    var waterproof: Bool = false
    var statement: Bool = false
    var styles: [String] = []
    var seasons: [String] = []

    var lastWornAt: Date?
    var wornCount: Int = 0

    init(imagePath: String, createdAt: Date = .now) {
        self.itemID = WardrobeItem.newID()
        self.imagePath = imagePath
        self.createdAt = createdAt
    }

    static func newID() -> String {
        String(UUID().uuidString.replacingOccurrences(of: "-", with: "").prefix(8)).lowercased()
    }

    var isTagged: Bool { tagStatus == "done" }

    var type: ItemType {
        get { ItemType(rawValue: typeRaw) ?? .top }
        set { typeRaw = newValue.rawValue }
    }

    /// Short Turkish description, e.g. "lacivert yün kazak".
    var title: String {
        let colorText = colors.prefix(2).map(ColorName.turkish).joined(separator: "-")
        let fabricText = Fabric(rawValue: fabric).flatMap { $0 == .other ? nil : $0.adjective }
        return [colorText, fabricText, type.displayName.lowercased()].compactMap { $0?.isEmpty == false ? $0 : nil }.joined(separator: " ")
    }

    func apply(_ t: WardrobeAPI.Tags) {
        typeRaw = t.type
        colors = t.colors
        undertone = t.undertone
        pattern = t.pattern
        patternScale = t.patternScale
        fabric = t.fabric
        fit = t.fit
        length = t.length
        formality = t.formality
        warmth = t.warmth
        waterproof = t.waterproof
        statement = t.statement
        styles = t.styles
        seasons = t.seasons
        tagStatus = "done"
    }

    var tags: WardrobeAPI.Tags {
        WardrobeAPI.Tags(type: typeRaw, colors: colors.isEmpty ? ["unknown"] : colors, undertone: undertone, pattern: pattern,
                         patternScale: patternScale, fabric: fabric, fit: fit, length: length, formality: formality,
                         warmth: warmth, waterproof: waterproof, statement: statement, styles: styles, seasons: seasons)
    }
}

/// One suggested outfit and what she did with it. Liked / rejected ones guide later suggestions.
@Model
final class OutfitRecord {
    var itemIDs: [String]
    var reason: String
    var occasion: String
    var weatherSummary: String
    /// "suggested", "liked", "worn", "rejected".
    var status: String
    var createdAt: Date

    init(itemIDs: [String], reason: String, occasion: String, weatherSummary: String, status: String = "suggested", createdAt: Date = .now) {
        self.itemIDs = itemIDs
        self.reason = reason
        self.occasion = occasion
        self.weatherSummary = weatherSummary
        self.status = status
        self.createdAt = createdAt
    }
}
