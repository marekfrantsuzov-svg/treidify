import Foundation
import Observation
import SwiftUI
import TreidifyCore

enum Tab: String, Hashable, CaseIterable { case dashboard, markets, news, coach, more }

/// Pushed screens. Each tab keeps its own stack.
enum Route: Hashable {
    case instrument(String)
    case newsItem(String)
    case accounts
    case connectAccount
    case accountDetail(TradingAccount)
    case performance
    case journal
    case trade(ClosedTrade)
    case notifications
    case chartAnalysis
    case community
    case blocked
    case moderation
    case plan
    case settingsNotifications
    case settingsSecurity
    case settingsPrivacy
    case profile
    case deleteAccount
}

enum NewsSegment: String, CaseIterable, Hashable { case news = "News", calendar = "Calendar", macro = "Macro" }

/// App-wide state: who is signed in, what they can access, and navigation.
@MainActor @Observable
final class AppState {
    enum Phase: Equatable { case launching, signedOut, onboarding, inactive(String), ready }

    var phase: Phase = .launching
    private(set) var me: Me?
    var tab: Tab = .dashboard
    var paths: [Tab: [Route]] = [:]
    var newsSegment: NewsSegment = .news
    /// A password-reset link opened while signed out.
    var resetToken: String?
    var toast: String?
    private var pendingLink: DeepLink?

    /// The trading account and period chosen on the dashboard, shared by Performance, Journal and Coach.
    var accountId: String? { didSet { UserDefaults.standard.set(accountId, forKey: "selectedAccountId") } }
    var period: String = UserDefaults.standard.string(forKey: "period") ?? "30D" { didSet { UserDefaults.standard.set(period, forKey: "period") } }

    let lock = BiometricLock()
    let network = NetworkMonitor()
    let store = StoreManager()
    let notifier = PushManager.shared
    let auth = AuthService()
    private let api = APIClient.shared

    init() {
        accountId = UserDefaults.standard.string(forKey: "selectedAccountId")
        api.onSignedOut = { [weak self] in self?.sessionEnded() }
        api.onAccessChanged = { [weak self] in Task { await self?.refreshMe() } }
        store.onEntitlementChanged = { [weak self] in await self?.refreshMe() }
    }

    func has(_ feature: String) -> Bool { me?.plan.has(feature) ?? false }
    var services: Me.Services? { me?.services }

    // MARK: Session

    func bootstrap() async {
        if ProcessInfo.processInfo.arguments.contains("-ui-reset") {
            Keychain.delete(Keychain.sessionToken)
            UserDefaults.standard.removeObject(forKey: "selectedAccountId")
            accountId = nil
        }
        store.start()
        guard api.token != nil else { phase = .signedOut; return }
        await refreshMe()
        if phase == .launching { phase = .signedOut }
    }

    /// Re-reads /me and moves to the right phase. Offline keeps the current phase and the last profile.
    func refreshMe() async {
        do {
            let m = try await api.send(API.me, as: Me.self)
            me = m
            phase = Self.phase(for: m)
            if phase == .ready { await afterReady() }
        } catch APIError.signedOut {
            sessionEnded()
        } catch {
            if phase == .launching, me == nil {
                // No connection at launch with a saved session: open the app; screens show the offline state.
                phase = .ready
            }
        }
    }

    static func phase(for m: Me) -> Phase {
        if !m.access.allowed { return .inactive(m.access.state) }
        if m.profile?.onboarded != true { return .onboarding }
        return .ready
    }

    func didSignIn() async {
        Haptics.success()
        await refreshMe()
        await notifier.refreshStatus()
        await notifier.upload()
        await store.syncUnfinished()
    }

    private func afterReady() async {
        if let link = pendingLink { pendingLink = nil; open(link) }
    }

    func signOut() async {
        await notifier.unregister()
        await auth.signOut()
        clearLocal()
    }

    /// After account deletion or a server-side sign-out.
    func sessionEnded() {
        Keychain.delete(Keychain.sessionToken)
        clearLocal()
    }

    private func clearLocal() {
        me = nil
        paths = [:]
        tab = .dashboard
        accountId = nil
        lock.reset()
        URLCache.shared.removeAllCachedResponses()
        phase = .signedOut
    }

    func updateProfile(_ fields: [String: Any?]) async throws {
        try await api.send(API.updateProfile(fields))
        await refreshMe()
    }

    // MARK: Navigation

    func path(_ tab: Tab) -> Binding<[Route]> {
        Binding(get: { self.paths[tab] ?? [] }, set: { self.paths[tab] = $0 })
    }

    func push(_ route: Route, on tab: Tab? = nil) {
        let t = tab ?? self.tab
        self.tab = t
        paths[t, default: []].append(route)
    }

    /// Tapping the current tab again returns to its root, as in every iOS app.
    func select(_ t: Tab) {
        if t == tab { paths[t] = [] } else { tab = t }
        Haptics.select()
    }

    func open(_ link: DeepLink) {
        if case .resetPassword(let token) = link {
            if phase == .signedOut { resetToken = token } else { toast = "You’re signed in. Change your password in Settings › Security." }
            return
        }
        guard phase == .ready else { if link != .signIn { pendingLink = link }; return }
        switch link {
        case .dashboard: tab = .dashboard; paths[.dashboard] = []
        case .markets(let s): tab = .markets; paths[.markets] = s.map { [Route.instrument($0)] } ?? []
        case .news(let id): tab = .news; newsSegment = .news; paths[.news] = id.map { [Route.newsItem($0)] } ?? []
        case .calendar: tab = .news; newsSegment = .calendar; paths[.news] = []
        case .macro: tab = .news; newsSegment = .macro; paths[.news] = []
        case .coach: tab = .coach; paths[.coach] = []
        case .chartAnalysis: tab = .coach; paths[.coach] = [.chartAnalysis]
        case .community: tab = .more; paths[.more] = [.community]
        case .accounts: tab = .dashboard; paths[.dashboard] = [.accounts]
        case .performance: tab = .dashboard; paths[.dashboard] = [.performance]
        case .journal: tab = .dashboard; paths[.dashboard] = [.journal]
        case .notifications: tab = .dashboard; paths[.dashboard] = [.notifications]
        case .settings: tab = .more; paths[.more] = []
        case .plan: tab = .more; paths[.more] = [.plan]
        case .resetPassword, .signIn: break
        }
    }
}
