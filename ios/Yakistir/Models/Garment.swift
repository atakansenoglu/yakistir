import Foundation
import SwiftData

@Model
final class Garment {
    /// Path relative to ImageStore's root directory.
    var imagePath: String
    var garmentTypeRaw: String
    var note: String
    var createdAt: Date

    @Relationship(deleteRule: .cascade, inverse: \TryOn.garment)
    var tryOns: [TryOn] = []

    init(imagePath: String, garmentType: GarmentType, note: String = "", createdAt: Date = .now) {
        self.imagePath = imagePath
        self.garmentTypeRaw = garmentType.rawValue
        self.note = note
        self.createdAt = createdAt
    }

    var garmentType: GarmentType {
        get { GarmentType(rawValue: garmentTypeRaw) ?? .tshirt }
        set { garmentTypeRaw = newValue.rawValue }
    }
}
