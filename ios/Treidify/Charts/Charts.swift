import Charts
import SwiftUI
import TreidifyCore

/// Equity curve with a scrub to read any point (haptic tick per step).
struct EquityChart: View {
    let points: [EquityPoint]
    var currency = "USD"
    var height: CGFloat = 190
    @State private var selected: Date?

    var body: some View {
        let up = (points.last?.equity ?? 0) >= (points.first?.equity ?? 0)
        let tint = up ? Theme.up : Theme.down
        let lo = points.map(\.equity).min() ?? 0, hi = points.map(\.equity).max() ?? 1
        let pad = max((hi - lo) * 0.08, 1)
        Chart {
            ForEach(points, id: \.t) { p in
                AreaMark(x: .value("Time", p.t), yStart: .value("Base", lo - pad), yEnd: .value("Equity", p.equity))
                    .foregroundStyle(LinearGradient(colors: [tint.opacity(0.28), tint.opacity(0.0)], startPoint: .top, endPoint: .bottom))
                    .interpolationMethod(.monotone)
                LineMark(x: .value("Time", p.t), y: .value("Equity", p.equity))
                    .foregroundStyle(tint).lineStyle(StrokeStyle(lineWidth: 2)).interpolationMethod(.monotone)
            }
            if let s = selected, let p = nearest(s) {
                RuleMark(x: .value("Time", p.t)).foregroundStyle(Theme.text3.opacity(0.5))
                PointMark(x: .value("Time", p.t), y: .value("Equity", p.equity)).foregroundStyle(tint)
                    .annotation(position: .top, overflowResolution: .init(x: .fit, y: .disabled)) {
                        VStack(spacing: 2) {
                            Text(Fmt.money(p.equity, currency: currency)).font(.caption.weight(.semibold).monospacedDigit())
                            Text(p.t.formatted(date: .abbreviated, time: .shortened)).font(.caption2).foregroundStyle(Theme.text3)
                        }
                        .padding(6).background(Theme.surfaceTop, in: RoundedRectangle(cornerRadius: 8))
                    }
            }
        }
        .chartYScale(domain: (lo - pad)...(hi + pad))
        .chartXAxis { AxisMarks(values: .automatic(desiredCount: 4)) { _ in AxisGridLine().foregroundStyle(Theme.grid); AxisValueLabel().foregroundStyle(Theme.text3) } }
        .chartYAxis { AxisMarks(position: .trailing, values: .automatic(desiredCount: 4)) { _ in AxisGridLine().foregroundStyle(Theme.grid); AxisValueLabel().foregroundStyle(Theme.text3) } }
        .chartXSelection(value: $selected)
        .onChange(of: selected) { _, v in if v != nil { Haptics.select() } }
        .frame(height: height)
        .accessibilityElement()
        .accessibilityLabel("Equity curve")
        .accessibilityValue(points.isEmpty ? "No data" : "From \(Fmt.money(points.first?.equity, currency: currency)) to \(Fmt.money(points.last?.equity, currency: currency))")
    }

    private func nearest(_ d: Date) -> EquityPoint? { points.min { abs($0.t.timeIntervalSince(d)) < abs($1.t.timeIntervalSince(d)) } }
}

struct DrawdownChart: View {
    let points: [DrawdownPoint]
    var body: some View {
        Chart(points, id: \.t) { p in
            AreaMark(x: .value("Time", p.t), y: .value("Drawdown", -abs(p.dd)))
                .foregroundStyle(Theme.down.opacity(0.25)).interpolationMethod(.monotone)
            LineMark(x: .value("Time", p.t), y: .value("Drawdown", -abs(p.dd))).foregroundStyle(Theme.down).interpolationMethod(.monotone)
        }
        .chartXAxis { AxisMarks(values: .automatic(desiredCount: 4)) { _ in AxisValueLabel().foregroundStyle(Theme.text3) } }
        .chartYAxis { AxisMarks(position: .trailing, values: .automatic(desiredCount: 3)) { _ in AxisGridLine().foregroundStyle(Theme.grid); AxisValueLabel().foregroundStyle(Theme.text3) } }
        .frame(height: 120)
        .accessibilityLabel("Drawdown chart")
    }
}

/// Small price line for lists. Colour follows the direction of the period.
struct Sparkline: View {
    let values: [Double]
    var body: some View {
        let tint = (values.last ?? 0) >= (values.first ?? 0) ? Theme.up : Theme.down
        let lo = values.min() ?? 0, hi = values.max() ?? 1
        Chart(Array(values.enumerated()), id: \.offset) { i, v in
            LineMark(x: .value("i", i), y: .value("v", v)).foregroundStyle(tint).lineStyle(StrokeStyle(lineWidth: 1.6)).interpolationMethod(.monotone)
        }
        .chartXAxis(.hidden).chartYAxis(.hidden)
        .chartYScale(domain: lo...(hi > lo ? hi : lo + 1))
        .accessibilityHidden(true)
    }
}

/// Candlesticks from the live feed with the analysis' buy and sell zones drawn as bands.
struct CandleChart: View {
    let candles: [Candle]
    var zones: [Instrument.Zone] = []
    var digits = 2
    @State private var selected: Date?

    var body: some View {
        let lows = candles.map(\.l) + zones.map(\.lower), highs = candles.map(\.h) + zones.map(\.upper)
        let lo = lows.min() ?? 0, hi = highs.max() ?? 1
        let pad = (hi - lo) * 0.04
        let first = candles.first?.date ?? Date(), last = candles.last?.date ?? Date()
        let step = candles.count > 1 ? (last.timeIntervalSince(first) / Double(candles.count - 1)) : 60
        Chart {
            ForEach(zones) { z in
                RectangleMark(xStart: .value("Start", first), xEnd: .value("End", last.addingTimeInterval(step)), yStart: .value("Lower", z.lower), yEnd: .value("Upper", z.upper))
                    .foregroundStyle((z.side == "buy" ? Theme.up : Theme.down).opacity(0.13))
                    .annotation(position: .overlay, alignment: .leading) {
                        Text(z.side == "buy" ? "Buy zone \(z.timeframe)" : "Sell zone \(z.timeframe)").font(.system(size: 9, weight: .semibold))
                            .foregroundStyle(z.side == "buy" ? Theme.up : Theme.down).padding(.leading, 4)
                    }
            }
            ForEach(candles, id: \.t) { c in
                let color = c.c >= c.o ? Theme.up : Theme.down
                RuleMark(x: .value("Time", c.date), yStart: .value("Low", c.l), yEnd: .value("High", c.h)).foregroundStyle(color).lineStyle(StrokeStyle(lineWidth: 1))
                RectangleMark(x: .value("Time", c.date), yStart: .value("Open", min(c.o, c.c)), yEnd: .value("Close", max(c.o, c.c) == min(c.o, c.c) ? max(c.o, c.c) + (hi - lo) * 0.0015 : max(c.o, c.c)), width: .ratio(0.7))
                    .foregroundStyle(color)
            }
            if let s = selected, let c = candles.min(by: { abs($0.date.timeIntervalSince(s)) < abs($1.date.timeIntervalSince(s)) }) {
                RuleMark(x: .value("Time", c.date)).foregroundStyle(Theme.text3.opacity(0.4))
                    .annotation(position: .top, overflowResolution: .init(x: .fit, y: .disabled)) {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(c.date.formatted(date: .abbreviated, time: .shortened)).foregroundStyle(Theme.text3)
                            Text("O \(Fmt.price(c.o, digits: digits))  H \(Fmt.price(c.h, digits: digits))")
                            Text("L \(Fmt.price(c.l, digits: digits))  C \(Fmt.price(c.c, digits: digits))")
                        }
                        .font(.caption2.monospacedDigit()).padding(6).background(Theme.surfaceTop, in: RoundedRectangle(cornerRadius: 8))
                    }
            }
        }
        .chartYScale(domain: (lo - pad)...(hi + pad))
        .chartXAxis { AxisMarks(values: .automatic(desiredCount: 4)) { _ in AxisGridLine().foregroundStyle(Theme.grid); AxisValueLabel().foregroundStyle(Theme.text3) } }
        .chartYAxis { AxisMarks(position: .trailing, values: .automatic(desiredCount: 5)) { _ in AxisGridLine().foregroundStyle(Theme.grid); AxisValueLabel().foregroundStyle(Theme.text3) } }
        .chartXSelection(value: $selected)
        .onChange(of: selected) { _, v in if v != nil { Haptics.select() } }
        .accessibilityElement()
        .accessibilityLabel("Price chart")
        .accessibilityValue(candles.last.map { "Last close \(Fmt.price($0.c, digits: digits))" } ?? "No data")
    }
}

/// Account Health ring (0–100), as on the web dashboard.
struct HealthRing: View {
    let score: Double?
    var grade: String?
    var size: CGFloat = 112
    @State private var shown: Double = 0

    var body: some View {
        let s = score ?? 0
        let tint = s >= 70 ? Theme.up : s >= 45 ? Theme.warn : Theme.down
        ZStack {
            Circle().stroke(Theme.surfaceInset, lineWidth: 11)
            Circle().trim(from: 0, to: shown / 100)
                .stroke(AngularGradient(colors: [Theme.violet, Theme.pink, tint], center: .center), style: StrokeStyle(lineWidth: 11, lineCap: .round))
                .rotationEffect(.degrees(-90))
            VStack(spacing: 0) {
                Text(score.map { String(Int($0.rounded())) } ?? "—").font(.system(size: size * 0.3, weight: .bold, design: .rounded)).foregroundStyle(Theme.text)
                if let grade { Text(grade).font(.caption.weight(.semibold)).foregroundStyle(Theme.text3) }
            }
        }
        .frame(width: size, height: size)
        .onAppear { withAnimation(.easeOut(duration: 0.9)) { shown = s } }
        .onChange(of: score) { _, v in withAnimation(.easeOut(duration: 0.6)) { shown = v ?? 0 } }
        .accessibilityElement()
        .accessibilityLabel("Account health")
        .accessibilityValue(score.map { "\(Int($0.rounded())) out of 100\(grade.map { ", \($0)" } ?? "")" } ?? "Not enough data")
    }
}

struct MonthBars: View {
    let rows: [MonthRow]
    var currency = "USD"
    var body: some View {
        Chart(rows) { r in
            BarMark(x: .value("Month", r.label), y: .value("Net", r.net))
                .foregroundStyle(r.net >= 0 ? Theme.up : Theme.down).cornerRadius(4)
        }
        .chartYAxis { AxisMarks(position: .trailing, values: .automatic(desiredCount: 4)) { _ in AxisGridLine().foregroundStyle(Theme.grid); AxisValueLabel().foregroundStyle(Theme.text3) } }
        .chartXAxis { AxisMarks { _ in AxisValueLabel().foregroundStyle(Theme.text3) } }
        .frame(height: 160)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Net result by month")
        .accessibilityValue(rows.map { "\($0.label) \(Fmt.money($0.net, currency: currency, signed: true))" }.joined(separator: ", "))
    }
}
