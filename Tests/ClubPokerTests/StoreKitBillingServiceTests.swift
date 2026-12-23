import CryptoKit
import Foundation
import StoreKit
import StoreKitTest
import XCTest
@testable import ClubPokerCore

private struct RecordedReceiptCall: Equatable, Sendable {
    let serverUrl: String
    let token: String
    let provider: String
    let externalTxId: String
    let productSku: String
    let payloadToken: String
}

private final class StubReceiptSubmitter: IapReceiptSubmitting, @unchecked Sendable {
    private let lock = NSLock()
    private var _calls: [RecordedReceiptCall] = []
    private var _handler: @Sendable (RecordedReceiptCall) async -> Result<PurchaseCreditsResponse, Error>

    init(
        handler: @escaping @Sendable (RecordedReceiptCall) async -> Result<PurchaseCreditsResponse, Error>
    ) {
        self._handler = handler
    }

    var calls: [RecordedReceiptCall] {
        lock.lock()
        defer { lock.unlock() }
        return _calls
    }

    func setHandler(
        _ handler: @escaping @Sendable (RecordedReceiptCall) async -> Result<PurchaseCreditsResponse, Error>
    ) {
        lock.lock()
        self._handler = handler
        lock.unlock()
    }

    func submitIapReceipt(
        serverUrl: String,
        token: String,
        provider: String,
        externalTxId: String,
        productSku: String,
        payloadToken: String
    ) async -> Result<PurchaseCreditsResponse, Error> {
        let call = RecordedReceiptCall(
            serverUrl: serverUrl,
            token: token,
            provider: provider,
            externalTxId: externalTxId,
            productSku: productSku,
            payloadToken: payloadToken
        )
        let currentHandler: @Sendable (RecordedReceiptCall) async -> Result<PurchaseCreditsResponse, Error> = {
            lock.lock()
            defer { lock.unlock() }
            _calls.append(call)
            return _handler
        }()
        return await currentHandler(call)
    }
}

@MainActor
private final class MockStoreBillingPort: StoreBillingPort {
    var storeProducts: [String: StoreProductInfo]
    var loadProductsCallCount = 0
    var purchaseCalls: [(sku: String, session: UserSession)] = []
    var purchaseResult: StorePurchaseOutcome = .unavailable

    init(storeProducts: [String: StoreProductInfo] = [:]) {
        self.storeProducts = storeProducts
    }

    func loadProducts() async {
        loadProductsCallCount += 1
    }

    func purchase(sku: String, session: UserSession) async -> StorePurchaseOutcome {
        purchaseCalls.append((sku: sku, session: session))
        return purchaseResult
    }

    func recoverUnfinishedTransactions(session: UserSession) async {}
}

private final class BillingMockURLProtocol: URLProtocol {
    private static let lock = NSLock()
    private static var handler: (@Sendable (URLRequest) -> (Int, Data))?

    static func setHandler(_ handler: @escaping @Sendable (URLRequest) -> (Int, Data)) {
        lock.lock()
        self.handler = handler
        lock.unlock()
    }

    static func clearHandler() {
        lock.lock()
        self.handler = nil
        lock.unlock()
    }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        BillingMockURLProtocol.lock.lock()
        let currentHandler = BillingMockURLProtocol.handler
        BillingMockURLProtocol.lock.unlock()

        guard let currentHandler else {
            client?.urlProtocol(self, didFailWithError: URLError(.badServerResponse))
            return
        }

        let (status, data) = currentHandler(request)
        let response = HTTPURLResponse(
            url: request.url ?? URL(string: "http://127.0.0.1:8443")!,
            statusCode: status,
            httpVersion: "HTTP/1.1",
            headerFields: ["Content-Type": "application/json"]
        )!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: data)
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}

final class StoreKitBillingServiceTests: XCTestCase {

    private var testSession: SKTestSession!

    private static func storekitConfigURL() -> URL {
        let testFile = URL(fileURLWithPath: #filePath)
        return testFile
            .deletingLastPathComponent() // ClubPokerTests
            .deletingLastPathComponent() // Tests
            .deletingLastPathComponent() // repo root
            .appendingPathComponent("Sources/ClubPokerApp/ClubPoker.storekit")
    }

    private func makeAuthedSession() -> UserSession {
        UserSession(
            serverUrl: "http://127.0.0.1:8443",
            accessToken: "jwt-storekit-test",
            userId: 42,
            displayName: "Tester",
            ageVerified: true
        )
    }

    override func setUp() async throws {
        try await super.setUp()
        let configURL = Self.storekitConfigURL()
        XCTAssertTrue(FileManager.default.fileExists(atPath: configURL.path), "Missing ClubPoker.storekit at \(configURL.path)")
        testSession = try SKTestSession(contentsOf: configURL)
        testSession.resetToDefaultState()
        testSession.disableDialogs = true
        testSession.clearTransactions()
    }

    override func tearDown() async throws {
        testSession?.clearTransactions()
        testSession = nil
        BillingMockURLProtocol.clearHandler()
        try await super.tearDown()
    }

    private func unfinishedTransactionCount() async -> Int {
        var count = 0
        for await _ in Transaction.unfinished {
            count += 1
        }
        return count
    }

    private func waitForUnfinishedTransactionCount(_ expected: Int, timeoutSeconds: TimeInterval = 3.0) async -> Int {
        let deadline = Date().addingTimeInterval(timeoutSeconds)
        var latest = await unfinishedTransactionCount()
        while latest != expected && Date() < deadline {
            try? await Task.sleep(nanoseconds: 25_000_000)
            latest = await unfinishedTransactionCount()
        }
        return latest
    }

    @MainActor
    func testLoadProductsReadsAllThreeConsumablesFromStoreKitConfig() async {
        let submitter = StubReceiptSubmitter { _ in
            .failure(PokerApiError.transport("unused"))
        }
        let service = StoreKitBillingService(receiptSubmitter: submitter)

        await service.loadProducts()

        XCTAssertEqual(3, service.storeProducts.count)
        XCTAssertEqual("$9.99", service.storeProducts["pack_starter_10"]?.displayPrice)
        XCTAssertEqual("$29.99", service.storeProducts["pack_regular_45"]?.displayPrice)
        XCTAssertEqual("$59.99", service.storeProducts["pack_club_125"]?.displayPrice)
    }

    @MainActor
    func testConcurrentLoadProductsCallersBothAwaitAndObservePopulatedProducts() async {
        let submitter = StubReceiptSubmitter { _ in
            .failure(PokerApiError.transport("unused"))
        }
        let service = StoreKitBillingService(receiptSubmitter: submitter)

        async let firstSnapshot: [String: StoreProductInfo] = { @MainActor in
            await service.loadProducts()
            return service.storeProducts
        }()
        async let secondSnapshot: [String: StoreProductInfo] = { @MainActor in
            await service.loadProducts()
            return service.storeProducts
        }()

        let (snap1, snap2) = await (firstSnapshot, secondSnapshot)
        XCTAssertEqual(3, snap1.count)
        XCTAssertEqual(3, snap2.count)
        XCTAssertEqual("$9.99", snap1["pack_starter_10"]?.displayPrice)
        XCTAssertEqual("$9.99", snap2["pack_starter_10"]?.displayPrice)
        XCTAssertFalse(service.isLoadingProducts)
    }

    @MainActor
    func testPurchaseSubmitsJwsReceiptAndFinishesTransactionAfterServerAck() async throws {
        XCTAssertEqual("pack_starter_10", StoreKitBillingService.canonicalSku(for: "com.shekhardokania.clubpoker.pack_starter_10"))
        XCTAssertEqual("com.shekhardokania.clubpoker.pack_starter_10", StoreKitBillingService.appleProductId(for: "pack_starter_10"))

        let submitter = StubReceiptSubmitter { call in
            .success(
                PurchaseCreditsResponse(
                    ownerId: 42,
                    provider: call.provider,
                    productSku: call.productSku,
                    externalTxId: call.externalTxId,
                    creditedCentiCredits: 1000,
                    newBalanceCentiCredits: 1400,
                    alreadyProcessed: false
                )
            )
        }
        let service = StoreKitBillingService(receiptSubmitter: submitter)
        await service.loadProducts()

        let outcome = await service.purchase(sku: "pack_starter_10", session: makeAuthedSession())

        guard case let .purchased(resp) = outcome else {
            return XCTFail("Expected .purchased outcome, got \(outcome)")
        }
        XCTAssertEqual("apple_iap", resp.provider)
        XCTAssertEqual("pack_starter_10", resp.productSku)
        XCTAssertEqual(1000, resp.creditedCentiCredits)
        XCTAssertEqual(1400, resp.newBalanceCentiCredits)

        XCTAssertEqual(1, submitter.calls.count)
        let call = try XCTUnwrap(submitter.calls.first)
        XCTAssertEqual("apple_iap", call.provider)
        XCTAssertEqual("pack_starter_10", call.productSku)
        XCTAssertEqual("jwt-storekit-test", call.token)
        let jwsParts = call.payloadToken.split(separator: ".")
        XCTAssertEqual(3, jwsParts.count, "Expected 3-part JWS representation")
        var payloadB64 = String(jwsParts[1]).replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        while payloadB64.count % 4 != 0 { payloadB64.append("=") }
        let payloadData = try XCTUnwrap(Data(base64Encoded: payloadB64))
        let payloadJson = try XCTUnwrap(JSONSerialization.jsonObject(with: payloadData) as? [String: Any])
        XCTAssertEqual("com.shekhardokania.clubpoker.pack_starter_10", payloadJson["productId"] as? String)
        XCTAssertEqual(
            StoreKitBillingService.appAccountToken(for: 42).uuidString.lowercased(),
            (payloadJson["appAccountToken"] as? String)?.lowercased()
        )

        let remainingUnfinished = await unfinishedTransactionCount()
        XCTAssertEqual(0, remainingUnfinished, "Transaction must be finished after server ack")
    }

    @MainActor
    func testPurchaseLeavesTransactionUnfinishedWhenServerFailsAndRecoversOnStartup() async throws {
        let submitter = StubReceiptSubmitter { _ in
            .failure(PokerApiError.http(statusCode: 503, message: "backend unavailable"))
        }
        let service = StoreKitBillingService(receiptSubmitter: submitter)
        await service.loadProducts()

        let failedOutcome = await service.purchase(sku: "pack_regular_45", session: makeAuthedSession())
        guard case .failed = failedOutcome else {
            return XCTFail("Expected .failed when server returns error, got \(failedOutcome)")
        }
        XCTAssertEqual(1, submitter.calls.count)
        let unfinishedAfterFailure = await waitForUnfinishedTransactionCount(1)
        XCTAssertEqual(1, unfinishedAfterFailure, "Transaction must NOT be finished when server fails")

        // Unauthenticated recovery must be ignored and keep transaction unfinished.
        let signedOutSession = UserSession(
            serverUrl: "http://127.0.0.1:8443",
            accessToken: "",
            userId: 0,
            displayName: "",
            ageVerified: false
        )
        await service.recoverUnfinishedTransactions(session: signedOutSession)
        XCTAssertEqual(1, submitter.calls.count)
        let unfinishedWhileSignedOut = await unfinishedTransactionCount()
        XCTAssertEqual(1, unfinishedWhileSignedOut)

        // Now server recovers and returns 200 -> startup recovery submits JWS and finishes transaction.
        submitter.setHandler { call in
            .success(
                PurchaseCreditsResponse(
                    ownerId: 42,
                    provider: call.provider,
                    productSku: call.productSku,
                    externalTxId: call.externalTxId,
                    creditedCentiCredits: 4500,
                    newBalanceCentiCredits: 4900,
                    alreadyProcessed: false
                )
            )
        }

        await service.recoverUnfinishedTransactions(session: makeAuthedSession())

        XCTAssertEqual(2, submitter.calls.count)
        let recoveryCall = try XCTUnwrap(submitter.calls.last)
        XCTAssertEqual("pack_regular_45", recoveryCall.productSku)
        XCTAssertEqual(3, recoveryCall.payloadToken.split(separator: ".").count)
        XCTAssertEqual(4900, service.lastCreditedPurchase?.newBalanceCentiCredits)

        let unfinishedAfterRecovery = await unfinishedTransactionCount()
        XCTAssertEqual(0, unfinishedAfterRecovery, "Recovered transaction must be finished after server ack")
    }

    @MainActor
    func testUnverifiedDispositionNeverSubmitsReceiptAndNeverFinishes() async {
        let submitter = StubReceiptSubmitter { _ in
            XCTFail("submitIapReceipt must not be called for .unverified")
            return .failure(PokerApiError.transport("unexpected"))
        }
        let service = StoreKitBillingService(receiptSubmitter: submitter)

        let outcome = await service.processVerificationDisposition(.unverified, session: makeAuthedSession())

        guard case .failed = outcome else {
            return XCTFail("Expected .failed for .unverified, got \(outcome)")
        }
        XCTAssertTrue(submitter.calls.isEmpty)
    }

    @MainActor
    func testConcurrentVerificationForSameTransactionIdIsDeduplicated() async {
        final class Counter: @unchecked Sendable {
            private let lock = NSLock()
            var finishCount = 0
            func incFinish() {
                lock.lock()
                finishCount += 1
                lock.unlock()
            }
        }
        let counter = Counter()
        let submitter = StubReceiptSubmitter { call in
            try? await Task.sleep(nanoseconds: 60_000_000)
            return .success(
                PurchaseCreditsResponse(
                    ownerId: 42,
                    provider: call.provider,
                    productSku: call.productSku,
                    externalTxId: call.externalTxId,
                    creditedCentiCredits: 12500,
                    newBalanceCentiCredits: 12900,
                    alreadyProcessed: false
                )
            )
        }
        let service = StoreKitBillingService(receiptSubmitter: submitter)
        let session = makeAuthedSession()

        let disposition = StoreVerificationDisposition.verified(
            transactionId: 998877,
            productSku: "pack_club_125",
            jwsRepresentation: "header.payload.sig",
            isRevoked: false,
            finish: { counter.incFinish() }
        )

        async let first = service.processVerificationDisposition(disposition, session: session)
        async let second = service.processVerificationDisposition(disposition, session: session)
        let (r1, r2) = await (first, second)

        guard case let .purchased(p1) = r1, case let .purchased(p2) = r2 else {
            return XCTFail("Expected both coalesced calls to succeed, got \(r1) / \(r2)")
        }
        XCTAssertEqual(p1, p2)
        XCTAssertEqual(1, submitter.calls.count, "Duplicate transaction ID must only be submitted once")
        XCTAssertEqual(1, counter.finishCount, "Duplicate transaction ID must only finish once")
    }

    @MainActor
    func testTableViewModelRoutesToStoreIapAndOnlyFallsBackToBetaWhenCatalogEnablesBeta() async throws {
        let pack = CreditPackItem(
            sku: "pack_starter_10",
            title: "Starter Pack",
            subtitle: "10h hosting",
            centiCredits: 1000,
            credits: 10,
            estimatedHours: 10,
            displayPrice: "$4.99",
            currency: "USD"
        )

        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [BillingMockURLProtocol.self]
        let api = PokerApiClient(session: URLSession(configuration: config))

        final class RequestRecorder: @unchecked Sendable {
            private let lock = NSLock()
            var paths: [String] = []
            var betaEnabled = false
            func record(_ path: String) {
                lock.lock()
                paths.append(path)
                lock.unlock()
            }
        }
        let recorder = RequestRecorder()

        BillingMockURLProtocol.setHandler { req in
            let path = req.url?.path ?? ""
            recorder.record(path)
            switch path {
            case "/v1/billing/catalog":
                let json = """
                {"hourly_rate_centi_credits":100,"tick_cost_centi_credits":25,"tick_duration_secs":900,"starter_grant_centi_credits":400,"preflight_min_centi_credits":100,"beta_purchase_enabled":\(recorder.betaEnabled),"packs":[{"sku":"pack_starter_10","title":"Starter Pack","subtitle":"10h hosting","centi_credits":1000,"credits":10,"estimated_hours":10,"display_price":"$4.99","currency":"USD"}]}
                """
                return (200, Data(json.utf8))
            case "/v1/billing/wallet":
                return (200, Data(#"{"owner_id":42,"balance_centi_credits":400,"starter_grant_claimed":true,"active_tables":[]}"#.utf8))
            case "/v1/billing/purchase":
                return (200, Data(#"{"owner_id":42,"provider":"beta_sandbox","product_sku":"pack_starter_10","external_tx_id":"idem","credited_centi_credits":1000,"new_balance_centi_credits":1400,"already_processed":false}"#.utf8))
            default:
                return (404, Data(#"{"error":"not_found"}"#.utf8))
            }
        }

        // 1. StoreKit product available + betaPurchaseEnabled = false -> routes to StoreBillingPort
        let mockStore = MockStoreBillingPort(
            storeProducts: ["pack_starter_10": StoreProductInfo(sku: "pack_starter_10", displayPrice: "€4.99")]
        )
        mockStore.purchaseResult = .purchased(
            PurchaseCreditsResponse(
                ownerId: 42,
                provider: "apple_iap",
                productSku: "pack_starter_10",
                externalTxId: "tx-1",
                creditedCentiCredits: 1000,
                newBalanceCentiCredits: 1400,
                alreadyProcessed: false
            )
        )

        let vm = TableViewModel(
            api: api,
            session: makeAuthedSession(),
            tableIdOrCode: "1001",
            roomCode: "ROOM1",
            autoConnect: false,
            storeBilling: mockStore
        )
        vm.setFundingOwnerIdForTesting(42)
        vm.openRefillSheet()
        try await Task.sleep(nanoseconds: 120_000_000)

        XCTAssertEqual("€4.99", vm.storeProducts["pack_starter_10"]?.displayPrice)
        vm.purchaseRefillPack(pack)
        try await Task.sleep(nanoseconds: 120_000_000)

        XCTAssertEqual(1, mockStore.purchaseCalls.count)
        XCTAssertEqual("pack_starter_10", mockStore.purchaseCalls.first?.sku)
        XCTAssertEqual(1400, vm.uiState.refillWalletCenti)
        XCTAssertFalse(recorder.paths.contains("/v1/billing/purchase"))

        // 2. StoreKit product missing + betaPurchaseEnabled = false -> unavailable, no beta purchase call
        let emptyStore = MockStoreBillingPort(storeProducts: [:])
        let vmUnavailable = TableViewModel(
            api: api,
            session: makeAuthedSession(),
            tableIdOrCode: "1002",
            roomCode: "ROOM2",
            autoConnect: false,
            storeBilling: emptyStore
        )
        vmUnavailable.setFundingOwnerIdForTesting(42)
        vmUnavailable.openRefillSheet()
        try await Task.sleep(nanoseconds: 120_000_000)
        vmUnavailable.purchaseRefillPack(pack)
        try await Task.sleep(nanoseconds: 120_000_000)
        XCTAssertFalse(recorder.paths.contains("/v1/billing/purchase"))
        XCTAssertNotNil(vmUnavailable.uiState.refillError)

        // 3. StoreKit product missing + betaPurchaseEnabled = true -> falls back to beta_sandbox
        recorder.betaEnabled = true
        let vmBeta = TableViewModel(
            api: api,
            session: makeAuthedSession(),
            tableIdOrCode: "1003",
            roomCode: "ROOM3",
            autoConnect: false,
            storeBilling: emptyStore
        )
        vmBeta.setFundingOwnerIdForTesting(42)
        vmBeta.openRefillSheet()
        try await Task.sleep(nanoseconds: 120_000_000)
        vmBeta.purchaseRefillPack(pack)
        try await Task.sleep(nanoseconds: 120_000_000)
        XCTAssertTrue(recorder.paths.contains("/v1/billing/purchase"))
        XCTAssertEqual(1400, vmBeta.uiState.refillWalletCenti)
    }

    func testAppAccountTokenIsDeterministicAndDistinctPerUser() {
        let token42A = StoreKitBillingService.appAccountToken(for: 42)
        let token42B = StoreKitBillingService.appAccountToken(for: 42)
        let token43 = StoreKitBillingService.appAccountToken(for: 43)

        XCTAssertEqual(token42A, token42B)
        XCTAssertNotEqual(token42A, token43)

        let digest = Array(SHA256.hash(data: Data("acekicker:user:42".utf8)))
        let expectedBytes: uuid_t = (
            digest[0], digest[1], digest[2], digest[3],
            digest[4], digest[5],
            (digest[6] & 0x0F) | 0x50,
            digest[7],
            (digest[8] & 0x3F) | 0x80,
            digest[9],
            digest[10], digest[11], digest[12], digest[13], digest[14], digest[15]
        )
        let expected = UUID(uuid: expectedBytes)
        XCTAssertEqual(expected, token42A)

        // RFC 4122 version 5 (0101xxxx) and variant 1 (10xxxxxx)
        XCTAssertEqual(token42A.uuid.6 & 0xF0, 0x50)
        XCTAssertEqual(token42A.uuid.8 & 0xC0, 0x80)
    }
}
