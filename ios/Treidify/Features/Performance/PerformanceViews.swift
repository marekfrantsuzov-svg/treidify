import SwiftUI
import TreidifyCore

/// P&L analytics: metrics, equity and drawdown, month bars, and breakdowns by symbol, session, weekday and side.
struct PerformanceView: View {
    @Environment(AppState.self) private var app
    @State private var state: Loadable<PerformanceResponse> = .idle
    @State private var breakdown = "symbol"

    var body: some View {
        @Bindable var app = app
        ScreenScroll(refresh: load) {
            PillPicker(options: periodOptions, selection: $app.period)
            if case .failed(let e) = state, case .upgradeRequired(let m)? = (e as? APIError) {
                LockedFeatureCard(title: "Advanced analytics", message: m)
            } else {
                LoadableView(state: state, retry: load) { r in
                    if let p = r.panel { content(p) } else { EmptyStateView(icon: "chart.pie", title: "No trades yet", message: "Analytics appear after your first synced trades.", actionTitle: "Connect account") { app.push(.connectAccount) } }
                }
            }
            RiskFootnote()
        }
        .screen("Analytics", large: false)
        .task { await load() }
        .onChange(of: "\(app.accountId ?? "")|\(app.period)") { Task { await load() } }
    }

    private func load() async { await $state.run { try await APIClient.shared.send(API.performance(account: app.accountId, period: app.period), as: PerformanceResponse.self) } }

    @ViewBuilder private func content(_ p: PerformancePanel) -> some View {
        let m = p.metrics, cur = p.currency
        Card {
            SectionTitle(title: p.account.label, trailing: p.account.sample ? "Sample data" : nil)
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                StatTile(label: "Net P&L", value: Fmt.money(m.netProfit, currency: cur, signed: true), tint: Theme.pnl(m.netProfit), footnote: "Costs \(Fmt.money(m.totalCosts, currency: cur))")
                StatTile(label: "Win rate", value: Fmt.percent(fraction: m.winRate), footnote: "\(m.wins) wins · \(m.losses) losses · \(m.breakevens) even")
                StatTile(label: "Profit factor", value: Fmt.ratio(m.profitFactor), footnote: "Gross \(Fmt.money(m.grossProfit, currency: cur, decimals: 0)) / \(Fmt.money(abs(m.grossLoss), currency: cur, decimals: 0))")
                StatTile(label: "Expectancy", value: Fmt.money(m.expectancy, currency: cur, signed: true), tint: Theme.pnl(m.expectancy), footnote: "per trade")
                StatTile(label: "Avg winner", value: Fmt.money(m.averageWinner, currency: cur), tint: Theme.up)
                StatTile(label: "Avg loser", value: Fmt.money(m.averageLoser, currency: cur), tint: Theme.down)
                StatTile(label: "Reward : risk", value: Fmt.ratio(m.rewardToRisk))
                StatTile(label: "Max drawdown", value: m.maxDrawdownPercent.map { Fmt.number($0, decimals: 1) + "%" } ?? Fmt.money(m.maxDrawdown, currency: cur), tint: Theme.down)
                StatTile(label: "Best streak", value: "\(m.maxConsecutiveWins) wins")
                StatTile(label: "Worst streak", value: "\(m.maxConsecutiveLosses) losses")
            }
        }
        if p.equityCurve.count > 1 { Card { SectionTitle(title: "Equity"); EquityChart(points: p.equityCurve, currency: cur) } }
        if p.drawdown.count > 1 { Card { SectionTitle(title: "Drawdown"); DrawdownChart(points: p.drawdown) } }
        if !p.byMonth.isEmpty { Card { SectionTitle(title: "By month"); MonthBars(rows: p.byMonth, currency: cur) } }
        Card {
            Picker("Breakdown", selection: $breakdown) {
                Text("Symbol").tag("symbol"); Text("Session").tag("session"); Text("Weekday").tag("weekday"); Text("Side").tag("side")
            }
            .pickerStyle(.segmented)
            let rows = breakdown == "symbol" ? p.bySymbol : breakdown == "session" ? p.bySession : breakdown == "weekday" ? p.byWeekday : p.bySide
            if rows.isEmpty { Text("No trades in this period.").font(.footnote).foregroundStyle(Theme.text3) }
            ForEach(rows) { g in
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(g.label).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.text)
                        Text("\(g.metrics.tradeCount) trades · win \(Fmt.percent(fraction: g.metrics.winRate)) · PF \(Fmt.ratio(g.metrics.profitFactor))").font(.caption).foregroundStyle(Theme.text3)
                    }
                    Spacer()
                    Text(Fmt.money(g.metrics.netProfit, currency: cur, signed: true)).font(.subheadline.monospacedDigit()).foregroundStyle(Theme.pnl(g.metrics.netProfit))
                }
                .padding(.vertical, 3)
                .accessibilityElement(children: .combine)
            }
        }
    }
}

/// Trade journal: closed trades, paged, with notes and tags.
struct JournalView: View {
    @Environment(AppState.self) private var app
    @State private var trades: [ClosedTrade] = []
    @State private var account: TradingAccount?
    @State private var page = 1
    @State private var total = 0
    @State private var state: Loadable<Bool> = .idle
    @State private var loadingMore = false

    var body: some View {
        ScreenScroll(refresh: { await load(reset: true) }) {
            LoadableView(state: state, retry: { await load(reset: true) }) { _ in
                if trades.isEmpty {
                    EmptyStateView(icon: "book", title: "No closed trades yet", message: "Closed trades from your connected account appear here.")
                } else {
                    Card {
                        SectionTitle(title: account?.label ?? "Trades", trailing: "\(total) trades")
                        ForEach(trades) { t in
                            Button { app.push(.trade(t)) } label: { TradeRow(trade: t, currency: account?.currency ?? "USD") }.buttonStyle(.plain)
                                .onAppear { if t.id == trades.last?.id, trades.count < total { Task { await more() } } }
                            if t.id != trades.last?.id { Divider().overlay(Theme.border) }
                        }
                        if loadingMore { ProgressView().frame(maxWidth: .infinity) }
                    }
                }
            }
        }
        .screen("Journal", large: false)
        .task { await load(reset: true) }
        .onChange(of: app.accountId) { Task { await load(reset: true) } }
    }

    private func load(reset: Bool) async {
        await $state.run {
            let r = try await APIClient.shared.send(API.journal(account: app.accountId, page: 1), as: JournalResponse.self)
            trades = r.page?.trades ?? []; account = r.page?.account; total = r.page?.total ?? 0; page = 1
            return true
        }
    }

    private func more() async {
        guard !loadingMore else { return }
        loadingMore = true
        defer { loadingMore = false }
        if let r = try? await APIClient.shared.send(API.journal(account: app.accountId, page: page + 1), as: JournalResponse.self), let p = r.page {
            let known = Set(trades.map(\.id))
            trades += p.trades.filter { !known.contains($0.id) }
            page = p.page
        }
    }
}

struct TradeDetailView: View {
    let trade: ClosedTrade
    @State private var notes: String
    @State private var lessons: String
    @State private var setups: String
    @State private var mistakes: String
    @State private var saving = false
    @State private var saved = false
    @State private var error: String?

    init(trade: ClosedTrade) {
        self.trade = trade
        _notes = State(initialValue: trade.journal?.notes ?? "")
        _lessons = State(initialValue: trade.journal?.lessons ?? "")
        _setups = State(initialValue: trade.journal?.setupTags.joined(separator: ", ") ?? "")
        _mistakes = State(initialValue: trade.journal?.mistakeTags.joined(separator: ", ") ?? "")
    }

    var body: some View {
        ScreenScroll {
            Card {
                HStack {
                    Text(trade.symbol).font(.tTitle).foregroundStyle(Theme.text)
                    Badge(text: trade.side.uppercased(), color: trade.side.lowercased() == "buy" ? Theme.up : Theme.down)
                    Spacer()
                    Text(Fmt.money(trade.net, signed: true)).font(.tFigureSmall).foregroundStyle(Theme.pnl(trade.net))
                }
                KeyValueRow(key: "Volume", value: "\(Fmt.number(trade.volume, decimals: 2)) lots")
                KeyValueRow(key: "Opened", value: trade.openTime.formatted(date: .abbreviated, time: .shortened))
                KeyValueRow(key: "Closed", value: trade.closeTime.formatted(date: .abbreviated, time: .shortened))
                KeyValueRow(key: "Open price", value: Fmt.number(trade.openPrice, decimals: 5))
                KeyValueRow(key: "Close price", value: Fmt.number(trade.closePrice, decimals: 5))
                if let sl = trade.stopLoss { KeyValueRow(key: "Stop loss", value: Fmt.number(sl, decimals: 5)) }
                if let tp = trade.takeProfit { KeyValueRow(key: "Take profit", value: Fmt.number(tp, decimals: 5)) }
                KeyValueRow(key: "Gross", value: Fmt.money(trade.profit, signed: true), tint: Theme.pnl(trade.profit))
                KeyValueRow(key: "Commission · swap · fees", value: "\(Fmt.money(trade.commission)) · \(Fmt.money(trade.swap)) · \(Fmt.money(trade.fees))")
                KeyValueRow(key: "Duration", value: duration)
            }
            Card {
                SectionTitle(title: "Journal")
                TextField("What was the plan? How did it go?", text: $notes, axis: .vertical).lineLimit(3...8).modifier(FieldStyle()).frame(minHeight: 50)
                TextField("Lesson learned", text: $lessons, axis: .vertical).lineLimit(2...5).modifier(FieldStyle())
                TextField("Setup tags, comma separated", text: $setups).textInputAutocapitalization(.never).modifier(FieldStyle())
                TextField("Mistake tags, comma separated", text: $mistakes).textInputAutocapitalization(.never).modifier(FieldStyle())
                if let error { Text(error).font(.footnote).foregroundStyle(Theme.down) }
                PrimaryButton(title: saved ? "Saved" : "Save note", icon: saved ? "checkmark" : nil, loading: saving, action: save).disabled(saving)
            }
        }
        .screen("Trade", large: false)
    }

    private var duration: String {
        let s = Int(trade.closeTime.timeIntervalSince(trade.openTime))
        if s < 3600 { return "\(max(1, s / 60)) min" }
        if s < 86_400 { return "\(s / 3600) h \((s % 3600) / 60) min" }
        return "\(s / 86_400) d \((s % 86_400) / 3600) h"
    }

    private func tags(_ s: String) -> [String] { s.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty } }

    private func save() {
        saving = true; error = nil
        Task {
            defer { saving = false }
            do {
                try await APIClient.shared.send(API.saveJournal(tradeId: trade.id, note: JournalNote(notes: notes, lessons: lessons, setupTags: tags(setups), mistakeTags: tags(mistakes))))
                Haptics.success(); saved = true
            } catch { self.error = error.localizedDescription }
        }
    }
}
