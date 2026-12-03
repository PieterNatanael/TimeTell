//
//  SubscriptionManager.swift
//  TimeTalk
//

import Foundation
import StoreKit

class SubscriptionManager: NSObject, ObservableObject {

    // MARK: - Product IDs

    static let weeklyID  = "com.timetell.premium.weekly"
    static let monthlyID = "com.timetell.premium.monthly"
    static let yearlyID  = "com.timetell.premium.yearly"

    static let maxFreeStarts = 9

    // Anyone whose App Store receipt shows an original purchase date before this
    // cutoff is a legacy paid user and gets permanent free access.
    // April 29, 2026 = the day the subscription model launched.
    private static let grandfatherCutoff: Date = {
        var c = DateComponents()
        c.year = 2026; c.month = 4; c.day = 29
        c.hour = 0; c.minute = 0; c.second = 0
        return Calendar(identifier: .gregorian).date(from: c)!
    }()

    // MARK: - UserDefaults keys

    private enum Keys {
        static let isSubscribed    = "isSubscribed"
        static let isGrandfathered = "isGrandfathered"
        static let initialized     = "subscriptionSystemInitialized"
        static let startsUsed      = "startsUsed"
    }

    // MARK: - Published state

    @Published var products: [SKProduct] = []
    @Published var isSubscribed: Bool = false
    @Published var isGrandfathered: Bool = false
    @Published var isLoading: Bool = false
    @Published var purchaseError: String?
    @Published var startsUsed: Int = 0

    var isPremium: Bool { isSubscribed || isGrandfathered }
    var hasRemainingFreeStarts: Bool { startsUsed < Self.maxFreeStarts }
    var freeStartsLeft: Int { max(0, Self.maxFreeStarts - startsUsed) }

    // MARK: - Init

    override init() {
        isSubscribed    = UserDefaults.standard.bool(forKey: Keys.isSubscribed)
        isGrandfathered = UserDefaults.standard.bool(forKey: Keys.isGrandfathered)
        startsUsed      = UserDefaults.standard.integer(forKey: Keys.startsUsed)
        super.init()
        checkGrandfatherStatus()
        SKPaymentQueue.default().add(self)
        fetchProducts()
    }

    deinit {
        SKPaymentQueue.default().remove(self)
    }

    // MARK: - Grandfather
    //
    // Reads the App Store receipt's originalApplicationVersion field (the CFBundleVersion
    // at the time of the user's first purchase). If it is <= grandfatherMaxBuild, the user
    // bought the app when it was a paid download and gets permanent free access.
    // The Apple reviewer and all new downloaders of the subscription version have a higher
    // build number in their receipt, so they correctly hit the paywall.

    private func checkGrandfatherStatus() {
        // If already decided, honour the stored value and skip the receipt scan.
        guard !UserDefaults.standard.bool(forKey: Keys.initialized) else { return }
        UserDefaults.standard.set(true, forKey: Keys.initialized)

        if let purchaseDate = Self.originalPurchaseDateFromReceipt(),
           purchaseDate < Self.grandfatherCutoff {
            UserDefaults.standard.set(true, forKey: Keys.isGrandfathered)
            isGrandfathered = true
        }
    }

    // Scans the raw PKCS#7 receipt bytes for field type 18 (originalPurchaseDate)
    // without requiring OpenSSL or a server. The date string Apple stores looks like
    // "2024-03-07T12:00:00Z". Returns nil when no receipt is present (Simulator).
    private static func originalPurchaseDateFromReceipt() -> Date? {
        guard let url  = Bundle.main.appStoreReceiptURL,
              let data = try? Data(contentsOf: url) else { return nil }

        let bytes = [UInt8](data)
        let n     = bytes.count

        // Each receipt attribute: SEQUENCE { INTEGER(type) INTEGER(version) OCTET_STRING(value) }
        // Field 18 in DER: 02 01 12  02 01 01  04 <len> <IA5String contents>
        let pattern: [UInt8] = [0x02, 0x01, 0x12, 0x02, 0x01, 0x01, 0x04]

        var i = 0
        while i <= n - pattern.count - 2 {
            guard bytes[i ..< i + pattern.count].elementsEqual(pattern) else { i += 1; continue }

            // Read OCTET STRING length (supports both short and long DER form).
            var cursor = i + pattern.count
            let lenByte = bytes[cursor]; cursor += 1
            var octetLen = 0
            if lenByte & 0x80 == 0 {
                octetLen = Int(lenByte)
            } else {
                let extra = Int(lenByte & 0x7F)
                guard cursor + extra <= n else { i += 1; continue }
                for _ in 0 ..< extra { octetLen = (octetLen << 8) | Int(bytes[cursor]); cursor += 1 }
            }

            guard cursor + octetLen <= n else { i += 1; continue }
            let octet = bytes[cursor ..< cursor + octetLen]

            // The OCTET STRING wraps an IA5String tag (0x16) + length + ASCII bytes.
            var strBytes: [UInt8]
            if let first = octet.first, (first == 0x16 || first == 0x0C), octet.count >= 2 {
                var s = octet.startIndex + 1
                let sl = Int(octet[s]); s += 1
                strBytes = s + sl <= octet.endIndex ? Array(octet[s ..< s + sl]) : Array(octet)
            } else {
                strBytes = Array(octet)
            }

            guard let dateString = String(bytes: strBytes, encoding: .ascii) else { i += 1; continue }
            return parseReceiptDate(dateString)
        }
        return nil
    }

    private static func parseReceiptDate(_ string: String) -> Date? {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "UTC")
        for format in ["yyyy-MM-dd'T'HH:mm:ssZ", "yyyy-MM-dd'T'HH:mm:ss'Z'", "yyyy-MM-dd HH:mm:ss 'Etc/GMT'"] {
            formatter.dateFormat = format
            if let date = formatter.date(from: string) { return date }
        }
        return nil
    }

    // MARK: - Free starts counter

    func incrementStarts() {
        startsUsed += 1
        UserDefaults.standard.set(startsUsed, forKey: Keys.startsUsed)
    }

    // MARK: - Products

    func fetchProducts() {
        isLoading = true
        let ids: Set<String> = [Self.weeklyID, Self.monthlyID, Self.yearlyID]
        let request = SKProductsRequest(productIdentifiers: ids)
        request.delegate = self
        request.start()
    }

    // MARK: - Purchase

    func purchase(_ product: SKProduct) {
        guard SKPaymentQueue.canMakePayments() else {
            purchaseError = "Purchases are disabled on this device."
            return
        }
        isLoading = true
        SKPaymentQueue.default().add(SKPayment(product: product))
    }

    func restorePurchases() {
        isLoading = true
        SKPaymentQueue.default().restoreCompletedTransactions()
    }

    // MARK: - Private helpers

    private func unlockPremium() {
        DispatchQueue.main.async {
            self.isLoading = false
            self.isSubscribed = true
            UserDefaults.standard.set(true, forKey: Keys.isSubscribed)
        }
    }
}

// MARK: - SKProductsRequestDelegate

extension SubscriptionManager: SKProductsRequestDelegate {

    func productsRequest(_ request: SKProductsRequest, didReceive response: SKProductsResponse) {
        let order: [String: Int] = [
            Self.weeklyID: 0,
            Self.monthlyID: 1,
            Self.yearlyID: 2
        ]
        DispatchQueue.main.async {
            self.isLoading = false
            self.products = response.products.sorted {
                (order[$0.productIdentifier] ?? 0) < (order[$1.productIdentifier] ?? 0)
            }
        }
    }

    func request(_ request: SKRequest, didFailWithError error: Error) {
        DispatchQueue.main.async {
            self.isLoading = false
            self.purchaseError = error.localizedDescription
        }
    }
}

// MARK: - SKPaymentTransactionObserver

extension SubscriptionManager: SKPaymentTransactionObserver {

    func paymentQueue(_ queue: SKPaymentQueue, updatedTransactions transactions: [SKPaymentTransaction]) {
        for transaction in transactions {
            switch transaction.transactionState {
            case .purchased, .restored:
                unlockPremium()
                queue.finishTransaction(transaction)
            case .failed:
                DispatchQueue.main.async {
                    self.isLoading = false
                    if let error = transaction.error as? SKError, error.code != .paymentCancelled {
                        self.purchaseError = error.localizedDescription
                    }
                }
                queue.finishTransaction(transaction)
            case .deferred, .purchasing:
                break
            @unknown default:
                break
            }
        }
    }

    func paymentQueueRestoreCompletedTransactionsFinished(_ queue: SKPaymentQueue) {
        DispatchQueue.main.async { self.isLoading = false }
    }

    func paymentQueue(_ queue: SKPaymentQueue, restoreCompletedTransactionsFailedWithError error: Error) {
        DispatchQueue.main.async {
            self.isLoading = false
            self.purchaseError = error.localizedDescription
        }
    }
}
