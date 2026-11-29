import SwiftUI
import SwiftData

struct TryOnView: View {
    var onProfile: () -> Void
    @State private var showAdd = false

    @Environment(\.modelContext) private var context
    @Query private var profiles: [Profile]
    @Query(sort: \Garment.createdAt, order: .reverse) private var garments: [Garment]

    @State private var selectedID: PersistentIdentifier?
    @State private var task: Task<Void, Never>?
    @State private var startedAt: Date?
    @State private var shownResult: TryOn?
    @State private var errorMessage: String?

    private var profile: Profile? { profiles.first }
    private var selected: Garment? {
        garments.first { $0.persistentModelID == selectedID } ?? garments.first
    }

    var body: some View {
            Group {
                if profile?.photoPath == nil {
                    ContentUnavailableView {
                        Label("Önce profilini oluştur", systemImage: "person.crop.circle.badge.plus")
                    } description: {
                        Text("Kıyafetleri üzerinde görebilmek için tam boy bir fotoğrafın gerekiyor.")
                    } actions: {
                        Button("Profile git") { onProfile() }.buttonStyle(.borderedProminent)
                    }
                } else if profile?.photoCheck == "failed" {
                    ContentUnavailableView {
                        Label("Profil fotoğrafı uygun değil", systemImage: "person.fill.questionmark")
                    } description: {
                        Text(PersonCheck.warning)
                    } actions: {
                        Button("Profile git") { onProfile() }.buttonStyle(.borderedProminent)
                    }
                } else if garments.isEmpty {
                    ContentUnavailableView {
                        Label("Gardırobun boş", systemImage: "hanger")
                    } description: {
                        Text("Denemek için bir kıyafet fotoğrafı ekle.")
                    } actions: {
                        Button("Kıyafet ekle") { showAdd = true }.buttonStyle(.borderedProminent)
                    }
                } else if let profile, let selected {
                    content(profile: profile, garment: selected)
                }
            }
            .navigationTitle("Dene")
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button { showAdd = true } label: { Label("Kıyafet ekle", systemImage: "plus") }
                }
            }
            .sheet(isPresented: $showAdd) { AddGarmentSheet() }
        .task(id: profile?.photoPath) { await checkLegacyPhoto() }
        .overlay {
            if let startedAt { GeneratingOverlay(startedAt: startedAt) { cancel() } }
        }
        .fullScreenCover(item: $shownResult) { tryOn in
            TryOnResultView(tryOn: tryOn)
        }
        .alert("Deneme yapılamadı", isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })) {
            Button("Tamam", role: .cancel) {}
        } message: {
            Text(errorMessage ?? "")
        }
    }

    @ViewBuilder
    private func content(profile: Profile, garment: Garment) -> some View {
        let existing = TryOnService.existing(for: garment, profile: profile)
        VStack(spacing: 16) {
            HStack(spacing: 12) {
                Color(.secondarySystemBackground)
                    .overlay { StoredImage(path: profile.photoPath, contentMode: .fit) }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .clipShape(RoundedRectangle(cornerRadius: 14))
                Image(systemName: "plus").foregroundStyle(.secondary)
                Color(.secondarySystemBackground)
                    .overlay { StoredImage(path: garment.imagePath, contentMode: .fit) }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .clipShape(RoundedRectangle(cornerRadius: 14))
            }
            .frame(maxHeight: .infinity)
            .padding(.horizontal)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(garments) { g in
                        Button { selectedID = g.persistentModelID } label: {
                            Color(.secondarySystemBackground)
                                .overlay { StoredImage(path: g.imagePath, contentMode: .fit) }
                                .frame(width: 70, height: 90)
                                .clipShape(RoundedRectangle(cornerRadius: 10))
                                .overlay {
                                    RoundedRectangle(cornerRadius: 10)
                                        .stroke(g.persistentModelID == garment.persistentModelID ? Color.accentColor : .clear, lineWidth: 3)
                                }
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal)
                .padding(.vertical, 2)
            }

            VStack(spacing: 8) {
                if let existing {
                    Button { shownResult = existing } label: {
                        Text("Sonucu göster").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    Button("Yeniden üret") { start(garment: garment, profile: profile) }
                    Text("Bu kıyafeti bu fotoğrafla daha önce denedin.")
                        .font(.footnote).foregroundStyle(.secondary)
                } else {
                    Button { start(garment: garment, profile: profile) } label: {
                        Label("Dene", systemImage: "sparkles").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    Text("\(garment.garmentType.displayName)\(garment.note.isEmpty ? "" : " · \(garment.note)")")
                        .font(.footnote).foregroundStyle(.secondary).lineLimit(1)
                }
            }
            .padding(.horizontal)
            .padding(.bottom)
        }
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

    private func start(garment: Garment, profile: Profile) {
        guard profile.photoUsable else {
            errorMessage = PersonCheck.warning
            return
        }
        startedAt = .now
        task = Task {
            defer { startedAt = nil; task = nil }
            do {
                shownResult = try await TryOnService.generate(garment: garment, profile: profile, context: context)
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
}
