import SwiftUI
import TreidifyCore

/// Chooses the screen for the current phase and lays the Face ID lock and offline banner on top.
struct RootView: View {
    @Environment(AppState.self) private var app

    var body: some View {
        ZStack {
            AppBackground()
            switch app.phase {
            case .launching: LaunchView()
            case .signedOut: SignInView()
            case .onboarding: OnboardingView()
            case .inactive(let state): AccessGateView(state: state)
            case .ready: MainTabView()
            }
            if app.lock.locked && app.me != nil { LockView().transition(.opacity) }
        }
        .animation(.easeInOut(duration: 0.25), value: app.phase)
        .animation(.easeInOut(duration: 0.2), value: app.lock.locked)
        .overlay(alignment: .top) {
            if !app.network.isOnline { OfflineBanner().transition(.move(edge: .top).combined(with: .opacity)) }
        }
        .overlay(alignment: .bottom) {
            if let t = app.toast { ToastView(text: t).task { try? await Task.sleep(for: .seconds(3)); app.toast = nil } }
        }
        .animation(.spring(response: 0.35), value: app.network.isOnline)
        .animation(.spring(response: 0.35), value: app.toast)
    }
}

struct LaunchView: View {
    var body: some View {
        VStack(spacing: Space.m) {
            BrandMark(size: 72)
            ProgressView().tint(Theme.accent)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Treidify is loading")
    }
}

struct BrandMark: View {
    var size: CGFloat = 40
    var body: some View {
        Image("BrandMark").resizable().scaledToFit().frame(width: size, height: size)
            .shadow(color: Theme.violet.opacity(0.5), radius: size / 4)
            .accessibilityLabel("Treidify")
    }
}

struct OfflineBanner: View {
    var body: some View {
        Label("You’re offline. Showing what was last loaded.", systemImage: "wifi.slash")
            .font(.footnote.weight(.semibold)).foregroundStyle(.white)
            .padding(.horizontal, 14).padding(.vertical, 8)
            .background(Capsule().fill(Color.black.opacity(0.78)))
            .padding(.top, 4)
            .accessibilityAddTraits(.updatesFrequently)
    }
}

struct ToastView: View {
    let text: String
    var body: some View {
        Text(text).font(.footnote.weight(.semibold)).foregroundStyle(.white)
            .padding(.horizontal, 16).padding(.vertical, 10)
            .background(Capsule().fill(Color.black.opacity(0.82)))
            .padding(.bottom, 90)
            .transition(.move(edge: .bottom).combined(with: .opacity))
    }
}

/// Face ID lock cover. Content underneath stays hidden until the owner unlocks.
struct LockView: View {
    @Environment(AppState.self) private var app
    var body: some View {
        ZStack {
            AppBackground()
            Rectangle().fill(.ultraThinMaterial).ignoresSafeArea()
            VStack(spacing: Space.l) {
                BrandMark(size: 64)
                Text("Treidify is locked").font(.tTitle).foregroundStyle(Theme.text)
                PrimaryButton(title: "Unlock with \(app.lock.biometryName ?? "passcode")", icon: "faceid") { Task { await app.lock.unlock() } }
                    .frame(maxWidth: 320)
            }
            .padding()
        }
        .task { await app.lock.unlock() }
    }
}

/// The five tabs. iOS 17's TabView gives the native bar, safe areas and accessibility.
struct MainTabView: View {
    @Environment(AppState.self) private var app

    var body: some View {
        TabView(selection: Binding(get: { app.tab }, set: { app.select($0) })) {
            stack(.dashboard) { DashboardView() }
                .tabItem { Label("Dashboard", systemImage: "square.grid.2x2.fill") }.tag(Tab.dashboard)
            stack(.markets) { MarketsView() }
                .tabItem { Label("Markets", systemImage: "chart.xyaxis.line") }.tag(Tab.markets)
            stack(.news) { NewsHubView() }
                .tabItem { Label("News", systemImage: "newspaper.fill") }.tag(Tab.news)
            stack(.coach) { CoachView() }
                .tabItem { Label("AI Coach", systemImage: "sparkles") }.tag(Tab.coach)
            stack(.more) { MoreView() }
                .tabItem { Label("More", systemImage: "ellipsis.circle.fill") }.tag(Tab.more)
        }
        .toolbarBackground(.visible, for: .tabBar)
    }

    private func stack<V: View>(_ tab: Tab, @ViewBuilder root: () -> V) -> some View {
        NavigationStack(path: app.path(tab)) {
            root().navigationDestination(for: Route.self) { RouteView(route: $0) }
        }
    }
}

struct RouteView: View {
    let route: Route
    var body: some View {
        switch route {
        case .instrument(let s): InstrumentDetailView(symbol: s)
        case .newsItem(let id): NewsDetailView(id: id)
        case .accounts: AccountsView()
        case .connectAccount: ConnectAccountView()
        case .accountDetail(let a): AccountDetailView(account: a)
        case .performance: PerformanceView()
        case .journal: JournalView()
        case .trade(let t): TradeDetailView(trade: t)
        case .notifications: NotificationsView()
        case .chartAnalysis: ChartAnalysisView()
        case .community: CommunityView()
        case .blocked: BlockedPeopleView()
        case .moderation: ModerationView()
        case .plan: PlanView()
        case .settingsNotifications: NotificationSettingsView()
        case .settingsSecurity: SecurityView()
        case .settingsPrivacy: PrivacyView()
        case .profile: ProfileView()
        case .deleteAccount: DeleteAccountView()
        }
    }
}

extension View {
    /// Standard screen chrome: large title, brand background behind the navigation bar.
    func screen(_ title: String, large: Bool = true) -> some View {
        self.navigationTitle(title)
            .navigationBarTitleDisplayMode(large ? .large : .inline)
            .toolbarBackground(.hidden, for: .navigationBar)
    }
}
