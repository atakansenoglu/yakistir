import SwiftUI
import SwiftData

/// One wardrobe item: photo and its tags, which she can correct.
struct WardrobeItemView: View {
    @Bindable var item: WardrobeItem
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(\.theme) private var theme
    @State private var confirmDelete = false

    var body: some View {
        Form {
            Section {
                Color.white
                    .overlay { StoredImage(path: item.imagePath, contentMode: .fit).padding(10) }
                    .frame(height: 260)
                    .listRowInsets(EdgeInsets())
            } footer: {
                if !item.isTagged {
                    Text(item.tagStatus == "failed" ? "Etiketlenemedi. Alanları elle doldurabilir ya da dolap ekranından tekrar deneyebilirsin." : "Etiketleniyor…")
                }
            }

            Section("Tür ve renk") {
                Picker("Tür", selection: Binding(get: { item.type }, set: { item.type = $0; touched() })) {
                    ForEach(ItemType.allCases) { Text($0.displayName).tag($0) }
                }
                VStack(alignment: .leading, spacing: 8) {
                    Text("Renkler (en fazla 3)").font(.subheadline).foregroundStyle(.secondary)
                    FlowLayout {
                        ForEach(ColorName.palette, id: \.key) { c in
                            Chip(title: c.tr, selected: item.colors.map(ColorName.key).contains(c.key), swatch: c.hex) {
                                toggleColor(c.key)
                            }
                        }
                    }
                }
                .padding(.vertical, 4)
                Picker("Desen", selection: binding(\.pattern)) {
                    ForEach(ItemPattern.allCases) { Text($0.displayName).tag($0.rawValue) }
                }
                Picker("Kumaş", selection: binding(\.fabric)) {
                    ForEach(Fabric.allCases) { Text($0.displayName).tag($0.rawValue) }
                }
            }
            .listRowBackground(theme.surface)

            Section("Kesim") {
                Picker("Kalıp", selection: binding(\.fit)) {
                    ForEach(Fit.allCases) { Text($0.displayName).tag($0.rawValue) }
                }
                Picker("Boy", selection: binding(\.length)) {
                    ForEach(ItemLength.allCases) { Text($0.displayName).tag($0.rawValue) }
                }
            }
            .listRowBackground(theme.surface)

            Section {
                Stepper("Resmiyet: \(formalityText)", value: binding(\.formality), in: 1...5)
                Stepper("Sıcaklık: \(warmthText)", value: binding(\.warmth), in: 1...5)
                Toggle("Su geçirmez", isOn: binding(\.waterproof))
                Toggle("Dikkat çeken parça", isOn: binding(\.statement))
            } header: {
                Text("Kullanım")
            } footer: {
                Text("Resmiyet 1 spor, 5 çok şık. Sıcaklık 1 çok ince, 5 çok kalın.")
            }
            .listRowBackground(theme.surface)

            Section("Tarz") {
                FlowLayout {
                    ForEach(StyleTag.allCases) { s in
                        Chip(title: s.displayName, selected: item.styles.contains(s.rawValue)) { toggleStyle(s.rawValue) }
                    }
                }
                .padding(.vertical, 4)
            }
            .listRowBackground(theme.surface)

            if item.wornCount > 0, let last = item.lastWornAt {
                Section {
                    Text("\(item.wornCount) kez giyildi, en son \(last.formatted(.relative(presentation: .named)))")
                        .foregroundStyle(.secondary)
                }
                .listRowBackground(theme.surface)
            }

            Section {
                Button("Bu parçayı sil", role: .destructive) { confirmDelete = true }
                    .foregroundStyle(.red)
            }
            .listRowBackground(theme.surface)
        }
        .themedScreen()
        .navigationTitle(item.isTagged ? item.title.capitalized(with: Locale(identifier: "tr_TR")) : "Parça")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Bitti") { try? context.save(); dismiss() }
            }
        }
        .confirmationDialog("Parça silinsin mi?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Sil", role: .destructive) {
                WardrobeService.delete(item, context: context)
                dismiss()
            }
            Button("Vazgeç", role: .cancel) {}
        }
    }

    private var formalityText: String { ["spor", "rahat", "günlük şık", "ofis/akşam", "çok şık"][max(0, min(4, item.formality - 1))] }
    private var warmthText: String { ["çok ince", "ince", "mevsimlik", "kalın", "çok kalın"][max(0, min(4, item.warmth - 1))] }

    /// Any manual edit counts as tagging done, so a failed item becomes usable once she fills it in.
    private func touched() {
        if item.tagStatus != "done" { item.tagStatus = "done" }
    }

    private func binding<T>(_ keyPath: ReferenceWritableKeyPath<WardrobeItem, T>) -> Binding<T> {
        Binding(get: { item[keyPath: keyPath] }, set: { item[keyPath: keyPath] = $0; touched() })
    }

    private func toggleColor(_ key: String) {
        var current = item.colors.map(ColorName.key)
        if let i = current.firstIndex(of: key) { current.remove(at: i) } else if current.count < 3 { current.append(key) }
        item.colors = current
        touched()
    }

    private func toggleStyle(_ key: String) {
        if let i = item.styles.firstIndex(of: key) { item.styles.remove(at: i) } else { item.styles.append(key) }
        touched()
    }
}
