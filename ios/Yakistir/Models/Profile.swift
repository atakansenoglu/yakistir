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

    var bodyType: BodyType? {
        get { bodyTypeRaw.flatMap(BodyType.init(rawValue:)) }
        set { bodyTypeRaw = newValue?.rawValue }
    }

    var skinTone: SkinTone? {
        get { skinToneRaw.flatMap(SkinTone.init(rawValue:)) }
        set { skinToneRaw = newValue?.rawValue }
    }
}
