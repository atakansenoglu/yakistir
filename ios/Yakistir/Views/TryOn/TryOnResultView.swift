import SwiftUI
import SwiftData
import Photos

/// Full-screen result with before/after toggle, regenerate and save to Photos.
struct TryOnResultView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Query private var profiles: [Profile]

    @State private var current: TryOn
    @State private var showBefore = false
    @State private var task: Task<Void, Never>?
    @State private var startedAt: Date?
    @State private var message: String?
    @State private var isError = false

    init(tryOn: TryOn) {
        _current = State(initialValue: tryOn)
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 12) {
                Picker("Görünüm", selection: $showBefore) {
                    Text("Önce").tag(true)
                    Text("Sonra").tag(false)
                }
                .pickerStyle(.segmented)
                .padding(.horizontal)

                StoredImage(path: showBefore ? (current.profilePhotoPath ?? profiles.first?.photoPath) : current.resultImagePath,
                            contentMode: .fit)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                    .padding(.horizontal)
                    .onLongPressGesture(minimumDuration: 0.15, maximumDistance: 30) {} onPressingChanged: { pressing in
                        showBefore = pressing
                    }

                Text(details)
                    .font(.footnote)
                    .foregroundStyle(.secondary)

                HStack {
                    Button {
                        regenerate()
                    } label: {
                        Label("Yeniden üret", systemImage: "arrow.clockwise").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .disabled(current.garment == nil || profiles.first?.photoUsable != true)

                    Button {
                        Task { await saveToPhotos() }
                    } label: {
                        Label("Kaydet", systemImage: "square.and.arrow.down").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.primary)
                }
                .controlSize(.large)
                .padding(.horizontal)
                .padding(.bottom)
            }
            .navigationTitle(current.garment?.garmentType.displayName ?? "Sonuç")
            .themedScreen()
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Kapat") { task?.cancel(); dismiss() }
                }
            }
        }
        .overlay {
            if let startedAt { GeneratingOverlay(startedAt: startedAt) { task?.cancel(); self.startedAt = nil } }
        }
        .alert(isError ? "Deneme yapılamadı" : "Kaydedildi",
               isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
            Button("Tamam", role: .cancel) {}
        } message: {
            Text(message ?? "")
        }
    }

    private var details: String {
        var parts = [current.createdAt.formatted(.dateTime.day().month().hour().minute().locale(Locale(identifier: "tr_TR"))),
                     current.durationText]
        if let cost = current.costText { parts.append(cost) }
        return parts.joined(separator: " · ")
    }

    private func regenerate() {
        guard let garment = current.garment, let profile = profiles.first else { return }
        startedAt = .now
        task = Task {
            defer { startedAt = nil; task = nil }
            do {
                current = try await TryOnService.generate(garment: garment, profile: profile, context: context)
                showBefore = false
            } catch is CancellationError {
            } catch {
                isError = true
                message = error.localizedDescription
            }
        }
    }

    private func saveToPhotos() async {
        let status = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
        guard status == .authorized || status == .limited else {
            isError = true
            message = "Fotoğraflara kaydetmek için izin gerekiyor. Ayarlar > Yakıştır > Fotoğraflar'dan izin verebilirsin."
            return
        }
        let url = ImageStore.shared.url(for: current.resultImagePath)
        do {
            try await PHPhotoLibrary.shared().performChanges {
                PHAssetCreationRequest.forAsset().addResource(with: .photo, fileURL: url, options: nil)
            }
            isError = false
            message = "Sonuç fotoğraflarına kaydedildi."
        } catch {
            isError = true
            message = "Kaydedilemedi: \(error.localizedDescription)"
        }
    }
}
