import SwiftUI
import TreidifyCore

/// Market Overview and AI Market Analysis: the core read (bias, buy and sell zones) and the watchlist.
struct MarketsView: View {
    @Environment(AppState.self) private var app
    @State private var state: Loadable<MarketResponse> = .idle
    @State private var query = ""

    var body: some View {
        ScreenScroll(refresh: load) {
            LoadableView(state: state, retry: load) { m in
                coreCard(m.core)
                let rows = m.overview.filter { query.isEmpty || $0.symbol.localizedCaseInsensitiveContains(query) || $0.name.localizedCaseInsensitiveContains(query) }
                ForEach(groups(rows), id: \.0) { cat, items in
                    Card {
                        SectionTitle(title: cat)
                        ForEach(items) { r in
                            Button { Haptics.tap(); app.push(.instrument(r.symbol)) } label: { OverviewRowView(r: r, favorite: m.favorites.contains(r.symbol)) }.buttonStyle(.plain)
                        }
                    }
                }
                if rows.isEmpty && !query.isEmpty { EmptyStateView(icon: "magnifyingglass", title: "No matches", message: "Try a symbol such as XAUUSD or EURUSD.") }
                RiskFootnote()
            }
        }
        .searchable(text: $query, prompt: "Search instruments")
        .screen("Markets")
        .task { if state.value == nil { await load() } }
        .onChange(of: app.network.reconnects) { Task { await load() } }
        .task {
            // Prices refresh every minute while the screen is open.
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(60))
                if app.network.isOnline { await load() }
            }
        }
    }

    private func load() async { await $state.run { try await APIClient.shared.send(API.market, as: MarketResponse.self) } }

    private func groups(_ rows: [OverviewRow]) -> [(String, [OverviewRow])] {
        var order: [String] = []
        var map: [String: [OverviewRow]] = [:]
        for r in rows { if map[r.category] == nil { order.append(r.category) }; map[r.category, default: []].append(r) }
        return order.map { ($0, map[$0] ?? []) }
    }

    private func coreCard(_ m: MarketSnapshot) -> some View {
        Card {
            HStack { SectionTitle(title: "AI Market Analysis"); DataStatusBadge(mode: m.mode, freshness: m.freshness) }
            if let o = m.overall {
                HStack(alignment: .top) { BiasChip(bias: o.bias); Text(o.detail).font(.footnote).foregroundStyle(Theme.text2) }
            }
            ForEach(m.instruments) { i in
                Button { Haptics.tap(); app.push(.instrument(i.symbol)) } label: { InstrumentRow(i: i) }.buttonStyle(.plain)
            }
            if m.isSample { Text(m.message ?? "Live prices aren’t connected right now. These figures are labelled examples, not market prices.").font(.caption).foregroundStyle(Theme.warn) }
            SourceLine(source: m.vendor, time: m.asOf)
        }
    }
}

struct OverviewRowView: View {
    let r: OverviewRow
    var favorite = false
    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 4) {
                    Text(r.symbol).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.text)
                    if favorite { Image(systemName: "star.fill").font(.caption2).foregroundStyle(Theme.warn) }
                    if r.status == "sample" { Badge(text: "Example", color: Theme.warn) }
                }
                Text(r.name).font(.caption).foregroundStyle(Theme.text3).lineLimit(1)
            }
            Spacer()
            if let s = r.spark, s.count > 1 { Sparkline(values: s).frame(width: 60, height: 24) }
            VStack(alignment: .trailing, spacing: 2) {
                Text(Fmt.price(r.price, digits: r.digits)).font(.subheadline.monospacedDigit()).foregroundStyle(Theme.text)
                Text(Fmt.change(percent: r.changePct)).font(.caption.monospacedDigit()).foregroundStyle(Theme.pnl(r.changePct))
            }
            .frame(minWidth: 76, alignment: .trailing)
        }
        .padding(.vertical, 4)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

/// One instrument: live candles with buy/sell zones, bias and score breakdown, multi-timeframe trend, notes,
/// invalidation and limitations.
struct InstrumentDetailView: View {
    let symbol: String
    @Environment(AppState.self) private var app
    @State private var intel: Loadable<Instrument> = .idle
    @State private var series: Loadable<CandleSeries> = .idle
    @State private var tf = "1H"

    var body: some View {
        ScreenScroll(refresh: { await loadAll() }) {
            chartCard
            LoadableView(state: intel, retry: loadIntel) { i in analysis(i) }
            RiskFootnote()
        }
        .screen(symbol, large: false)
        .task { await loadAll() }
        .onChange(of: tf) { Task { await loadCandles() } }
    }

    private func loadAll() async { async let a: () = loadIntel(); async let b: () = loadCandles(); _ = await (a, b) }

    private func loadIntel() async {
        await $intel.run {
            let m = try await APIClient.shared.send(API.market, as: MarketResponse.self)
            if let i = m.core.instruments.first(where: { $0.symbol == symbol }) { return i }
            let d = try await APIClient.shared.send(API.desk([symbol]), as: DeskResponse.self)
            guard let i = d.items.first else { throw APIError.notFound(message: "No analysis for \(symbol) right now.") }
            return i
        }
    }

    private func loadCandles() async {
        await $series.run { try await APIClient.shared.send(API.candles(symbol: symbol, timeframe: tf), as: CandleSeries.self) }
    }

    private var chartCard: some View {
        Card {
            PillPicker(options: [("5M", "5M"), ("15M", "15M"), ("1H", "1H"), ("4H", "4H"), ("1D", "1D")], selection: $tf)
            switch series {
            case .idle: Skeleton(height: 260).task { try? await Task.sleep(for: .milliseconds(350)); if !Task.isCancelled { await loadCandles() } }
            case .loading: Skeleton(height: 260)
            case .failed(let e): ErrorStateView(error: e) { Task { await loadCandles() } }
            case .loaded(let s, let err):
                if let err { StaleBanner(error: err) }
                if s.candles.isEmpty {
                    Text("No bars for this timeframe yet.").font(.footnote).foregroundStyle(Theme.text3).frame(height: 120)
                } else {
                    CandleChart(candles: Array(s.candles.suffix(120)), zones: intel.value?.zones.filter { ["1H", "4H", tf].contains($0.timeframe) } ?? [], digits: s.digits ?? intel.value?.digits ?? 2)
                        .frame(height: 280)
                }
                HStack {
                    SourceLine(source: [s.vendor, s.savedCopy == true ? "saved copy" : nil].compactMap { $0 }.joined(separator: " · "), time: s.lastBarAt ?? s.fetchedAt)
                    if let f = s.freshness { Spacer(); DataStatusBadge(mode: "live", freshness: f) }
                }
            }
        }
    }

    @ViewBuilder private func analysis(_ i: Instrument) -> some View {
        Card {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(i.name).font(.footnote).foregroundStyle(Theme.text3)
                    Text(Fmt.price(i.lastPrice, digits: i.digits)).font(.tFigure).foregroundStyle(Theme.text)
                    Text(Fmt.change(percent: i.changePct)).font(.subheadline.monospacedDigit()).foregroundStyle(Theme.pnl(i.changePct))
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 6) {
                    BiasChip(bias: i.bias)
                    if let s = i.score { Text("Score \(Fmt.number(s, decimals: 0))").font(.caption.monospacedDigit()).foregroundStyle(Theme.text2) }
                    if let c = i.confidence { Text("\(c.capitalized) confidence").font(.caption).foregroundStyle(Theme.text3) }
                }
            }
            HStack(spacing: 8) {
                trend("4H", i.trends.h4); trend("1H", i.trends.h1); trend("15M", i.trends.m15); trend("5M", i.trends.m5)
            }
            if i.status == "sample" || i.status == "unavailable" || i.status == "error" {
                Text(i.message ?? "Live data is unavailable for this instrument.").font(.caption).foregroundStyle(Theme.warn)
            }
            SourceLine(source: i.freshness, time: i.asOf)
        }
        if !i.zones.isEmpty {
            Card {
                SectionTitle(title: "Buy and sell zones")
                ForEach(i.zones) { z in ZoneView(z: z, digits: i.digits) }
            }
        }
        if !i.notes.isEmpty {
            Card {
                SectionTitle(title: "What the analysis sees")
                ForEach(i.notes) { n in
                    VStack(alignment: .leading, spacing: 3) {
                        Text("\(n.title) · \(n.timeframe)").font(.subheadline.weight(.semibold)).foregroundStyle(Theme.text)
                        Text(n.text).font(.footnote).foregroundStyle(Theme.text2)
                    }
                    .padding(.vertical, 3)
                }
            }
        }
        if !i.components.isEmpty {
            Card {
                SectionTitle(title: "Score breakdown")
                ForEach(i.components) { c in
                    HStack(alignment: .top) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(c.label).font(.footnote.weight(.semibold)).foregroundStyle(Theme.text)
                            Text(c.detail).font(.caption).foregroundStyle(Theme.text3)
                        }
                        Spacer()
                        Text(c.value.map { $0 > 0 ? "+\(Fmt.number($0 * c.weight, decimals: 0))" : Fmt.number($0 * c.weight, decimals: 0) } ?? "—")
                            .font(.footnote.monospacedDigit()).foregroundStyle(Theme.pnl(c.value))
                    }
                    .accessibilityElement(children: .combine)
                }
            }
        }
        Card {
            SectionTitle(title: "Risk context")
            if let inv = i.invalidation { KeyValueText(key: "Invalidation", text: inv) }
            if let v = i.volatility { KeyValueText(key: "Volatility", text: v) }
            if let f = i.fib, !f.levels.isEmpty {
                KeyValueText(key: "Fibonacci (\(f.direction))", text: f.levels.map { "\(Fmt.number($0.ratio * 100, decimals: 1))% \(Fmt.price($0.price, digits: i.digits))" }.joined(separator: " · "))
            }
            ForEach(i.limitations, id: \.self) { l in Label(l, systemImage: "info.circle").font(.caption).foregroundStyle(Theme.text3) }
        }
    }

    private func trend(_ tf: String, _ t: String?) -> some View {
        VStack(spacing: 3) {
            Text(tf).font(.caption2.weight(.semibold)).foregroundStyle(Theme.text3)
            Image(systemName: t == "bullish" ? "arrow.up.right" : t == "bearish" ? "arrow.down.right" : "arrow.right").font(.caption.weight(.bold)).foregroundStyle(Theme.bias(t))
        }
        .frame(maxWidth: .infinity).padding(.vertical, 8)
        .background(Theme.surfaceInset, in: RoundedRectangle(cornerRadius: 10))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(tf) trend \(t ?? "unclear")")
    }
}

struct ZoneView: View {
    let z: Instrument.Zone
    let digits: Int
    @State private var open = false
    var body: some View {
        DisclosureGroup(isExpanded: $open) {
            VStack(alignment: .leading, spacing: 6) {
                ForEach(z.reasons, id: \.self) { Label($0, systemImage: "checkmark.circle").font(.caption).foregroundStyle(Theme.text2) }
                KeyValueText(key: "Confirmation", text: z.confirmation)
                KeyValueText(key: "Invalidation", text: z.invalidationText)
            }
            .padding(.top, 6)
        } label: {
            HStack {
                Badge(text: z.side == "buy" ? "BUY" : "SELL", color: z.side == "buy" ? Theme.up : Theme.down)
                Text("\(Fmt.price(z.lower, digits: digits)) – \(Fmt.price(z.upper, digits: digits))").font(.subheadline.monospacedDigit()).foregroundStyle(Theme.text)
                Spacer()
                Text("\(z.timeframe) · \(z.status)").font(.caption).foregroundStyle(Theme.text3)
            }
        }
        .tint(Theme.text3)
        .padding(.vertical, 3)
    }
}

struct KeyValueText: View {
    let key: String
    let text: String
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(key).font(.caption.weight(.semibold)).foregroundStyle(Theme.text3)
            Text(text).font(.footnote).foregroundStyle(Theme.text2)
        }
        .accessibilityElement(children: .combine)
    }
}
