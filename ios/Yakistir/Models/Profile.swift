import Foundation
import SwiftData

@Model
final class Profile {
    /// Path relative to ImageStore's root directory.
    var photoPath: String?
    var heightCm: Double?
    var weightKg: Double?
    var bustCm: Double?
    var waistCm: Double?
    var hipCm: Double?
    var bodyTypeRaw: String?
    var skinToneRaw: String?
    var updatedAt: Date
    /// Result of the full-body person check for the current photo: "passed", "failed",
    /// "overridden" (user chose "Yine de kullan"), or nil when not checked yet.
    var photoCheck: String?

    // Style card (v2 outfit suggestions). Colour values use the tagger's English names.
    var likedColors: [String] = []
    var dislikedColors: [String] = []
    var styleTags: [String] = []
    /// Cuts or items she avoids, free words ("crop", "dar paça").
    var avoidNote: String = ""
    var undertoneRaw: String?

    init(photoPath: String? = nil, heightCm: Double? = nil, weightKg: Double? = nil,
         bustCm: Double? = nil, waistCm: Double? = nil, hipCm: Double? = nil,
         bodyType: BodyType? = nil, skinTone: SkinTone? = nil) {
        self.photoPath = photoPath
        self.heightCm = heightCm
        self.weightKg = weightKg
        self.bustCm = bustCm
        self.waistCm = waistCm
        self.hipCm = hipCm
        self.bodyTypeRaw = bodyType?.rawValue
        self.skinToneRaw = skinTone?.rawValue
        self.updatedAt = .now
    }

    /// Whether the current photo may be sent for a try-on.
    var photoUsable: Bool { photoCheck == "passed" || photoCheck == "overridden" }

    var undertone: Undertone? {
        get { undertoneRaw.flatMap(Undertone.init(rawValue:)) }
        set { undertoneRaw = newValue?.rawValue }
    }

    var bodyType: BodyType? {
        get { bodyTypeRaw.flatMap(BodyType.init(rawValue:)) }
        set { bodyTypeRaw = newValue?.rawValue }
    }

    var skinTone: SkinTone? {
        get { skinToneRaw.flatMap(SkinTone.init(rawValue:)) }
        set { skinToneRaw = newValue?.rawValue }
    }
}
