import SwiftUI
import SwiftData

@main
struct YakistirApp: App {
    @Environment(\.scenePhase) private var scenePhase
    @State private var lock = AppLock()
    @AppStorage(OnboardingView.doneKey) private var didOnboard = false

    var body: some Scene {
        WindowGroup {
            RootTabView()
                .overlay {
                    if !didOnboard {
                        OnboardingView { withAnimation { didOnboard = true } }
                    }
                }
                .overlay {
                    if lock.isLocked {
                        LockScreen { Task { await lock.unlockIfNeeded() } }
                    } else if scenePhase != .active {
                        PrivacyCover()
                    }
                }
                .task { await lock.autoUnlock() }
                .onChange(of: scenePhase) { _, phase in
                    switch phase {
                    case .background: lock.didEnterBackground()
                    case .active: Task { await lock.autoUnlock() }
                    default: break
                    }
                }
        }
        .modelContainer(for: [Profile.self, Garment.self, TryOn.self])
    }
}
