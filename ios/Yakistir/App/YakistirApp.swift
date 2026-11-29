import SwiftUI
import SwiftData

@main
struct YakistirApp: App {
    @Environment(\.scenePhase) private var scenePhase
    @State private var lock = AppLock()
    @State private var overlay = OverlayWindow()
    @AppStorage(OnboardingView.doneKey) private var didOnboard = false
    @State private var path: [HomeRoute] = []

    var body: some Scene {
        WindowGroup {
            HomeView(path: $path)
                .overlay {
                    if !didOnboard {
                        OnboardingView {
                            withAnimation { didOnboard = true }
                            path = [.profile]   // first step: the profile photo
                        }
                    }
                }
                .overlay {
                    if lock.isLocked {
                        LockScreen { Task { await lock.unlockIfNeeded() } }
                    } else if scenePhase != .active {
                        PrivacyCover()
                    }
                }
                .task {
                    updateOverlay()
                    await lock.autoUnlock()
                }
                .onChange(of: lock.isLocked) { updateOverlay() }
                .onChange(of: scenePhase) { _, phase in
                    switch phase {
                    case .background: lock.didEnterBackground()
                    case .active:
                        lock.didBecomeActive()
                        Task { await lock.autoUnlock() }
                    default: break
                    }
                    updateOverlay()
                }
        }
        .modelContainer(for: [Profile.self, Garment.self, TryOn.self])
    }

    /// Mirrors the in-window overlay into a top-level window so it also covers sheets.
    private func updateOverlay() {
        if lock.isLocked {
            overlay.show(LockScreen { Task { await lock.unlockIfNeeded() } })
        } else if scenePhase != .active {
            overlay.show(PrivacyCover())
        } else {
            overlay.hide()
        }
    }
}
