//
//  PaywallView.swift
//  TimeTalk
//

import SwiftUI
import StoreKit

struct PaywallView: View {
    @EnvironmentObject var subscriptionManager: SubscriptionManager
    @Environment(\.presentationMode) var presentationMode

    private let blue = Color(#colorLiteral(red: 0, green: 0.5898008943, blue: 1, alpha: 1))
    private let privacyURL = URL(string: "https://github.com/PieterNatanael/TimeTell/blob/main/README.md")!
    private let termsURL   = URL(string: "https://github.com/PieterNatanael/TimeTell/blob/main/TERMS.md")!

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [blue, .clear],
                startPoint: .top, endPoint: .bottom
            )
            .ignoresSafeArea()

            ScrollView {
                VStack(spacing: 0) {
                    // Close button
                    HStack {
                        Spacer()
                        Button {
                            presentationMode.wrappedValue.dismiss()
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.title2)
                                .foregroundColor(.white.opacity(0.6))
                        }
                        .padding()
                    }

                    // Header
                    VStack(spacing: 10) {
                        Image(systemName: "timer")
                            .font(.system(size: 52))
                            .foregroundColor(.white)

                        Text("TimeTell Premium")
                            .font(.largeTitle.bold())
                            .foregroundColor(.white)

                        Text("Unlimited sessions, every day.")
                            .font(.subheadline)
                            .foregroundColor(.white.opacity(0.75))
                    }
                    .padding(.bottom, 24)

                    // What you get
                    VStack(alignment: .leading, spacing: 10) {
                        BenefitRow(icon: "infinity",        text: "Unlimited timed sessions")
                        BenefitRow(icon: "bell.fill",       text: "Unlimited chime intervals")
                        BenefitRow(icon: "icloud.fill",     text: "Full access on all your devices")
                        BenefitRow(icon: "arrow.clockwise", text: "New features as they ship")
                    }
                    .padding(.horizontal, 24)
                    .padding(.bottom, 28)

                    // Plans
                    if subscriptionManager.isLoading {
                        ProgressView()
                            .colorScheme(.dark)
                            .scaleEffect(1.4)
                            .padding(.vertical, 32)
                    } else if subscriptionManager.products.isEmpty {
                        VStack(spacing: 16) {
                            Text("Could not load plans.\nCheck your connection and try again.")
                                .foregroundColor(.white.opacity(0.75))
                                .multilineTextAlignment(.center)
                                .padding(.horizontal)
                            Button("Retry") {
                                subscriptionManager.fetchProducts()
                            }
                            .font(.headline)
                            .foregroundColor(blue)
                            .padding(.horizontal, 32)
                            .padding(.vertical, 12)
                            .background(Color.white)
                            .cornerRadius(14)
                        }
                        .padding(.vertical, 32)
                    } else {
                        VStack(spacing: 12) {
                            ForEach(subscriptionManager.products, id: \.productIdentifier) { product in
                                PlanButton(product: product) {
                                    subscriptionManager.purchase(product)
                                }
                            }
                        }
                        .padding(.horizontal)
                    }

                    // Restore
                    Button("Restore Purchases") {
                        subscriptionManager.restorePurchases()
                    }
                    .font(.footnote)
                    .foregroundColor(blue)
                    .padding(.top, 20)
                    .padding(.bottom, 12)

                    // Full subscription disclosure (Apple requires this)
                    Text("""
                        Payment will be charged to your Apple ID account at confirmation of purchase. \
                        Your subscription automatically renews for the same price and duration unless cancelled \
                        at least 24 hours before the end of the current period. \
                        Your account will be charged for renewal within 24 hours prior to the end of the current period. \
                        To manage or cancel your subscription, go to Settings → [Your Name] → Subscriptions. \
                        Cancellation takes effect at the end of the current billing period.
                        """)
                        .font(.caption2)
                        .foregroundColor(blue.opacity(0.8))
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 24)
                        .padding(.bottom, 12)

                    // Privacy & Terms links
                    HStack(spacing: 4) {
                        Link("Privacy Policy", destination: privacyURL)
                        Text("·")
                        Link("Terms of Use", destination: termsURL)
                    }
                    .font(.caption2)
                    .foregroundColor(blue)
                    .padding(.bottom, 32)
                }
            }
        }
        .alert(isPresented: Binding(
            get: { subscriptionManager.purchaseError != nil },
            set: { if !$0 { subscriptionManager.purchaseError = nil } }
        )) {
            Alert(
                title: Text("Purchase Failed"),
                message: Text(subscriptionManager.purchaseError ?? ""),
                dismissButton: .default(Text("OK"))
            )
        }
        .onChange(of: subscriptionManager.isPremium) { isPremium in
            if isPremium { presentationMode.wrappedValue.dismiss() }
        }
    }
}

// MARK: - Benefit row

private struct BenefitRow: View {
    let icon: String
    let text: String
    private let blue = Color(#colorLiteral(red: 0, green: 0.5898008943, blue: 1, alpha: 1))

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: icon)
                .font(.body.bold())
                .foregroundColor(blue)
                .frame(width: 28)
                .padding(8)
                .background(Color.white)
                .cornerRadius(8)
            Text(text)
                .font(.subheadline)
                .foregroundColor(.white)
            Spacer()
        }
    }
}

// MARK: - Plan button

private struct PlanButton: View {
    let product: SKProduct
    let action: () -> Void

    private let blue = Color(#colorLiteral(red: 0, green: 0.5898008943, blue: 1, alpha: 1))

    private var priceString: String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .currency
        formatter.locale = product.priceLocale
        return formatter.string(from: product.price) ?? "\(product.price)"
    }

    private var periodLabel: String {
        switch product.productIdentifier {
        case SubscriptionManager.weeklyID:  return "/ week"
        case SubscriptionManager.monthlyID: return "/ month"
        case SubscriptionManager.yearlyID:  return "/ year"
        default: return ""
        }
    }

    private var billingNote: String {
        switch product.productIdentifier {
        case SubscriptionManager.weeklyID:  return "Billed weekly · auto-renews every week"
        case SubscriptionManager.monthlyID: return "Billed monthly · auto-renews every month"
        case SubscriptionManager.yearlyID:  return "Billed yearly · auto-renews every year"
        default: return "Auto-renewing subscription"
        }
    }

    private var planLabel: String {
        switch product.productIdentifier {
        case SubscriptionManager.weeklyID:  return "Weekly"
        case SubscriptionManager.monthlyID: return "Monthly"
        case SubscriptionManager.yearlyID:  return "Yearly"
        default: return product.localizedTitle
        }
    }

    private var isYearly: Bool { product.productIdentifier == SubscriptionManager.yearlyID }

    var body: some View {
        Button(action: action) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(planLabel)
                            .font(.headline)
                            .foregroundColor(.black)
                        if isYearly {
                            Text("Best Value")
                                .font(.caption.bold())
                                .foregroundColor(blue)
                        }
                    }
                    Text(billingNote)
                        .font(.caption2)
                        .foregroundColor(.gray)
                }
                Spacer()
                Text("\(priceString) \(periodLabel)")
                    .font(.subheadline.bold())
                    .foregroundColor(.black)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 16)
            .background(isYearly ? Color.white : Color.white.opacity(0.88))
            .cornerRadius(16)
            .overlay(
                RoundedRectangle(cornerRadius: 16)
                    .stroke(isYearly ? blue : Color.clear, lineWidth: 2)
            )
        }
    }
}

// MARK: - Preview

struct PaywallView_Previews: PreviewProvider {
    static var previews: some View {
        PaywallView()
            .environmentObject(SubscriptionManager())
    }
}
