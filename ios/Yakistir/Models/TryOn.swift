import Foundation
import SwiftData

@Model
final class TryOn {
    var garment: Garment?
    /// Path relative to ImageStore's root directory.
    var resultImagePath: String
    /// Profile photo used for this result; lets us reuse a result instead of paying for a new one.
    var profilePhotoPath: String?
    var model: String
    var durationMs: Int
    /// As reported by the backend ("minimal", "low", "high", "default", …).
    var thinkingLevelRaw: String
    var estimatedTry: Double?
    var estimatedUsd: Double?
    var createdAt: Date

    init(garment: Garment?, resultImagePath: String, profilePhotoPath: String?, model: String, durationMs: Int,
         thinkingLevel: String, estimatedTry: Double?, estimatedUsd: Double?, createdAt: Date = .now) {
        self.garment = garment
        self.resultImagePath = resultImagePath
        self.profilePhotoPath = profilePhotoPath
        self.model = model
        self.durationMs = durationMs
        self.thinkingLevelRaw = thinkingLevel
        self.estimatedTry = estimatedTry
        self.estimatedUsd = estimatedUsd
        self.createdAt = createdAt
    }

    var thinkingLevel: ThinkingLevel? { ThinkingLevel(rawValue: thinkingLevelRaw) }

    var costText: String? {
        if let estimatedTry { return "≈ " + estimatedTry.formatted(.currency(code: "TRY").locale(Locale(identifier: "tr_TR"))) }
        if let estimatedUsd { return "≈ " + estimatedUsd.formatted(.currency(code: "USD").locale(Locale(identifier: "tr_TR"))) }
        return nil
    }

    var durationText: String { "\(Int((Double(durationMs) / 1000).rounded())) sn" }
}
