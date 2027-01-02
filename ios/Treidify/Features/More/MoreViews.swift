import AuthenticationServices
import SwiftUI
import TreidifyCore
import UserNotifications

struct MoreView: View {
    @Environment(AppState.self) private var app

    var body: some View {
        List {
            if let m = app.me {
                Section {
                    Button { app.push(.profile) } label: {
                        HStack(spacing: 12) {
                            Avatar(name: m.user.name)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(m.user.name).font(.headline).foregroundStyle(Theme.text)
                                Text(m.user.email).font(.caption).foregroundStyle(Theme.text3)
                            }
                            Spacer()
                            Badge(text: m.plan.name)
                        }
                    }
                }
            }
            Section("Trading") {
                row("Accounts", "building.columns", .accounts)
                row("Analytics", "chart.pie", .performance)
                row("Journal", "book", .journal)
            }
            Section("Community") {
                row("Community feed", "bubble.left.and.bubble.right", .community)
                row("Notifications", "bell", .notifications)
            }
            Section("Account") {
                row("Plan and billing", "creditcard", .plan)
                row("Notifications", "bell.badge", .settingsNotifications)
                row("Security and sign-in", "lock.shield", .settingsSecurity)
                row("Privacy and AI", "hand.raised", .settingsPrivacy)
            }
            Section("Help and legal") {
                Link(destination: AppConfig.supportURL) { Label("Contact support", systemImage: "questionmark.circle") }
                Link(destination: AppConfig.termsURL) { Label("Terms of Service", systemImage: "doc.text") }
                Link(destination: AppConfig.privacyURL) { Label("Privacy Policy", systemImage: "lock.doc") }
                Link(destination: AppConfig.riskURL) { Label("Risk disclosure", systemImage: "exclamationmark.triangle") }
            }
            Section {
                Button("Sign out") { Task { await app.signOut() } }.foregroundStyle(Theme.text)
                row("Delete account", "trash", .deleteAccount, tint: Theme.down)
            } footer: {
                Text("Treidify \(AppConfig.appVersion) (\(AppConfig.build)). Analytics and market information only; not investment advice.").font(.caption2)
            }
        }
        .scrollContentBackground(.hidden)
        .background(AppBackground())
        .screen("More")
    }

    private func row(_ title: String, _ icon: String, _ r: Route, tint: Color = Theme.text) -> some View {
        NavigationLink(value: r) { Label(title, systemImage: icon).foregroundStyle(tint) }
    }
}

struct NotificationsView: View {
    @State private var state: Loadable<NotificationsResponse> = .idle
    @Environment(AppState.self) private var app
    var body: some View {
        ScreenScroll(refresh: load) {
            LoadableView(state: state, retry: load) { n in
                if n.items.isEmpty { EmptyStateView(icon: "bell", title: "No notifications", message: "Account, billing and community updates appear here.") }
                else {
                    Card {
                        ForEach(n.items) { i in
                            Button { if let h = i.href, let l = DeepLink.parse(href: h) { app.open(l) } } label: {
                                HStack(alignment: .top, spacing: 10) {
                                    Circle().fill(i.read ? Color.clear : Theme.pink).frame(width: 8, height: 8).padding(.top, 6)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(i.title).font(.subheadline.weight(i.read ? .regular : .semibold)).foregroundStyle(Theme.text)
                                        if let b = i.body { Text(b).font(.footnote).foregroundStyle(Theme.text2) }
                                        Text(Fmt.relative(i.createdAt)).font(.caption2).foregroundStyle(Theme.text3)
                                    }
                                    Spacer()
                                }
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("\(i.read ? "" : "Unread. ")\(i.title). \(i.body ?? "")")
                            if i.id != n.items.last?.id { Divider().overlay(Theme.border) }
                        }
                    }
                }
            }
        }
        .screen("Notifications", large: false)
        .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Mark all read") { Task { try? await APIClient.shared.send(API.markAllRead); await load() } } } }
        .task { await load() }
    }
    private func load() async { await $state.run { try await APIClient.shared.send(API.notifications, as: NotificationsResponse.self) } }
}

/// Push is opt-in: iOS only asks for permission when the person turns it on here.
struct NotificationSettingsView: View {
    @Environment(AppState.self) private var app
    @State private var prefs: [PushPref] = []
    @State private var error: String?

    var body: some View {
        List {
            Section {
                switch app.notifier.status {
                case .authorized, .provisional, .ephemeral:
                    Label("Push notifications are on for this iPhone", systemImage: "checkmark.circle.fill").foregroundStyle(Theme.up)
                case .denied:
                    Text("Notifications are turned off for Treidify in iPhone Settings.")
                    Button("Open iPhone Settings") { if let u = URL(string: UIApplication.openNotificationSettingsURLString) { UIApplication.shared.open(u) } }
                default:
                    Button("Turn on push notifications") { Task { if await app.notifier.requestPermission() { await app.notifier.upload() } } }
                }
            } footer: { Text("Choose below which updates may send a push. They always appear in Notifications inside the app.") }
            Section("Send a push for") {
                ForEach($prefs) { $p in
                    Toggle(isOn: $p.push) {
                        VStack(alignment: .leading, spacing: 2) { Text(p.title); Text(p.detail).font(.caption).foregroundStyle(Theme.text3) }
                    }
                    .tint(Theme.accent)
                    .onChange(of: p.push) { _, _ in save() }
                }
            }
            if let error { Text(error).foregroundStyle(Theme.down) }
        }
        .scrollContentBackground(.hidden).background(AppBackground())
        .screen("Notifications", large: false)
        .task {
            await app.notifier.refreshStatus()
            if let r = try? await APIClient.shared.send(API.notifications, as: NotificationsResponse.self) { prefs = r.prefs }
        }
    }

    private func save() {
        let snapshot = prefs.map { ($0.id, $0.push) }
        Task { do { try await APIClient.shared.send(API.setPush(snapshot)) } catch { self.error = error.localizedDescription } }
    }
}

struct SecurityView: View {
    @Environment(AppState.self) private var app
    @State private var lockOn = false
    @State private var current = ""
    @State private var new = ""
    @State private var message: String?
    @State private var busy = false
    @State private var appleNonce = ""

    var body: some View {
        List {
            if let name = app.lock.biometryName {
                Section {
                    Toggle("Lock with \(name)", isOn: Binding(get: { app.lock.enabled }, set: { on in Task { _ = await app.lock.setEnabled(on) } })).tint(Theme.accent)
                } footer: { Text("Asks for \(name) when you open Treidify and after a minute in the background.") }
            }
            if let m = app.me {
                Section("Sign-in methods") {
                    methodRow("Email and password", on: m.signInMethods.contains("credential"))
                    HStack {
                        methodRow("Apple", on: m.signInMethods.contains("apple"))
                        if !m.signInMethods.contains("apple") {
                            SignInWithAppleButton(.continue) { r in appleNonce = AuthService.randomNonce(); r.requestedScopes = [.email]; r.nonce = AuthService.sha256(appleNonce) } onCompletion: { res in
                                if case .success(let a) = res, let c = a.credential as? ASAuthorizationAppleIDCredential {
                                    Task { do { try await app.auth.linkApple(c, rawNonce: appleNonce); message = "Apple is linked."; await app.refreshMe() } catch { message = error.localizedDescription } }
                                }
                            }
                            .frame(width: 140, height: 34)
                        }
                    }
                    HStack {
                        methodRow("Google", on: m.signInMethods.contains("google"))
                        if !m.signInMethods.contains("google"), AppConfig.googleClientID != nil {
                            Button("Link") { Task { do { try await app.auth.linkGoogle(anchor: keyWindow()); message = "Google is linked."; await app.refreshMe() } catch is CancellationError {} catch { message = error.localizedDescription } } }
                        }
                    }
                    Text("All methods open the same Treidify account, on the web and in the app.").font(.caption).foregroundStyle(Theme.text3)
                }
                if m.signInMethods.contains("credential") {
                    Section("Change password") {
                        SecureField("Current password", text: $current).textContentType(.password)
                        SecureField("New password (10+ characters)", text: $new).textContentType(.newPassword)
                        Button(busy ? "Saving…" : "Change password") {
                            busy = true
                            Task {
                                defer { busy = false }
                                do { _ = try await APIClient.shared.raw(API.changePassword(current: current, new: new)); message = "Password changed. Other devices were signed out."; current = ""; new = "" }
                                catch { message = "That didn’t work. Check your current password." }
                            }
                        }
                        .disabled(current.isEmpty || Validation.passwordProblem(new) != nil || busy)
                    }
                }
                Section { Text(m.user.twoFactorEnabled ? "Two-step verification is on." : "Two-step verification can be turned on at app.treidify.com › Settings › Security.").font(.footnote) }
            }
            if let message { Section { Text(message).font(.footnote) } }
        }
        .scrollContentBackground(.hidden).background(AppBackground())
        .screen("Security", large: false)
    }

    private func methodRow(_ t: String, on: Bool) -> some View {
        HStack { Text(t); Spacer(); if on { Image(systemName: "checkmark.circle.fill").foregroundStyle(Theme.up).accessibilityLabel("Linked") } }
    }
}

struct PrivacyView: View {
    @Environment(AppState.self) private var app
    var body: some View {
        List {
            Section {
                Toggle("Allow AI features", isOn: Binding(get: { app.me?.profile?.aiConsent ?? false }, set: { v in Task { try? await app.updateProfile(["aiConsent": v]) } })).tint(Theme.accent)
            } header: { Text("AI") } footer: {
                Text("When on, the data needed for the AI feature you use is sent to Anthropic (Claude): trade statistics for coach reviews, the headline for news explanations, the screenshot for chart analysis. Turn it off any time; nothing more is sent.")
            }
            Section("Your data") {
                Text("Treidify stores your profile, connected account metadata, synced trades, journal notes and community posts to run the service. We don’t sell data or track you across other apps.").font(.footnote)
                Link("Privacy Policy", destination: AppConfig.privacyURL)
                NavigationLink("Delete account and data", value: Route.deleteAccount).foregroundStyle(Theme.down)
            }
        }
        .scrollContentBackground(.hidden).background(AppBackground())
        .screen("Privacy", large: false)
    }
}

struct ProfileView: View {
    @Environment(AppState.self) private var app
    @State private var name = ""
    @State private var timezone = TimeZone.current.identifier
    @State private var message: String?

    var body: some View {
        List {
            Section("Profile") {
                TextField("Name", text: $name).textContentType(.name)
                if let m = app.me { LabeledContent("Email", value: m.user.email) }
                Picker("Time zone", selection: $timezone) {
                    ForEach(Array(Set(TimeZone.knownTimeZoneIdentifiers + [timezone])).sorted(), id: \.self) { Text($0).tag($0) }
                }
            }
            Section {
                Button("Save") {
                    Task { do { try await app.updateProfile(["name": name.trimmingCharacters(in: .whitespaces), "timezone": timezone]); message = "Saved"; Haptics.success() } catch { message = error.localizedDescription } }
                }
                .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                if let message { Text(message).font(.footnote) }
            }
        }
        .scrollContentBackground(.hidden).background(AppBackground())
        .screen("Profile", large: false)
        .onAppear { name = app.me?.user.name ?? ""; timezone = app.me?.profile?.timezone ?? timezone }
    }
}

/// In-app account deletion (guideline 5.1.1(v)): deletes the Treidify account and its data right away.
struct DeleteAccountView: View {
    @Environment(AppState.self) private var app
    @State private var password = ""
    @State private var typed = ""
    @State private var busy = false
    @State private var error: String?
    @State private var done: String?
    @State private var appleNonce = ""
    @State private var reauthed = false

    private var methods: [String] { app.me?.signInMethods ?? [] }
    private var usesPassword: Bool { methods.contains("credential") }

    var body: some View {
        ScreenScroll {
            if let done {
                Card {
                    Label("Account deleted", systemImage: "checkmark.circle.fill").font(.tHeadline).foregroundStyle(Theme.up)
                    Text(done).foregroundStyle(Theme.text2)
                    PrimaryButton(title: "Close") { app.sessionEnded() }
                }
            } else {
                Card {
                    Label("This can’t be undone", systemImage: "exclamationmark.triangle.fill").font(.tHeadline).foregroundStyle(Theme.down)
                    Text("Deleting your account removes your profile, connected MetaTrader accounts (access is revoked), synced trades, journal, AI reviews, community posts and notifications, on the web and in the app.").font(.subheadline).foregroundStyle(Theme.text2)
                    Text("A subscription from treidify.com is cancelled. An App Store subscription is billed by Apple: cancel it in iPhone Settings › Apple Account › Subscriptions.").font(.footnote).foregroundStyle(Theme.text3)
                }
                Card {
                    if usesPassword {
                        SecureField("Your password", text: $password).textContentType(.password).modifier(FieldStyle())
                    } else if !reauthed {
                        Text("Confirm it’s you by signing in again.").font(.subheadline).foregroundStyle(Theme.text2)
                        if methods.contains("apple") {
                            SignInWithAppleButton(.continue) { r in appleNonce = AuthService.randomNonce(); r.requestedScopes = []; r.nonce = AuthService.sha256(appleNonce) } onCompletion: { res in
                                if case .success(let a) = res, let c = a.credential as? ASAuthorizationAppleIDCredential { reauthApple(c) }
                            }
                            .frame(height: 48)
                        }
                        if methods.contains("google") && AppConfig.googleClientID != nil {
                            SecondaryButton(title: "Continue with Google") { reauthGoogle() }
                        }
                    } else {
                        Label("Confirmed", systemImage: "checkmark.seal.fill").foregroundStyle(Theme.up)
                    }
                    TextField("Type DELETE to confirm", text: $typed).textInputAutocapitalization(.characters).autocorrectionDisabled().modifier(FieldStyle())
                        .accessibilityIdentifier("delete-confirm")
                    if let error { Text(error).font(.footnote).foregroundStyle(Theme.down) }
                    SecondaryButton(title: busy ? "Deleting…" : "Delete my account", icon: "trash", role: .destructive) { delete(appleCode: nil) }
                        .disabled(typed != "DELETE" || busy || (usesPassword ? password.isEmpty : !reauthed))
                }
            }
        }
        .screen("Delete account", large: false)
    }

    private func reauthApple(_ c: ASAuthorizationAppleIDCredential) {
        Task {
            if await confirmSameUser({ try await app.auth.signInWithApple(c, rawNonce: appleNonce) }) {
                // The unused authorization code lets the server revoke Sign in with Apple tokens on deletion.
                pendingAppleCode = c.authorizationCode.flatMap { String(data: $0, encoding: .utf8) }
            }
        }
    }

    /// Re-authentication must land on the same Treidify account; if another Apple/Google account was picked, that
    /// new session is signed out and the original one is kept, so the wrong account can never be deleted.
    private func confirmSameUser(_ work: () async throws -> Void) async -> Bool {
        let originalId = app.me?.user.id
        let oldToken = APIClient.shared.token
        do {
            try await work()
            let m = try await APIClient.shared.send(API.me, as: Me.self)
            guard m.user.id == originalId else {
                _ = try? await APIClient.shared.raw(API.signOut())
                if let oldToken { Keychain.set(oldToken, for: Keychain.sessionToken) }
                error = "That sign-in belongs to a different Treidify account. Use the account you normally sign in with."
                return false
            }
            reauthed = true
            return true
        } catch is CancellationError { return false }
        catch {
            if let oldToken, APIClient.shared.token != oldToken, reauthed == false { Keychain.set(oldToken, for: Keychain.sessionToken) }
            self.error = error.localizedDescription
            return false
        }
    }

    @State private var pendingAppleCode: String?

    private func reauthGoogle() {
        Task { _ = await confirmSameUser({ try await app.auth.signInWithGoogle(anchor: keyWindow()) }) }
    }

    private func delete(appleCode: String?) {
        busy = true; error = nil
        Task {
            defer { busy = false }
            do {
                await app.notifier.unregister()
                let r = try await APIClient.shared.send(API.deleteMyAccount(password: usesPassword ? password : nil, appleAuthorizationCode: appleCode ?? pendingAppleCode), as: DeleteResult.self)
                Keychain.delete(Keychain.sessionToken)
                Haptics.success()
                done = r.message
            } catch APIError.reauthRequired(let m) { reauthed = false; error = m }
            catch { Haptics.error(); self.error = error.localizedDescription }
        }
    }
}
