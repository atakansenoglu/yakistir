import SwiftUI
import SwiftData
import PhotosUI

struct ProfileView: View {
    @Environment(\.modelContext) private var context
    @Query private var profiles: [Profile]

    var body: some View {
        NavigationStack {
            Group {
                if let profile = profiles.first {
                    ProfileForm(profile: profile)
                } else {
                    ProgressView()
                }
            }
            .navigationTitle("Profil")
        }
        .task {
            if profiles.isEmpty { context.insert(Profile()) }
        }
    }
}

private struct ProfileForm: View {
    @Bindable var profile: Profile
    @State private var pickerItem: PhotosPickerItem?
    @State private var showCamera = false
    @State private var isLoadingPhoto = false
    @FocusState private var keyboardFocused: Bool

    var body: some View {
        Form {
            Section {
                photo
                    .frame(maxWidth: .infinity)
                    .listRowInsets(EdgeInsets())
                HStack {
                    PhotosPicker(selection: $pickerItem, matching: .images) {
                        Label("Galeriden seç", systemImage: "photo.on.rectangle")
                    }
                    Spacer()
                    Button {
                        showCamera = true
                    } label: {
                        Label("Fotoğraf çek", systemImage: "camera")
                    }
                    .disabled(!CameraPicker.isAvailable)
                }
                .buttonStyle(.borderless)
            } header: {
                Text("Tam boy fotoğraf")
            } footer: {
                Text("Düz arka plan, tam boy, önden, iyi ışık. Fotoğraf yalnızca bu telefonda saklanır.")
            }

            Section("Ölçüler") {
                NumberField(title: "Boy", unit: "cm", value: $profile.heightCm)
                NumberField(title: "Kilo", unit: "kg", value: $profile.weightKg)
            }
            .focused($keyboardFocused)

            Section {
                NumberField(title: "Göğüs", unit: "cm", value: $profile.bustCm)
                NumberField(title: "Bel", unit: "cm", value: $profile.waistCm)
                NumberField(title: "Kalça", unit: "cm", value: $profile.hipCm)
            } header: {
                Text("İsteğe bağlı ölçüler")
            }
            .focused($keyboardFocused)

            Section("Görünüm") {
                Picker("Vücut tipi", selection: $profile.bodyType) {
                    Text("Seçilmedi").tag(BodyType?.none)
                    ForEach(BodyType.allCases) { Text($0.displayName).tag(Optional($0)) }
                }
                Picker("Ten rengi", selection: $profile.skinTone) {
                    Text("Seçilmedi").tag(SkinTone?.none)
                    ForEach(SkinTone.allCases) { Text($0.displayName).tag(Optional($0)) }
                }
            }
        }
        .scrollDismissesKeyboard(.interactively)
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Bitti") { keyboardFocused = false }
            }
        }
        .fullScreenCover(isPresented: $showCamera) {
            CameraPicker { setPhoto($0) }.ignoresSafeArea()
        }
        .onChange(of: pickerItem) { _, item in
            guard let item else { return }
            isLoadingPhoto = true
            Task {
                defer { isLoadingPhoto = false; pickerItem = nil }
                if let data = try? await item.loadTransferable(type: Data.self), let image = UIImage(data: data) {
                    setPhoto(image)
                }
            }
        }
    }

    @ViewBuilder private var photo: some View {
        ZStack {
            if profile.photoPath != nil {
                StoredImage(path: profile.photoPath, contentMode: .fit)
                    .frame(height: 360)
            } else {
                VStack(spacing: 8) {
                    Image(systemName: "figure.stand").font(.system(size: 64))
                    Text("Henüz fotoğraf yok")
                }
                .foregroundStyle(.secondary)
                .frame(height: 220)
            }
            if isLoadingPhoto { ProgressView() }
        }
    }

    private func setPhoto(_ image: UIImage) {
        let resized = ImageProcessing.normalized(image, maxSide: 1024)
        guard let path = try? ImageStore.shared.save(resized, in: .profile, quality: 0.9) else { return }
        if let old = profile.photoPath { ImageStore.shared.delete(old) }
        profile.photoPath = path
        profile.updatedAt = .now
    }
}
