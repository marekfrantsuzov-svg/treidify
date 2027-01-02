import AuthenticationServices
import SwiftUI
import TreidifyCore

/// Sign in or create a Treidify account. The same account works on treidify.com: Apple, Google and email all land
/// on one account per email (the server links them), so nobody ends up with duplicates.
struct SignInView: View {
    enum Mode { case signIn, signUp }
    @Environment(AppState.self) private var app
    @State private var mode: Mode = .signIn
    @State private var name = ""
    @State private var email = ""
    @State private var password = ""
    @State private var busy = false
    @State private var error: String?
    @State private var showTwoFactor = false
    @State private var showForgot = false
    @State private var verifyEmail: String?
    @State private var appleNonce = ""
    /// Which sign-in methods the server has switched on (from /api/health). Unknown = show them all.
    @State private var serverSignIn: (apple: Bool, google: Bool)?
    @FocusState private var focus: Field?
    enum Field { case name, email, password }

    var body: some View {
        ScrollView {
            VStack(spacing: Space.l) {
                header
                if let verifyEmail { verifyCard(verifyEmail) } else { form }
                legal
            }
            .padding(.horizontal, Space.l)
            .padding(.vertical, Space.xl)
            .frame(maxWidth: 480)
            .frame(maxWidth: .infinity)
        }
        .scrollDismissesKeyboard(.interactively)
        .sheet(isPresented: $showTwoFactor) { TwoFactorView() }
        .sheet(isPresented: $showForgot) { ForgotPasswordView(email: email) }
        .sheet(item: Binding(get: { app.resetToken.map(ResetToken.init) }, set: { app.resetToken = $0?.id })) { t in ResetPasswordView(token: t.id) }
        .task { serverSignIn = await Self.loadServerSignIn() }
    }

    /// Hides Apple or Google until the server has their keys, so no button leads to an error.
    private static func loadServerSignIn() async -> (apple: Bool, google: Bool)? {
        struct Health: Decodable { struct SignIn: Decodable { let apple: Bool; let google: Bool }; let signIn: SignIn }
        var req = URLRequest(url: AppConfig.apiBase.appendingPathComponent("api/health"))
        req.timeoutInterval = 10
        guard let (data, resp) = try? await URLSession.shared.data(for: req), (resp as? HTTPURLResponse)?.statusCode == 200,
              let h = try? JSONDecoder().decode(Health.self, from: data) else { return nil }
        return (h.signIn.apple, h.signIn.google)
    }

    private var header: some View {
        VStack(spacing: Space.s) {
            BrandMark(size: 64)
            Text("Treidify").font(.largeTitle.weight(.bold)).foregroundStyle(Theme.text)
            Text("Your Trading Intelligence").font(.subheadline).foregroundStyle(Theme.text2)
        }
        .padding(.bottom, Space.s)
    }

    private var showApple: Bool { serverSignIn?.apple != false }
    private var showGoogle: Bool { AppConfig.googleClientID != nil && serverSignIn?.google != false }

    private var form: some View {
        Card(padding: Space.l) {
            PillPicker(options: [(Mode.signIn, "Sign in"), (Mode.signUp, "Create account")], selection: $mode)
                .padding(.bottom, Space.xs)

            VStack(spacing: Space.s) {
                if showApple {
                    SignInWithAppleButton(mode == .signUp ? .signUp : .signIn) { req in
                        appleNonce = AuthService.randomNonce()
                        req.requestedScopes = [.fullName, .email]
                        req.nonce = AuthService.sha256(appleNonce)
                    } onCompletion: { result in apple(result) }
                    .signInWithAppleButtonStyle(.white)
                    .frame(height: 50)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .accessibilityIdentifier("apple-sign-in")
                }
                if showGoogle {
                    Button { google() } label: {
                        HStack(spacing: 10) {
                            Image("GoogleG").resizable().frame(width: 18, height: 18)
                            Text("Continue with Google").font(.body.weight(.semibold))
                        }
                        .frame(maxWidth: .infinity).frame(height: 50)
                        .foregroundStyle(Theme.text)
                        .background(Theme.surfaceInset, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Theme.borderStrong))
                    }
                    .buttonStyle(PressStyle())
                    .accessibilityIdentifier("google-sign-in")
                }
            }

            if showApple || showGoogle { HStack { line; Text("or with email").font(.caption).foregroundStyle(Theme.text3); line }.padding(.vertical, 4) }

            VStack(spacing: Space.s) {
                if mode == .signUp {
                    field("Name", text: $name, content: .name, f: .name)
                }
                field("Email", text: $email, content: .username, f: .email, keyboard: .emailAddress)
                SecureField("Password", text: $password)
                    .textContentType(mode == .signUp ? .newPassword : .password)
                    .focused($focus, equals: .password)
                    .submitLabel(.go)
                    .onSubmit(submit)
                    .modifier(FieldStyle())
                    .accessibilityIdentifier("password")
                if mode == .signUp { Text("At least 10 characters.").font(.caption).foregroundStyle(Theme.text3).frame(maxWidth: .infinity, alignment: .leading) }
            }

            if let error {
                Label(error, systemImage: "exclamationmark.circle").font(.footnote).foregroundStyle(Theme.down)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityIdentifier("auth-error")
            }

            PrimaryButton(title: mode == .signIn ? "Sign in" : "Create account", loading: busy, action: submit)
                .disabled(!canSubmit || busy)
                .accessibilityIdentifier("submit")

            if mode == .signIn {
                Button("Forgot password?") { showForgot = true }
                    .font(.footnote.weight(.semibold)).foregroundStyle(Theme.accent)
                    .frame(maxWidth: .infinity)
            } else {
                Text("New accounts join the Treidify waitlist and open once approved, or straight away with a subscription.")
                    .font(.caption).foregroundStyle(Theme.text3)
            }
        }
    }

    private var line: some View { Rectangle().fill(Theme.border).frame(height: 1) }

    private func verifyCard(_ mail: String) -> some View {
        Card(padding: Space.l) {
            Image(systemName: "envelope.badge").font(.largeTitle).foregroundStyle(Theme.accent)
            Text("Check your email").font(.tTitle).foregroundStyle(Theme.text)
            Text("We sent a confirmation link to \(mail). Open it on this iPhone, then sign in.").foregroundStyle(Theme.text2)
            PrimaryButton(title: "Back to sign in") { verifyEmail = nil; mode = .signIn }
            Button("Send the link again") {
                Task { try? await app.auth.resendVerification(email: mail); app.toast = "Link sent" }
            }
            .font(.footnote.weight(.semibold)).foregroundStyle(Theme.accent).frame(maxWidth: .infinity)
        }
    }

    private var legal: some View {
        VStack(spacing: 6) {
            markdownText("By continuing you agree to the [Terms](\(AppConfig.termsURL.absoluteString)) and [Privacy Policy](\(AppConfig.privacyURL.absoluteString)).")
            Text("Treidify does not place trades or give personal investment advice.")
        }
        .font(.caption).foregroundStyle(Theme.text3).multilineTextAlignment(.center)
    }

    private func field(_ title: String, text: Binding<String>, content: UITextContentType, f: Field, keyboard: UIKeyboardType = .default) -> some View {
        TextField(title, text: text)
            .textContentType(content)
            .keyboardType(keyboard)
            .textInputAutocapitalization(f == .name ? .words : .never)
            .autocorrectionDisabled()
            .focused($focus, equals: f)
            .submitLabel(.next)
            .onSubmit { focus = f == .name ? .email : .password }
            .modifier(FieldStyle())
            .accessibilityIdentifier(f == .email ? "email" : "name")
    }

    private var canSubmit: Bool {
        Validation.isEmail(email) && !password.isEmpty && (mode == .signIn || (!name.trimmingCharacters(in: .whitespaces).isEmpty && Validation.passwordProblem(password) == nil))
    }

    private func submit() {
        guard canSubmit, !busy else {
            if mode == .signUp, let p = Validation.passwordProblem(password) { error = p }
            return
        }
        error = nil; busy = true; focus = nil
        Task {
            defer { busy = false }
            do {
                if mode == .signIn {
                    switch try await app.auth.signIn(email: email, password: password) {
                    case .signedIn: await app.didSignIn()
                    case .needsTwoFactor: showTwoFactor = true
                    case .verifyEmail(let m): verifyEmail = m
                    }
                } else {
                    if case .verifyEmail(let m) = try await app.auth.signUp(name: name, email: email, password: password) { verifyEmail = m; password = "" }
                }
            } catch { fail(error) }
        }
    }

    private func apple(_ result: Result<ASAuthorization, Error>) {
        switch result {
        case .failure(let e):
            if (e as? ASAuthorizationError)?.code != .canceled { fail(e) }
        case .success(let a):
            guard let c = a.credential as? ASAuthorizationAppleIDCredential else { return }
            busy = true
            Task {
                defer { busy = false }
                do { try await app.auth.signInWithApple(c, rawNonce: appleNonce); await app.didSignIn() } catch { fail(error) }
            }
        }
    }

    private func google() {
        busy = true
        Task {
            defer { busy = false }
            do { try await app.auth.signInWithGoogle(anchor: keyWindow()); await app.didSignIn() }
            catch is CancellationError {}
            catch { fail(error) }
        }
    }

    private func fail(_ e: Error) {
        Haptics.error()
        if case APIError.rejected(let m, let code) = e {
            if code == "EMAIL_NOT_VERIFIED" { verifyEmail = email.lowercased(); return }
            error = m
        } else if case APIError.signedOut = e {
            error = "The email or password is incorrect."
        } else { error = e.localizedDescription }
    }
}

struct ResetToken: Identifiable { let id: String }

struct FieldStyle: ViewModifier {
    func body(content: Content) -> some View {
        content
            .padding(.horizontal, 14).frame(height: 50)
            .background(Theme.surfaceInset, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Theme.border))
            .foregroundStyle(Theme.text)
    }
}

struct TwoFactorView: View {
    @Environment(AppState.self) private var app
    @Environment(\.dismiss) private var dismiss
    @State private var code = ""
    @State private var backup = false
    @State private var busy = false
    @State private var error: String?

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: Space.m) {
                Text(backup ? "Enter one of your backup codes." : "Enter the 6-digit code from your authenticator app.").foregroundStyle(Theme.text2)
                TextField(backup ? "Backup code" : "123456", text: $code)
                    .textContentType(.oneTimeCode).keyboardType(backup ? .asciiCapable : .numberPad)
                    .textInputAutocapitalization(.never).autocorrectionDisabled()
                    .font(.title3.monospacedDigit()).modifier(FieldStyle())
                if let error { Text(error).font(.footnote).foregroundStyle(Theme.down) }
                PrimaryButton(title: "Verify", loading: busy) { verify() }.disabled(code.count < 6 || busy)
                Button(backup ? "Use authenticator code" : "Use a backup code") { backup.toggle(); code = "" }
                    .font(.footnote.weight(.semibold)).foregroundStyle(Theme.accent)
                Spacer()
            }
            .padding(Space.l)
            .background(AppBackground())
            .navigationTitle("Two-step verification").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
        }
    }

    private func verify() {
        busy = true; error = nil
        Task {
            defer { busy = false }
            do { try await app.auth.verifyTwoFactor(code: code.trimmingCharacters(in: .whitespaces), backup: backup); dismiss(); await app.didSignIn() }
            catch { Haptics.error(); self.error = (error as? APIError).map { if case .rejected(let m, _) = $0 { return m }; return $0.localizedDescription } ?? error.localizedDescription }
        }
    }
}

struct ForgotPasswordView: View {
    @Environment(AppState.self) private var app
    @Environment(\.dismiss) private var dismiss
    @State var email: String
    @State private var sent = false
    @State private var busy = false

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: Space.m) {
                if sent {
                    Label("If an account exists for \(email), a reset link is on its way. Open it on this iPhone.", systemImage: "envelope.open")
                        .foregroundStyle(Theme.text2)
                    PrimaryButton(title: "Done") { dismiss() }
                } else {
                    Text("We’ll email you a link to choose a new password.").foregroundStyle(Theme.text2)
                    TextField("Email", text: $email).textContentType(.username).keyboardType(.emailAddress)
                        .textInputAutocapitalization(.never).autocorrectionDisabled().modifier(FieldStyle())
                    PrimaryButton(title: "Send reset link", loading: busy) {
                        busy = true
                        Task { try? await app.auth.requestReset(email: email); busy = false; sent = true }
                    }
                    .disabled(!Validation.isEmail(email) || busy)
                }
                Spacer()
            }
            .padding(Space.l)
            .background(AppBackground())
            .navigationTitle("Reset password").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } } }
        }
    }
}

/// Opened from the reset email's universal link (app.treidify.com/reset-password?token=…).
struct ResetPasswordView: View {
    let token: String
    @Environment(AppState.self) private var app
    @Environment(\.dismiss) private var dismiss
    @State private var password = ""
    @State private var confirm = ""
    @State private var busy = false
    @State private var error: String?
    @State private var done = false

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: Space.m) {
                if done {
                    Label("Your password was changed. Sign in with the new one.", systemImage: "checkmark.seal.fill").foregroundStyle(Theme.up)
                    PrimaryButton(title: "Sign in") { dismiss() }
                } else {
                    SecureField("New password", text: $password).textContentType(.newPassword).modifier(FieldStyle())
                    SecureField("Repeat new password", text: $confirm).textContentType(.newPassword).modifier(FieldStyle())
                    Text(Validation.passwordProblem(password) ?? (confirm.isEmpty || confirm == password ? " " : "The passwords don’t match."))
                        .font(.caption).foregroundStyle(Theme.text3)
                    if let error { Text(error).font(.footnote).foregroundStyle(Theme.down) }
                    PrimaryButton(title: "Save new password", loading: busy) {
                        busy = true; error = nil
                        Task {
                            defer { busy = false }
                            do { try await app.auth.resetPassword(token: token, newPassword: password); done = true; Haptics.success() }
                            catch { self.error = "This link has expired or was already used. Ask for a new one." }
                        }
                    }
                    .disabled(Validation.passwordProblem(password) != nil || password != confirm || busy)
                }
                Spacer()
            }
            .padding(Space.l)
            .background(AppBackground())
            .navigationTitle("Choose a new password").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } } }
        }
    }
}
