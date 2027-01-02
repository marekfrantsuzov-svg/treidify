import StoreKit
import SwiftUI
import TreidifyCore

/// Settings › Plan and the paywall. One access system for web and app: a plan bought on treidify.com works here,
/// and an App Store subscription works on the website. In-app purchases use StoreKit only.
struct PlanView: View {
    var embedded = false
    @Environment(AppState.self) private var app
    @State private var state: Loadable<BillingState> = .idle
    @State private var annual = false
    @State private var showManage = false
    @State private var message: String?
    @State private var restoring = false

    var body: some View {
        Group {
            if embedded { content } else { ScreenScroll(refresh: load) { content }.screen("Plan", large: false) }
        }
        .task { if state.value == nil { await load() } }
        .manageSubscriptionsSheet(isPresented: $showManage)
        .onChange(of: showManage) { _, open in if !open { Task { await load(); await app.refreshMe() } } }
    }

    @ViewBuilder private var content: some View {
        LoadableView(state: state, retry: load) { b in
            current(b)
            if let msg = message { Card { Text(msg).font(.subheadline).foregroundStyle(Theme.text) } }
            if b.canPurchase {
                offers(b)
            } else if let reason = b.purchaseBlockedReason {
                Card { Label(reason, systemImage: "info.circle").font(.subheadline).foregroundStyle(Theme.text2) }
            }
            footer
        }
    }

    private func current(_ b: BillingState) -> some View {
        Card {
            SectionTitle(title: "Your plan")
            HStack(alignment: .firstTextBaseline) {
                Text(b.plan.name).font(.tFigure).foregroundStyle(Theme.text)
                Spacer()
                Badge(text: sourceLabel(b.plan.source))
            }
            if let t = b.plan.trialEndsAt, t > Date() { KeyValueRow(key: "Trial ends", value: t.formatted(date: .abbreviated, time: .omitted)) }
            if let e = b.plan.accessEndsAt { KeyValueRow(key: "Access until", value: e.formatted(date: .abbreviated, time: .omitted)) }
            ForEach(b.appStore.filter { $0.status == "active" || $0.status == "grace" || $0.status == "billing_retry" }, id: \.productId) { s in
                Divider().overlay(Theme.border)
                KeyValueRow(key: "App Store", value: "\(s.plan.capitalized) · \(s.interval == "annual" ? "yearly" : "monthly")")
                if let e = s.expiresAt { KeyValueRow(key: s.autoRenew ? "Renews" : "Ends", value: e.formatted(date: .abbreviated, time: .omitted)) }
                if s.environment == "Sandbox" { Text("Test purchase (sandbox)").font(.caption).foregroundStyle(Theme.warn) }
                Button("Manage subscription") { showManage = true }.font(.subheadline.weight(.semibold)).foregroundStyle(Theme.accent)
            }
            if let w = b.web, w.active {
                Divider().overlay(Theme.border)
                KeyValueRow(key: "Subscription", value: "\((w.plan ?? "").capitalized) · from treidify.com")
                if let e = w.currentPeriodEnd { KeyValueRow(key: w.cancelAtPeriodEnd ? "Ends" : "Renews", value: e.formatted(date: .abbreviated, time: .omitted)) }
                Text("This subscription was bought on treidify.com and works in the app too. Manage it on the website.").font(.caption).foregroundStyle(Theme.text3)
            }
        }
    }

    @ViewBuilder private func offers(_ b: BillingState) -> some View {
        let hasAnnual = b.products.contains { $0.interval == "annual" }
        Card {
            SectionTitle(title: "Subscribe in the app")
            if hasAnnual { PillPicker(options: [(false, "Monthly"), (true, "Yearly")], selection: $annual) }
            if app.store.loadingProducts && app.store.products.isEmpty {
                Skeleton(height: 120)
            } else if app.store.products.isEmpty {
                Text(app.store.lastError ?? "Subscriptions aren’t available from the App Store right now.").font(.subheadline).foregroundStyle(Theme.text2)
            }
        }
        ForEach(b.products.filter { $0.interval == (annual ? "annual" : "monthly") }) { p in
            if let product = app.store.products.first(where: { $0.id == p.id }) {
                ProductCard(info: p, product: product, current: b.appStore.contains { $0.productId == p.id && ($0.status == "active" || $0.status == "grace") },
                            busy: app.store.purchasing == p.id) { buy(product, token: b.appAccountToken) }
            }
        }
    }

    private var footer: some View {
        VStack(alignment: .leading, spacing: Space.s) {
            Button {
                restoring = true
                Task { message = await app.store.restore() ?? "Purchases restored."; restoring = false; await load() }
            } label: { if restoring { ProgressView() } else { Text("Restore purchases") } }
            .font(.subheadline.weight(.semibold)).foregroundStyle(Theme.accent)
            Text("Subscriptions renew automatically at the price shown until cancelled. Payment is charged to your Apple Account at confirmation. Cancel at least 24 hours before the end of the period in Settings › Apple Account › Subscriptions. Prices include applicable taxes.")
                .font(.caption2).foregroundStyle(Theme.text3)
            HStack(spacing: Space.m) {
                Link("Terms of Use (EULA)", destination: AppConfig.appleEULA)
                Link("Subscription terms", destination: AppConfig.subscriptionTermsURL)
                Link("Privacy", destination: AppConfig.privacyURL)
            }
            .font(.caption2.weight(.semibold))
        }
        .padding(.horizontal, 4)
    }

    private func sourceLabel(_ s: String) -> String {
        switch s {
        case "apple": return "App Store"
        case "stripe": return "treidify.com"
        case "trial": return "Trial"
        case "owner": return "Owner"
        case "grant", "approved": return "Granted"
        default: return s.capitalized
        }
    }

    private func load() async {
        await $state.run { try await APIClient.shared.send(API.billing, as: BillingState.self) }
        if let b = state.value, b.canPurchase, app.store.products.isEmpty { await app.store.loadProducts(ids: b.products.map(\.id)) }
    }

    private func buy(_ p: Product, token: String) {
        Task {
            switch await app.store.purchase(p, appAccountToken: token) {
            case .purchased: message = "Thank you. Your \(p.displayName) subscription is active."; await load()
            case .pending: message = "Your purchase is waiting for approval (for example Ask to Buy). Access opens as soon as it’s approved."
            case .cancelled: break
            case .failed(let m): Haptics.error(); message = m
            }
        }
    }
}

private struct ProductCard: View {
    let info: BillingState.Product
    let product: Product
    let current: Bool
    let busy: Bool
    let buy: () -> Void

    var body: some View {
        Card {
            HStack(alignment: .firstTextBaseline) {
                Text(product.displayName.isEmpty ? info.plan.capitalized : product.displayName).font(.tHeadline).foregroundStyle(Theme.text)
                if info.plan == "premium" { Badge(text: "Most complete", color: Theme.accent2) }
                Spacer()
                VStack(alignment: .trailing) {
                    Text(product.displayPrice).font(.tFigureSmall).foregroundStyle(Theme.text)
                    Text(info.interval == "annual" ? "per year" : "per month").font(.caption).foregroundStyle(Theme.text3)
                }
            }
            if let intro = product.subscription?.introductoryOffer, intro.paymentMode == .freeTrial {
                Badge(text: "Free for \(intro.period.value) \(unit(intro.period.unit, intro.period.value))", color: Theme.up, icon: "gift")
            }
            ForEach(info.features.prefix(6), id: \.self) { f in
                Label(f, systemImage: "checkmark").font(.footnote).foregroundStyle(Theme.text2)
            }
            if current {
                Label("Your current plan", systemImage: "checkmark.seal.fill").font(.subheadline.weight(.semibold)).foregroundStyle(Theme.up)
            } else {
                PrimaryButton(title: "Subscribe", loading: busy, action: buy).disabled(busy)
                    .accessibilityHint("\(product.displayPrice) \(info.interval == "annual" ? "per year" : "per month"), renews automatically")
            }
        }
    }

    private func unit(_ u: Product.SubscriptionPeriod.Unit, _ n: Int) -> String {
        switch u { case .day: return n == 1 ? "day" : "days"; case .week: return n == 1 ? "week" : "weeks"; case .month: return n == 1 ? "month" : "months"; case .year: return n == 1 ? "year" : "years"; @unknown default: return "" }
    }
}

/// Signed in, but access is not active: waitlist, ended or suspended.
struct AccessGateView: View {
    let state: String
    @Environment(AppState.self) private var app
    @State private var showDelete = false
    @State private var refreshing = false

    var body: some View {
        NavigationStack {
            ScreenScroll(refresh: { await app.refreshMe() }) {
                Card {
                    Image(systemName: icon).font(.largeTitle).foregroundStyle(Theme.accent)
                    Text(title).font(.tTitle).foregroundStyle(Theme.text)
                    Text(text).foregroundStyle(Theme.text2)
                    if let m = app.me { Text("Signed in as \(m.user.email)").font(.caption).foregroundStyle(Theme.text3) }
                    SecondaryButton(title: "Check again", icon: "arrow.clockwise") {
                        Task { refreshing = true; await app.refreshMe(); refreshing = false }
                    }
                }
                if state == "pending" || state == "expired" { PlanView(embedded: true) }
                Card {
                    Button("Sign out") { Task { await app.signOut() } }.foregroundStyle(Theme.text)
                    Divider().overlay(Theme.border)
                    NavigationLink("Delete account") { DeleteAccountView() }.foregroundStyle(Theme.down)
                    Divider().overlay(Theme.border)
                    Link("Contact support", destination: AppConfig.supportURL)
                }
            }
            .navigationTitle("Treidify").navigationBarTitleDisplayMode(.inline)
        }
    }

    private var icon: String { state == "pending" ? "hourglass" : state == "expired" ? "calendar.badge.exclamationmark" : "hand.raised" }
    private var title: String { state == "pending" ? "You’re on the waitlist" : state == "expired" ? "Your access has ended" : "Access is paused" }
    private var text: String {
        switch state {
        case "pending": return "Treidify opens accounts in small groups. We’ll email you when yours is approved. A subscription opens access straight away when subscriptions are available."
        case "expired": return "Renew your plan to keep using your dashboard, analytics and AI Coach. Your data is kept."
        default: return "This account isn’t active right now. If you think this is a mistake, contact support@treidify.com."
        }
    }
}
