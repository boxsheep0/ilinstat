#if APP_STORE
import Foundation
import StoreKit

@MainActor
final class CoffeeStore {
    enum Outcome: Equatable {
        case thanks, cancelled, pending
    }

    private static let productIDs = ["small", "medium", "large"].map { "app.ilin.stat.coffee.\($0)" }
    private var updates: Task<Void, Never>?
    private var recovery: Task<Void, Never>?
    private var finishing = Set<UInt64>()
    private var pending = Set<String>()
    private let onDelayedThanks: (() -> Void)?

    init(onDelayedThanks: (() -> Void)? = nil) {
        self.onDelayedThanks = onDelayedThanks
        updates = Task { [weak self] in
            for await result in Transaction.updates {
                guard !Task.isCancelled else { return }
                await self?.process(result)
            }
        }
        recovery = Task { [weak self] in
            await self?.recover()
        }
    }

    deinit {
        updates?.cancel()
        recovery?.cancel()
    }

    func stopObserving() {
        updates?.cancel()
        recovery?.cancel()
    }

    // Ask to Buy may complete while the app is inactive. Reconcile on
    // activation as well as at launch, even when no update was delivered.
    func recover() async {
        for await result in Transaction.unfinished {
            guard !Task.isCancelled else { return }
            await process(result)
        }
    }

    func products() async throws -> [Product] {
        let available = try await Product.products(for: Self.productIDs)
        return Self.productIDs.compactMap { id in
            available.first { $0.id == id && $0.type == .consumable }
        }
    }

    func purchase(_ product: Product) async throws -> Outcome {
        guard Self.productIDs.contains(product.id), product.type == .consumable else {
            throw Product.PurchaseError.productUnavailable
        }
        let result: Product.PurchaseResult
        do {
            result = try await product.purchase()
        } catch StoreKitError.userCancelled {
            return .cancelled
        }
        switch result {
        case .success(let verification):
            let transaction = try verification.payloadValue
            guard transaction.productID == product.id, isCoffee(transaction), transaction.revocationDate == nil else {
                throw StoreKitError.unknown
            }
            await finish(transaction)
            return .thanks
        case .pending:
            pending.insert(product.id)
            return .pending
        case .userCancelled:
            return .cancelled
        @unknown default:
            throw StoreKitError.unknown
        }
    }

    private func isCoffee(_ transaction: Transaction) -> Bool {
        transaction.appBundleID == Bundle.main.bundleIdentifier &&
            transaction.productType == .consumable && Self.productIDs.contains(transaction.productID)
    }

    private func process(_ result: VerificationResult<Transaction>) async {
        guard case .verified(let transaction) = result, isCoffee(transaction) else { return }
        // Finish launch recovery quietly. Only an outstanding request in this
        // session warrants an asynchronous acknowledgement.
        guard await finish(transaction), transaction.revocationDate == nil,
              pending.remove(transaction.productID) != nil else { return }
        onDelayedThanks?()
    }

    @discardableResult
    private func finish(_ transaction: Transaction) async -> Bool {
        // Coalesce concurrent delivery through updates and unfinished, but
        // allow StoreKit to redeliver a transaction that still needs finishing.
        guard finishing.insert(transaction.id).inserted else { return false }
        defer { finishing.remove(transaction.id) }
        await transaction.finish()
        return true
    }
}
#endif
