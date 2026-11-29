import SwiftUI
import SwiftData
import PhotosUI

/// Source → crop → details flow for adding a garment.
struct AddGarmentSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context

    /// Upright working copy (≤ 2048 px) of the picked image.
    @State private var image: UIImage?
    @State private var cropped: UIImage?
    @State private var showGallery = false
    @State private var showScreenshots = false
    @State private var showCamera = false
    @State private var pickerItem: PhotosPickerItem?
    @State private var isLoading = false

    var body: some View {
        NavigationStack {
            Group {
                if let cropped {
                    GarmentDetailsStep(image: cropped, onSave: save)
                        .toolbar {
                            ToolbarItem(placement: .topBarLeading) {
                                Button("Geri") { self.cropped = nil }
                            }
                        }
                } else if let image {
                    CropStep(image: image) { rect in
                        cropped = ImageProcessing.crop(image, to: rect)
                    }
                    .toolbar {
                        ToolbarItem(placement: .topBarLeading) {
                            Button("Geri") { self.image = nil }
                        }
                    }
                } else {
                    SourceStep(onCamera: { showCamera = true },
                               onGallery: { showGallery = true },
                               onScreenshots: { showScreenshots = true },
                               onPaste: use)
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("Vazgeç") { dismiss() }
                        }
                    }
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .overlay { if isLoading { ProgressView() } }
        }
        // Pickers live here, not inside SourceStep, so swapping steps never tears down their presenter.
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
                if let data = try? await item.loadTransferable(type: Data.self), let picked = UIImage(data: data) {
                    use(picked)
                }
            }
        }
        .interactiveDismissDisabled(image != nil)
    }

    private func use(_ picked: UIImage) {
        image = ImageProcessing.normalized(picked, maxSide: 2048)
    }

    private func save(type: GarmentType, note: String) {
        guard let cropped else { return }
        let final = ImageProcessing.normalized(cropped, maxSide: 1024)
        guard let path = try? ImageStore.shared.save(final, in: .garments, quality: 0.9) else { return }
        context.insert(Garment(imagePath: path, garmentType: type, note: note))
        dismiss()
    }
}

// MARK: - Source

private struct SourceStep: View {
    var onCamera: () -> Void
    var onGallery: () -> Void
    var onScreenshots: () -> Void
    var onPaste: (UIImage) -> Void

    @State private var hasPasteImage = UIPasteboard.general.hasImages

    var body: some View {
        List {
            Section {
                Button(action: onCamera) {
                    Label("Kamera", systemImage: "camera")
                }
                .disabled(!CameraPicker.isAvailable)

                Button(action: onGallery) {
                    Label("Galeri", systemImage: "photo.on.rectangle")
                }

                Button(action: onScreenshots) {
                    Label("Son ekran görüntüleri", systemImage: "camera.viewfinder")
                }

                Button {
                    if let image = UIPasteboard.general.image { onPaste(image) }
                } label: {
                    Label("Panodan yapıştır", systemImage: "doc.on.clipboard")
                }
                .disabled(!hasPasteImage)
            } footer: {
                Text("Mağaza sitesinden ekran görüntüsü alabilir ya da ürün fotoğrafını kopyalayıp yapıştırabilirsin.")
            }
        }
        .navigationTitle("Kıyafet ekle")
        .onReceive(NotificationCenter.default.publisher(for: UIPasteboard.changedNotification)) { _ in
            hasPasteImage = UIPasteboard.general.hasImages
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
            hasPasteImage = UIPasteboard.general.hasImages
        }
    }
}

// MARK: - Crop

private struct CropStep: View {
    let image: UIImage
    var onUse: (CGRect) -> Void

    @State private var rect = CGRect(x: 0, y: 0, width: 1, height: 1)
    @State private var detecting = true

    var body: some View {
        VStack(spacing: 12) {
            CropRectEditor(image: image, rect: $rect)
                .padding(.horizontal)
            Text(detecting ? "Kıyafet algılanıyor…" : "Köşeleri sürükleyerek kıyafeti çerçevele")
                .font(.footnote)
                .foregroundStyle(.secondary)
            HStack {
                Button("Tüm fotoğraf") { rect = CGRect(x: 0, y: 0, width: 1, height: 1) }
                    .buttonStyle(.bordered)
                Spacer()
                Button("Devam") { onUse(rect) }
                    .buttonStyle(.borderedProminent)
            }
            .padding(.horizontal)
            .padding(.bottom)
        }
        .navigationTitle("Kırp")
        .task {
            if let proposal = await ImageProcessing.subjectRect(in: image) {
                withAnimation { rect = proposal }
            }
            detecting = false
        }
    }
}

/// Image with a draggable / resizable crop rectangle. `rect` is normalized, origin top-left.
struct CropRectEditor: View {
    let image: UIImage
    @Binding var rect: CGRect
    @State private var startRect: CGRect?

    private enum Handle: CaseIterable { case move, topLeft, topRight, bottomLeft, bottomRight }
    private let minSize: CGFloat = 0.08

    var body: some View {
        GeometryReader { geo in
            let fit = fittedSize(image.size, in: geo.size)
            let origin = CGPoint(x: (geo.size.width - fit.width) / 2, y: (geo.size.height - fit.height) / 2)
            let frame = CGRect(x: origin.x + rect.minX * fit.width, y: origin.y + rect.minY * fit.height,
                               width: rect.width * fit.width, height: rect.height * fit.height)
            ZStack(alignment: .topLeading) {
                Image(uiImage: image)
                    .resizable()
                    .frame(width: fit.width, height: fit.height)
                    .offset(x: origin.x, y: origin.y)

                Path { p in
                    p.addRect(CGRect(origin: origin, size: fit))
                    p.addRect(frame)
                }
                .fill(Color.black.opacity(0.55), style: FillStyle(eoFill: true))
                .allowsHitTesting(false)

                Color.clear
                    .contentShape(Rectangle())
                    .overlay { Rectangle().stroke(.white, lineWidth: 2) }
                    .frame(width: frame.width, height: frame.height)
                    .offset(x: frame.minX, y: frame.minY)
                    .gesture(drag(.move, fit: fit))

                ForEach([Handle.topLeft, .topRight, .bottomLeft, .bottomRight], id: \.self) { handle in
                    Circle()
                        .fill(.white)
                        .frame(width: 22, height: 22)
                        .shadow(radius: 2)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                        .position(point(for: handle, in: frame))
                        .gesture(drag(handle, fit: fit))
                }
            }
        }
    }

    private func fittedSize(_ size: CGSize, in bounds: CGSize) -> CGSize {
        guard size.width > 0, size.height > 0 else { return bounds }
        let scale = min(bounds.width / size.width, bounds.height / size.height)
        return CGSize(width: size.width * scale, height: size.height * scale)
    }

    private func point(for handle: Handle, in frame: CGRect) -> CGPoint {
        switch handle {
        case .topLeft: CGPoint(x: frame.minX, y: frame.minY)
        case .topRight: CGPoint(x: frame.maxX, y: frame.minY)
        case .bottomLeft: CGPoint(x: frame.minX, y: frame.maxY)
        case .bottomRight, .move: CGPoint(x: frame.maxX, y: frame.maxY)
        }
    }

    private func drag(_ handle: Handle, fit: CGSize) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                let start = startRect ?? rect
                if startRect == nil { startRect = rect }
                let dx = value.translation.width / max(fit.width, 1)
                let dy = value.translation.height / max(fit.height, 1)
                rect = adjusted(start, handle, dx, dy)
            }
            .onEnded { _ in startRect = nil }
    }

    private func adjusted(_ s: CGRect, _ handle: Handle, _ dx: CGFloat, _ dy: CGFloat) -> CGRect {
        switch handle {
        case .move: CropMath.moved(s, dx: dx, dy: dy)
        case .topLeft: CropMath.resized(s, corner: .topLeft, dx: dx, dy: dy, minSize: minSize)
        case .topRight: CropMath.resized(s, corner: .topRight, dx: dx, dy: dy, minSize: minSize)
        case .bottomLeft: CropMath.resized(s, corner: .bottomLeft, dx: dx, dy: dy, minSize: minSize)
        case .bottomRight: CropMath.resized(s, corner: .bottomRight, dx: dx, dy: dy, minSize: minSize)
        }
    }
}

/// Pure geometry for the crop rectangle (normalized 0…1, origin top-left).
enum CropMath {
    enum Corner { case topLeft, topRight, bottomLeft, bottomRight }

    static func moved(_ s: CGRect, dx: CGFloat, dy: CGFloat) -> CGRect {
        let x = min(max(s.minX + dx, 0), 1 - s.width)
        let y = min(max(s.minY + dy, 0), 1 - s.height)
        return CGRect(x: x, y: y, width: s.width, height: s.height)
    }

    static func resized(_ s: CGRect, corner: Corner, dx: CGFloat, dy: CGFloat, minSize: CGFloat) -> CGRect {
        var minX = s.minX, minY = s.minY, maxX = s.maxX, maxY = s.maxY
        switch corner {
        case .topLeft: minX += dx; minY += dy
        case .topRight: maxX += dx; minY += dy
        case .bottomLeft: minX += dx; maxY += dy
        case .bottomRight: maxX += dx; maxY += dy
        }
        // Clamp only the dragged edges, against the fixed ones, so the opposite corner never moves.
        let movesLeft = corner == .topLeft || corner == .bottomLeft
        let movesTop = corner == .topLeft || corner == .topRight
        if movesLeft { minX = min(max(minX, 0), maxX - minSize) } else { maxX = max(min(maxX, 1), minX + minSize) }
        if movesTop { minY = min(max(minY, 0), maxY - minSize) } else { maxY = max(min(maxY, 1), minY + minSize) }
        return CGRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY)
    }
}

// MARK: - Details

private struct GarmentDetailsStep: View {
    let image: UIImage
    var onSave: (GarmentType, String) -> Void

    @State private var type: GarmentType?
    @State private var note = ""
    private let noteLimit = 80

    var body: some View {
        Form {
            Section {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .frame(maxHeight: 240)
                    .frame(maxWidth: .infinity)
            }
            Section("Tür") {
                Picker("Kıyafet türü", selection: $type) {
                    Text("Seç").tag(GarmentType?.none)
                    ForEach(GarmentType.allCases) { Text($0.displayName).tag(Optional($0)) }
                }
            }
            Section {
                TextField("örn. bej trençkot", text: $note)
                    .onChange(of: note) { _, newValue in
                        if newValue.count > noteLimit { note = String(newValue.prefix(noteLimit)) }
                    }
            } header: {
                Text("Not (isteğe bağlı)")
            } footer: {
                Text("\(note.count)/\(noteLimit) · Fotoğrafta birden fazla parça varsa hangisi olduğunu yaz.")
            }
        }
        .navigationTitle("Ayrıntılar")
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Kaydet") {
                    if let type { onSave(type, note.trimmingCharacters(in: .whitespacesAndNewlines)) }
                }
                .disabled(type == nil)
            }
        }
    }
}
