import StoreKit
import StoreKitTest
import XCTest
@testable import ilinstat

// StoreKitTest has a single local environment. Run this suite serially.
final class CoffeeTests: XCTestCase {
    private var session: SKTestSession!

    override func setUpWithError() throws {
        let file = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "Coffee", withExtension: "storekit"))
        session = try SKTestSession(contentsOf: file)
        session.resetToDefaultState()
        session.clearTransactions()
        session.disableDialogs = true
        session.storefront = "USA"
        session.locale = Locale(identifier: "en_US")
    }

    override func tearDownWithError() throws {
        session?.clearTransactions()
        session?.resetToDefaultState()
        session = nil
    }

    @MainActor
    func testConsumablePricesInCupOrder() async throws {
        let products = try await CoffeeStore().products()
        XCTAssertEqual(products.map(\.id), [
            "app.ilin.stat.coffee.small", "app.ilin.stat.coffee.medium", "app.ilin.stat.coffee.large"
        ])
        XCTAssertEqual(products.map(\.price), [99, 299, 499].map { Decimal($0) / 100 })
        XCTAssertTrue(products.allSatisfy { $0.type == .consumable && !$0.displayPrice.isEmpty })
    }

    @MainActor
    func testSameCoffeeCanBePurchasedTwice() async throws {
        let store = CoffeeStore { XCTFail("An immediate purchase must not trigger a delayed thank-you.") }
        let products = try await store.products()
        let product = try XCTUnwrap(products.first)
        var purchaseIDs = Set<UInt>()
        for attempt in 1...2 {
            let result = try await store.purchase(product)
            XCTAssertEqual(result, .thanks)
            // StoreKitTest updates its transaction list asynchronously. Capture
            // each ID before the next purchase, even if older rows disappear.
            for _ in 0..<100 {
                let purchases = session.allTransactions().filter { $0.productIdentifier == product.id }
                purchaseIDs.formUnion(purchases.map(\.identifier))
                if purchaseIDs.count >= attempt { break }
                try await Task.sleep(for: .milliseconds(50))
            }
            XCTAssertEqual(purchaseIDs.count, attempt, "Distinct local purchase IDs: \(purchaseIDs)")
            try await assertFinished()
        }
    }

    @MainActor
    func testCancellationDoesNotCreatePurchase() async throws {
        guard #available(macOS 14, *) else { throw XCTSkip("Simulating cancellation requires macOS 14.") }
        let store = CoffeeStore { XCTFail("Cancelled purchase was acknowledged.") }
        let products = try await store.products()
        let product = try XCTUnwrap(products.last)
        try await session.setSimulatedError(.generic(.userCancelled), forAPI: .purchase)
        let result = try await store.purchase(product)
        XCTAssertEqual(result, .cancelled)
        XCTAssertFalse(session.allTransactions().contains { $0.state == .purchased })
    }

    @MainActor
    func testAskToBuyListenerAcknowledgesApprovalWithoutRecovery() async throws {
        var acknowledgements = 0
        let store = CoffeeStore { acknowledgements += 1 }
        defer { withExtendedLifetime(store) {} }
        let request = try await askToBuy(using: store)
        XCTAssertEqual(acknowledgements, 0)
        try session.approveAskToBuyTransaction(identifier: request.identifier)
        for _ in 0..<100 {
            if acknowledgements > 0 { break }
            try await Task.sleep(for: .milliseconds(50))
        }
        XCTAssertEqual(acknowledgements, 1)
        try await assertFinished()
    }

    @MainActor
    func testRecoveryAcknowledgesMissedApprovalOnlyOnce() async throws {
        var acknowledgements = 0
        let store = CoffeeStore { acknowledgements += 1 }
        let request = try await askToBuy(using: store)
        store.stopObserving()
        try session.approveAskToBuyTransaction(identifier: request.identifier)
        for _ in 0..<100 {
            if await !unfinishedIDs().isEmpty { break }
            try await Task.sleep(for: .milliseconds(50))
        }
        let before = await unfinishedIDs()
        XCTAssertEqual(before.count, 1)
        XCTAssertEqual(acknowledgements, 0)
        await store.recover()
        try await assertFinished()
        XCTAssertEqual(acknowledgements, 1)
        await store.recover()
        XCTAssertEqual(acknowledgements, 1)
    }

    @MainActor
    private func askToBuy(using store: CoffeeStore) async throws -> SKTestTransaction {
        session.askToBuyEnabled = true
        let products = try await store.products()
        let product = try XCTUnwrap(products.last)
        let result = try await store.purchase(product)
        XCTAssertEqual(result, .pending)
        return try XCTUnwrap(session.allTransactions().first { $0.pendingAskToBuyConfirmation })
    }

    @MainActor
    func testLaunchFinishesPreviousTipSilently() async throws {
        let productID = "app.ilin.stat.coffee.medium"
        if #available(macOS 14, *) {
            let transaction = try await session.buyProduct(identifier: productID)
            XCTAssertEqual(transaction.environment, .xcode)
            let before = await unfinishedIDs()
            XCTAssertTrue(before.contains(transaction.id))
        } else {
            try session.buyProduct(productIdentifier: productID)
            let before = await unfinishedIDs()
            XCTAssertEqual(before.count, 1)
        }
        let store = CoffeeStore { XCTFail("Recovery should be silent.") }
        defer { withExtendedLifetime(store) {} }
        try await assertFinished()
    }

    @MainActor
    private func unfinishedIDs() async -> Set<UInt64> {
        var ids = Set<UInt64>()
        for await result in Transaction.unfinished {
            guard case .verified(let transaction) = result else {
                XCTFail("Unexpected unverified test transaction.")
                continue
            }
            ids.insert(transaction.id)
        }
        return ids
    }

    @MainActor
    private func assertFinished(file: StaticString = #filePath, line: UInt = #line) async throws {
        for _ in 0..<100 {
            if await unfinishedIDs().isEmpty { return }
            try await Task.sleep(for: .milliseconds(50))
        }
        let ids = await unfinishedIDs()
        XCTFail("Unfinished local transaction IDs: \(ids)", file: file, line: line)
    }
}
