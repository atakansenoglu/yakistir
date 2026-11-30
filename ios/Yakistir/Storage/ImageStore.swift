import Foundation
import UIKit

/// Stores images as JPEGs under Application Support/Images, protected with
/// NSFileProtectionComplete (results: completeUnlessOpen) and excluded from iCloud backup.
/// Models keep the returned relative path, never an absolute one (the container path changes).
struct ImageStore {
    enum Folder: String {
        case profile, garments, results, wardrobe

        /// Results are written while a try-on may finish with the phone locked, so they use
        /// "complete unless open"; everything else is unreadable while the phone is locked.
        var protection: FileProtectionType { self == .results ? .completeUnlessOpen : .complete }
        var writeOption: Data.WritingOptions {
            self == .results ? .completeFileProtectionUnlessOpen : .completeFileProtection
        }
    }

    enum StoreError: Error { case encodingFailed }

    static let shared = ImageStore()

    let root: URL

    init(fileManager: FileManager = .default) {
        let base = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        root = base.appendingPathComponent("Images", isDirectory: true)
    }

    /// Writes the image and returns its path relative to `root`.
    @discardableResult
    func save(_ image: UIImage, in folder: Folder, quality: CGFloat = 0.9) throws -> String {
        guard let data = image.jpegData(compressionQuality: quality) else { throw StoreError.encodingFailed }
        return try save(jpegData: data, in: folder)
    }

    @discardableResult
    func save(jpegData data: Data, in folder: Folder) throws -> String {
        let dir = try directory(for: folder)
        let name = "\(UUID().uuidString).jpg"
        let url = dir.appendingPathComponent(name)
        try data.write(to: url, options: [.atomic, folder.writeOption])
        return "\(folder.rawValue)/\(name)"
    }

    func url(for relativePath: String) -> URL {
        root.appendingPathComponent(relativePath)
    }

    func load(_ relativePath: String) -> UIImage? {
        guard let data = try? Data(contentsOf: url(for: relativePath)) else { return nil }
        return UIImage(data: data)
    }

    func delete(_ relativePath: String) {
        try? FileManager.default.removeItem(at: url(for: relativePath))
    }

    /// Removes every stored image.
    func deleteAll() {
        try? FileManager.default.removeItem(at: root)
    }

    private func directory(for folder: Folder) throws -> URL {
        let fm = FileManager.default
        var dir = root.appendingPathComponent(folder.rawValue, isDirectory: true)
        if !fm.fileExists(atPath: dir.path) {
            try fm.createDirectory(at: dir, withIntermediateDirectories: true,
                                   attributes: [.protectionKey: folder.protection])
            var values = URLResourceValues()
            values.isExcludedFromBackup = true
            try? dir.setResourceValues(values)
        }
        return dir
    }
}
