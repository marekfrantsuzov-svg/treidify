import SwiftUI
import TreidifyCore

// MARK: - Background and surfaces

/// The web's ambient background: near-black with a violet and a pink glow (light: soft lavender).
struct AppBackground: View {
    var body: some View {
        ZStack {
            LinearGradient(colors: [Theme.bg0, Theme.bg1], startPoint: .top, endPoint: .bottom)
            Circle().fill(Theme.glowA).frame(width: 420).blur(radius: 120).offset(x: -140, y: -300)
            Circle().fill(Theme.glowB).frame(width: 360).blur(radius: 120).offset(x: 170, y: -140)
            Circle().fill(Theme.glowIce).frame(width: 300).blur(radius: 120).offset(x: 120, y: 380)
        }
        .ignoresSafeArea()
        // Decoration only: it extends under bars and pickers and must never take their taps.
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Glass card, the web's `.dcard`.
struct Card<Content: View>: View {
    var padding: CGFloat = Space.m
    @ViewBuilder var content: Content
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        VStack(alignment: .leading, spacing: Space.s) { content }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(padding)
            .background {
                RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
                    .fill(reduceTransparency ? AnyShapeStyle(Theme.surfaceTop) : AnyShapeStyle(Theme.surface))
                    .background(reduceTransparency ? nil : RoundedRectangle(cornerRadius: Radius.card, style: .continuous).fill(.ultraThinMaterial))
            }
            .overlay(RoundedRectangle(cornerRadius: Radius.card, style: .continuous).strokeBorder(Theme.border, lineWidth: 1))
            .shadow(color: .black.opacity(0.18), radius: 18, y: 10)
    }
}

struct SectionTitle: View {
    let title: String
    var trailing: String? = nil
    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title).font(.tHeadline).foregroundStyle(Theme.text)
            Spacer()
            if let trailing { Text(trailing).font(.tCaption).foregroundStyle(Theme.text3) }
        }
        .accessibilityAddTraits(.isHeader)
    }
}

// MARK: - Buttons

struct PrimaryButton: View {
    let title: String
    var icon: String? = nil
    var loading = false
    var action: () -> Void
    @Environment(\.isEnabled) private var enabled

    var body: some View {
        Button { Haptics.tap(); action() } label: {
            HStack(spacing: 8) {
                if loading { ProgressView().tint(.white) } else if let icon { Image(systemName: icon) }
                Text(title).fontWeight(.semibold)
            }
            .frame(maxWidth: .infinity, minHeight: 50)
            .foregroundStyle(.white)
            .background(Theme.gradient.opacity(enabled ? 1 : 0.45), in: RoundedRectangle(cornerRadius: 15, style: .continuous))
            .shadow(color: Theme.violet.opacity(enabled ? 0.45 : 0), radius: 14, y: 6)
        }
        .buttonStyle(PressStyle())
        .disabled(loading)
    }
}

struct SecondaryButton: View {
    let title: String
    var icon: String? = nil
    var role: ButtonRole? = nil
    var action: () -> Void
    var body: some View {
        Button(role: role) { Haptics.tap(); action() } label: {
            HStack(spacing: 8) {
                if let icon { Image(systemName: icon) }
                Text(title).fontWeight(.medium)
            }
            .frame(maxWidth: .infinity, minHeight: 48)
            .foregroundStyle(role == .destructive ? Theme.down : Theme.text)
            .background(Theme.surfaceInset, in: RoundedRectangle(cornerRadius: 15, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 15, style: .continuous).strokeBorder(Theme.borderStrong))
        }
        .buttonStyle(PressStyle())
    }
}

/// Lift-and-press feedback like the web's `.press`.
struct PressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.7), value: configuration.isPressed)
    }
}

// MARK: - Badges and chips

struct Badge: View {
    let text: String
    var color: Color = Theme.accent
    var icon: String? = nil
    var body: some View {
        HStack(spacing: 4) {
            if let icon { Image(systemName: icon).imageScale(.small) }
            Text(text)
        }
        .font(.caption2.weight(.semibold))
        .padding(.horizontal, 8).padding(.vertical, 4)
        .foregroundStyle(color)
        .background(color.opacity(0.14), in: Capsule())
    }
}

/// Always shown next to figures that are not live: Sample, Delayed, Stale, Market closed, Live.
struct DataStatusBadge: View {
    let mode: String?
    var freshness: String? = nil
    var body: some View {
        switch (mode, freshness) {
        case ("sample", _): Badge(text: "Sample data", color: Theme.warn, icon: "flask")
        case ("error", _): Badge(text: "Unavailable", color: Theme.down, icon: "exclamationmark.triangle")
        case (_, "delayed"): Badge(text: "Delayed", color: Theme.warn, icon: "clock")
        case (_, "stale"): Badge(text: "Stale", color: Theme.down, icon: "clock.badge.exclamationmark")
        case (_, "closed"): Badge(text: "Market closed", color: Theme.text3, icon: "moon")
        default: Badge(text: "Live", color: Theme.up, icon: "dot.radiowaves.left.and.right")
        }
    }
}

struct BiasChip: View {
    let bias: String?
    var body: some View {
        let label = (bias ?? "—").capitalized
        Text(label == "Insufficient" ? "Not enough data" : label)
            .font(.caption.weight(.semibold))
            .padding(.horizontal, 10).padding(.vertical, 5)
            .foregroundStyle(Theme.bias(bias))
            .background(Theme.bias(bias).opacity(0.13), in: Capsule())
            .accessibilityLabel("Bias \(label)")
    }
}

/// Segmented control with the web's sliding pill.
struct PillPicker<T: Hashable>: View {
    let options: [(T, String)]
    @Binding var selection: T
    @Namespace private var ns

    var body: some View {
        HStack(spacing: 4) {
            ForEach(options, id: \.0) { value, label in
                Button {
                    Haptics.select()
                    withAnimation(.spring(response: 0.32, dampingFraction: 0.82)) { selection = value }
                } label: {
                    Text(label)
                        .font(.footnote.weight(.semibold))
                        .padding(.vertical, 7).frame(maxWidth: .infinity)
                        .foregroundStyle(selection == value ? Color.white : Theme.text2)
                        .background {
                            if selection == value { Capsule().fill(Theme.gradient).matchedGeometryEffect(id: "pill", in: ns) }
                        }
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selection == value ? .isSelected : [])
            }
        }
        .padding(4)
        .background(Theme.surfaceInset, in: Capsule())
        .overlay(Capsule().strokeBorder(Theme.border))
    }
}

// MARK: - Figures

struct StatTile: View {
    let label: String
    let value: String
    var tint: Color = Theme.text
    var footnote: String? = nil
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label).font(.caption).foregroundStyle(Theme.text3)
            Text(value).font(.tFigureSmall).foregroundStyle(tint).lineLimit(1).minimumScaleFactor(0.6)
            if let footnote { Text(footnote).font(.caption2).foregroundStyle(Theme.text3).lineLimit(2) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(Theme.surfaceInset, in: RoundedRectangle(cornerRadius: Radius.inner, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}

struct KeyValueRow: View {
    let key: String
    let value: String
    var tint: Color = Theme.text
    var body: some View {
        HStack {
            Text(key).foregroundStyle(Theme.text2)
            Spacer()
            Text(value).foregroundStyle(tint).monospacedDigit()
        }
        .font(.subheadline)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - States

/// Shimmering placeholder while loading.
struct Skeleton: View {
    var height: CGFloat = 16
    var width: CGFloat? = nil
    @State private var phase: CGFloat = -1
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var body: some View {
        RoundedRectangle(cornerRadius: 8, style: .continuous)
            .fill(Theme.surfaceInset)
            .overlay {
                if !reduceMotion {
                    GeometryReader { g in
                        LinearGradient(colors: [.clear, Theme.edge.opacity(0.6), .clear], startPoint: .leading, endPoint: .trailing)
                            .frame(width: g.size.width * 0.6)
                            .offset(x: phase * g.size.width)
                    }
                    .clipped()
                }
            }
            .frame(width: width, height: height)
            .onAppear { withAnimation(.linear(duration: 1.3).repeatForever(autoreverses: false)) { phase = 1.4 } }
            .accessibilityHidden(true)
    }
}

struct SkeletonCard: View {
    var lines = 3
    var body: some View {
        Card {
            Skeleton(height: 14, width: 120)
            ForEach(0..<lines, id: \.self) { i in Skeleton(height: i == 0 ? 34 : 12, width: i == 0 ? 180 : nil) }
        }
        .accessibilityElement()
        .accessibilityLabel("Loading")
    }
}

struct ErrorStateView: View {
    let error: Error
    var retry: (() -> Void)? = nil
    var body: some View {
        let api = error as? APIErrorConvertible
        Card {
            Label(api?.title ?? "Something went wrong", systemImage: api?.icon ?? "exclamationmark.triangle")
                .font(.tHeadline).foregroundStyle(Theme.text)
            Text(error.localizedDescription).font(.subheadline).foregroundStyle(Theme.text2)
            if let retry, api?.retryable ?? true {
                Button("Try again") { Haptics.tap(); retry() }.font(.subheadline.weight(.semibold)).foregroundStyle(Theme.accent)
            }
        }
    }
}

struct EmptyStateView: View {
    let icon: String
    let title: String
    let message: String
    var actionTitle: String? = nil
    var action: (() -> Void)? = nil
    var body: some View {
        Card {
            Image(systemName: icon).font(.title2).foregroundStyle(Theme.accent)
            Text(title).font(.tHeadline).foregroundStyle(Theme.text)
            Text(message).font(.subheadline).foregroundStyle(Theme.text2)
            if let actionTitle, let action { Button(actionTitle) { Haptics.tap(); action() }.font(.subheadline.weight(.semibold)).foregroundStyle(Theme.accent) }
        }
    }
}

/// A Premium feature on a plan without it: the card keeps its place and says how to get it.
struct LockedFeatureCard: View {
    let title: String
    let message: String
    @Environment(AppState.self) private var app
    var body: some View {
        Card {
            Label(title, systemImage: "lock.fill").font(.tHeadline).foregroundStyle(Theme.text)
            Text(message).font(.subheadline).foregroundStyle(Theme.text2)
            Button("See plans") { app.open(.plan) }.font(.subheadline.weight(.semibold)).foregroundStyle(Theme.accent)
        }
    }
}

/// Source and time under every data panel, as on the web ("Source · updated 2 min ago").
struct SourceLine: View {
    let source: String?
    let time: Date?
    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: "info.circle")
            Text([source, time.map { "updated " + Fmt.relative($0) }].compactMap { $0 }.joined(separator: " · "))
                .lineLimit(2)
        }
        .font(.caption2)
        .foregroundStyle(Theme.text3)
        .accessibilityElement(children: .combine)
    }
}

/// The risk line shown under analysis screens.
struct RiskFootnote: View {
    var body: some View {
        Text("Treidify provides market analysis and performance analytics for information only. It does not execute trades or give personal investment advice. Trading involves substantial risk of loss.")
            .font(.caption2).foregroundStyle(Theme.text3)
            .padding(.top, 4)
    }
}

/// Lets any screen use the Card list layout with the app background and pull-to-refresh.
struct ScreenScroll<Content: View>: View {
    var refresh: (() async -> Void)? = nil
    @ViewBuilder var content: Content
    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: Space.m) { content }
                .padding(.horizontal, Space.screen)
                .padding(.vertical, Space.s)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(AppBackground())
        .refreshable { await refresh?() }
    }
}

/// Text with Markdown links built from a runtime string (a plain String literal with interpolation would not be parsed).
func markdownText(_ s: String) -> Text { Text(LocalizedStringKey(s)) }
