import SwiftUI

/// Full-screen waiting state while a try-on runs.
struct GeneratingOverlay: View {
    let startedAt: Date
    var onCancel: () -> Void
    @Environment(\.theme) private var theme

    var body: some View {
        ZStack {
            theme.background.opacity(0.97).ignoresSafeArea()
            VStack(spacing: 16) {
                ProgressView().controlSize(.large)
                Text("Deneniyor…").font(.title3.weight(.semibold))
                Text("Yaklaşık 15–30 sn").foregroundStyle(.secondary)
                Label("Fotoğrafın işleniyor, saklanmıyor.", systemImage: "lock.fill")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                TimelineView(.periodic(from: startedAt, by: 1)) { context in
                    Text("\(Int(context.date.timeIntervalSince(startedAt))) sn")
                        .font(.footnote.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
                Button("İptal", role: .cancel, action: onCancel)
                    .buttonStyle(.bordered)
                    .padding(.top, 8)
            }
            .padding(32)
        }
    }
}
