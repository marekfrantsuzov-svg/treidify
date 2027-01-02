import PhotosUI
import SwiftUI
import TreidifyCore

/// AI Coach: period results, rule-based observations from the person's own trades (always on), and AI reviews
/// (Premium, only with AI consent). Chart screenshot analysis is one tap away.
struct CoachView: View {
    @Environment(AppState.self) private var app
    @State private var state: Loadable<CoachResponse> = .idle
    @State private var generating: String?
    @State private var error: String?
    @State private var askConsent: String?

    var body: some View {
        ScreenScroll(refresh: load) {
            Button { app.push(.chartAnalysis) } label: {
                HStack(spacing: 12) {
                    Image(systemName: "viewfinder").font(.title2).foregroundStyle(.white).frame(width: 46, height: 46).background(Theme.gradient, in: RoundedRectangle(cornerRadius: 14))
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Analyse a chart screenshot").font(.subheadline.weight(.semibold)).foregroundStyle(Theme.text)
                        Text("Structure, levels and scenarios from any chart image").font(.caption).foregroundStyle(Theme.text3)
                    }
                    Spacer()
                    Image(systemName: "chevron.right").foregroundStyle(Theme.text3)
                }
                .padding(Space.m)
                .background(Theme.surface, in: RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: Radius.card, style: .continuous).strokeBorder(Theme.border))
            }
            .buttonStyle(PressStyle())

            LoadableView(state: state, retry: load) { c in
                if c.account == nil {
                    EmptyStateView(icon: "person.crop.circle.badge.questionmark", title: "Connect an account for coaching", message: "The coach works from your real trade history.", actionTitle: "Connect account") { app.push(.connectAccount, on: .dashboard) }
                } else {
                    periods(c)
                    reviews(c)
                    observations(c)
                }
            }
            RiskFootnote()
        }
        .screen("AI Coach")
        .task { await load() }
        .onChange(of: app.accountId) { Task { await load() } }
        .alert("Allow AI features?", isPresented: Binding(get: { askConsent != nil }, set: { if !$0 { askConsent = nil } })) {
            Button("Allow") { let p = askConsent; Task { try? await app.updateProfile(["aiConsent": true]); if let p { generate(p) } } }
            Button("Not now", role: .cancel) {}
        } message: {
            Text("Your computed trade statistics for the period (not your broker login or password) are sent to Anthropic (Claude) to write the review.")
        }
    }

    private func load() async {
        await $state.run { try await APIClient.shared.send(API.coach(account: app.accountId == nil ? nil : app.accountId), as: CoachResponse.self) }
    }

    private func periods(_ c: CoachResponse) -> some View {
        Card {
            SectionTitle(title: "Your results", trailing: c.account?.label)
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                ForEach(c.periods) { p in
                    StatTile(label: p.label, value: Fmt.money(p.net, currency: c.account?.currency ?? "USD", decimals: 0, signed: true), tint: Theme.pnl(p.net),
                             footnote: "\(p.trades) trades · \(Fmt.percent(fraction: p.winRate))")
                }
            }
        }
    }

    @ViewBuilder private func reviews(_ c: CoachResponse) -> some View {
        if !c.premium {
            LockedFeatureCard(title: "AI reviews are part of Premium", message: "Get a written daily, weekly or monthly review of your trading with concrete next steps.")
        } else {
            Card {
                SectionTitle(title: "AI reviews")
                if !c.aiAvailable {
                    Text("AI reviews are not available right now. Your observations below still update.").font(.footnote).foregroundStyle(Theme.text3)
                } else {
                    HStack(spacing: 8) {
                        ForEach([("daily", "Daily"), ("weekly", "Weekly"), ("monthly", "Monthly")], id: \.0) { id, label in
                            Button { generate(id) } label: {
                                Group { if generating == id { ProgressView().tint(.white) } else { Text(label) } }
                                    .font(.footnote.weight(.semibold)).frame(maxWidth: .infinity).padding(.vertical, 10)
                                    .foregroundStyle(.white).background(Theme.gradient, in: Capsule())
                            }
                            .buttonStyle(PressStyle()).disabled(generating != nil)
                        }
                    }
                    if let error { Text(error).font(.footnote).foregroundStyle(Theme.down) }
                }
            }
            ForEach(c.reviews) { r in ReviewCard(r: r) }
        }
    }

    @ViewBuilder private func observations(_ c: CoachResponse) -> some View {
        Card {
            SectionTitle(title: "Observations", trailing: "from your trades")
            if c.observations.isEmpty { Text("Not enough closed trades yet for reliable observations.").font(.footnote).foregroundStyle(Theme.text3) }
            ForEach(c.observations) { o in
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Image(systemName: icon(o.severity)).foregroundStyle(color(o.severity))
                        Text(o.title).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.text)
                    }
                    Text(o.finding).font(.footnote).foregroundStyle(Theme.text2)
                    ForEach(o.evidence, id: \.self) { Text("• \($0)").font(.caption).foregroundStyle(Theme.text3) }
                    Text(o.suggestion).font(.footnote.weight(.medium)).foregroundStyle(Theme.accent)
                    Text("Based on \(o.sampleSize) trades").font(.caption2).foregroundStyle(Theme.text3)
                }
                .padding(.vertical, 4)
                .accessibilityElement(children: .combine)
            }
        }
    }

    private func icon(_ s: String) -> String { s == "strength" ? "checkmark.seal.fill" : s == "important" ? "exclamationmark.octagon.fill" : s == "watch" ? "eye.fill" : "info.circle.fill" }
    private func color(_ s: String) -> Color { s == "strength" ? Theme.up : s == "important" ? Theme.down : s == "watch" ? Theme.warn : Theme.ice }

    private func generate(_ period: String) {
        guard app.me?.profile?.aiConsent == true else { askConsent = period; return }
        generating = period; error = nil
        Task {
            defer { generating = nil }
            do {
                _ = try await APIClient.shared.send(API.generateReview(period: period, account: state.value?.account?.id), as: ActionResult.self)
                Haptics.success()
                await load()
            } catch APIError.aiConsentRequired { askConsent = period }
            catch { Haptics.error(); self.error = error.localizedDescription }
        }
    }
}

struct ReviewCard: View {
    let r: CoachResponse.Review
    @State private var open = false
    var body: some View {
        Card {
            HStack {
                Badge(text: r.period.capitalized)
                Spacer()
                Text(r.createdAt.formatted(date: .abbreviated, time: .shortened)).font(.caption).foregroundStyle(Theme.text3)
            }
            Text(r.review.headline).font(.tHeadline).foregroundStyle(Theme.text)
            DisclosureGroup(isExpanded: $open) {
                VStack(alignment: .leading, spacing: 8) {
                    list("Strengths", r.review.strengths, Theme.up)
                    list("Problems", r.review.problems, Theme.down)
                    list("Next actions", r.review.actions, Theme.accent)
                    list("Learn", r.review.learn, Theme.ice)
                    list("Data gaps", r.review.dataGaps, Theme.text3)
                    Text("Written by AI from your computed statistics. Not investment advice.").font(.caption2).foregroundStyle(Theme.text3)
                }
                .padding(.top, 6)
            } label: { Text(open ? "Hide details" : "Read the review").font(.subheadline.weight(.semibold)).foregroundStyle(Theme.accent) }
        }
    }
    @ViewBuilder private func list(_ title: String, _ items: [String], _ c: Color) -> some View {
        if !items.isEmpty {
            Text(title).font(.caption.weight(.semibold)).foregroundStyle(c)
            ForEach(items, id: \.self) { Text("• \($0)").font(.footnote).foregroundStyle(Theme.text2) }
        }
    }
}

/// AI chart analysis. PhotosPicker needs no photo library permission: only the image the person picks is read.
/// The screenshot is sent for analysis and not stored.
struct ChartAnalysisView: View {
    @Environment(AppState.self) private var app
    @State private var item: PhotosPickerItem?
    @State private var image: UIImage?
    @State private var question = ""
    @State private var result: Loadable<ChartAnalysisResponse> = .idle
    @State private var askConsent = false

    var body: some View {
        ScreenScroll {
            Card {
                PhotosPicker(selection: $item, matching: .images) {
                    if let image {
                        Image(uiImage: image).resizable().scaledToFit().clipShape(RoundedRectangle(cornerRadius: Radius.inner)).frame(maxHeight: 260)
                    } else {
                        VStack(spacing: 8) {
                            Image(systemName: "photo.badge.plus").font(.largeTitle).foregroundStyle(Theme.accent)
                            Text("Choose a chart screenshot").font(.subheadline.weight(.semibold)).foregroundStyle(Theme.text)
                            Text("PNG or JPG, up to 10 MB").font(.caption).foregroundStyle(Theme.text3)
                        }
                        .frame(maxWidth: .infinity).frame(height: 170)
                        .background(Theme.surfaceInset, in: RoundedRectangle(cornerRadius: Radius.inner))
                    }
                }
                .accessibilityLabel(image == nil ? "Choose a chart screenshot" : "Change screenshot")
                TextField("Optional question, e.g. where is support?", text: $question, axis: .vertical).lineLimit(1...3).modifier(FieldStyle())
                PrimaryButton(title: "Analyse chart", icon: "sparkles", loading: result.isLoading) { analyse() }
                    .disabled(image == nil || result.isLoading || app.services?.ai == false)
                if app.services?.ai == false { Text("AI analysis is not available right now.").font(.caption).foregroundStyle(Theme.text3) }
                Text("Your screenshot is sent to Anthropic (Claude) for this analysis and is not stored by Treidify.").font(.caption2).foregroundStyle(Theme.text3)
            }
            switch result {
            case .idle, .loading: EmptyView()
            case .failed(let e): ErrorStateView(error: e) { analyse() }
            case .loaded(let r, _): ReadingView(r: r.reading)
            }
            RiskFootnote()
        }
        .screen("Chart analysis", large: false)
        .onChange(of: item) { _, new in
            Task {
                if let d = try? await new?.loadTransferable(type: Data.self), let img = UIImage(data: d) { image = img; result = .idle }
            }
        }
        .alert("Allow AI features?", isPresented: $askConsent) {
            Button("Allow") { Task { try? await app.updateProfile(["aiConsent": true]); analyse() } }
            Button("Not now", role: .cancel) {}
        } message: { Text("The screenshot you choose is sent to Anthropic (Claude) for analysis. You can turn this off in Settings › Privacy.") }
    }

    private func analyse() {
        guard app.me?.profile?.aiConsent == true else { askConsent = true; return }
        guard let image, let data = Self.jpeg(image) else { return }
        Task {
            var fields: [String: String] = [:]
            let q = question.trimmingCharacters(in: .whitespacesAndNewlines)
            if !q.isEmpty { fields["question"] = q }
            await $result.run { try await APIClient.shared.upload("/api/mobile/v1/ai/chart", fileField: "chart", fileName: "chart.jpg", mime: "image/jpeg", data: data, fields: fields, as: ChartAnalysisResponse.self) }
            if case .loaded = result { Haptics.success() }
        }
    }

    /// Long edge at most 2400 px, JPEG under 10 MB.
    static func jpeg(_ img: UIImage) -> Data? {
        let maxEdge: CGFloat = 2400
        let s = img.size, scale = min(1, maxEdge / max(s.width, s.height))
        let size = CGSize(width: s.width * scale, height: s.height * scale)
        let r = UIGraphicsImageRenderer(size: size, format: { let f = UIGraphicsImageRendererFormat(); f.scale = 1; return f }())
        let out = r.image { _ in img.draw(in: CGRect(origin: .zero, size: size)) }
        for q in [0.85, 0.7, 0.55] { if let d = out.jpegData(compressionQuality: q), d.count < 10_000_000 { return d } }
        return nil
    }
}

struct ReadingView: View {
    let r: ChartReading
    var body: some View {
        if !r.legible {
            Card { Label(r.summary, systemImage: "eye.slash").foregroundStyle(Theme.text2) }
        } else {
            Card {
                HStack {
                    SectionTitle(title: [r.instrument, r.timeframe].compactMap { $0 }.joined(separator: " · ").ifEmpty("Chart reading"))
                    BiasChip(bias: r.structure.trend)
                }
                Text(r.summary).font(.subheadline).foregroundStyle(Theme.text2)
                ForEach(r.structure.evidence, id: \.self) { Text("• \($0)").font(.caption).foregroundStyle(Theme.text3) }
            }
            if !r.levels.isEmpty {
                Card {
                    SectionTitle(title: "Levels")
                    ForEach(Array(r.levels.enumerated()), id: \.offset) { _, l in
                        HStack(alignment: .top) {
                            Badge(text: l.kind.capitalized, color: l.kind.contains("support") || l.kind.contains("demand") ? Theme.up : l.kind.contains("resist") || l.kind.contains("supply") ? Theme.down : Theme.accent)
                            Text([l.price.map { Fmt.number($0, decimals: 2) }, l.description].compactMap { $0 }.joined(separator: " · ")).font(.footnote).foregroundStyle(Theme.text2)
                        }
                    }
                }
            }
            if !r.scenarios.isEmpty {
                Card {
                    SectionTitle(title: "Scenarios")
                    ForEach(Array(r.scenarios.enumerated()), id: \.offset) { _, s in
                        VStack(alignment: .leading, spacing: 3) {
                            BiasChip(bias: s.bias)
                            KeyValueText(key: "Trigger", text: s.trigger)
                            KeyValueText(key: "Target", text: s.target)
                            KeyValueText(key: "Invalidation", text: s.invalidation)
                        }
                        .padding(.vertical, 4)
                    }
                }
            }
            if !r.liquidity.isEmpty || r.fibonacci != nil || !r.uncertainty.isEmpty {
                Card {
                    if !r.liquidity.isEmpty { KeyValueText(key: "Liquidity", text: r.liquidity.joined(separator: "\n")) }
                    if let f = r.fibonacci { KeyValueText(key: "Fibonacci", text: f) }
                    ForEach(r.uncertainty, id: \.self) { Label($0, systemImage: "questionmark.circle").font(.caption).foregroundStyle(Theme.text3) }
                    Text("Written by AI from the image. It can misread charts and is not investment advice.").font(.caption2).foregroundStyle(Theme.text3)
                }
            }
        }
    }
}

extension String { func ifEmpty(_ s: String) -> String { isEmpty ? s : self } }
