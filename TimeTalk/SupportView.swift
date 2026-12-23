//
//  SupportView.swift
//  TimeTalk
//
//  "Support TimeTell": the tip jar and the yearly supporter subscription.
//  Every feature stays free; Supporters get a few thank-you extras.
//

import SwiftUI
import StoreKit

struct SupportView: View {
    @EnvironmentObject var subscriptionManager: SubscriptionManager
    @CurrentTheme private var theme
    @Environment(\.dismiss) private var dismiss

    private let privacyURL = TimeTellLinks.privacy
    private let termsURL   = TimeTellLinks.terms

    /// Names for the three tips, smallest first.
    private let tipNames = [String(localized: "Tick"), String(localized: "Bell"), String(localized: "Clock Tower")]
    private let tipIcons = ["metronome", "bell.fill", "building.columns.fill"]

    var body: some View {
        ZStack {
            theme.backgroundGradient
                .ignoresSafeArea()

            ScrollView {
                VStack(spacing: 24) {
                    closeButton
                    header
                    if subscriptionManager.isSupporter { supporterCard }
                    tipJar
                    yearlySection
                    extrasSection
                    footer
                }
                .padding(.horizontal)
                .padding(.bottom, 32)
            }
        }
        .alert("Thank you", isPresented: Binding(
            get: { subscriptionManager.thankYou != nil },
            set: { if !$0 { subscriptionManager.thankYou = nil } }
        )) {
            Button("OK") { subscriptionManager.thankYou = nil }
        } message: {
            Text(subscriptionManager.thankYou ?? "")
        }
        .alert("Something went wrong", isPresented: Binding(
            get: { subscriptionManager.purchaseError != nil },
            set: { if !$0 { subscriptionManager.purchaseError = nil } }
        )) {
            Button("OK") { subscriptionManager.purchaseError = nil }
        } message: {
            Text(subscriptionManager.purchaseError ?? "")
        }
        .task {
            if subscriptionManager.tips.isEmpty || subscriptionManager.yearly == nil {
                await subscriptionManager.fetchProducts()
            }
        }
    }

    // MARK: - Header

    private var closeButton: some View {
        HStack {
            Spacer()
            Button { dismiss() } label: {
                Image(systemName: "xmark.circle.fill")
                    .font(.title2)
                    .frame(width: 40, height: 40)
            }
            .buttonStyle(.tactileRound(face: theme.keyFace, glyph: .white.opacity(0.85), depth: 3))
            .accessibilityLabel("Close")
        }
        .padding(.top)
    }

    private var header: some View {
        VStack(spacing: 10) {
            Image(systemName: "heart.fill")
                .font(.system(size: 48))
                .foregroundColor(.white)
            Text("Support TimeTell")
                .font(.largeTitle.bold())
                .foregroundColor(.white)
            Text("Every feature is free, for everyone. Supporters keep it that way, and get a few extras as thanks.")
                .font(.subheadline)
                .foregroundColor(.white.opacity(0.85))
                .multilineTextAlignment(.center)
        }
    }

    private var supporterCard: some View {
        HStack(spacing: 12) {
            Image(systemName: "heart.circle.fill")
                .font(.system(size: 32))
                .foregroundColor(theme.accent)
            VStack(alignment: .leading, spacing: 2) {
                Text("You're a TimeTell Supporter")
                    .font(.headline)
                    .foregroundColor(.black)
                Text("Thank you for keeping it free for everyone.")
                    .font(.caption)
                    .foregroundColor(.gray)
            }
            Spacer()
        }
        .padding()
        .background(Color.white)
        .cornerRadius(16)
    }

    // MARK: - Tip jar

    private var tipJar: some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionTitle("Leave a tip")

            if subscriptionManager.tips.isEmpty {
                unavailable("Tips aren't available right now.")
            } else {
                HStack(spacing: 10) {
                    ForEach(Array(subscriptionManager.tips.enumerated()), id: \.element.id) { index, product in
                        tipButton(product, index: index)
                    }
                }
            }

            Text("A one-time thank-you. Any tip makes you a Supporter on this Apple ID.")
                .font(.caption)
                .foregroundColor(.gray)
        }
        .padding()
        .background(Color.white)
        .cornerRadius(16)
    }

    private func tipButton(_ product: Product, index: Int) -> some View {
        Button {
            Task { await subscriptionManager.purchase(product) }
        } label: {
            VStack(spacing: 6) {
                Image(systemName: tipIcons[min(index, tipIcons.count - 1)])
                    .font(.title2)
                    .foregroundColor(theme.accent)
                Text(tipNames[min(index, tipNames.count - 1)])
                    .font(.subheadline.bold())
                    .foregroundColor(.black)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Text(product.displayPrice)
                    .font(.subheadline)
                    .foregroundColor(.gray)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
        }
        .buttonStyle(.tactileKey(face: theme.accent.shaded(-0.88), glyph: .black, radius: 14))
        .disabled(subscriptionManager.isLoading)
        .accessibilityLabel("\(tipNames[min(index, tipNames.count - 1)]) tip, \(product.displayPrice)")
    }

    // MARK: - Yearly

    private var yearlySection: some View {
        Group {
            if let yearly = subscriptionManager.yearly {
                VStack(alignment: .leading, spacing: 12) {
                    Text("Or support every year")
                        .font(.subheadline)
                        .foregroundColor(.gray)
                    HStack {
                        Text("Yearly Supporter")
                            .font(.headline)
                            .foregroundColor(.black)
                        Spacer()
                        Text("\(yearly.displayPrice) / year")
                            .font(.headline)
                            .foregroundColor(theme.accent)
                    }

                    if subscriptionManager.isSupporter && !subscriptionManager.isSubscribed {
                        Label("You already have all Supporter extras. The yearly option is simply ongoing support.",
                              systemImage: "info.circle")
                            .font(.caption)
                            .foregroundColor(.gray)
                    }

                    Button {
                        Task { await subscriptionManager.purchase(yearly) }
                    } label: {
                        Text(subscriptionManager.isSubscribed ? "You're subscribed" : "Become a Yearly Supporter")
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                    }
                    .buttonStyle(.tactileKey(face: theme.highlight, glyph: theme.onHighlight, radius: 12))
                    .disabled(subscriptionManager.isSubscribed || subscriptionManager.isLoading)
                    .opacity(subscriptionManager.isSubscribed ? 0.6 : 1)

                    Text("Auto-renews yearly unless cancelled at least 24 hours before the end of the period. Payment is charged to your Apple ID. Manage or cancel anytime in Settings → [your name] → Subscriptions.")
                        .font(.caption2)
                        .foregroundColor(.gray)
                }
                .padding()
                .background(Color.white)
                .cornerRadius(16)
            } else {
                unavailable("The yearly option isn't available right now.")
                    .padding()
                    .background(Color.white)
                    .cornerRadius(16)
            }
        }
    }

    // MARK: - Extras

    private var extrasSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 12) {
                sectionTitle("Supporter extras")
                extraRow("paintpalette.fill", "Three extra color themes: Sunset, Forest and Lavender")
                extraRow("timer", "Four extra clock faces for both timers: Ticks, Dots, Bold and Elegant")
                extraRow("bell.fill", "Five extra chime sounds: Singing bowl, Wood block, Soft gong, Kalimba and Digital beep")
                extraRow("app.badge.fill", "Four extra app icons to match the themes")
                extraRow("person.wave.2.fill", "Choose the voice that speaks the time")
                extraRow("heart.fill", "A Supporter badge in Settings")
            }
            .padding()
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.white)
            .cornerRadius(16)
        }
    }

    private func extraRow(_ icon: String, _ text: LocalizedStringKey) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .foregroundColor(theme.accent)
                .frame(width: 24)
            Text(text)
                .font(.subheadline)
                .foregroundColor(.black)
        }
    }

    // MARK: - Footer

    private var footer: some View {
        VStack(spacing: 12) {
            Button("Restore Purchases") {
                Task { await subscriptionManager.restorePurchases() }
            }
            .font(.footnote)
            .foregroundColor(theme.highlight)

            HStack(spacing: 4) {
                Link("Privacy Policy", destination: privacyURL)
                Text("·")
                Link("Terms of Use", destination: termsURL)
            }
            .font(.caption2)
            .foregroundColor(theme.highlight)
        }
    }

    // MARK: - Helpers

    private func sectionTitle(_ text: LocalizedStringKey) -> some View {
        Text(text)
            .font(.headline)
            .foregroundColor(.black)
    }

    private func unavailable(_ message: LocalizedStringKey) -> some View {
        HStack {
            if subscriptionManager.isLoading {
                ProgressView()
            } else {
                Text(message)
                    .font(.subheadline)
                    .foregroundColor(.gray)
                Spacer()
                Button("Retry") {
                    Task { await subscriptionManager.fetchProducts() }
                }
                .font(.subheadline.bold())
                .foregroundColor(theme.accent)
            }
        }
        .frame(maxWidth: .infinity)
    }
}

// MARK: - Good moments

/// What, if anything, to show right after a session ends. Only good
/// sessions (10 minutes or more) count, and never more than one thing:
///
/// - The tip line: an inline line, at most once a week, never to Supporters.
/// - Apple's rating prompt: from the 3rd good session on, at most every
///   120 days, never on the same day as the tip line. Apple also caps it
///   at 3 times a year and may decide not to show it.
enum GoodMoments {
    enum Moment: Equatable {
        case nothing
        case tipLine
        case askForRating
    }

    static let minimumSessionSeconds = 10 * 60
    static let goodSessionsBeforeRating = 3
    static let daysBetweenTipLines = 7
    static let daysBetweenRatingAsks = 120

    static let lastTipKey = "GoodMoments.lastTipMention"
    static let lastRatingAskKey = "GoodMoments.lastRatingAsk"
    static let goodSessionsKey = "GoodMoments.goodSessions"

    static func afterSession(seconds: Int,
                             defaults: UserDefaults = .standard,
                             now: Date = Date()) -> Moment {
        guard seconds >= minimumSessionSeconds else { return .nothing }

        let goodSessions = defaults.integer(forKey: goodSessionsKey) + 1
        defaults.set(goodSessions, forKey: goodSessionsKey)

        func daysSince(_ key: String) -> Double {
            guard let date = defaults.object(forKey: key) as? Date else { return .infinity }
            return now.timeIntervalSince(date) / 86_400
        }

        let isSupporter = defaults.bool(forKey: SubscriptionManager.supporterDefaultsKey)
        if !isSupporter && daysSince(lastTipKey) >= Double(daysBetweenTipLines) {
            defaults.set(now, forKey: lastTipKey)
            return .tipLine
        }

        if goodSessions >= goodSessionsBeforeRating,
           daysSince(lastRatingAskKey) >= Double(daysBetweenRatingAsks),
           daysSince(lastTipKey) >= 1 {
            defaults.set(now, forKey: lastRatingAskKey)
            return .askForRating
        }
        return .nothing
    }
}

/// The small inline line shown after a good session.
struct TipLine: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label("Enjoying TimeTell? Leave a tip", systemImage: "heart")
                .font(.subheadline)
                .foregroundColor(.white)
                .padding(.horizontal, 14)
                .padding(.vertical, 7)
        }
        // It sits on the screen, so it has no theme color either.
        .buttonStyle(.tactileCapsule(face: .hex(0x2C2C2E), glyph: .white, depth: 3))
        .transition(.opacity)
    }
}

struct SupportView_Previews: PreviewProvider {
    static var previews: some View {
        SupportView()
            .environmentObject(SubscriptionManager())
    }
}
