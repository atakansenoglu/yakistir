import SwiftUI
import SwiftData
import PhotosUI

/// Add a garment and try it on in one go: pick a source (or a recent garment), check the
/// automatic crop, tap a type chip, press "Dene".
struct TryFlowView: View {
    var onProfile: () -> Void
    var onResult: (TryOn) -> Void

    @Environment(\.modelContext) private var context
    @Query private var profiles: [Profile]
    @Query(sort: \Garment.createdAt, order: .reverse) private var garments: [Garment]

    /// The garment being prepared.
    struct Draft {
        /// Upright working copy (≤ 2048 px) for new images; the stored image for existing garments.
        var image: UIImage
        var crop = CGRect(x: 0, y: 0, width: 1, height: 1)
        var preview: UIImage
        var detecting = false
        var existing: Garment?
        var type: GarmentType?
        var note = ""
        var showNote = false
    }

    @State private var draft: Draft?
    @State private var showGallery = false
    @State private var showScreenshots = false
    @State private var showCamera = false
    @State private var pickerItem: PhotosPickerItem?
    @State private var isLoading = false
    @State private var showCropEditor = false
    @State private var task: Task<Void, Never>?
    @State private var startedAt: Date?
    @State private var errorMessage: String?
    @State private var hasPasteImage = UIPasteboard.general.hasImages
    @Environment(\.theme) private var theme

    private var profile: Profile? { profiles.first }

    var body: some View {
        Group {
            if let profile, profile.photoUsable {
                if draft != nil {
                    prepare(profile: profile)
                } else {
                    source
                }
            } else if profile?.photoPath != nil && profile?.photoCheck == nil {
                ProgressView("Profil fotoğrafı kontrol ediliyor…")
            } else {
                ContentUnavailableView {
                    Label("Önce tam boy fotoğrafını ekle", systemImage: "person.crop.rectangle.badge.plus")
                } description: {
                    Text(profile?.photoCheck == "failed"
                         ? PersonCheck.warning
                         : "Kıyafetleri üzerinde görebilmek için önden, tam boy bir fotoğrafın gerekiyor.")
                } actions: {
                    Button("Profil fotoğrafı ekle", action: onProfile).buttonStyle(.primary)
                }
            }
        }
        .navigationTitle(draft == nil ? "Kıyafet dene" : "Hazırla")
        .themedScreen()
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden(draft != nil)
        .toolbar {
            if draft != nil {
                ToolbarItem(placement: .topBarLeading) {
                    Button { draft = nil } label: { Label("Geri", systemImage: "chevron.backward") }
                }
            }
        }
        .task(id: profile?.photoPath) { await checkLegacyPhoto() }
        .photosPicker(isPresented: $showGallery, selection: $pickerItem, matching: .images)
        .photosPicker(isPresented: $showScreenshots, selection: $pickerItem, matching: .screenshots)
        .fullScreenCover(isPresented: $showCamera) {
            CameraPicker { use($0) }.ignoresSafeArea()
        }
        .onChange(of: pickerItem) { _, item in
            guard let item else { return }
            isLoading = true
            Task {
                defer { isLoading = false; pickerItem = nil }
                if let data = try? await item.loadTransferable(type: Data.self), let image = UIImage(data: data) {
                    use(image)
                }
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIPasteboard.changedNotification)) { _ in
            hasPasteImage = UIPasteboard.general.hasImages
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
            hasPasteImage = UIPasteboard.general.hasImages
        }
        .overlay { if isLoading { ProgressView() } }
        .overlay {
            if let startedAt { GeneratingOverlay(startedAt: startedAt) { cancel() } }
        }
        .alert("Deneme yapılamadı", isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })) {
            Button("Tamam", role: .cancel) {}
        } message: {
            Text(errorMessage ?? "")
        }
    }

    // MARK: - Source

    private var source: some View {
        List {
            Section {
                sourceButton("Son ekran görüntüsü", "camera.viewfinder") { showScreenshots = true }
                sourceButton("Kamera", "camera") { showCamera = true }
                    .disabled(!CameraPicker.isAvailable)
                sourceButton("Galeri", "photo.on.rectangle") { showGallery = true }
                sourceButton("Panodan yapıştır", "doc.on.clipboard") {
                    if let image = UIPasteboard.general.image { use(image) }
                }
                .disabled(!hasPasteImage)
            } footer: {
                Text("Mağazadaki ürünün ekran görüntüsünü alman yeterli.")
            }
            .listRowBackground(theme.surface)

            if !garments.isEmpty {
                Section("Son kıyafetler") {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 10) {
                            ForEach(garments.prefix(20)) { garment in
                                Button { reuse(garment) } label: {
                                    theme.background
                                        .overlay { StoredImage(path: garment.imagePath, contentMode: .fit) }
                                        .frame(width: 76, height: 100)
                                        .clipShape(RoundedRectangle(cornerRadius: 12))
                                }
                                .buttonStyle(.plain)
                                .contextMenu {
                                    Button(role: .destructive) {
                                        TryOnService.deleteGarment(garment, context: context)
                                    } label: {
                                        Label("Sil", systemImage: "trash")
                                    }
                                }
                            }
                        }
                        .padding(.vertical, 4)
                    }
                    .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
                }
                .listRowBackground(theme.surface)
            }
        }
    }

    private func sourceButton(_ title: String, _ symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: symbol)
        }
    }

    // MARK: - Prepare

    @ViewBuilder
    private func prepare(profile: Profile) -> some View {
        if let d = draft {
            ScrollView {
                VStack(spacing: 18) {
                    theme.surface
                        .overlay { Image(uiImage: d.preview).resizable().scaledToFit() }
                        .frame(height: 300)
                        .clipShape(RoundedRectangle(cornerRadius: 18))
                        .overlay {
                            if d.detecting {
                                ProgressView("Kıyafet algılanıyor…")
                                    .padding(12)
                                    .background(theme.background, in: RoundedRectangle(cornerRadius: 12))
                            }
                        }
                        .overlay(alignment: .bottomTrailing) {
                            if d.existing == nil && !d.detecting {
                                Button { showCropEditor = true } label: {
                                    Label("Düzelt", systemImage: "crop")
                                        .font(.footnote.weight(.semibold))
                                }
                                .buttonStyle(.bordered)
                                .padding(10)
                            }
                        }

                    VStack(alignment: .leading, spacing: 10) {
                        Text("Bu ne?").font(.headline)
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 100), spacing: 8)], spacing: 8) {
                            ForEach(GarmentType.allCases) { type in
                                chip(type, selected: d.type == type)
                            }
                        }
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        if d.showNote {
                            TextField("örn. bej trençkot", text: noteBinding)
                                .textFieldStyle(.roundedBorder)
                            Text("Fotoğraftaki hangi parçayı denemek istediğini yaz (\(d.note.count)/80).")
                                .font(.caption).foregroundStyle(.secondary)
                        } else {
                            Button("Görselde birden çok parça mı var?") { draft?.showNote = true }
                                .font(.footnote)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)

                    Button { start(profile: profile) } label: {
                        Label("Dene", systemImage: "sparkles").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.primary)
                    .disabled(d.type == nil || d.detecting)
                }
                .padding()
            }
            .sheet(isPresented: $showCropEditor) { cropSheet }
        }
    }

    private func chip(_ type: GarmentType, selected: Bool) -> some View {
        Button { draft?.type = type } label: {
            Text(type.displayName)
                .font(.subheadline.weight(selected ? .semibold : .regular))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
                .background(
                    Capsule().fill(selected ? theme.accent.opacity(0.35) : theme.surface)
                )
                .overlay(Capsule().stroke(selected ? theme.accent : .clear, lineWidth: 1.5))
        }
        .buttonStyle(.plain)
    }

    private var noteBinding: Binding<String> {
        Binding(get: { draft?.note ?? "" }, set: { draft?.note = String($0.prefix(80)) })
    }

    private var cropSheet: some View {
        NavigationStack {
            VStack {
                if let d = draft {
                    CropRectEditor(image: d.image, rect: Binding(
                        get: { draft?.crop ?? d.crop },
                        set: { draft?.crop = $0 }))
                    .padding()
                }
                Button("Tüm fotoğraf") { draft?.crop = CGRect(x: 0, y: 0, width: 1, height: 1) }
                    .buttonStyle(.bordered)
                    .padding(.bottom)
            }
            .navigationTitle("Kırp")
            .themedScreen()
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Tamam") {
                        updatePreview()
                        showCropEditor = false
                    }
                }
            }
        }
        .interactiveDismissDisabled()
    }

    // MARK: - Actions

    private func use(_ picked: UIImage) {
        let working = ImageProcessing.normalized(picked, maxSide: 2048)
        draft = Draft(image: working, preview: working, detecting: true)
        Task {
            let proposal = await ImageProcessing.subjectRect(in: working)
            guard draft?.image === working else { return }
            if let proposal { draft?.crop = proposal }
            draft?.detecting = false
            updatePreview()
        }
    }

    private func reuse(_ garment: Garment) {
        guard let image = ImageStore.shared.load(garment.imagePath) else { return }
        draft = Draft(image: image, preview: image, existing: garment, type: garment.garmentType,
                      note: garment.note, showNote: !garment.note.isEmpty)
    }

    private func updatePreview() {
        guard let d = draft else { return }
        draft?.preview = d.existing == nil ? ImageProcessing.crop(d.image, to: d.crop) : d.image
    }

    private func start(profile: Profile) {
        guard let d = draft, let type = d.type else { return }
        let note = d.note.trimmingCharacters(in: .whitespacesAndNewlines)

        // Save (or update) the garment first, so it is kept even if the try-on fails.
        let garment: Garment
        if let existing = d.existing {
            let unchanged = existing.garmentType == type && existing.note == note
            if unchanged, let previous = TryOnService.existing(for: existing, profile: profile) {
                onResult(previous)   // same garment + same photo: reuse, don't pay again
                return
            }
            existing.garmentType = type
            existing.note = note
            garment = existing
        } else {
            let final = ImageProcessing.normalized(d.preview, maxSide: 1024)
            guard let path = try? ImageStore.shared.save(final, in: .garments, quality: 0.9) else {
                errorMessage = "Kıyafet fotoğrafı kaydedilemedi."
                return
            }
            garment = Garment(imagePath: path, garmentType: type, note: note)
            context.insert(garment)
            draft?.existing = garment
        }
        try? context.save()

        startedAt = .now
        task = Task {
            defer { startedAt = nil; task = nil }
            do {
                let result = try await TryOnService.generate(garment: garment, profile: profile, context: context)
                draft = nil
                onResult(result)
            } catch is CancellationError {
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }

    private func cancel() {
        task?.cancel()
        startedAt = nil
    }

    /// Photos saved before the person check existed get checked once here.
    private func checkLegacyPhoto() async {
        guard let profile, profile.photoCheck == nil, let path = profile.photoPath,
              let image = ImageStore.shared.load(path) else { return }
        switch await PersonCheck.check(image) {
        case .passed, .unavailable: profile.photoCheck = "passed"
        case .noPerson, .notFullBody: profile.photoCheck = "failed"
        }
    }
}
