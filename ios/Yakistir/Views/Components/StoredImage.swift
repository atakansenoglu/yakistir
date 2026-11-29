import SwiftUI

/// Shows an image from ImageStore by its relative path, with a neutral placeholder.
struct StoredImage: View {
    let path: String?
    var contentMode: ContentMode = .fill

    var body: some View {
        if let path, let image = ImageStore.shared.load(path) {
            Image(uiImage: image).resizable().aspectRatio(contentMode: contentMode)
        } else {
            Rectangle().fill(.quaternary)
                .overlay { Image(systemName: "photo").foregroundStyle(.secondary) }
        }
    }
}

