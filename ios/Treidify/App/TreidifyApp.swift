import SwiftUI
import TreidifyCore
import UIKit

@main
struct TreidifyApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @State private var app = AppState()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(app)
                .tint(Theme.accent)
                .onOpenURL { url in
                    if let link = DeepLink.parse(url) { app.open(link) }
                }
                .onContinueUserActivity(NSUserActivityTypeBrowsingWeb) { activity in
                    if let url = activity.webpageURL, let link = DeepLink.parse(url) { app.open(link) }
                }
                .task { await app.bootstrap() }
                .onChange(of: app.notifier.tappedLink) { _, link in
                    if let link { app.open(link); app.notifier.tappedLink = nil }
                }
        }
        .onChange(of: scenePhase) { _, p in
            switch p {
            case .background: app.lock.didEnterBackground()
            case .active:
                app.lock.willEnterForeground()
                if app.me != nil { Task { await app.refreshMe() } }
            default: break
            }
        }
    }
}

final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        _ = PushManager.shared // sets the notification delegate before any tap is delivered
        return true
    }

    func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
        Task { @MainActor in PushManager.shared.didRegister(token: deviceToken) }
    }

    func application(_ application: UIApplication, didFailToRegisterForRemoteNotificationsWithError error: Error) {
        // Simulator or no network: push stays off; Settings shows the state.
    }
}
