import "server-only";
import type { InstrumentIntel } from "@/lib/intelligence";
import { bySessionOpened, bySide, bySymbol, byMonth, byWeekday, drawdownSeries, equitySeries, healthScore, inRange, performanceMetrics, periodRange, type PeriodId } from "@/lib/analytics";
import type { ClosedTrade } from "@/lib/analytics";
import type { AccountOverview, AccountSummary } from "../account-data";
import type { DeskItem, IntelSnapshot } from "../market/intelligence";

/**
 * Stable JSON shapes for the iOS app (API contract v1). The app decodes exactly these; web internals can change
 * without breaking installed apps as long as these mappers keep their output. Every figure comes from the server's
 * existing engines (analytics, intelligence, sync): nothing is computed differently for mobile.
 */
export const API_VERSION = 1;

type Quote = { last: number | null; changePct: number | null; lastBarAt: string | null; spark?: number[]; high24?: number | null; low24?: number | null };

export function instrumentDTO(i: InstrumentIntel, q?: Quote | null, extra: { name?: string; status?: string; message?: string | null; freshness?: string | null } = {}) {
  return {
    symbol: i.symbol, name: extra.name ?? i.symbol, digits: i.digits, asOf: i.asOf, engine: i.engine,
    lastPrice: q?.last ?? i.lastPrice, changePct: q?.changePct ?? null, lastBarAt: q?.lastBarAt ?? null,
    spark: q?.spark ?? [], high24: q?.high24 ?? null, low24: q?.low24 ?? null,
    status: extra.status ?? null, message: extra.message ?? null, freshness: extra.freshness ?? null,
    bias: i.bias, score: i.score, confidence: i.confidence,
    trends: { h4: i.trends["4H"], h1: i.trends["1H"], m15: i.trends["15M"], m5: i.trends["5M"] },
    components: i.components.map((c) => ({ id: c.id, label: c.label, weight: c.weight, value: c.value, detail: c.detail })),
    zones: i.zones.map((z) => ({ id: z.id, side: z.side, lower: z.lower, upper: z.upper, timeframe: z.timeframe, status: z.status, withTrend: z.withTrend, reasons: z.reasons, confirmation: z.confirmation, invalidationLevel: z.invalidation.level, invalidationText: z.invalidation.text, distanceATR: z.distanceATR })),
    notes: i.bubbles.map((b) => ({ id: b.id, kind: b.kind, title: b.title, text: b.text, timeframe: b.timeframe })),
    fib: i.fib ? { direction: i.fib.direction, levels: i.fib.levels.map((l) => ({ ratio: l.ratio, price: l.price })) } : null,
    invalidation: i.invalidation, volatility: i.volatility, limitations: i.limitations,
  };
}

export function marketDTO(s: IntelSnapshot) {
  return {
    mode: s.mode, asOf: s.asOf, vendor: s.vendor, freshness: s.freshness, message: s.message, needs: s.needs, dxyMethod: s.dxyMethod,
    overall: s.overall,
    instruments: [instrumentDTO(s.gold, s.quotes.XAUUSD, { name: "Gold" }), instrumentDTO(s.dxy, s.quotes.DXY, { name: "US Dollar Index" }), instrumentDTO(s.silver, s.quotes.XAGUSD, { name: "Silver" })],
  };
}

export const deskItemDTO = (d: DeskItem) => ({ ...instrumentDTO(d.intel, d.quote, { name: d.name, status: d.status, message: d.message, freshness: d.freshness }), category: d.category, short: d.short });

export function accountDTO(a: AccountSummary) {
  return { id: a.id, label: a.label, platform: a.platform, login: a.login, server: a.server, broker: a.broker, currency: a.currency, sample: a.source === "sample", status: a.status, lastSyncAt: a.lastSyncAt, lastError: a.lastError, lastErrorAt: a.lastErrorAt, accessMode: a.accessMode };
}

const tradeDTO = (t: ClosedTrade) => ({
  id: t.id, symbol: t.symbol, side: t.side, volume: t.volume, openTime: new Date(t.openTime * 1000).toISOString(), closeTime: new Date(t.closeTime * 1000).toISOString(),
  openPrice: t.openPrice ?? null, closePrice: t.closePrice ?? null, stopLoss: t.stopLoss ?? null, takeProfit: t.takeProfit ?? null,
  profit: t.profit, commission: t.commission, swap: t.swap, fees: t.fees, net: t.profit + t.commission + t.swap + t.fees,
});

/** Keeps a chart series readable on a phone: at most `max` points, always including the first and last. */
export function downsample<T>(xs: readonly T[], max = 120): T[] {
  if (xs.length <= max) return [...xs];
  const step = (xs.length - 1) / (max - 1);
  return Array.from({ length: max }, (_, i) => xs[Math.round(i * step)]!);
}

export const PERIODS: PeriodId[] = ["7D", "30D", "90D", "MTD", "ALL"];
export const readPeriodId = (v: string | null): PeriodId => (PERIODS.includes(v as PeriodId) ? (v as PeriodId) : "30D");

/** Account Health, balance/equity, P&L, win rate, profit factor and the equity curve for one period. */
export function accountPanel(o: AccountOverview, period: PeriodId, tz: string, now = new Date()) {
  const r = periodRange(period, now, tz);
  const inPeriod = o.trades.filter((t) => inRange(t, r));
  const metrics = performanceMetrics(inPeriod, null);
  const all = performanceMetrics(o.trades, o.startingEquity);
  const health = healthScore(o.trades, o.startingEquity, all);
  const eq = equitySeries(o.trades, o.startingEquity, r);
  return {
    account: accountDTO(o.account), period,
    balance: o.balance, equity: o.equity, floating: o.floating, margin: o.margin, freeMargin: o.freeMargin, marginLevel: o.marginLevel,
    snapshotAt: o.snapshotAt, netDeposits: o.netDeposits,
    metrics, allTime: { tradeCount: all.tradeCount, maxDrawdownPercent: all.maxDrawdownPercent },
    health: { score: health.score, grade: health.grade, reason: health.reason, algorithm: health.algorithm, components: health.components },
    equityCurve: downsample(eq.map((p) => ({ t: new Date(p.t * 1000).toISOString(), equity: Math.round(p.equity * 100) / 100 }))),
    positions: o.positions.map((p) => ({ id: p.id, symbol: p.symbol, side: p.side, volume: p.volume, openPrice: p.openPrice, currentPrice: p.currentPrice, stopLoss: p.stopLoss, takeProfit: p.takeProfit, profit: p.floatingPnl, swap: p.swap, openedAt: p.openedAt.toISOString() })),
    orders: o.orders.map((p) => ({ id: p.id, symbol: p.symbol, type: p.type, volume: p.volume, price: p.price, stopLoss: p.stopLoss, takeProfit: p.takeProfit, placedAt: p.placedAt.toISOString() })),
    recentTrades: [...o.trades].slice(-10).reverse().map(tradeDTO),
  };
}

/** Performance analytics screen: metrics plus breakdowns by month, instrument, session, weekday and direction. */
export function performancePanel(o: AccountOverview, period: PeriodId, tz: string, now = new Date()) {
  const r = periodRange(period, now, tz);
  const trades = o.trades.filter((t) => inRange(t, r));
  const eq = equitySeries(o.trades, o.startingEquity, r);
  return {
    account: accountDTO(o.account), period, currency: o.account.currency,
    metrics: performanceMetrics(trades, null),
    equityCurve: downsample(eq.map((p) => ({ t: new Date(p.t * 1000).toISOString(), equity: Math.round(p.equity * 100) / 100 }))),
    drawdown: downsample(drawdownSeries(eq).map((p) => ({ t: new Date(p.t * 1000).toISOString(), dd: Math.round(p.dd * 100) / 100 }))),
    byMonth: byMonth(trades, tz), bySymbol: bySymbol(trades), bySession: bySessionOpened(trades), byWeekday: byWeekday(trades, tz), bySide: bySide(trades),
  };
}

export const tradesPage = (o: AccountOverview, page: number, size = 25) => {
  const sorted = [...o.trades].sort((a, b) => b.closeTime - a.closeTime);
  return { account: accountDTO(o.account), page, pageSize: size, total: sorted.length, trades: sorted.slice(page * size, page * size + size).map(tradeDTO) };
};
