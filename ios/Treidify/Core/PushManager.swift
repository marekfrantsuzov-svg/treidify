import Foundation
import Observation
import TreidifyCore
import UIKit
import UserNotifications

/// Push notifications are opt-in: iOS is asked only when the person turns them on in Settings › Notifications
/// (never at launch). The device token is sent to Treidify so account, billing and community alerts can arrive.
@MainActor @Observable
final class PushManager: NSObject, UNUserNotificationCenterDelegate {
    static let shared = PushManager()
    private(set) var status: UNAuthorizationStatus = .notDetermined
    private(set) var deviceToken: String?
    /// A notification tap, for the router.
    var tappedLink: DeepLink?

    override init() {
        super.init()
        UNUserNotificationCenter.current().delegate = self
    }

    func refreshStatus() async {
        status = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
        if status == .authorized || status == .provisional { UIApplication.shared.registerForRemoteNotifications() }
    }

    /// Returns true if allowed.
    func requestPermission() async -> Bool {
        let granted = (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .badge, .sound])) ?? false
        await refreshStatus()
        return granted
    }

    func didRegister(token: Data) {
        let hex = token.map { String(format: "%02x", $0) }.joined()
        deviceToken = hex
        Task { await upload() }
    }

    func upload() async {
        guard let t = deviceToken, APIClient.shared.token != nil else { return }
        #if DEBUG
        let sandbox = true
        #else
        let sandbox = false
        #endif
        try? await APIClient.shared.send(API.registerDevice(token: t, sandbox: sandbox, appVersion: AppConfig.appVersion, timezone: TimeZone.current.identifier))
    }

    /// Called on sign-out so a shared phone never gets the previous person's alerts.
    func unregister() async {
        guard let t = deviceToken else { return }
        try? await APIClient.shared.send(API.unregisterDevice(token: t))
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .list, .sound]
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        let href = response.notification.request.content.userInfo["href"] as? String
        await MainActor.run { if let href { self.tappedLink = DeepLink.parse(href: href) } }
    }
}
