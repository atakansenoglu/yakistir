import Foundation
import SwiftData
import UIKit

/// Runs a try-on against the backend and stores the result locally.
@MainActor
enum TryOnService {
    enum ServiceError: LocalizedError {
        case missingProfilePhoto, missingGarmentImage, badImage, photoNotUsable
        var errorDescription: String? {
            switch self {
            case .missingProfilePhoto: "Profil fotoğrafı bulunamadı. Profil sekmesinden yeniden ekle."
            case .missingGarmentImage: "Kıyafet fotoğrafı bulunamadı."
            case .badImage: "Sunucudan gelen görsel açılamadı, tekrar dene."
            case .photoNotUsable: PersonCheck.warning
            }
        }
    }

    static func generate(garment: Garment, profile: Profile, context: ModelContext) async throws -> TryOn {
        guard profile.photoUsable else { throw ServiceError.photoNotUsable }
        // Keep running for a while if the user leaves the app or locks the phone mid-request.
        var taskID = UIBackgroundTaskIdentifier.invalid
        taskID = UIApplication.shared.beginBackgroundTask(withName: "tryon") {
            UIApplication.shared.endBackgroundTask(taskID)
            taskID = .invalid
        }
        defer { if taskID != .invalid { UIApplication.shared.endBackgroundTask(taskID) } }
        guard let photoPath = profile.photoPath,
              let person = try? Data(contentsOf: ImageStore.shared.url(for: photoPath)) else {
            throw ServiceError.missingProfilePhoto
        }
        guard let garmentData = try? Data(contentsOf: ImageStore.shared.url(for: garment.imagePath)) else {
            throw ServiceError.missingGarmentImage
        }

        let response = try await TryOnAPI.tryOn(.init(
            person: person, garment: garmentData, garmentType: garment.garmentType, garmentNote: garment.note,
            heightCm: profile.heightCm, weightKg: profile.weightKg,
            bustCm: profile.bustCm, waistCm: profile.waistCm, hipCm: profile.hipCm,
            bodyType: profile.bodyType, skinTone: profile.skinTone))
        try Task.checkCancellation()

        guard let image = UIImage(data: response.imageData) else { throw ServiceError.badImage }
        let path = try ImageStore.shared.save(image, in: .results, quality: 0.92)
        let tryOn = TryOn(garment: garment, resultImagePath: path, profilePhotoPath: photoPath,
                          model: response.model, durationMs: response.durationMs,
                          thinkingLevel: response.thinkingLevel,
                          estimatedTry: response.usage?.estimatedTry, estimatedUsd: response.usage?.estimatedUsd)
        context.insert(tryOn)
        try? context.save()
        return tryOn
    }

    /// Most recent result for this garment made with the profile's current photo, if any.
    static func existing(for garment: Garment, profile: Profile) -> TryOn? {
        garment.tryOns
            .filter { $0.profilePhotoPath == profile.photoPath && $0.profilePhotoPath != nil }
            .max { $0.createdAt < $1.createdAt }
    }

    static func delete(_ tryOn: TryOn, context: ModelContext) {
        ImageStore.shared.delete(tryOn.resultImagePath)
        let photo = tryOn.profilePhotoPath
        context.delete(tryOn)
        try? context.save()
        if let photo { deletePhotoIfUnused(photo, context: context) }
    }

    /// Deletes a garment, its image and its results.
    static func deleteGarment(_ garment: Garment, context: ModelContext) {
        let results = garment.tryOns
        for t in results { ImageStore.shared.delete(t.resultImagePath) }
        let photos = Set(results.compactMap(\.profilePhotoPath))
        ImageStore.shared.delete(garment.imagePath)
        context.delete(garment)
        try? context.save()
        for photo in photos { deletePhotoIfUnused(photo, context: context) }
    }

    /// Whether any saved result was made from this profile photo.
    static func isPhotoUsed(_ path: String, context: ModelContext) -> Bool {
        let p: String? = path
        let count = (try? context.fetchCount(FetchDescriptor<TryOn>(predicate: #Predicate { $0.profilePhotoPath == p }))) ?? 0
        return count > 0
    }

    /// Removes an old profile photo once neither the profile nor any result refers to it.
    static func deletePhotoIfUnused(_ path: String, context: ModelContext) {
        let current = (try? context.fetch(FetchDescriptor<Profile>()))?.first?.photoPath
        guard path != current, !isPhotoUsed(path, context: context) else { return }
        ImageStore.shared.delete(path)
    }
}
