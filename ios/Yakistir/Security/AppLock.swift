import SwiftUI
import LocalAuthentication

/// Face ID / passcode lock shown on launch and after returning from the background.
@MainActor
@Observable
final class AppLock {
    static let enabledKey = "appLockEnabled"

    var isLocked: Bool
    private var isAuthenticating = false
    /// Prompt automatically only once per launch / return from background,
    /// so cancelling the prompt does not immediately show it again.
    private var shouldAutoPrompt = true

    init() {
        isLocked = Self.isEnabled && Self.canAuthenticate
    }

    static var isEnabled: Bool {
        UserDefaults.standard.object(forKey: enabledKey) as? Bool ?? true
    }

    /// False when the device has no passcode set; then the lock cannot be used.
    static var canAuthenticate: Bool {
        LAContext().canEvaluatePolicy(.deviceOwnerAuthentication, error: nil)
    }

    /// Returning within this many seconds does not ask again.
    static let gracePeriod: TimeInterval = 5 * 60
    private var backgroundedAt: Date?

    func didEnterBackground(at date: Date = .now) {
        // The privacy cover hides content meanwhile; the lock itself is decided on return.
        if isLocked { shouldAutoPrompt = true } else { backgroundedAt = date }
    }

    /// Locks when the app was away longer than the grace period.
    func didBecomeActive(at date: Date = .now) {
        defer { backgroundedAt = nil }
        guard let since = backgroundedAt, Self.isEnabled, Self.canAuthenticate else { return }
        if date.timeIntervalSince(since) >= Self.gracePeriod {
            isLocked = true
            shouldAutoPrompt = true
        }
    }

    /// Called when the app becomes active.
    func autoUnlock() async {
        guard shouldAutoPrompt else { return }
        shouldAutoPrompt = false
        await unlockIfNeeded()
    }

    func unlockIfNeeded() async {
        guard isLocked, !isAuthenticating else { return }
        guard Self.isEnabled, Self.canAuthenticate else { isLocked = false; return }
        isAuthenticating = true
        defer { isAuthenticating = false }
        if await Self.authenticate(reason: "Yakıştır'ı açmak için kimliğini doğrula") { isLocked = false }
    }

    static func authenticate(reason: String) async -> Bool {
        let context = LAContext()
        context.localizedCancelTitle = "Vazgeç"
        return (try? await context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason)) ?? false
    }
}

struct LockScreen: View {
    var onUnlock: () -> Void
    @Environment(\.theme) private var theme

    var body: some View {
        ZStack {
            theme.background.ignoresSafeArea()
            VStack(spacing: 16) {
                Image(systemName: "lock.fill").font(.system(size: 44)).foregroundStyle(.secondary)
                Text("Yakıştır kilitli").font(.title3.weight(.semibold))
                Button("Kilidi aç", action: onUnlock).buttonStyle(.primary)
            }
        }
    }
}

/// Opaque cover over app content (app switcher, Control Center, …).
struct PrivacyCover: View {
    @Environment(\.theme) private var theme

    var body: some View {
        ZStack {
            theme.background.ignoresSafeArea()
            Image(systemName: "hanger").font(.system(size: 44)).foregroundStyle(.secondary)
        }
    }
}

/// A separate window above everything in the app, including sheets and full-screen covers,
/// used for the lock screen and the privacy cover.
@MainActor
final class OverlayWindow {
    private var window: UIWindow?

    func show(_ content: some View) {
        guard let scene = UIApplication.shared.connectedScenes
            .compactMap({ $0 as? UIWindowScene })
            .first(where: { $0.activationState != .unattached }) else { return }
        if window == nil || window?.windowScene !== scene {
            let w = UIWindow(windowScene: scene)
            w.windowLevel = .alert + 1
            window = w
        }
        let host = UIHostingController(rootView: AnyView(content))
        host.view.backgroundColor = .clear
        window?.rootViewController = host
        window?.isHidden = false
    }

    func hide() {
        window?.isHidden = true
        window?.rootViewController = nil
        window = nil
    }
}
