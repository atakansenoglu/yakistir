import SwiftUI
import SwiftData

struct WardrobeView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \Garment.createdAt, order: .reverse) private var garments: [Garment]
    @State private var showAdd = false

    private let columns = [GridItem(.adaptive(minimum: 105), spacing: 10)]

    var body: some View {
        NavigationStack {
            Group {
                if garments.isEmpty {
                    ContentUnavailableView {
                        Label("Gardırobun boş", systemImage: "hanger")
                    } description: {
                        Text("Denemek istediğin kıyafetlerin fotoğrafını ekle.")
                    } actions: {
                        Button("Kıyafet ekle") { showAdd = true }
                            .buttonStyle(.borderedProminent)
                    }
                } else {
                    ScrollView {
                        LazyVGrid(columns: columns, spacing: 10) {
                            ForEach(garments) { garment in
                                GarmentCell(garment: garment)
                                    .contextMenu {
                                        Button(role: .destructive) {
                                            delete(garment)
                                        } label: {
                                            Label("Sil", systemImage: "trash")
                                        }
                                    }
                            }
                        }
                        .padding()
                    }
                }
            }
            .navigationTitle("Gardırop")
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button { showAdd = true } label: { Label("Ekle", systemImage: "plus") }
                }
            }
            .sheet(isPresented: $showAdd) {
                AddGarmentSheet()
            }
        }
    }

    private func delete(_ garment: Garment) {
        for tryOn in garment.tryOns { ImageStore.shared.delete(tryOn.resultImagePath) }
        ImageStore.shared.delete(garment.imagePath)
        context.delete(garment)
    }
}

private struct GarmentCell: View {
    let garment: Garment

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Color.clear
                .aspectRatio(3/4, contentMode: .fit)
                .background(Color(.secondarySystemBackground))
                .overlay { StoredImage(path: garment.imagePath, contentMode: .fit) }
                .clipShape(RoundedRectangle(cornerRadius: 10))
            Text(garment.garmentType.displayName)
                .font(.caption.weight(.semibold))
            if !garment.note.isEmpty {
                Text(garment.note)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
    }
}
