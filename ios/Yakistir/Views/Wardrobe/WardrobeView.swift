import SwiftUI
import SwiftData
import PhotosUI

/// "Dolabım": the clothes she owns. Adding a photo removes its background and tags it once.
struct WardrobeView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.theme) private var theme
    @Query(sort: \WardrobeItem.createdAt, order: .reverse) private var items: [WardrobeItem]
    @State private var filter: Zone?
    @State private var pickerItems: [PhotosPickerItem] = []
    @State private var showGallery = false
    @State private var showCamera = false
    @State private var adding = 0
    @State private var selected: WardrobeItem?

    private var shown: [WardrobeItem] {
        guard let filter else { return items }
        return items.filter { $0.isTagged && $0.type.zone == filter }
    }

    private var pendingCount: Int { items.filter { $0.tagStatus == "pending" }.count }
    private var failedCount: Int { items.filter { $0.tagStatus == "failed" }.count }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        Chip(title: "Tümü (\(items.count))", selected: filter == nil) { filter = nil }
                        ForEach(Zone.allCases) { zone in
                            Chip(title: zone.displayName, selected: filter == zone) { filter = zone }
                        }
                    }
                }

                if adding > 0 || pendingCount > 0 {
                    Label(adding > 0 ? "\(adding) fotoğraf hazırlanıyor…" : "\(pendingCount) parça etiketleniyor…", systemImage: "hourglass")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                if failedCount > 0 {
                    Button {
                        Task { await WardrobeService.tagPending(context: context, retryFailed: true) }
                    } label: {
                        Label("\(failedCount) parça etiketlenemedi. Tekrar dene", systemImage: "arrow.clockwise")
                            .font(.footnote)
                    }
                }

                if items.isEmpty {
                    empty
                } else {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 104), spacing: 10)], spacing: 10) {
                        ForEach(shown) { item in
                            Button { selected = item } label: { cell(item) }
                                .buttonStyle(.plain)
                                .contextMenu {
                                    Button(role: .destructive) { WardrobeService.delete(item, context: context) } label: {
                                        Label("Sil", systemImage: "trash")
                                    }
                                }
                        }
                    }
                }

                Label(PrivacyText.wardrobe, systemImage: "lock.fill")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .padding(.top, 8)
            }
            .padding()
        }
        .navigationTitle("Dolabım")
        .themedScreen()
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button { showGallery = true } label: { Label("Galeriden seç", systemImage: "photo.on.rectangle") }
                    Button { showCamera = true } label: { Label("Fotoğraf çek", systemImage: "camera") }
                        .disabled(!CameraPicker.isAvailable)
                } label: {
                    Image(systemName: "plus.circle.fill").font(.title3)
                }
                .accessibilityLabel("Parça ekle")
            }
        }
        .photosPicker(isPresented: $showGallery, selection: $pickerItems, maxSelectionCount: 30, matching: .images)
        .fullScreenCover(isPresented: $showCamera) {
            CameraPicker { image in Task { await add([image]) } }.ignoresSafeArea()
        }
        .onChange(of: pickerItems) { _, picked in
            guard !picked.isEmpty else { return }
            pickerItems = []
            Task {
                adding = picked.count
                var images: [UIImage] = []
                for p in picked {
                    if let data = try? await p.loadTransferable(type: Data.self), let image = UIImage(data: data) { images.append(image) }
                }
                await add(images)
            }
        }
        .sheet(item: $selected) { item in
            NavigationStack { WardrobeItemView(item: item) }.themed(theme)
        }
        .task { await WardrobeService.tagPending(context: context) }
    }

    private func add(_ images: [UIImage]) async {
        adding = images.count
        for image in images {
            await WardrobeService.add(image, context: context)
            adding -= 1
        }
        adding = 0
        await WardrobeService.tagPending(context: context)
    }

    private var empty: some View {
        VStack(spacing: 12) {
            Image(systemName: "hanger").font(.system(size: 44)).foregroundStyle(.secondary)
            Text("Dolabın boş").font(.headline)
            Text("Kıyafetlerinin fotoğraflarını ekle. Her birini düz bir zemine ya da askıya koyup çekmen yeterli; arka planı ben silerim.")
                .font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
            Button { showGallery = true } label: { Label("Galeriden ekle", systemImage: "photo.on.rectangle") }
                .buttonStyle(.primary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 40)
    }

    private func cell(_ item: WardrobeItem) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Color.white
                .overlay { StoredImage(path: item.imagePath, contentMode: .fit).padding(6) }
                .aspectRatio(0.8, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: 12))
                .overlay(alignment: .topTrailing) {
                    if item.tagStatus == "pending" {
                        ProgressView().padding(6)
                    } else if item.tagStatus == "failed" {
                        Image(systemName: "exclamationmark.circle.fill").foregroundStyle(.orange).padding(6)
                    }
                }
            Text(item.isTagged ? item.title : (item.tagStatus == "failed" ? "Etiketlenemedi" : "Etiketleniyor"))
                .font(.caption)
                .lineLimit(2)
                .foregroundStyle(.secondary)
        }
    }
}
