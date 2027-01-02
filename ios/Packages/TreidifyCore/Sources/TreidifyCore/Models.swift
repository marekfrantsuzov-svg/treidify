import Foundation

// Treidify mobile API contract v1 (server: web/src/server/mobile/dto.ts and web/src/app/api/mobile/v1).
// Optional wherever the server can send null, so a provider being offline never breaks decoding.

// MARK: - Session, profile and access

public struct SignInResponse: Decodable, Sendable {
    public let token: String?
    public let twoFactorRedirect: Bool?
    public let user: AuthUser?
}

public struct AuthUser: Decodable, Sendable, Hashable {
    public let id: String
    public let name: String
    public let email: String
    public let emailVerified: Bool?
}

public struct Me: Decodable, Sendable {
    public let apiVersion: Int
    public let user: MeUser
    public let profile: Profile?
    public let access: Access
    public let plan: PlanInfo
    public let signInMethods: [String]
    public let services: Services

    public struct MeUser: Decodable, Sendable, Hashable {
        public let id: String
        public let name: String
        public let email: String
        public let emailVerified: Bool
        public let username: String?
        public let image: String?
        public let twoFactorEnabled: Bool
        public let createdAt: Date?
    }
    public struct Profile: Decodable, Sendable, Hashable {
        public let timezone: String
        public let experience: String?
        public let instruments: [String]
        public let country: String?
        public let bio: String?
        public let onboarded: Bool
        public let riskAcknowledgedAt: Date?
        public let aiConsent: Bool
    }
    public struct Access: Decodable, Sendable, Hashable {
        public let allowed: Bool
        /// owner | active | pending | expired | suspended | revoked
        public let state: String
        public let source: String
        public let plan: String
        public let endsAt: Date?
        public let owner: Bool
        public let staff: Bool
    }
    public struct PlanInfo: Decodable, Sendable, Hashable {
        public let id: String
        public let name: String
        public let source: String
        public let trialEndsAt: Date?
        public let accessEndsAt: Date?
        public let features: [String]
        public let accounts: Int
        public func has(_ feature: String) -> Bool { features.contains(feature) }
    }
    public struct Services: Decodable, Sendable, Hashable {
        public let sync: Bool
        public let marketData: Bool
        public let news: Bool
        public let ai: Bool
        public let billing: Bool
        public let signIn: SignIn
        public struct SignIn: Decodable, Sendable, Hashable { public let email: Bool; public let google: Bool; public let apple: Bool }
    }
}

// MARK: - Trading accounts and dashboard

public struct TradingAccount: Decodable, Sendable, Hashable, Identifiable {
    public let id: String
    public let label: String
    public let platform: String
    public let login: String
    public let server: String
    public let broker: String?
    public let currency: String
    public let sample: Bool
    public let status: String?
    public let lastSyncAt: Date?
    public let lastError: String?
    public let lastErrorAt: Date?
    public let accessMode: String?
}

public struct PerformanceMetrics: Decodable, Sendable, Hashable {
    public let tradeCount: Int
    public let wins: Int
    public let losses: Int
    public let breakevens: Int
    public let netProfit: Double
    public let grossProfit: Double
    public let grossLoss: Double
    public let totalCosts: Double
    public let winRate: Double?
    public let profitFactor: Double?
    public let expectancy: Double?
    public let averageWinner: Double?
    public let averageLoser: Double?
    public let rewardToRisk: Double?
    public let maxConsecutiveWins: Int
    public let maxConsecutiveLosses: Int
    public let maxDrawdown: Double
    public let maxDrawdownPercent: Double?
}

public struct HealthScore: Decodable, Sendable, Hashable {
    public let score: Double?
    public let grade: String?
    public let reason: String?
    public let algorithm: String
    public let components: [Component]
    public struct Component: Decodable, Sendable, Hashable, Identifiable {
        public let key: String
        public let label: String
        public let max: Double
        public let points: Double
        public let detail: String
        public var id: String { key }
    }
}

public struct EquityPoint: Decodable, Sendable, Hashable { public let t: Date; public let equity: Double }
public struct DrawdownPoint: Decodable, Sendable, Hashable { public let t: Date; public let dd: Double }

public struct Position: Decodable, Sendable, Hashable, Identifiable {
    public let id: String
    public let symbol: String
    public let side: String
    public let volume: Double
    public let openPrice: Double
    public let currentPrice: Double?
    public let stopLoss: Double?
    public let takeProfit: Double?
    public let profit: Double?
    public let swap: Double?
    public let openedAt: Date?
}

public struct PendingOrder: Decodable, Sendable, Hashable, Identifiable {
    public let id: String
    public let symbol: String
    public let type: String
    public let volume: Double
    public let price: Double
    public let stopLoss: Double?
    public let takeProfit: Double?
    public let placedAt: Date?
}

public struct ClosedTrade: Decodable, Sendable, Hashable, Identifiable {
    public let id: String
    public let symbol: String
    public let side: String
    public let volume: Double
    public let openTime: Date
    public let closeTime: Date
    public let openPrice: Double?
    public let closePrice: Double?
    public let stopLoss: Double?
    public let takeProfit: Double?
    public let profit: Double
    public let commission: Double
    public let swap: Double
    public let fees: Double
    public let net: Double
    public let journal: JournalNote?
}

public struct JournalNote: Codable, Sendable, Hashable {
    public var notes: String?
    public var lessons: String?
    public var setupTags: [String]
    public var mistakeTags: [String]
    public init(notes: String?, lessons: String?, setupTags: [String], mistakeTags: [String]) {
        self.notes = notes; self.lessons = lessons; self.setupTags = setupTags; self.mistakeTags = mistakeTags
    }
}

public struct AccountPanel: Decodable, Sendable, Hashable {
    public let account: TradingAccount
    public let period: String
    public let balance: Double?
    public let equity: Double?
    public let floating: Double?
    public let margin: Double?
    public let freeMargin: Double?
    public let marginLevel: Double?
    public let snapshotAt: Date?
    public let netDeposits: Double
    public let metrics: PerformanceMetrics
    public let allTime: AllTime
    public let health: HealthScore
    public let equityCurve: [EquityPoint]
    public let positions: [Position]
    public let orders: [PendingOrder]
    public let recentTrades: [ClosedTrade]
    public struct AllTime: Decodable, Sendable, Hashable { public let tradeCount: Int; public let maxDrawdownPercent: Double? }
}

public struct FeedStatus: Decodable, Sendable, Hashable {
    public let ok: Bool
    public let vendor: String?
    public let fetchedAt: Date?
    public let message: String?
    public let upgrade: Bool?
}

public struct Dashboard: Decodable, Sendable {
    public let generatedAt: Date
    public let accounts: [TradingAccount]
    public let canCombine: Bool
    public let allAccountsId: String
    public let panel: AccountPanel?
    public let market: MarketSnapshot
    public let events: [EconEvent]
    public let eventsStatus: FeedStatus
    public let news: [Headline]
    public let newsStatus: FeedStatus
}

// MARK: - Market intelligence

public struct MarketSnapshot: Decodable, Sendable, Hashable {
    /// live | sample | error
    public let mode: String
    public let asOf: Date?
    public let vendor: String?
    public let freshness: String?
    public let message: String?
    public let overall: Overall?
    public let instruments: [Instrument]
    public var isSample: Bool { mode == "sample" }
    public struct Overall: Decodable, Sendable, Hashable { public let bias: String; public let score: Double?; public let detail: String }
}

public struct Instrument: Decodable, Sendable, Hashable, Identifiable {
    public let symbol: String
    public let name: String
    public let digits: Int
    public let asOf: Date?
    public let lastPrice: Double?
    public let changePct: Double?
    public let lastBarAt: Date?
    public let spark: [Double]
    public let high24: Double?
    public let low24: Double?
    /// live | sample | unavailable | error (desk items); nil on the core read
    public let status: String?
    public let message: String?
    public let freshness: String?
    /// bullish | bearish | neutral | insufficient
    public let bias: String
    public let score: Double?
    public let confidence: String?
    public let trends: Trends
    public let components: [ScoreComponent]
    public let zones: [Zone]
    public let notes: [Note]
    public let fib: Fib?
    public let invalidation: String?
    public let volatility: String?
    public let limitations: [String]
    public let category: String?
    public let short: String?
    public var id: String { symbol }

    public struct Trends: Decodable, Sendable, Hashable { public let h4: String?; public let h1: String?; public let m15: String?; public let m5: String? }
    public struct ScoreComponent: Decodable, Sendable, Hashable, Identifiable { public let id: String; public let label: String; public let weight: Double; public let value: Double?; public let detail: String }
    public struct Zone: Decodable, Sendable, Hashable, Identifiable {
        public let id: String
        /// buy | sell
        public let side: String
        public let lower: Double
        public let upper: Double
        public let timeframe: String
        /// watching | in-zone | confirmed
        public let status: String
        public let withTrend: Bool
        public let reasons: [String]
        public let confirmation: String
        public let invalidationLevel: Double
        public let invalidationText: String
        public let distanceATR: Double?
    }
    public struct Note: Decodable, Sendable, Hashable, Identifiable { public let id: String; public let kind: String; public let title: String; public let text: String; public let timeframe: String }
    public struct Fib: Decodable, Sendable, Hashable { public let direction: String; public let levels: [Level]; public struct Level: Decodable, Sendable, Hashable { public let ratio: Double; public let price: Double } }
}

public struct OverviewRow: Decodable, Sendable, Hashable, Identifiable {
    public let symbol: String
    public let name: String
    public let category: String
    public let digits: Int
    public let price: Double?
    public let changePct: Double?
    public let trend: String?
    public let trendTf: String?
    public let status: String
    public let spark: [Double]?
    public let high24: Double?
    public let low24: Double?
    public var id: String { symbol }
}

public struct MarketResponse: Decodable, Sendable {
    public let core: MarketSnapshot
    public let overview: [OverviewRow]
    public let desk: [String]
    public let favorites: [String]
}

public struct DeskResponse: Decodable, Sendable {
    public let mode: String
    public let asOf: Date?
    public let vendor: String?
    public let message: String?
    public let items: [Instrument]
}

public struct Candle: Decodable, Sendable, Hashable {
    /// Unix seconds
    public let t: Double
    public let o: Double
    public let h: Double
    public let l: Double
    public let c: Double
    public let v: Double?
    public var date: Date { Date(timeIntervalSince1970: t) }
}

public struct CandleSeries: Decodable, Sendable {
    public let symbol: String
    public let timeframe: String
    public let candles: [Candle]
    public let freshness: String?
    public let lastBarAt: Date?
    public let fetchedAt: Date?
    public let vendor: String?
    public let digits: Int?
    public let refreshSeconds: Double?
    public let savedCopy: Bool?
}

// MARK: - News, calendar, macro

public struct Headline: Decodable, Sendable, Hashable, Identifiable {
    public let id: String
    public let title: String
    public let summary: String
    public let source: String
    public let url: String
    public let publishedAt: Date
    public let instruments: [String]
    /// high | medium | low
    public let importance: String
    public let categories: [String]
    public let breaking: Bool
}

public struct NewsResponse: Decodable, Sendable { public let vendor: String; public let fetchedAt: Date; public let items: [Headline] }
public struct NewsDetail: Decodable, Sendable { public let item: Headline; public let vendor: String; public let fetchedAt: Date }

public struct NewsBrief: Decodable, Sendable, Hashable {
    public let whatHappened: String
    public let whyItMatters: String
    public let instruments: [String]
    public let bullishCase: String
    public let bearishCase: String
    public let uncertain: [String]
}
public struct BriefResponse: Decodable, Sendable { public let ok: Bool; public let brief: NewsBrief; public let generatedAt: Date }

public struct EconEvent: Decodable, Sendable, Hashable, Identifiable {
    public let id: String
    public let title: String
    public let country: String
    public let at: Date
    public let importance: String
    public let actual: String?
    public let forecast: String?
    public let previous: String?
    public let status: String?
    public let period: String?
    public let agency: String?
    public let sourceUrl: String?
}
public struct CalendarResponse: Decodable, Sendable { public let vendor: String; public let fetchedAt: Date; public let items: [EconEvent] }

public struct MacroIndicator: Decodable, Sendable, Hashable, Identifiable {
    public let id: String
    public let ok: Bool
    public let value: String?
    public let measure: String
    public let period: String?
    public let releasedOn: String?
    public let previous: String?
    public let previousLabel: String
    public let facts: [Fact]
    public let next: Next?
    public let history: [Point]
    public let source: Source
    public let message: String?
    public struct Fact: Decodable, Sendable, Hashable { public let label: String; public let value: String }
    public struct Next: Decodable, Sendable, Hashable { public let label: String; public let at: String }
    public struct Point: Decodable, Sendable, Hashable { public let date: String; public let value: Double }
    public struct Source: Decodable, Sendable, Hashable { public let name: String; public let url: String }
}
public struct YieldReading: Decodable, Sendable, Hashable, Identifiable { public let id: String; public let label: String; public let value: Double; public let date: String; public let prev: Double?; public let url: String }
public struct MacroBundle: Decodable, Sendable {
    public let rates: MacroIndicator
    public let inflation: MacroIndicator
    public let gdp: MacroIndicator
    public let yields: Yields
    public let asOf: Date
    public struct Yields: Decodable, Sendable { public let ok: Bool; public let items: [YieldReading]; public let message: String? }
}
public struct MacroResponse: Decodable, Sendable { public let macro: MacroBundle; public let desk: DeskResponse }

// MARK: - Performance, journal, accounts

public struct GroupMetrics: Decodable, Sendable, Hashable, Identifiable { public let key: String; public let label: String; public let metrics: PerformanceMetrics; public var id: String { key } }
public struct MonthRow: Decodable, Sendable, Hashable, Identifiable { public let month: String; public let label: String; public let net: Double; public let trades: Int; public let winRate: Double?; public var id: String { month } }

public struct PerformancePanel: Decodable, Sendable {
    public let account: TradingAccount
    public let period: String
    public let currency: String
    public let metrics: PerformanceMetrics
    public let equityCurve: [EquityPoint]
    public let drawdown: [DrawdownPoint]
    public let byMonth: [MonthRow]
    public let bySymbol: [GroupMetrics]
    public let bySession: [GroupMetrics]
    public let byWeekday: [GroupMetrics]
    public let bySide: [GroupMetrics]
}
public struct PerformanceResponse: Decodable, Sendable { public let panel: PerformancePanel? }

public struct JournalPage: Decodable, Sendable { public let account: TradingAccount; public let page: Int; public let pageSize: Int; public let total: Int; public let trades: [ClosedTrade] }
public struct JournalResponse: Decodable, Sendable { public let page: JournalPage? }

public struct AccountsResponse: Decodable, Sendable { public let accounts: [TradingAccount]; public let limit: Int; public let syncAvailable: Bool }

public struct ConnectionProgress: Decodable, Sendable, Hashable {
    public let ok: Bool
    public let phase: String
    public let status: String?
    public let accessMode: String?
    public let message: String?
}
public struct LiveState: Decodable, Sendable, Hashable {
    public let accountId: String
    public let status: String
    public let currency: String?
    public let balance: Double?
    public let equity: Double?
    public let floating: Double?
    public let margin: Double?
    public let freeMargin: Double?
    public let asOf: Date?
    public let lastSyncAt: Date?
    public let error: String?
}
public struct AccountDetail: Decodable, Sendable { public let live: LiveState; public let progress: ConnectionProgress }

// MARK: - Coach

public struct CoachResponse: Decodable, Sendable {
    public let account: TradingAccount?
    public let premium: Bool
    public let aiAvailable: Bool
    public let aiConsent: Bool
    public let periods: [Period]
    public let observations: [Observation]
    public let reviews: [Review]
    public struct Period: Decodable, Sendable, Hashable, Identifiable { public let id: String; public let label: String; public let trades: Int; public let net: Double; public let winRate: Double?; public let profitFactor: Double? }
    public struct Observation: Decodable, Sendable, Hashable, Identifiable {
        public let kind: String
        /// strength | info | watch | important
        public let severity: String
        public let title: String
        public let finding: String
        public let evidence: [String]
        public let suggestion: String
        public let sampleSize: Int
        public let methodology: String?
        public var id: String { kind + title }
    }
    public struct Review: Decodable, Sendable, Hashable, Identifiable {
        public let id: String
        public let period: String
        public let createdAt: Date
        public let review: Body
        public let facts: String?
        public let model: String?
        public struct Body: Decodable, Sendable, Hashable { public let headline: String; public let strengths: [String]; public let problems: [String]; public let actions: [String]; public let learn: [String]; public let dataGaps: [String] }
    }
}

public struct ChartReading: Decodable, Sendable, Hashable {
    public let legible: Bool
    public let instrument: String?
    public let timeframe: String?
    public let summary: String
    public let structure: Structure
    public let levels: [Level]
    public let liquidity: [String]
    public let fibonacci: String?
    public let scenarios: [Scenario]
    public let uncertainty: [String]
    public struct Structure: Decodable, Sendable, Hashable { public let trend: String; public let evidence: [String] }
    public struct Level: Decodable, Sendable, Hashable { public let kind: String; public let price: Double?; public let description: String }
    public struct Scenario: Decodable, Sendable, Hashable { public let bias: String; public let trigger: String; public let target: String; public let invalidation: String }
}
public struct ChartAnalysisResponse: Decodable, Sendable { public let ok: Bool; public let reading: ChartReading; public let analysedAt: Date }

// MARK: - Community

public struct FeedPost: Decodable, Sendable, Hashable, Identifiable {
    public let id: String
    public let body: String
    public let createdAt: Date
    public let instruments: [String]
    public let author: Author
    public let likes: Int
    public let liked: Bool
    public let comments: [Comment]
    public struct Author: Decodable, Sendable, Hashable { public let id: String; public let name: String; public let handle: String?; public let virtual: Bool; public let image: String? }
    public struct Comment: Decodable, Sendable, Hashable, Identifiable {
        public let id: String
        public let body: String
        public let createdAt: Date
        public let author: CommentAuthor
        public struct CommentAuthor: Decodable, Sendable, Hashable { public let id: String?; public let name: String; public let handle: String?; public let virtual: Bool }
    }
}
public struct FeedResponse: Decodable, Sendable { public let posts: [FeedPost]; public let guidelinesUrl: String }
public struct BlockedPerson: Decodable, Sendable, Hashable, Identifiable { public let id: String; public let name: String; public let handle: String?; public let at: Date }
public struct BlocksResponse: Decodable, Sendable { public let blocked: [BlockedPerson] }

public struct ModerationReport: Decodable, Sendable, Hashable, Identifiable {
    public let id: String
    public let targetType: String
    public let targetId: String
    public let reason: String
    public let details: String?
    public let createdAt: Date
    public let content: Content?
    public struct Content: Decodable, Sendable, Hashable { public let id: String; public let body: String; public let status: String; public let authorId: String }
}
public struct ModerationResponse: Decodable, Sendable { public let reports: [ModerationReport] }

// MARK: - Notifications and billing

public struct AppNotification: Decodable, Sendable, Hashable, Identifiable {
    public let id: String
    public let category: String
    public let title: String
    public let body: String?
    public let href: String?
    public let read: Bool
    public let createdAt: Date
}
public struct PushPref: Decodable, Sendable, Hashable, Identifiable { public let id: String; public let title: String; public let detail: String; public let defaultOn: Bool; public var push: Bool }
public struct NotificationsResponse: Decodable, Sendable { public let items: [AppNotification]; public let prefs: [PushPref] }

public struct BillingState: Decodable, Sendable {
    public let plan: Plan
    public let web: WebSubscription?
    public let appStore: [AppStoreSubscription]
    public let products: [Product]
    public let appAccountToken: String
    public let canPurchase: Bool
    public let purchaseBlockedReason: String?
    public let manageWebUrl: String
    public struct Plan: Decodable, Sendable, Hashable { public let id: String; public let name: String; public let source: String; public let trialEndsAt: Date?; public let accessEndsAt: Date? }
    public struct WebSubscription: Decodable, Sendable, Hashable { public let status: String; public let plan: String?; public let interval: String?; public let currentPeriodEnd: Date?; public let cancelAtPeriodEnd: Bool; public let active: Bool }
    public struct AppStoreSubscription: Decodable, Sendable, Hashable { public let productId: String; public let plan: String; public let interval: String; public let status: String; public let expiresAt: Date?; public let autoRenew: Bool; public let inTrial: Bool; public let environment: String }
    public struct Product: Decodable, Sendable, Hashable, Identifiable { public let id: String; public let plan: String; public let interval: String; public let features: [String] }
}

public struct ActionResult: Decodable, Sendable { public let ok: Bool; public let message: String? }
public struct PurchaseResult: Decodable, Sendable { public let ok: Bool; public let warning: String? }
public struct DeleteResult: Decodable, Sendable { public let ok: Bool; public let appStoreSubscriptionActive: Bool; public let message: String }
