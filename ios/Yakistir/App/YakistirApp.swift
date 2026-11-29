import SwiftUI
import SwiftData

@main
struct YakistirApp: App {
    var body: some Scene {
        WindowGroup {
            RootTabView()
        }
        .modelContainer(for: [Profile.self, Garment.self, TryOn.self])
    }
}
