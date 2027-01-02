import Charts
import SwiftUI
import TreidifyCore

struct NewsHubView: View {
    @Environment(AppState.self) private var app
    var body: some View {
        @Bindable var app = app
        VStack(spacing: 0) {
            Picker("Section", selection: $app.newsSegment) {
                ForEach(NewsSegment.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)
            .padding(.horizontal, Space.screen).padding(.bottom, 6)
            .zIndex(1)
            switch app.newsSegment {
            case .news: NewsListView()
            case .calendar: CalendarView()
            case .macro: MacroView()
            }
        }
        .background(AppBackground())
        .screen(app.newsSegment == .news ? "News" : app.newsSegment == .calendar ? "Economic Calendar" : "Macro Desk", large: false)
    }
}

/// Real-time headlines with impact, filterable by importance; refreshes every two minutes while open.
struct NewsListView: View {
    @Environment(AppState.self) private var app
    @State private var state: Loadable<NewsResponse> = .idle
    @State private var filter = "all"

    var body: some View {
        ScreenScroll(refresh: load) {
            PillPicker(options: [("all", "All"), ("high", "High impact"), ("breaking", "Breaking")], selection: $filter)
            LoadableView(state: state, retry: load) { n in
                let items = n.items.filter { filter == "all" || (filter == "high" && $0.importance == "high") || (filter == "breaking" && $0.breaking) }
                if items.isEmpty { EmptyStateView(icon: "newspaper", title: "Nothing here right now", message: "New headlines appear as they are published.") }
                Card {
                    ForEach(items) { h in
                        Button { Haptics.tap(); app.push(.newsItem(h.id)) } label: { HeadlineRow(h: h) }.buttonStyle(.plain)
                        if h.id != items.last?.id { Divider().overlay(Theme.border) }
                    }
                    SourceLine(source: n.vendor, time: n.fetchedAt)
                }
            }
        }
        .task { if state.value == nil { await load() } }
        .task { while !Task.isCancelled { try? await Task.sleep(for: .seconds(120)); if app.network.isOnline { await load() } } }
        .onChange(of: app.network.reconnects) { Task { await load() } }
    }

    private func load() async { await $state.run { try await APIClient.shared.send(API.news, as: NewsResponse.self) } }
}

/// One headline with the AI impact explanation (what happened, why it matters, bull and bear case).
struct NewsDetailView: View {
    let id: String
    @Environment(AppState.self) private var app
    @State private var state: Loadable<NewsDetail> = .idle
    @State private var brief: Loadable<BriefResponse> = .idle
    @State private var askConsent = false

    var body: some View {
        ScreenScroll(refresh: load) {
            LoadableView(state: state, retry: load) { d in
                let h = d.item
                Card {
                    HeadlineRow(h: h)
                    if !h.summary.isEmpty { Text(h.summary).font(.subheadline).foregroundStyle(Theme.text2) }
                    if let url = URL(string: h.url), url.scheme == "https" {
                        Link(destination: url) { Label("Read at \(h.source)", systemImage: "safari") }.font(.subheadline.weight(.semibold))
                    }
                    SourceLine(source: d.vendor, time: h.publishedAt)
                }
                impactCard
            }
            RiskFootnote()
        }
        .screen("News", large: false)
        .task { await load() }
        .alert("Allow AI features?", isPresented: $askConsent) {
            Button("Allow") { Task { try? await app.updateProfile(["aiConsent": true]); explain() } }
            Button("Not now", role: .cancel) {}
        } message: {
            Text("The headline is sent to Anthropic (Claude) to write the explanation. You can turn this off in Settings › Privacy.")
        }
    }

    @ViewBuilder private var impactCard: some View {
        Card {
            SectionTitle(title: "AI impact analysis")
            switch brief {
            case .idle:
                Text("Get a short explanation of what this means for the markets, with the bullish and bearish case.").font(.footnote).foregroundStyle(Theme.text2)
                if app.services?.ai == false {
                    Text("AI analysis is not available right now.").font(.caption).foregroundStyle(Theme.text3)
                } else {
                    SecondaryButton(title: "Explain the impact", icon: "sparkles") { explain() }
                }
            case .loading:
                HStack { ProgressView(); Text("Analysing…").font(.footnote).foregroundStyle(Theme.text2) }
            case .failed(let e):
                ErrorStateView(error: e) { explain() }
            case .loaded(let b, _):
                KeyValueText(key: "What happened", text: b.brief.whatHappened)
                KeyValueText(key: "Why it matters", text: b.brief.whyItMatters)
                if !b.brief.instruments.isEmpty { KeyValueText(key: "Instruments", text: b.brief.instruments.joined(separator: ", ")) }
                KeyValueText(key: "Bullish case", text: b.brief.bullishCase)
                KeyValueText(key: "Bearish case", text: b.brief.bearishCase)
                ForEach(b.brief.uncertain, id: \.self) { Label($0, systemImage: "questionmark.circle").font(.caption).foregroundStyle(Theme.text3) }
                Text("Written by AI from the headline. It can be wrong and is not investment advice.").font(.caption2).foregroundStyle(Theme.text3)
            }
        }
    }

    private func load() async { await $state.run { try await APIClient.shared.send(API.newsItem(id), as: NewsDetail.self) } }

    private func explain() {
        guard app.me?.profile?.aiConsent == true else { askConsent = true; return }
        Task {
            await $brief.run { try await APIClient.shared.send(API.explainNews(id), as: BriefResponse.self) }
            if case .failed(let e) = brief, (e as? APIError) == .aiConsentRequired { brief = .idle; askConsent = true }
        }
    }
}

/// Economic calendar for the chosen week, grouped by day, in the person's time zone.
struct CalendarView: View {
    @Environment(AppState.self) private var app
    @State private var state: Loadable<CalendarResponse> = .idle
    @State private var weekOffset = 0
    @State private var highOnly = false

    var body: some View {
        ScreenScroll(refresh: load) {
            HStack {
                Button { weekOffset -= 1 } label: { Image(systemName: "chevron.left") }.accessibilityLabel("Previous week")
                Spacer()
                Text(weekLabel).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.text)
                Spacer()
                Button { weekOffset += 1 } label: { Image(systemName: "chevron.right") }.accessibilityLabel("Next week")
            }
            .padding(.horizontal, 4)
            Toggle("High impact only", isOn: $highOnly).font(.subheadline).tint(Theme.accent)
            LoadableView(state: state, retry: load) { c in
                let items = c.items.filter { !highOnly || $0.importance == "high" }
                if items.isEmpty { EmptyStateView(icon: "calendar", title: "No events", message: "Nothing scheduled for this week with the current filter.") }
                ForEach(days(items), id: \.0) { day, evs in
                    Card {
                        SectionTitle(title: day.formatted(.dateTime.weekday(.wide).day().month()))
                        ForEach(evs) { e in
                            EventRow(event: e)
                            if e.id != evs.last?.id { Divider().overlay(Theme.border) }
                        }
                    }
                }
                SourceLine(source: c.vendor, time: c.fetchedAt)
            }
        }
        .task { await load() }
        .onChange(of: weekOffset) { Task { await load() } }
    }

    private var range: (Date, Date) {
        var cal = Calendar.current
        cal.firstWeekday = 2
        let start = cal.date(byAdding: .weekOfYear, value: weekOffset, to: cal.dateInterval(of: .weekOfYear, for: Date())?.start ?? Date()) ?? Date()
        return (start, cal.date(byAdding: .day, value: 7, to: start) ?? start)
    }
    private var weekLabel: String {
        let (a, b) = range
        if weekOffset == 0 { return "This week" }
        return "\(a.formatted(.dateTime.day().month())) – \(b.addingTimeInterval(-1).formatted(.dateTime.day().month()))"
    }

    private func days(_ items: [EconEvent]) -> [(Date, [EconEvent])] {
        let g = Dictionary(grouping: items) { Calendar.current.startOfDay(for: $0.at) }
        return g.keys.sorted().map { ($0, g[$0]!.sorted { $0.at < $1.at }) }
    }

    private func load() async {
        let (a, b) = range
        await $state.run { try await APIClient.shared.send(API.calendar(from: a, to: b), as: CalendarResponse.self) }
    }
}

/// Macro Desk: policy rate, inflation, GDP and Treasury yields from official sources, plus the macro instruments.
struct MacroView: View {
    @Environment(AppState.self) private var app
    @State private var state: Loadable<MacroResponse> = .idle

    var body: some View {
        ScreenScroll(refresh: load) {
            if case .failed(let e) = state, case .upgradeRequired(let m)? = (e as? APIError) {
                LockedFeatureCard(title: "Macro Desk is part of Premium", message: m)
            } else {
                LoadableView(state: state, retry: load) { r in
                    indicator("Policy rate", r.macro.rates)
                    indicator("Inflation", r.macro.inflation)
                    indicator("GDP", r.macro.gdp)
                    yields(r.macro.yields)
                    if !r.desk.items.isEmpty {
                        Card {
                            HStack { SectionTitle(title: "Macro instruments"); DataStatusBadge(mode: r.desk.mode) }
                            ForEach(r.desk.items) { i in
                                Button { app.open(.markets(symbol: i.symbol)) } label: { InstrumentRow(i: i) }.buttonStyle(.plain)
                            }
                        }
                    }
                }
            }
        }
        .task { if state.value == nil { await load() } }
    }

    private func load() async { await $state.run { try await APIClient.shared.send(API.macro, as: MacroResponse.self) } }

    private func indicator(_ title: String, _ m: MacroIndicator) -> some View {
        Card {
            SectionTitle(title: title, trailing: m.period)
            if m.ok {
                HStack(alignment: .firstTextBaseline) {
                    Text(m.value ?? "—").font(.tFigure).foregroundStyle(Theme.text)
                    Text(m.measure).font(.caption).foregroundStyle(Theme.text3)
                    Spacer()
                    if let p = m.previous { Text("\(m.previousLabel) \(p)").font(.caption).foregroundStyle(Theme.text2) }
                }
                if m.history.count > 1 {
                    Chart(m.history, id: \.date) { p in
                        LineMark(x: .value("Date", p.date), y: .value("Value", p.value)).foregroundStyle(Theme.accent).interpolationMethod(.monotone)
                    }
                    .chartXAxis(.hidden)
                    .chartYAxis { AxisMarks(position: .trailing, values: .automatic(desiredCount: 3)) { _ in AxisGridLine().foregroundStyle(Theme.grid); AxisValueLabel().foregroundStyle(Theme.text3) } }
                    .frame(height: 90)
                    .accessibilityHidden(true)
                }
                ForEach(m.facts, id: \.label) { KeyValueRow(key: $0.label, value: $0.value) }
                if let n = m.next { KeyValueRow(key: n.label, value: releaseTime(n.at)) }
            } else {
                Text(m.message ?? "This source is unavailable right now.").font(.footnote).foregroundStyle(Theme.text3)
            }
            if let u = URL(string: m.source.url) { Link(m.source.name, destination: u).font(.caption) }
        }
    }

    private func yields(_ y: MacroBundle.Yields) -> some View {
        Card {
            SectionTitle(title: "US Treasury yields")
            if y.ok {
                ForEach(y.items) { r in
                    HStack {
                        Text(r.label).foregroundStyle(Theme.text2)
                        Spacer()
                        Text(Fmt.number(r.value, decimals: 2) + "%").monospacedDigit().foregroundStyle(Theme.text)
                        if let p = r.prev { Text(Fmt.number((r.value - p) * 100, decimals: 0) + " bp").font(.caption.monospacedDigit()).foregroundStyle(Theme.pnl(r.value - p)).frame(width: 56, alignment: .trailing) }
                    }
                    .font(.subheadline)
                }
            } else {
                Text(y.message ?? "Yields are unavailable right now.").font(.footnote).foregroundStyle(Theme.text3)
            }
        }
    }
}

/// Server release times are ISO-8601 instants; show them in the reader's own time zone.
func releaseTime(_ iso: String) -> String {
    let f = ISO8601DateFormatter(); f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    let g = ISO8601DateFormatter()
    guard let d = f.date(from: iso) ?? g.date(from: iso) else { return iso }
    return d.formatted(date: .abbreviated, time: .shortened)
}
