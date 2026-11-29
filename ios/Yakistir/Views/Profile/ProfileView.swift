import SwiftUI
import SwiftData
import PhotosUI

struct ProfileView: View {
    @Environment(\.modelContext) private var context
    @Query private var profiles: [Profile]

    var body: some View {
        Group {
            if let profile = profiles.first {
                ProfileForm(profile: profile)
            } else {
                ProgressView()
            }
        }
        .navigationTitle("Profil")
        .onChange(of: profiles.isEmpty, initial: true) { _, isEmpty in
            if isEmpty { context.insert(Profile()) }
        }
    }
}

private struct ProfileForm: View {
    @Environment(\.modelContext) private var context
    @Bindable var profile: Profile
    @AppStorage(AppLock.enabledKey) private var lockEnabled = true
    @State private var pendingPhoto: UIImage?
    @State private var showDeleteAll = false
    @State private var showDetails = false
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
                Text("Tam boy fotoğraf (zorunlu)")
            } footer: {
                Text("Düz arka plan, tam boy, önden, iyi ışık.")
            }

            Section {
                NumberField(title: "Boy", unit: "cm", value: $profile.heightCm)
                NumberField(title: "Kilo", unit: "kg", value: $profile.weightKg)
                DisclosureGroup("Ayrıntılar", isExpanded: $showDetails) {
                    NumberField(title: "Göğüs", unit: "cm", value: $profile.bustCm)
                    NumberField(title: "Bel", unit: "cm", value: $profile.waistCm)
                    NumberField(title: "Kalça", unit: "cm", value: $profile.hipCm)
                    Picker("Vücut tipi", selection: $profile.bodyType) {
                        Text("Seçilmedi").tag(BodyType?.none)
                        ForEach(BodyType.allCases) { Text($0.displayName).tag(Optional($0)) }
                    }
                    Picker("Ten tonu", selection: $profile.skinTone) {
                        Text("Seçilmedi").tag(SkinTone?.none)
                        ForEach(SkinTone.allCases) { Text($0.displayName).tag(Optional($0)) }
                    }
                }
            } header: {
                Text("Ölçüler (isteğe bağlı)")
            } footer: {
                Text("Boy ve kilo, kıyafetin üzerindeki duruşunu daha gerçekçi yapar.")
            }
            .focused($keyboardFocused)

            Section {
                Label(PrivacyText.body, systemImage: "lock.fill")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                Toggle("Face ID / şifre ile kilitle", isOn: $lockEnabled)
                    .disabled(!AppLock.canAuthenticate)
                Button("Tüm verileri sil", role: .destructive) { showDeleteAll = true }
            } header: {
                Text("Gizlilik")
            } footer: {
                Text(AppLock.canAuthenticate
                     ? "Kilit açıkken uygulama açılışta ve 5 dakikadan uzun aradan sonra kimliğini sorar."
                     : "Bu cihazda şifre tanımlı olmadığı için kilit kullanılamıyor.")
            }
        }
        .scrollDismissesKeyboard(.interactively)
        .onChange(of: lockEnabled) { old, new in
            // Turning the lock off requires proving you are the owner.
            guard old, !new else { return }
            Task {
                if !(await AppLock.authenticate(reason: "Kilidi kapatmak için kimliğini doğrula")) { lockEnabled = true }
            }
        }
        .confirmationDialog("Tüm veriler silinsin mi?", isPresented: $showDeleteAll, titleVisibility: .visible) {
            Button("Tümünü sil", role: .destructive) { deleteAll() }
            Button("Vazgeç", role: .cancel) {}
        } message: {
            Text("Profil fotoğrafın, ölçülerin, gardırobun ve tüm deneme sonuçların bu telefondan kalıcı olarak silinir. Bu işlem geri alınamaz.")
        }
        .alert("Tam boy fotoğraf gerekli",
               isPresented: Binding(get: { pendingPhoto != nil }, set: { if !$0 { pendingPhoto = nil } })) {
            Button("Başka fotoğraf seç", role: .cancel) { pendingPhoto = nil }
            Button("Yine de kullan") {
                if let image = pendingPhoto { store(image, check: "overridden") }
                pendingPhoto = nil
            }
        } message: {
            Text(PersonCheck.warning)
        }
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
                pickerItem = nil
                if let data = try? await item.loadTransferable(type: Data.self), let image = UIImage(data: data) {
                    setPhoto(image)
                } else {
                    isLoadingPhoto = false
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
        isLoadingPhoto = true
        Task {
            let outcome = await PersonCheck.check(resized)
            isLoadingPhoto = false
            switch outcome {
            case .passed, .unavailable: store(resized, check: "passed")
            case .noPerson, .notFullBody: pendingPhoto = resized
            }
        }
    }

    private func store(_ resized: UIImage, check: String) {
        guard let path = try? ImageStore.shared.save(resized, in: .profile, quality: 0.9) else { return }
        let old = profile.photoPath
        profile.photoPath = path
        // Results keep showing the photo they were made from, so only delete it when unused.
        if let old, !TryOnService.isPhotoUsed(old, context: context) { ImageStore.shared.delete(old) }
        profile.photoCheck = check
        profile.updatedAt = .now
    }

    private func deleteAll() {
        for t in (try? context.fetch(FetchDescriptor<TryOn>())) ?? [] { context.delete(t) }
        for g in (try? context.fetch(FetchDescriptor<Garment>())) ?? [] { context.delete(g) }
        for p in (try? context.fetch(FetchDescriptor<Profile>())) ?? [] { context.delete(p) }
        try? context.save()
        ImageStore.shared.deleteAll()
    }
}
