import SwiftUI
import TreidifyCore

/// MT4/MT5 connections: status, last sync, sync now, disconnect or delete.
struct AccountsView: View {
    @Environment(AppState.self) private var app
    @State private var state: Loadable<AccountsResponse> = .idle

    var body: some View {
        ScreenScroll(refresh: load) {
            LoadableView(state: state, retry: load) { r in
                if r.accounts.isEmpty { EmptyStateView(icon: "link.badge.plus", title: "No accounts yet", message: "Connect MetaTrader 4 or 5 with an investor (read-only) password.") }
                ForEach(r.accounts) { a in
                    Button { app.push(.accountDetail(a)) } label: { AccountRow(a: a) }.buttonStyle(PressStyle())
                }
                Card {
                    Text("\(r.accounts.filter { !$0.sample }.count) of \(r.limit) accounts on your plan").font(.footnote).foregroundStyle(Theme.text2)
                    if !r.syncAvailable { Text("Account sync is temporarily unavailable. Existing data stays visible.").font(.caption).foregroundStyle(Theme.warn) }
                    PrimaryButton(title: "Connect account", icon: "plus") { app.push(.connectAccount) }
                        .disabled(!r.syncAvailable || r.accounts.filter { !$0.sample }.count >= r.limit)
                }
            }
        }
        .screen("Accounts", large: false)
        .task { await load() }
    }

    private func load() async { await $state.run { try await APIClient.shared.send(API.accounts, as: AccountsResponse.self) } }
}

struct AccountRow: View {
    let a: TradingAccount
    var body: some View {
        Card {
            HStack {
                Image(systemName: a.sample ? "sparkles" : "building.columns.fill").foregroundStyle(Theme.accent).frame(width: 28)
                VStack(alignment: .leading, spacing: 2) {
                    Text(a.label).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.text)
                    Text("\(a.platform.uppercased()) · \(a.login) · \(a.server)").font(.caption).foregroundStyle(Theme.text3).lineLimit(1)
                }
                Spacer()
                StatusPill(status: a.sample ? "sample" : a.status)
            }
            if let e = a.lastError, !a.sample { Text(e).font(.caption).foregroundStyle(Theme.down).lineLimit(2) }
            else if let s = a.lastSyncAt { Text("Synced \(Fmt.relative(s))").font(.caption).foregroundStyle(Theme.text3) }
        }
    }
}

struct StatusPill: View {
    let status: String?
    var body: some View {
        let (label, color): (String, Color) = switch status {
        case "connected", "active", "synced": ("Connected", Theme.up)
        case "syncing", "deploying", "connecting", "pending": ("Connecting", Theme.warn)
        case "error", "failed": ("Needs attention", Theme.down)
        case "disconnected": ("Disconnected", Theme.text3)
        case "sample": ("Sample", Theme.warn)
        default: (status?.capitalized ?? "Unknown", Theme.text3)
        }
        Badge(text: label, color: color)
    }
}

struct ConnectAccountView: View {
    @Environment(AppState.self) private var app
    @Environment(\.dismiss) private var dismiss
    @State private var platform = "mt5"
    @State private var server = ""
    @State private var login = ""
    @State private var password = ""
    @State private var confirmed = false
    @State private var busy = false
    @State private var error: String?

    var body: some View {
        ScreenScroll {
            Card {
                PillPicker(options: [("mt5", "MetaTrader 5"), ("mt4", "MetaTrader 4")], selection: $platform)
                TextField("Broker server (e.g. ICMarketsSC-Live07)", text: $server).textInputAutocapitalization(.never).autocorrectionDisabled().modifier(FieldStyle())
                TextField("Account number", text: $login).keyboardType(.numberPad).textContentType(.username).modifier(FieldStyle())
                SecureField("Investor password", text: $password).textContentType(.password).modifier(FieldStyle())
                Text("Use the investor (read-only) password from your broker, not the master password. Treidify can read your history and positions but can never place or close trades.")
                    .font(.caption).foregroundStyle(Theme.text3)
                Toggle(isOn: $confirmed) { Text("This is my investor (read-only) password").font(.subheadline) }.tint(Theme.accent)
                if let error { Text(error).font(.footnote).foregroundStyle(Theme.down) }
                PrimaryButton(title: "Connect", icon: "link", loading: busy, action: connect)
                    .disabled(!Validation.isMTServer(server) || !Validation.isMTLogin(login) || password.count < 4 || !confirmed || busy)
            }
            Card {
                Label("Your password is sent over an encrypted connection to MetaApi, the provider that reads MetaTrader accounts for Treidify, and is not stored on this iPhone.", systemImage: "lock.shield")
                    .font(.caption).foregroundStyle(Theme.text2)
            }
        }
        .screen("Connect account", large: false)
    }

    private func connect() {
        busy = true; error = nil
        Task {
            defer { busy = false }
            do {
                let r = try await APIClient.shared.send(API.connectAccount(platform: platform, server: server.trimmingCharacters(in: .whitespaces), login: login, password: password), as: ActionResult.self)
                password = ""
                Haptics.success()
                app.toast = r.message ?? "Connecting. The first sync can take a few minutes."
                dismiss()
            } catch { Haptics.error(); self.error = error.localizedDescription }
        }
    }
}

/// Live balance and equity, connection progress, sync now, disconnect and delete.
struct AccountDetailView: View {
    let account: TradingAccount
    @Environment(AppState.self) private var app
    @Environment(\.dismiss) private var dismiss
    @State private var state: Loadable<AccountDetail> = .idle
    @State private var syncing = false
    @State private var confirm: String?

    var body: some View {
        ScreenScroll(refresh: load) {
            AccountRow(a: account)
            if account.sample {
                Card {
                    Text("This sample account shows how Treidify works with example trades. It isn’t connected to a broker.").font(.footnote).foregroundStyle(Theme.text2)
                    SecondaryButton(title: "Remove sample account", icon: "trash", role: .destructive) { confirm = "demo" }
                }
            } else {
                LoadableView(state: state, retry: load) { d in
                    Card {
                        SectionTitle(title: "Live", trailing: d.live.asOf.map { "as of " + Fmt.relative($0) })
                        let cur = d.live.currency ?? account.currency
                        KeyValueRow(key: "Balance", value: Fmt.money(d.live.balance, currency: cur))
                        KeyValueRow(key: "Equity", value: Fmt.money(d.live.equity, currency: cur))
                        KeyValueRow(key: "Floating P&L", value: Fmt.money(d.live.floating, currency: cur, signed: true), tint: Theme.pnl(d.live.floating))
                        KeyValueRow(key: "Margin", value: Fmt.money(d.live.margin, currency: cur))
                        KeyValueRow(key: "Free margin", value: Fmt.money(d.live.freeMargin, currency: cur))
                        if let e = d.live.error { Text(e).font(.caption).foregroundStyle(Theme.down) }
                    }
                    Card {
                        SectionTitle(title: "Connection")
                        KeyValueRow(key: "Status", value: d.progress.status?.capitalized ?? d.progress.phase.capitalized)
                        if let m = d.progress.accessMode { KeyValueRow(key: "Access", value: m == "investor" ? "Read-only" : m.capitalized) }
                        if let m = d.progress.message { Text(m).font(.caption).foregroundStyle(Theme.text3) }
                        if let s = d.live.lastSyncAt { KeyValueRow(key: "Last sync", value: Fmt.relative(s)) }
                        SecondaryButton(title: syncing ? "Syncing…" : "Sync now", icon: "arrow.triangle.2.circlepath") { sync() }.disabled(syncing)
                    }
                }
                Card {
                    SecondaryButton(title: "Disconnect (keep history)", icon: "bolt.horizontal.circle") { confirm = "disconnect" }
                    SecondaryButton(title: "Delete account and its data", icon: "trash", role: .destructive) { confirm = "delete" }
                }
            }
        }
        .screen(account.label, large: false)
        .task { if !account.sample { await load() } }
        .confirmationDialog(confirmTitle, isPresented: Binding(get: { confirm != nil }, set: { if !$0 { confirm = nil } }), titleVisibility: .visible) {
            Button(confirm == "disconnect" ? "Disconnect" : "Delete", role: .destructive) { if let c = confirm { remove(c) } }
        } message: { Text(confirmMessage) }
    }

    private var confirmTitle: String { confirm == "disconnect" ? "Disconnect \(account.label)?" : "Delete \(account.label)?" }
    private var confirmMessage: String {
        switch confirm {
        case "disconnect": return "Syncing stops and Treidify’s access at the broker is revoked. Your synced history stays."
        case "demo": return "The sample account and its example trades are removed."
        default: return "The connection and all synced trades, journal notes and snapshots for this account are deleted. This can’t be undone."
        }
    }

    private func load() async { await $state.run { try await APIClient.shared.send(API.account(account.id), as: AccountDetail.self) } }

    private func sync() {
        syncing = true
        Task {
            defer { syncing = false }
            do { let r = try await APIClient.shared.send(API.syncAccount(account.id), as: ActionResult.self); Haptics.success(); app.toast = r.message ?? "Synced"; await load() }
            catch { Haptics.error(); app.toast = error.localizedDescription }
        }
    }

    private func remove(_ mode: String) {
        Task {
            do {
                switch mode {
                case "demo": try await APIClient.shared.send(API.removeDemoAccount)
                case "disconnect": try await APIClient.shared.send(API.disconnectAccount(account.id))
                default: try await APIClient.shared.send(API.deleteAccount(account.id))
                }
                Haptics.success()
                if mode != "disconnect" { if app.accountId == account.id { app.accountId = nil }; dismiss() } else { await load() }
            } catch { app.toast = error.localizedDescription }
        }
    }
}
