import SwiftUI
import TreidifyCore

/// First run after sign-up: risk acknowledgement (required, as on the web), time zone, experience and instruments,
/// and the separate, optional consent to send data to the AI provider (App Store guideline 5.1.2(i)).
struct OnboardingView: View {
    @Environment(AppState.self) private var app
    @State private var step = 0
    @State private var experience = "intermediate"
    @State private var instruments: Set<String> = ["XAUUSD", "EURUSD"]
    @State private var acknowledged = false
    @State private var aiConsent = false
    @State private var busy = false
    @State private var error: String?

    static let instrumentChoices = ["XAUUSD", "EURUSD", "GBPUSD", "USDJPY", "US30", "NAS100", "SPX500", "BTCUSD", "ETHUSD", "XAGUSD", "USOIL", "GER40"]

    var body: some View {
        VStack(spacing: 0) {
            ProgressView(value: Double(step + 1), total: 3).tint(Theme.accent).padding(.horizontal, Space.l).padding(.top, Space.m)
            // Steps advance only with the buttons, so the risk acknowledgement can't be swiped past.
            Group {
                switch step {
                case 0: welcome
                case 1: profile
                default: consent
                }
            }
            .transition(.asymmetric(insertion: .move(edge: .trailing), removal: .move(edge: .leading)).combined(with: .opacity))
            .animation(.easeInOut, value: step)
        }
    }

    private var welcome: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.m) {
                BrandMark(size: 56)
                Text("Welcome to Treidify").font(.largeTitle.weight(.bold)).foregroundStyle(Theme.text)
                Text("Before you start, please read how Treidify works.").foregroundStyle(Theme.text2)
                Card {
                    bullet("chart.bar.xaxis", "Analytics, not advice", "Treidify analyses your MetaTrader history and the markets. It never places trades and doesn’t give personal investment advice.")
                    bullet("exclamationmark.triangle", "Trading is risky", "Trading leveraged products such as forex and CFDs carries a high risk of losing money. Past results don’t predict future results.")
                    bullet("lock.shield", "Read-only connections", "Accounts connect with an investor (read-only) password, so Treidify can read but never trade.")
                }
                Toggle(isOn: $acknowledged) {
                    markdownText("I understand and accept the [risk disclosure](\(AppConfig.riskURL.absoluteString)).").font(.subheadline).foregroundStyle(Theme.text)
                }
                .tint(Theme.accent)
                .accessibilityIdentifier("risk-ack")
                PrimaryButton(title: "Continue") { withAnimation { step = 1 } }.disabled(!acknowledged)
                Button("Sign out") { Task { await app.signOut() } }.font(.footnote).foregroundStyle(Theme.text3).frame(maxWidth: .infinity)
            }
            .padding(Space.l)
        }
    }

    private var profile: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.m) {
                Text("Your trading").font(.largeTitle.weight(.bold)).foregroundStyle(Theme.text)
                Card {
                    SectionTitle(title: "Experience")
                    Picker("Experience", selection: $experience) {
                        Text("Beginner").tag("beginner"); Text("Intermediate").tag("intermediate")
                        Text("Advanced").tag("advanced"); Text("Professional").tag("professional")
                    }
                    .pickerStyle(.segmented)
                }
                Card {
                    SectionTitle(title: "Instruments you follow", trailing: "\(instruments.count) of 12")
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 92), spacing: 8)], spacing: 8) {
                        ForEach(Self.instrumentChoices, id: \.self) { s in
                            let on = instruments.contains(s)
                            Button { Haptics.select(); if on { instruments.remove(s) } else { instruments.insert(s) } } label: {
                                Text(s).font(.footnote.weight(.semibold)).frame(maxWidth: .infinity).padding(.vertical, 9)
                                    .foregroundStyle(on ? .white : Theme.text2)
                                    .background(on ? AnyShapeStyle(Theme.gradient) : AnyShapeStyle(Theme.surfaceInset), in: Capsule())
                            }
                            .buttonStyle(.plain)
                            .accessibilityAddTraits(on ? .isSelected : [])
                        }
                    }
                }
                Card {
                    KeyValueRow(key: "Time zone", value: TimeZone.current.identifier)
                    Text("Used for sessions, daily P&L and the calendar. Change it any time in Settings.").font(.caption).foregroundStyle(Theme.text3)
                }
                PrimaryButton(title: "Continue") { withAnimation { step = 2 } }
            }
            .padding(Space.l)
        }
    }

    private var consent: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.m) {
                Text("AI features").font(.largeTitle.weight(.bold)).foregroundStyle(Theme.text)
                Card {
                    Text("AI Coach reviews, news explanations and chart analysis are written by Anthropic’s Claude models.").foregroundStyle(Theme.text)
                    Text("If you allow this, Treidify sends the data needed for each request to Anthropic: trade statistics for coach reviews, the headline for news explanations, and the screenshot you pick for chart analysis. Anthropic processes it for Treidify and doesn’t use it to train models. Nothing is sent until you ask for an AI feature.")
                        .font(.subheadline).foregroundStyle(Theme.text2)
                    Link("Read the privacy policy", destination: AppConfig.privacyURL).font(.subheadline.weight(.semibold))
                }
                Toggle("Allow AI features", isOn: $aiConsent).tint(Theme.accent).accessibilityIdentifier("ai-consent")
                Text("Optional. Everything else in Treidify works without it.").font(.caption).foregroundStyle(Theme.text3)
                if let error { Text(error).font(.footnote).foregroundStyle(Theme.down) }
                PrimaryButton(title: "Start using Treidify", loading: busy, action: finish).disabled(busy)
            }
            .padding(Space.l)
        }
    }

    private func bullet(_ icon: String, _ title: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon).foregroundStyle(Theme.accent).frame(width: 24)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.text)
                Text(text).font(.footnote).foregroundStyle(Theme.text2)
            }
        }
        .padding(.vertical, 4)
    }

    private func finish() {
        busy = true; error = nil
        Task {
            defer { busy = false }
            do {
                try await app.updateProfile([
                    "timezone": TimeZone.current.identifier, "experience": experience,
                    "instruments": Self.instrumentChoices.filter(instruments.contains), "riskAcknowledged": true, "aiConsent": aiConsent,
                ])
            } catch { self.error = error.localizedDescription }
        }
    }
}
