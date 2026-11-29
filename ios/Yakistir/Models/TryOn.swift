import Foundation
import SwiftData

@Model
final class TryOn {
    var garment: Garment?
    /// Path relative to ImageStore's root directory.
    var resultImagePath: String
    var model: String
    var durationMs: Int
    var thinkingLevelRaw: String
    var estimatedTry: Double?
    var createdAt: Date

    init(garment: Garment?, resultImagePath: String, model: String, durationMs: Int,
         thinkingLevel: ThinkingLevel, estimatedTry: Double?, createdAt: Date = .now) {
        self.garment = garment
        self.resultImagePath = resultImagePath
        self.model = model
        self.durationMs = durationMs
        self.thinkingLevelRaw = thinkingLevel.rawValue
        self.estimatedTry = estimatedTry
        self.createdAt = createdAt
    }

    var thinkingLevel: ThinkingLevel {
        get { ThinkingLevel(rawValue: thinkingLevelRaw) ?? .minimal }
        set { thinkingLevelRaw = newValue.rawValue }
    }
}
