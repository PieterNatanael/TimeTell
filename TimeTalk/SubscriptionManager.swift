//
//  SubscriptionManager.swift
//  TimeTalk
//
//  How TimeTell makes money: every feature is free, for everyone.
//  People can support the app with
//    • a yearly supporter subscription (com.timetell.premium.yearly), or
//    • a one-off tip (three sizes, consumable in-app purchases).
//  Either makes them a "Supporter", which unlocks thank-you extras
//  (extra color themes) and never a feature.
//
//  Also Supporters, so nobody who already paid loses anything:
//    • anyone still on the old weekly or monthly plan, and
//    • anyone who bought the app before it went subscription-based.
//
//  Premium status is never trusted from a saved flag alone: it is re-read
//  from Apple's signed transactions on every launch, on returning to the
//  foreground, and whenever a transaction changes. The result is mirrored
//  to UserDefaults (supporterDefaultsKey) so views can read it synchronously,
//  e.g. to decide which theme to show.
//

import Foundation
import StoreKit
import UIKit

@MainActor
final class SubscriptionManager: ObservableObject {

    // MARK: - Product IDs

    static let yearlyID  = "com.timetell.premium.yearly"
    // Old plans: no longer sold in the app, but still honoured.
    static let weeklyID  = "com.timetell.premium.weekly"
    static let monthlyID = "com.timetell.premium.monthly"
    static let subscriptionIDs = [weeklyID, monthlyID, yearlyID]

    static let tipIDs = ["com.timetell.tip.small", "com.timetell.tip.medium", "com.timetell.tip.large"]

    // Anyone who first got the app before this date bought it when it was a
    // paid download, and is a Supporter for life.
    // April 29, 2026 = the day the subscription model launched.
    nonisolated static let grandfatherCutoff: Date = {
        var c = DateComponents()
        c.year = 2026; c.month = 4; c.day = 29
        c.timeZone = TimeZone(identifier: "UTC")
        return Calendar(identifier: .gregorian).date(from: c)!
    }()

    // MARK: - UserDefaults keys

    nonisolated static let supporterDefaultsKey = "Supporter.isSupporter"

    private enum Keys {
        static let isSubscribed    = "isSubscribed"   // cache, overwritten from Apple's data
        static let isGrandfathered = "isGrandfathered"
        static let hasTipped       = "Supporter.hasTipped"
    }

    // MARK: - Published state

    @Published private(set) var yearly: Product?
    @Published private(set) var tips: [Product] = []
    @Published private(set) var isSubscribed: Bool = false
    @Published private(set) var isGrandfathered: Bool = false
    @Published private(set) var hasTipped: Bool = false
    @Published var isLoading: Bool = false
    @Published var purchaseError: String?
    @Published var thankYou: String?

    #if DEBUG
    /// Xcode builds only: pretend to be a Supporter, to try the extras on a
    /// phone without buying anything. Release builds (TestFlight and the
    /// App Store) don't contain this at all. Ignored while unit tests run,
    /// so a switch left on can't change their results.
    static let pretendSupporterKey = "Debug.pretendSupporter"

    @Published var pretendSupporter: Bool = {
        guard ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil else { return false }
        return UserDefaults.standard.bool(forKey: SubscriptionManager.pretendSupporterKey)
    }() {
        didSet {
            UserDefaults.standard.set(pretendSupporter, forKey: Self.pretendSupporterKey)
            publishSupporter()
        }
    }

    var isSupporter: Bool { isSubscribed || isGrandfathered || hasTipped || pretendSupporter }
    #else
    var isSupporter: Bool { isSubscribed || isGrandfathered || hasTipped }
    #endif

    private var updatesTask: Task<Void, Never>?
    private var foregroundObserver: NSObjectProtocol?

    // MARK: - Init

    init() {
        let defaults = UserDefaults.standard
        isSubscribed    = defaults.bool(forKey: Keys.isSubscribed)
        isGrandfathered = defaults.bool(forKey: Keys.isGrandfathered)
        hasTipped       = defaults.bool(forKey: Keys.hasTipped)

        // Start listening before anything else so no transaction is missed.
        updatesTask = Task { [weak self] in
            for await result in Transaction.updates {
                await self?.handle(result)
            }
        }

        // Subscriptions can expire while the app sits in the background;
        // expiry does not always arrive through Transaction.updates.
        // willEnterForeground rather than didBecomeActive, which also fires
        // whenever a system alert closes.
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
        guard ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil else {
            publishSupporter()
            return
        }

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

    /// Asks StoreKit which subscriptions are active right now (expired,
    /// refunded and revoked ones are not returned) and whether this Apple ID
    /// has ever tipped.
    func refreshEntitlements() async {
        var active = false
        for await result in Transaction.currentEntitlements {
            guard case .verified(let transaction) = result,
                  Self.subscriptionIDs.contains(transaction.productID),
                  transaction.revocationDate == nil else { continue }
            if let expiry = transaction.expirationDate, expiry <= Date() { continue }
            active = true
        }
        isSubscribed = active
        UserDefaults.standard.set(active, forKey: Keys.isSubscribed)

        // Tips are consumables. On iOS 18+ (with SKIncludeConsumableInAppPurchaseHistory
        // in Info.plist) they appear in the history, so a reinstall keeps the
        // extras; on older iOS the local flag is the record.
        if !hasTipped {
            for await result in Transaction.all {
                if case .verified(let transaction) = result,
                   Self.tipIDs.contains(transaction.productID),
                   transaction.revocationDate == nil {
                    markTipped()
                    break
                }
            }
        }
        publishSupporter()
    }

    private func handle(_ result: VerificationResult<Transaction>) async {
        if case .verified(let transaction) = result {
            if Self.tipIDs.contains(transaction.productID), transaction.revocationDate == nil {
                markTipped()
            }
            await transaction.finish()
        }
        await refreshEntitlements()
    }

    private func markTipped() {
        hasTipped = true
        UserDefaults.standard.set(true, forKey: Keys.hasTipped)
        // Save the Supporter flag right away, not after the purchase has
        // been finished with Apple: views read it from there.
        publishSupporter()
    }

    private func publishSupporter() {
        UserDefaults.standard.set(isSupporter, forKey: Self.supporterDefaultsKey)
    }

    // MARK: - Grandfather
    //
    // Reads the app's original purchase date from Apple's signed AppTransaction.
    // Legacy status can only be granted, never taken away, so once it is true
    // we stop checking. If the check fails (offline, no receipt yet after a
    // reinstall) nothing is saved, and it runs again on the next launch.

    /// Only a real App Store download counts. Xcode and TestFlight builds get
    /// their AppTransaction from Apple's sandbox, which reports a made-up,
    /// very old purchase date, and would make every test install a lifetime
    /// Supporter.
    nonisolated static func grantsLifetime(environment: AppStore.Environment,
                                           originalPurchaseDate: Date) -> Bool {
        environment == .production && originalPurchaseDate < grandfatherCutoff
    }

    private func checkGrandfatherStatus() async {
        guard !isGrandfathered else { return }
        do {
            let result = try await AppTransaction.shared
            guard case .verified(let appTransaction) = result else { return }
            if Self.grantsLifetime(environment: appTransaction.environment,
                                   originalPurchaseDate: appTransaction.originalPurchaseDate) {
                isGrandfathered = true
                UserDefaults.standard.set(true, forKey: Keys.isGrandfathered)
                publishSupporter()
            }
        } catch {
            // Try again next launch.
        }
    }

    // MARK: - Products

    func fetchProducts() async {
        isLoading = true
        defer { isLoading = false }
        do {
            let fetched = try await Product.products(for: [Self.yearlyID] + Self.tipIDs)
            yearly = fetched.first { $0.id == Self.yearlyID }
            tips = fetched.filter { Self.tipIDs.contains($0.id) }.sorted { $0.price < $1.price }
        } catch {
            purchaseError = String(localized: "Couldn't reach the App Store. Check your connection and try again.")
        }
    }

    // MARK: - Purchase

    func purchase(_ product: Product) async {
        guard AppStore.canMakePayments else {
            purchaseError = String(localized: "Purchases are turned off on this device.")
            return
        }
        isLoading = true
        defer { isLoading = false }
        do {
            switch try await product.purchase() {
            case .success(let verification):
                guard case .verified(let transaction) = verification else {
                    purchaseError = String(localized: "The purchase couldn't be verified.")
                    return
                }
                if Self.tipIDs.contains(transaction.productID) {
                    markTipped()
                }
                await transaction.finish()
                await refreshEntitlements()
                thankYou = Self.tipIDs.contains(product.id)
                    ? String(localized: "Thank you! Your tip keeps TimeTell free for everyone.")
                    : String(localized: "Thank you for supporting TimeTell!")
            case .pending:
                purchaseError = String(localized: "Your purchase is waiting for approval.")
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
        if !isSupporter {
            purchaseError = String(localized: "No previous support was found for this Apple ID.")
        }
    }
}
