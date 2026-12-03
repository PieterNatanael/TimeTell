//
//  SubscriptionManager.swift
//  TimeTalk
//
//  StoreKit 2. Premium status is never trusted from a saved flag alone:
//  it is re-read from Apple's signed transactions on every launch, every time
//  the app returns to the foreground, and whenever a transaction changes
//  (renewal, expiry, refund, Ask to Buy approval, purchase on another device).
//

import Foundation
import StoreKit
import UIKit

@MainActor
final class SubscriptionManager: ObservableObject {

    // MARK: - Product IDs

    static let weeklyID  = "com.timetell.premium.weekly"
    static let monthlyID = "com.timetell.premium.monthly"
    static let yearlyID  = "com.timetell.premium.yearly"
    static let productIDs = [weeklyID, monthlyID, yearlyID]

    static let maxFreeStarts = 9

    // Anyone who first got the app before this date bought it when it was a
    // paid download, and gets permanent free access.
    // April 29, 2026 = the day the subscription model launched.
    private static let grandfatherCutoff: Date = {
        var c = DateComponents()
        c.year = 2026; c.month = 4; c.day = 29
        c.timeZone = TimeZone(identifier: "UTC")
        return Calendar(identifier: .gregorian).date(from: c)!
    }()

    // MARK: - UserDefaults keys
    //
    // isSubscribed is only a cache so the UI is right on the first frame;
    // refreshEntitlements() overwrites it from Apple's data straight after.

    private enum Keys {
        static let isSubscribed    = "isSubscribed"
        static let isGrandfathered = "isGrandfathered"
        static let startsUsed      = "startsUsed"
    }

    // MARK: - Published state

    @Published private(set) var products: [Product] = []
    @Published private(set) var isSubscribed: Bool = false
    @Published private(set) var isGrandfathered: Bool = false
    @Published var isLoading: Bool = false
    @Published var purchaseError: String?
    @Published private(set) var startsUsed: Int = 0

    var isPremium: Bool { isSubscribed || isGrandfathered }
    var hasRemainingFreeStarts: Bool { startsUsed < Self.maxFreeStarts }
    var freeStartsLeft: Int { max(0, Self.maxFreeStarts - startsUsed) }

    private var updatesTask: Task<Void, Never>?
    private var foregroundObserver: NSObjectProtocol?

    // MARK: - Init

    init() {
        let defaults = UserDefaults.standard
        isSubscribed    = defaults.bool(forKey: Keys.isSubscribed)
        isGrandfathered = defaults.bool(forKey: Keys.isGrandfathered)
        startsUsed      = defaults.integer(forKey: Keys.startsUsed)

        // Start listening before anything else so no transaction is missed.
        updatesTask = Task { [weak self] in
            for await result in Transaction.updates {
                await self?.handle(result)
            }
        }

        // Subscriptions can expire while the app sits in the background;
        // expiry does not always arrive through Transaction.updates.
        // willEnterForeground (not didBecomeActive): closing a system alert,
        // such as an App Store sign-in prompt, also fires didBecomeActive,
        // which would re-run the check and re-open the prompt in a loop.
        foregroundObserver = NotificationCenter.default.addObserver(
            forName: UIApplication.willEnterForegroundNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in await self?.refreshEntitlements() }
        }

        // Unit tests run inside the app and set up a local StoreKit session
        // first; a launch-time check would hit the real App Store and block
        // on a sign-in prompt. Tests call these methods themselves.
        guard ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil else { return }

        Task {
            await refreshEntitlements()
            await checkGrandfatherStatus()
            await fetchProducts()
        }
    }

    deinit {
        updatesTask?.cancel()
        if let foregroundObserver {
            NotificationCenter.default.removeObserver(foregroundObserver)
        }
    }

    // MARK: - Entitlements

    /// Asks StoreKit which subscriptions are active right now. Expired, refunded
    /// and revoked subscriptions are not returned, so premium turns off for them.
    func refreshEntitlements() async {
        var active = false
        for await result in Transaction.currentEntitlements {
            guard case .verified(let transaction) = result,
                  Self.productIDs.contains(transaction.productID),
                  transaction.revocationDate == nil else { continue }
            if let expiry = transaction.expirationDate, expiry <= Date() { continue }
            active = true
        }
        setSubscribed(active)
    }

    private func handle(_ result: VerificationResult<Transaction>) async {
        if case .verified(let transaction) = result {
            await transaction.finish()
        }
        await refreshEntitlements()
    }

    private func setSubscribed(_ value: Bool) {
        isSubscribed = value
        UserDefaults.standard.set(value, forKey: Keys.isSubscribed)
    }

    // MARK: - Grandfather
    //
    // Reads the app's original purchase date from Apple's signed AppTransaction.
    // Legacy status can only be granted, never taken away, so once it is true
    // we stop checking. If the check fails (offline, no receipt yet after a
    // reinstall) nothing is saved, and it runs again on the next launch.

    private func checkGrandfatherStatus() async {
        guard !isGrandfathered else { return }
        do {
            let result = try await AppTransaction.shared
            guard case .verified(let appTransaction) = result else { return }
            if appTransaction.originalPurchaseDate < Self.grandfatherCutoff {
                isGrandfathered = true
                UserDefaults.standard.set(true, forKey: Keys.isGrandfathered)
            }
        } catch {
            // Try again next launch.
        }
    }

    // MARK: - Free starts counter

    func incrementStarts() {
        startsUsed += 1
        UserDefaults.standard.set(startsUsed, forKey: Keys.startsUsed)
    }

    // MARK: - Products

    func fetchProducts() async {
        isLoading = true
        defer { isLoading = false }
        do {
            let fetched = try await Product.products(for: Self.productIDs)
            products = fetched.sorted {
                (Self.productIDs.firstIndex(of: $0.id) ?? 0) < (Self.productIDs.firstIndex(of: $1.id) ?? 0)
            }
        } catch {
            purchaseError = error.localizedDescription
        }
    }

    // MARK: - Purchase

    func purchase(_ product: Product) async {
        guard AppStore.canMakePayments else {
            purchaseError = "Purchases are disabled on this device."
            return
        }
        isLoading = true
        defer { isLoading = false }
        do {
            switch try await product.purchase() {
            case .success(let verification):
                guard case .verified(let transaction) = verification else {
                    purchaseError = "The purchase could not be verified."
                    return
                }
                await transaction.finish()
                await refreshEntitlements()
            case .pending:
                // Ask to Buy or similar: Transaction.updates delivers it later.
                break
            case .userCancelled:
                break
            @unknown default:
                break
            }
        } catch {
            purchaseError = error.localizedDescription
        }
    }

    func restorePurchases() async {
        isLoading = true
        defer { isLoading = false }
        do {
            try await AppStore.sync()
        } catch StoreKitError.userCancelled {
            return
        } catch {
            purchaseError = error.localizedDescription
        }
        await refreshEntitlements()
        await checkGrandfatherStatus()
        if !isPremium {
            purchaseError = "No active subscription was found for this Apple ID."
        }
    }
}
