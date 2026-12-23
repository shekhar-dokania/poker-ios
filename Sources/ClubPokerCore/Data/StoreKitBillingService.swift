import Combine
import CryptoKit
import Foundation
import StoreKit

public struct StoreProductInfo: Sendable, Equatable {
    public let sku: String
    public let displayPrice: String
    public let priceLocale: Locale

    public init(sku: String, displayPrice: String, priceLocale: Locale = .current) {
        self.sku = sku
        self.displayPrice = displayPrice
        self.priceLocale = priceLocale
    }
}

public enum StorePurchaseOutcome: Sendable, Equatable {
    case purchased(PurchaseCreditsResponse)
    case cancelled
    case pending
    case unavailable
    case failed(String)
}

public protocol IapReceiptSubmitting: Sendable {
    func submitIapReceipt(
        serverUrl: String,
        token: String,
        provider: String,
        externalTxId: String,
        productSku: String,
        payloadToken: String
    ) async -> Result<PurchaseCreditsResponse, Error>
}

extension PokerApiClient: IapReceiptSubmitting {}

@MainActor
public protocol StoreBillingPort: AnyObject {
    var storeProducts: [String: StoreProductInfo] { get }
    func loadProducts() async
    func purchase(sku: String, session: UserSession) async -> StorePurchaseOutcome
    func recoverUnfinishedTransactions(session: UserSession) async
}

enum StoreVerificationDisposition {
    case verified(
        transactionId: UInt64,
        productSku: String,
        jwsRepresentation: String,
        isRevoked: Bool,
        finish: @Sendable () async -> Void
    )
    case unverified
}

@MainActor
public final class StoreKitBillingService: ObservableObject, StoreBillingPort {
    public static let bundleProductPrefix = "com.shekhardokania.clubpoker."
    public static let canonicalSkus: [String] = [
        "pack_starter_10",
        "pack_regular_45",
        "pack_club_125",
    ]
    public static let productIds: [String] = canonicalSkus.map { bundleProductPrefix + $0 }

    public static func canonicalSku(for productId: String) -> String {
        if productId.hasPrefix(bundleProductPrefix) {
            let stripped = String(productId.dropFirst(bundleProductPrefix.count))
            if canonicalSkus.contains(stripped) {
                return stripped
            }
        }
        return productId
    }

    public static func appleProductId(for sku: String) -> String {
        if sku.hasPrefix(bundleProductPrefix) {
            return sku
        }
        return bundleProductPrefix + sku
    }

    /// Derives a deterministic RFC 4122-shaped v5-style UUID from `"acekicker:user:\(userId)"`
    /// using SHA-256 so StoreKit 2 transactions bind directly to the purchaser's account.
    public nonisolated static func appAccountToken(for userId: Int64) -> UUID {
        let digest = Array(SHA256.hash(data: Data("acekicker:user:\(userId)".utf8)))
        let bytes: uuid_t = (
            digest[0], digest[1], digest[2], digest[3],
            digest[4], digest[5],
            (digest[6] & 0x0F) | 0x50,
            digest[7],
            (digest[8] & 0x3F) | 0x80,
            digest[9],
            digest[10], digest[11], digest[12], digest[13], digest[14], digest[15]
        )
        return UUID(uuid: bytes)
    }

    @Published public private(set) var storeProducts: [String: StoreProductInfo] = [:]
    @Published public private(set) var isLoadingProducts: Bool = false
    @Published public private(set) var lastCreditedPurchase: PurchaseCreditsResponse?

    private let receiptSubmitter: any IapReceiptSubmitting
    private var productsById: [String: Product] = [:]
    private var loadProductsTask: Task<Void, Never>?
    private var inFlightTasks: [UInt64: Task<StorePurchaseOutcome, Never>] = [:]
    private var recentlyFinishedOrder: [UInt64] = []
    private var recentlyFinishedResponses: [UInt64: PurchaseCreditsResponse] = [:]
    private nonisolated(unsafe) var updatesTask: Task<Void, Never>?

    private static let maxRecentlyFinishedCache = 64

    public init(api: PokerApiClient = PokerApiClient()) {
        self.receiptSubmitter = api
    }

    public init(receiptSubmitter: any IapReceiptSubmitting) {
        self.receiptSubmitter = receiptSubmitter
    }

    deinit {
        updatesTask?.cancel()
    }

    public func loadProducts() async {
        await loadProducts(skus: nil)
    }

    public func loadProducts(skus: [String]?) async {
        if let existingTask = loadProductsTask {
            await existingTask.value
            return
        }

        let targetProductIds: [String] = {
            guard let skus else { return Self.productIds }
            let mapped = skus
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
                .map { Self.appleProductId(for: $0) }
            let deduped = Array(Set(mapped)).sorted()
            return deduped.isEmpty ? Self.productIds : deduped
        }()

        isLoadingProducts = true
        let task = Task<Void, Never> { @MainActor [weak self] in
            guard let self else { return }
            do {
                let products = try await Product.products(for: targetProductIds)
                var mapped: [String: StoreProductInfo] = [:]
                var byId: [String: Product] = [:]
                for product in products {
                    let canonical = Self.canonicalSku(for: product.id)
                    byId[canonical] = product
                    byId[product.id] = product
                    mapped[canonical] = StoreProductInfo(
                        sku: canonical,
                        displayPrice: product.displayPrice,
                        priceLocale: product.priceFormatStyle.locale
                    )
                }
                self.productsById = byId
                self.storeProducts = mapped
            } catch {
                // Preserve existing storeProducts if StoreKit product fetch fails.
            }
            self.isLoadingProducts = false
            self.loadProductsTask = nil
        }
        loadProductsTask = task
        await task.value
    }

    public func purchase(sku: String, session: UserSession) async -> StorePurchaseOutcome {
        guard Self.isSessionEligible(session) else {
            return .failed("Please sign in before completing an in-app purchase.")
        }

        let canonical = Self.canonicalSku(for: sku)
        let prefixed = Self.appleProductId(for: canonical)
        if productsById[canonical] == nil && productsById[prefixed] == nil {
            await loadProducts()
        }
        guard let product = productsById[canonical] ?? productsById[prefixed] else {
            return .unavailable
        }

        var options: Set<Product.PurchaseOption> = []
        if session.userId > 0 {
            options.insert(.appAccountToken(Self.appAccountToken(for: session.userId)))
        }
        do {
            let result = try await product.purchase(options: options)
            switch result {
            case let .success(verificationResult):
                return await processVerificationResult(verificationResult, session: session)
            case .userCancelled:
                return .cancelled
            case .pending:
                return .pending
            @unknown default:
                return .failed("Unsupported purchase result from Apple StoreKit.")
            }
        } catch {
            return .failed(error.localizedDescription)
        }
    }

    public func recoverUnfinishedTransactions(session: UserSession) async {
        guard Self.isSessionEligible(session) else { return }

        for await verificationResult in Transaction.unfinished {
            guard Self.isSessionEligible(session) else { break }
            _ = await processVerificationResult(verificationResult, session: session)
        }
    }

    public func observeTransactionUpdates(
        sessionProvider: @escaping @MainActor () -> UserSession?
    ) {
        updatesTask?.cancel()
        updatesTask = Task { [weak self] in
            for await verificationResult in Transaction.updates {
                guard !Task.isCancelled, let self else { break }
                guard let session = sessionProvider(), Self.isSessionEligible(session) else {
                    // Defer unfinished transactions until the user is authenticated.
                    continue
                }
                _ = await self.processVerificationResult(verificationResult, session: session)
            }
        }
    }

    public func stopObservingTransactionUpdates() {
        updatesTask?.cancel()
        updatesTask = nil
    }

    private static func isSessionEligible(_ session: UserSession) -> Bool {
        session.isSignedIn
            && session.ageVerified
            && !session.accessToken.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private static func isLocalTestServer(_ serverUrl: String) -> Bool {
        let lower = serverUrl.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return lower.contains("127.0.0.1") || lower.contains("localhost")
    }

    private static func jwsEnvironment(_ jws: String) -> String? {
        let parts = jws.split(separator: ".")
        guard parts.count == 3 else { return nil }
        var b64 = String(parts[1])
            .replacingOccurrences(of: "-", with: "+")
            .replacingOccurrences(of: "_", with: "/")
        while b64.count % 4 != 0 {
            b64.append("=")
        }
        guard let data = Data(base64Encoded: b64),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        else {
            return nil
        }
        return obj["environment"] as? String
    }

    private func processVerificationResult(
        _ verificationResult: VerificationResult<Transaction>,
        session: UserSession
    ) async -> StorePurchaseOutcome {
        let jws = verificationResult.jwsRepresentation
        switch verificationResult {
        case .unverified:
            return await processVerificationDisposition(.unverified, session: session)
        case let .verified(transaction):
            let disposition = StoreVerificationDisposition.verified(
                transactionId: transaction.id,
                productSku: Self.canonicalSku(for: transaction.productID),
                jwsRepresentation: jws,
                isRevoked: transaction.revocationDate != nil,
                finish: {
                    await transaction.finish()
                }
            )
            return await processVerificationDisposition(disposition, session: session)
        }
    }

    func processVerificationDisposition(
        _ disposition: StoreVerificationDisposition,
        session: UserSession
    ) async -> StorePurchaseOutcome {
        switch disposition {
        case .unverified:
            // Never finish unverified StoreKit transactions.
            return .failed("Apple StoreKit transaction failed local verification.")

        case let .verified(transactionId, productSku, jwsRepresentation, isRevoked, finish):
            let canonicalSku = Self.canonicalSku(for: productSku)
            guard Self.isSessionEligible(session) else {
                return .failed("Authentication required to submit purchase receipt.")
            }

            if isRevoked {
                return .failed("This StoreKit transaction was revoked.")
            }

            if !Self.isLocalTestServer(session.serverUrl),
               Self.jwsEnvironment(jwsRepresentation)?.lowercased() == "xcode" {
                await finish()
                return .failed("Xcode local StoreKit test mode is still active on this device. Launch the freshly reinstalled app (not an old Xcode session) to use Apple Sandbox.")
            }

            if let cached = recentlyFinishedResponses[transactionId] {
                return .purchased(cached)
            }

            if let existingTask = inFlightTasks[transactionId] {
                return await existingTask.value
            }

            let submitter = self.receiptSubmitter
            let task = Task<StorePurchaseOutcome, Never> { @MainActor in
                let res = await submitter.submitIapReceipt(
                    serverUrl: session.serverUrl,
                    token: session.accessToken,
                    provider: "apple_iap",
                    externalTxId: String(transactionId),
                    productSku: canonicalSku,
                    payloadToken: jwsRepresentation
                )
                switch res {
                case let .success(resp):
                    await finish()
                    return .purchased(resp)
                case let .failure(err):
                    // Do NOT finish transaction on server failure so Transaction.unfinished retains it.
                    return .failed(err.localizedDescription)
                }
            }

            inFlightTasks[transactionId] = task
            let outcome = await task.value
            inFlightTasks.removeValue(forKey: transactionId)

            if case let .purchased(resp) = outcome {
                recordRecentlyFinished(transactionId: transactionId, response: resp)
                lastCreditedPurchase = resp
            }

            return outcome
        }
    }

    private func recordRecentlyFinished(transactionId: UInt64, response: PurchaseCreditsResponse) {
        if recentlyFinishedResponses[transactionId] == nil {
            recentlyFinishedOrder.append(transactionId)
            if recentlyFinishedOrder.count > Self.maxRecentlyFinishedCache {
                let evicted = recentlyFinishedOrder.removeFirst()
                recentlyFinishedResponses.removeValue(forKey: evicted)
            }
        }
        recentlyFinishedResponses[transactionId] = response
    }
}
