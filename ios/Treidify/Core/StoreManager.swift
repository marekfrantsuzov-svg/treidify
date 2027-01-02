import Foundation
import Observation
import StoreKit
import TreidifyCore

/// App Store subscriptions with StoreKit 2. Every purchase carries the account's appAccountToken and is verified
/// again on Treidify's server (signed by Apple), which writes it to the same access system the website uses.
/// Purchases are offered only when the server says so (no double subscription with a treidify.com plan).
@MainActor @Observable
final class StoreManager {
    private(set) var products: [Product] = []
    private(set) var loadingProducts = false
    private(set) var purchasing: String?
    var lastError: String?
    private var updates: Task<Void, Never>?
    /// Called after the server accepted a transaction, so the app re-reads access.
    var onEntitlementChanged: (@MainActor () async -> Void)?

    func start() {
        guard updates == nil else { return }
        updates = Task { [weak self] in
            for await result in Transaction.updates { await self?.handle(result, announce: true) }
        }
    }

    func loadProducts(ids: [String]) async {
        guard !ids.isEmpty else { products = []; return }
        loadingProducts = true
        defer { loadingProducts = false }
        do {
            let loaded = try await Product.products(for: Set(ids))
            products = loaded.sorted { ($0.subscription?.subscriptionPeriod.unit == .year ? 1 : 0, $0.price) < ($1.subscription?.subscriptionPeriod.unit == .year ? 1 : 0, $1.price) }
        } catch { lastError = "The App Store didn’t answer. Check your connection and try again." }
    }

    enum PurchaseOutcome { case purchased, pending, cancelled, failed(String) }

    func purchase(_ product: Product, appAccountToken: String) async -> PurchaseOutcome {
        guard let token = UUID(uuidString: appAccountToken) else { return .failed("Your account could not be matched to the purchase. Please sign in again.") }
        purchasing = product.id
        defer { purchasing = nil }
        do {
            let result = try await product.purchase(options: [.appAccountToken(token)])
            switch result {
            case .success(let verification):
                if let msg = await handle(verification, announce: false) { return .failed(msg) }
                Haptics.success()
                return .purchased
            case .pending: return .pending
            case .userCancelled: return .cancelled
            @unknown default: return .cancelled
            }
        } catch {
            return .failed(error.localizedDescription)
        }
    }

    /// Restore: asks the App Store to sync, then sends every current entitlement to the server.
    func restore() async -> String? {
        do { try await AppStore.sync() } catch { return "The App Store could not restore purchases right now." }
        var items: [(String, String?)] = []
        var toFinish: [Transaction] = []
        for await r in Transaction.currentEntitlements {
            if case .verified(let t) = r { items.append((r.jwsRepresentation, nil)); toFinish.append(t) }
        }
        guard !items.isEmpty else { return "No App Store subscription was found for this Apple Account." }
        do {
            _ = try await APIClient.shared.send(API.submitTransactions(items.map { (signed: $0.0, renewal: $0.1) }), as: PurchaseResult.self)
            for t in toFinish { await t.finish() }
            await onEntitlementChanged?()
            return nil
        } catch { return error.localizedDescription }
    }

    /// Sends a verified transaction to the server, then finishes it. Returns an error message on failure.
    @discardableResult
    private func handle(_ result: VerificationResult<Transaction>, announce: Bool) async -> String? {
        guard case .verified(let t) = result else { return "The App Store could not verify this purchase." }
        guard APIClient.shared.token != nil else { return nil } // finish later, once signed in
        do {
            _ = try await APIClient.shared.send(API.submitTransactions([(signed: result.jwsRepresentation, renewal: nil)]), as: PurchaseResult.self)
            await t.finish()
            await onEntitlementChanged?()
            return nil
        } catch let e as APIError {
            if case .rejected(_, let code) = e, code == "other_account" {
                await t.finish()
                return "This App Store subscription belongs to a different Treidify account. Sign in with that account, or manage the subscription in your Apple Account settings."
            }
            return e.localizedDescription
        } catch { return error.localizedDescription }
    }

    /// Unfinished transactions from earlier launches (for example a purchase made just before the app closed).
    func syncUnfinished() async {
        for await r in Transaction.unfinished { await handle(r, announce: false) }
    }
}
