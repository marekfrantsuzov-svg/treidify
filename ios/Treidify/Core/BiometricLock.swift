import Foundation
import LocalAuthentication
import Observation

/// Optional Face ID / Touch ID lock. Off by default; when on, the app locks after 60 seconds in the background and
/// on launch. The device passcode is the fallback, so nobody is locked out of their own account.
@MainActor @Observable
final class BiometricLock {
    private static let key = "biometricLockEnabled"
    var enabled: Bool { didSet { UserDefaults.standard.set(enabled, forKey: Self.key) } }
    private(set) var locked = false
    private var backgroundedAt: Date?

    init() {
        enabled = UserDefaults.standard.bool(forKey: Self.key)
        locked = enabled && !AppConfig.isUITest
    }

    /// "Face ID", "Touch ID", "Optic ID" or nil when the device has none enrolled.
    var biometryName: String? {
        let c = LAContext()
        guard c.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: nil) else { return nil }
        switch c.biometryType {
        case .faceID: return "Face ID"
        case .touchID: return "Touch ID"
        case .opticID: return "Optic ID"
        default: return nil
        }
    }

    func didEnterBackground() { backgroundedAt = Date() }

    func willEnterForeground() {
        guard enabled, let t = backgroundedAt else { return }
        if Date().timeIntervalSince(t) > 60 { locked = true }
        backgroundedAt = nil
    }

    func unlock() async {
        let c = LAContext()
        c.localizedCancelTitle = "Cancel"
        do {
            if try await c.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: "Unlock Treidify") { locked = false; Haptics.success() }
        } catch { /* stays locked; the user can try again */ }
    }

    /// Turning the lock on asks for biometrics once, so it can't be enabled by someone who isn't the owner.
    func setEnabled(_ on: Bool) async -> Bool {
        guard on else { enabled = false; return true }
        let c = LAContext()
        do {
            let ok = try await c.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: "Turn on the app lock")
            if ok { enabled = true }
            return ok
        } catch { return false }
    }

    func reset() { enabled = false; locked = false }
}
