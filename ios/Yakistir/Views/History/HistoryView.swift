import SwiftUI
import SwiftData

struct HistoryView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \TryOn.createdAt, order: .reverse) private var tryOns: [TryOn]
    @State private var shown: TryOn?

    private let columns = [GridItem(.adaptive(minimum: 150), spacing: 12)]

    var body: some View {
        NavigationStack {
            Group {
                if tryOns.isEmpty {
                    ContentUnavailableView("Henüz deneme yok", systemImage: "clock.arrow.circlepath",
                                           description: Text("Dene sekmesinde yaptığın denemeler burada görünür."))
                } else {
                    ScrollView {
                        LazyVGrid(columns: columns, spacing: 12) {
                            ForEach(tryOns) { tryOn in
                                Button { shown = tryOn } label: { HistoryCell(tryOn: tryOn) }
                                    .buttonStyle(.plain)
                                    .contextMenu {
                                        Button(role: .destructive) {
                                            TryOnService.delete(tryOn, context: context)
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
            .navigationTitle("Geçmiş")
            .fullScreenCover(item: $shown) { TryOnResultView(tryOn: $0) }
        }
    }
}

private struct HistoryCell: View {
    let tryOn: TryOn

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Color(.secondarySystemBackground)
                .aspectRatio(3/4, contentMode: .fit)
                .overlay { StoredImage(path: tryOn.resultImagePath, contentMode: .fill) }
                .clipShape(RoundedRectangle(cornerRadius: 12))
                .overlay(alignment: .bottomTrailing) {
                    if let garment = tryOn.garment {
                        Color(.systemBackground)
                            .overlay { StoredImage(path: garment.imagePath, contentMode: .fit) }
                            .frame(width: 44, height: 56)
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                            .overlay { RoundedRectangle(cornerRadius: 8).stroke(.white, lineWidth: 2) }
                            .padding(6)
                    }
                }
            Text(tryOn.createdAt.formatted(.dateTime.day().month().hour().minute().locale(Locale(identifier: "tr_TR"))))
                .font(.caption.weight(.semibold))
            Text([tryOn.garment?.garmentType.displayName, tryOn.costText].compactMap { $0 }.joined(separator: " · "))
                .font(.caption2)
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
    }
}
