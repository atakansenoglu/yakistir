import Foundation
import SwiftData
import UIKit

/// Adds wardrobe items and tags them through the server, a few at a time.
@MainActor
enum WardrobeService {
    /// Cleans a picked photo (background removed, ≤ 768 px, no metadata) and stores it as a pending item.
    @discardableResult
    static func add(_ picked: UIImage, context: ModelContext) async -> WardrobeItem? {
        let working = ImageProcessing.normalized(picked, maxSide: 1600)
        let cleaned = await ImageProcessing.cutout(working) ?? working
        let final = ImageProcessing.normalized(cleaned, maxSide: 768)
        guard let path = try? ImageStore.shared.save(final, in: .wardrobe, quality: 0.85) else { return nil }
        let item = WardrobeItem(imagePath: path)
        context.insert(item)
        try? context.save()
        return item
    }

    private static var running = false

    /// Tags every item that is still pending (or failed, when `retryFailed`). Safe to call repeatedly.
    static func tagPending(context: ModelContext, retryFailed: Bool = false) async {
        guard !running else { return }
        running = true
        defer { running = false }
        var attempted = Set<String>()
        while true {
            let all = (try? context.fetch(FetchDescriptor<WardrobeItem>(sortBy: [SortDescriptor(\.createdAt)]))) ?? []
            let batch = all.filter {
                !attempted.contains($0.itemID) && ($0.tagStatus == "pending" || (retryFailed && $0.tagStatus == "failed"))
            }.prefix(3)
            if batch.isEmpty { return }
            batch.forEach { attempted.insert($0.itemID) }
            await withTaskGroup(of: Void.self) { group in
                for item in batch {
                    let path = item.imagePath
                    group.addTask { @MainActor in
                        guard let data = try? Data(contentsOf: ImageStore.shared.url(for: path)) else {
                            item.tagStatus = "failed"
                            return
                        }
                        do {
                            item.apply(try await WardrobeAPI.tag(jpeg: data))
                        } catch is CancellationError {
                            return
                        } catch {
                            item.tagStatus = "failed"
                        }
                    }
                }
            }
            try? context.save()
            if Task.isCancelled { return }
        }
    }

    static func delete(_ item: WardrobeItem, context: ModelContext) {
        ImageStore.shared.delete(item.imagePath)
        context.delete(item)
        try? context.save()
    }
}
