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

    func didEnterBackground() {
        if Self.isEnabled && Self.canAuthenticate {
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

    var body: some View {
        ZStack {
            Rectangle().fill(.regularMaterial).ignoresSafeArea()
            VStack(spacing: 16) {
                Image(systemName: "lock.fill").font(.system(size: 44)).foregroundStyle(.secondary)
                Text("Yakıştır kilitli").font(.title3.weight(.semibold))
                Button("Kilidi aç", action: onUnlock).buttonStyle(.borderedProminent)
            }
        }
    }
}

/// Covers app content in the app switcher.
struct PrivacyCover: View {
    var body: some View {
        ZStack {
            Rectangle().fill(.ultraThickMaterial).ignoresSafeArea()
            Image(systemName: "hanger").font(.system(size: 44)).foregroundStyle(.secondary)
        }
    }
}
