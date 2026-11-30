import SwiftUI
import SwiftData

@main
struct YakistirApp: App {
    @Environment(\.scenePhase) private var scenePhase
    @State private var lock = AppLock()
    @State private var overlay = OverlayWindow()
    @AppStorage(OnboardingView.doneKey) private var didOnboard = false
    @State private var path: [HomeRoute] = []
    @AppStorage(AppTheme.storageKey) private var themeRaw = AppTheme.default.rawValue

    private var theme: Theme { (AppTheme(rawValue: themeRaw) ?? .default).theme }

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
                .themed(theme)
                .onChange(of: themeRaw) { applyWindowTint() }
                .task {
                    applyWindowTint()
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
        .modelContainer(for: [Profile.self, Garment.self, TryOn.self, WardrobeItem.self, OutfitRecord.self])
    }

    /// UIKit-presented UI (alerts, pickers) takes the window tint, not SwiftUI's.
    private func applyWindowTint() {
        let color = UIColor(theme.accent)
        for scene in UIApplication.shared.connectedScenes {
            (scene as? UIWindowScene)?.windows.forEach { $0.tintColor = color }
        }
    }

    /// Mirrors the in-window overlay into a top-level window so it also covers sheets.
    private func updateOverlay() {
        if lock.isLocked {
            overlay.show(LockScreen { Task { await lock.unlockIfNeeded() } }.themed(theme))
        } else if scenePhase != .active {
            overlay.show(PrivacyCover().themed(theme))
        } else {
            overlay.hide()
        }
    }
}
