import SwiftUI
import TreidifyCore

let periodOptions: [(String, String)] = [("7D", "7D"), ("30D", "30D"), ("90D", "90D"), ("MTD", "MTD"), ("ALL", "All")]

/// Home: account health, balance and equity, P&L, win rate, profit factor, equity curve, positions, market bias,
/// upcoming events and headlines, all from the signed-in person's real data.
struct DashboardView: View {
    @Environment(AppState.self) private var app
    @State private var state: Loadable<Dashboard> = .idle
    @State private var addingDemo = false
    @State private var unread = 0

    var body: some View {
        @Bindable var app = app
        ScreenScroll(refresh: load) {
            LoadableView(state: state, retry: load) { d in
                if d.accounts.isEmpty {
                    noAccounts
                } else {
                    accountHeader(d)
                    PillPicker(options: periodOptions, selection: $app.period)
                    if let p = d.panel { panel(p) } else { EmptyStateView(icon: "chart.bar", title: "No data for this account yet", message: "Trades appear after the first sync.") }
                }
                marketCard(d.market)
                eventsCard(d.events, status: d.eventsStatus)
                newsCard(d.news, status: d.newsStatus)
                RiskFootnote()
            }
        }
        .screen("Dashboard")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { app.push(.notifications) } label: {
                    Image(systemName: unread > 0 ? "bell.badge.fill" : "bell")
                        .symbolRenderingMode(.palette).foregroundStyle(Theme.pink, Theme.text)
                }
                .accessibilityLabel(unread > 0 ? "Notifications, \(unread) unread" : "Notifications")
            }
        }
        .task { await load() }
        .onChange(of: "\(app.accountId ?? "")|\(app.period)") { Task { await load() } }
        .onChange(of: app.network.reconnects) { Task { await load() } }
    }

    private func load() async {
        await $state.run { try await APIClient.shared.send(API.dashboard(account: app.accountId, period: app.period), as: Dashboard.self) }
        if let d = state.value, let id = d.panel?.account.id {
            let valid = app.accountId == d.allAccountsId || d.accounts.contains { $0.id == app.accountId }
            if !valid { app.accountId = id }
        }
        if let n = try? await APIClient.shared.send(API.notifications, as: NotificationsResponse.self) { unread = n.items.filter { !$0.read }.count }
    }

    private var noAccounts: some View {
        Card(padding: Space.l) {
            Image(systemName: "link.badge.plus").font(.largeTitle).foregroundStyle(Theme.accent)
            Text("Connect your MetaTrader account").font(.tTitle).foregroundStyle(Theme.text)
            Text("Treidify reads your MT4 or MT5 history with an investor (read-only) password and turns it into health, performance and coaching insights.")
                .font(.subheadline).foregroundStyle(Theme.text2)
            PrimaryButton(title: "Connect account", icon: "plus") { app.push(.connectAccount) }
            SecondaryButton(title: addingDemo ? "Adding…" : "Explore with a sample account", icon: "sparkles") {
                addingDemo = true
                Task {
                    defer { addingDemo = false }
                    do { try await APIClient.shared.send(API.addDemoAccount); Haptics.success(); await load() } catch { app.toast = error.localizedDescription }
                }
            }
            Text("The sample account is clearly labelled and uses example trades, never your money.").font(.caption).foregroundStyle(Theme.text3)
        }
    }

    private func accountHeader(_ d: Dashboard) -> some View {
        Menu {
            if d.canCombine { Button { app.accountId = d.allAccountsId } label: { Label("All accounts", systemImage: "square.stack.3d.up") } }
            ForEach(d.accounts) { a in
                Button { Haptics.select(); app.accountId = a.id } label: { Label("\(a.label) · \(a.login)", systemImage: a.sample ? "sparkles" : "building.columns") }
            }
            Divider()
            Button { app.push(.accounts) } label: { Label("Manage accounts", systemImage: "gearshape") }
        } label: {
            HStack(spacing: 8) {
                Image(systemName: "building.columns").foregroundStyle(Theme.accent)
                VStack(alignment: .leading, spacing: 1) {
                    Text(d.panel?.account.label ?? "Choose account").font(.subheadline.weight(.semibold)).foregroundStyle(Theme.text)
                    if let a = d.panel?.account { Text("\(a.platform.uppercased()) · \(a.server)").font(.caption).foregroundStyle(Theme.text3) }
                }
                Spacer()
                if d.panel?.account.sample == true { Badge(text: "Sample data", color: Theme.warn, icon: "sparkles") }
                Image(systemName: "chevron.up.chevron.down").font(.caption).foregroundStyle(Theme.text3)
            }
            .padding(12)
            .background(Theme.surface, in: RoundedRectangle(cornerRadius: Radius.inner, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: Radius.inner, style: .continuous).strokeBorder(Theme.border))
        }
        .accessibilityLabel("Trading account: \(d.panel?.account.label ?? "none"). Double tap to change.")
    }

    @ViewBuilder private func panel(_ p: AccountPanel) -> some View {
        let cur = p.account.currency
        Card {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Equity").font(.caption).foregroundStyle(Theme.text3)
                    Text(Fmt.money(p.equity ?? p.balance, currency: cur)).font(.tFigure).foregroundStyle(Theme.text).contentTransition(.numericText())
                    HStack(spacing: Space.m) {
                        mini("Balance", Fmt.money(p.balance, currency: cur), Theme.text2)
                        mini("Floating", Fmt.money(p.floating, currency: cur, signed: true), Theme.pnl(p.floating))
                    }
                }
                Spacer()
                HealthRing(score: p.health.score, grade: p.health.grade, size: 92)
            }
            if let t = p.snapshotAt ?? p.account.lastSyncAt { SourceLine(source: p.account.sample ? "Sample account" : "MetaTrader sync", time: t) }
        }
        Card {
            SectionTitle(title: "Performance", trailing: periodOptions.first { $0.0 == p.period }?.1)
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                StatTile(label: "Net P&L", value: Fmt.money(p.metrics.netProfit, currency: cur, signed: true), tint: Theme.pnl(p.metrics.netProfit))
                StatTile(label: "Win rate", value: Fmt.percent(fraction: p.metrics.winRate), footnote: "\(p.metrics.wins)W · \(p.metrics.losses)L")
                StatTile(label: "Profit factor", value: Fmt.ratio(p.metrics.profitFactor))
                StatTile(label: "Max drawdown", value: p.metrics.maxDrawdownPercent.map { Fmt.number($0, decimals: 1) + "%" } ?? Fmt.money(p.metrics.maxDrawdown, currency: cur), tint: Theme.down)
                StatTile(label: "Expectancy", value: Fmt.money(p.metrics.expectancy, currency: cur, signed: true), tint: Theme.pnl(p.metrics.expectancy))
                StatTile(label: "Trades", value: "\(p.metrics.tradeCount)")
            }
            if p.equityCurve.count > 1 { EquityChart(points: p.equityCurve, currency: cur).padding(.top, 6) }
            HStack {
                Button { app.push(.performance) } label: { Label("Analytics", systemImage: "chart.pie") }
                Spacer()
                Button { app.push(.journal) } label: { Label("Journal", systemImage: "book") }
            }
            .font(.subheadline.weight(.semibold)).foregroundStyle(Theme.accent).padding(.top, 4)
        }
        healthCard(p.health)
        if !p.positions.isEmpty {
            Card {
                SectionTitle(title: "Open positions", trailing: "\(p.positions.count)")
                ForEach(p.positions) { pos in PositionRow(position: pos, currency: cur) }
            }
        }
        if !p.recentTrades.isEmpty {
            Card {
                SectionTitle(title: "Recent trades")
                ForEach(p.recentTrades.prefix(5)) { t in
                    Button { app.push(.trade(t)) } label: { TradeRow(trade: t, currency: cur) }.buttonStyle(.plain)
                }
            }
        }
    }

    private func healthCard(_ h: HealthScore) -> some View {
        Card {
            SectionTitle(title: "Account health", trailing: h.grade)
            if let r = h.reason { Text(r).font(.footnote).foregroundStyle(Theme.text2) }
            ForEach(h.components) { c in
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text(c.label).font(.footnote.weight(.semibold)).foregroundStyle(Theme.text)
                        Spacer()
                        Text("\(Fmt.number(c.points, decimals: 0))/\(Fmt.number(c.max, decimals: 0))").font(.footnote.monospacedDigit()).foregroundStyle(Theme.text2)
                    }
                    ProgressView(value: min(max(c.points, 0), c.max), total: max(c.max, 1)).tint(Theme.accent)
                    Text(c.detail).font(.caption).foregroundStyle(Theme.text3)
                }
                .accessibilityElement(children: .combine)
            }
        }
    }

    private func mini(_ label: String, _ value: String, _ tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(label).font(.caption2).foregroundStyle(Theme.text3)
            Text(value).font(.footnote.weight(.semibold).monospacedDigit()).foregroundStyle(tint)
        }
        .accessibilityElement(children: .combine)
    }

    private func marketCard(_ m: MarketSnapshot) -> some View {
        Card {
            HStack { SectionTitle(title: "Market overview"); DataStatusBadge(mode: m.mode, freshness: m.freshness) }
            if let o = m.overall {
                HStack { BiasChip(bias: o.bias); Text(o.detail).font(.footnote).foregroundStyle(Theme.text2).lineLimit(2) }
            }
            ForEach(m.instruments.prefix(4)) { i in
                Button { app.open(.markets(symbol: i.symbol)) } label: { InstrumentRow(i: i) }.buttonStyle(.plain)
            }
            if let msg = m.message { Text(msg).font(.caption).foregroundStyle(Theme.text3) }
            SourceLine(source: m.vendor, time: m.asOf)
        }
    }

    private func eventsCard(_ e: [EconEvent], status: FeedStatus) -> some View {
        Card {
            SectionTitle(title: "Upcoming events")
            if !status.ok { Text(status.message ?? "The calendar is unavailable right now.").font(.footnote).foregroundStyle(Theme.text3) }
            else if e.isEmpty { Text("No high-impact events in the next days.").font(.footnote).foregroundStyle(Theme.text3) }
            ForEach(e.prefix(4)) { ev in EventRow(event: ev) }
            Button("Open calendar") { app.open(.calendar) }.font(.subheadline.weight(.semibold)).foregroundStyle(Theme.accent)
        }
    }

    private func newsCard(_ n: [Headline], status: FeedStatus) -> some View {
        Card {
            SectionTitle(title: "Latest news")
            if !status.ok { Text(status.message ?? "News is unavailable right now.").font(.footnote).foregroundStyle(Theme.text3) }
            ForEach(n.prefix(3)) { h in
                Button { app.open(.news(id: h.id)) } label: { HeadlineRow(h: h) }.buttonStyle(.plain)
            }
        }
    }
}

// MARK: - Shared rows

struct PositionRow: View {
    let position: Position
    let currency: String
    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(position.symbol).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.text)
                    Badge(text: position.side.uppercased(), color: position.side.lowercased() == "buy" ? Theme.up : Theme.down)
                }
                Text("\(Fmt.number(position.volume, decimals: 2)) lots @ \(Fmt.number(position.openPrice, decimals: 5))").font(.caption).foregroundStyle(Theme.text3)
            }
            Spacer()
            Text(Fmt.money(position.profit, currency: currency, signed: true)).font(.subheadline.weight(.semibold).monospacedDigit()).foregroundStyle(Theme.pnl(position.profit))
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
    }
}

struct TradeRow: View {
    let trade: ClosedTrade
    let currency: String
    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(trade.symbol).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.text)
                    Badge(text: trade.side.uppercased(), color: trade.side.lowercased() == "buy" ? Theme.up : Theme.down)
                    if trade.journal != nil { Image(systemName: "note.text").font(.caption).foregroundStyle(Theme.accent).accessibilityLabel("Has journal note") }
                }
                Text("\(Fmt.number(trade.volume, decimals: 2)) lots · \(trade.closeTime.formatted(date: .abbreviated, time: .shortened))").font(.caption).foregroundStyle(Theme.text3)
            }
            Spacer()
            Text(Fmt.money(trade.net, currency: currency, signed: true)).font(.subheadline.weight(.semibold).monospacedDigit()).foregroundStyle(Theme.pnl(trade.net))
            Image(systemName: "chevron.right").font(.caption).foregroundStyle(Theme.text3)
        }
        .padding(.vertical, 4)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

struct InstrumentRow: View {
    let i: Instrument
    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(i.symbol).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.text)
                Text(i.name).font(.caption).foregroundStyle(Theme.text3).lineLimit(1)
            }
            Spacer()
            if i.spark.count > 1 { Sparkline(values: i.spark).frame(width: 64, height: 26) }
            VStack(alignment: .trailing, spacing: 2) {
                Text(Fmt.price(i.lastPrice, digits: i.digits)).font(.subheadline.monospacedDigit()).foregroundStyle(Theme.text)
                Text(Fmt.change(percent: i.changePct)).font(.caption.monospacedDigit()).foregroundStyle(Theme.pnl(i.changePct))
            }
            BiasChip(bias: i.bias)
        }
        .padding(.vertical, 4)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

struct EventRow: View {
    let event: EconEvent
    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Circle().fill(event.importance == "high" ? Theme.down : event.importance == "medium" ? Theme.warn : Theme.text3).frame(width: 8, height: 8).padding(.top, 6)
            VStack(alignment: .leading, spacing: 2) {
                Text(event.title).font(.subheadline).foregroundStyle(Theme.text)
                Text("\(event.country) · \(event.at.formatted(date: .abbreviated, time: .shortened))").font(.caption).foregroundStyle(Theme.text3)
                let figs = [event.actual.map { "Actual \($0)" }, event.forecast.map { "Forecast \($0)" }, event.previous.map { "Previous \($0)" }].compactMap { $0 }
                if !figs.isEmpty { Text(figs.joined(separator: " · ")).font(.caption.monospacedDigit()).foregroundStyle(Theme.text2) }
            }
        }
        .padding(.vertical, 3)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(event.importance) impact. \(event.title), \(event.country), \(event.at.formatted(date: .abbreviated, time: .shortened))")
    }
}

struct HeadlineRow: View {
    let h: Headline
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                if h.breaking { Badge(text: "Breaking", color: Theme.down) }
                Badge(text: "\(h.importance.capitalized) impact", color: h.importance == "high" ? Theme.down : h.importance == "medium" ? Theme.warn : Theme.text3)
                Spacer()
                Text(Fmt.relative(h.publishedAt)).font(.caption2).foregroundStyle(Theme.text3)
            }
            Text(h.title).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.text).multilineTextAlignment(.leading)
            HStack { Text(h.source).font(.caption).foregroundStyle(Theme.text3); if !h.instruments.isEmpty { Text(h.instruments.prefix(3).joined(separator: " · ")).font(.caption).foregroundStyle(Theme.accent) } }
        }
        .padding(.vertical, 4)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}
