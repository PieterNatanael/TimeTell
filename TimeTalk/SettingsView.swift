//
//  SettingsView.swift
//  TimeTalk
//

import SwiftUI
import StoreKit

struct SettingsView: View {
    @EnvironmentObject var subscriptionManager: SubscriptionManager
    @AppStorage(AppTheme.storageKey) private var theme: AppTheme = .ocean
    @Environment(\.dismiss) private var dismiss

    @State private var showPaywall = false
    @State private var showManageSubscriptions = false

    private let privacyURL = URL(string: "https://github.com/PieterNatanael/TimeTell/blob/main/README.md")!
    private let termsURL   = URL(string: "https://github.com/PieterNatanael/TimeTell/blob/main/TERMS.md")!

    private let moreApps: [(name: String, url: String)] = [
        ("Take Medication",   "https://apps.apple.com/id/app/take-medication/id6736924598"),
        ("Blink Screen Time", "https://apps.apple.com/id/app/blink-screen-time/id6587551095"),
        ("SOS Light",         "https://apps.apple.com/app/s0s-light/id6504213303"),
    ]

    var body: some View {
        NavigationStack {
            Form {
                appearanceSection
                subscriptionSection
                aboutSection
                moreAppsSection
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .tint(theme.highlight)
        .sheet(isPresented: $showPaywall) {
            PaywallView()
                .environmentObject(subscriptionManager)
        }
        .manageSubscriptionsSheet(isPresented: $showManageSubscriptions)
        .alert(isPresented: Binding(
            get: { subscriptionManager.purchaseError != nil && !showPaywall },
            set: { if !$0 { subscriptionManager.purchaseError = nil } }
        )) {
            Alert(
                title: Text("Restore purchases"),
                message: Text(subscriptionManager.purchaseError ?? ""),
                dismissButton: .default(Text("OK"))
            )
        }
    }

    // MARK: - Appearance

    private var appearanceSection: some View {
        Section("Appearance") {
            ForEach(AppTheme.allCases) { option in
                Button {
                    withAnimation(.easeInOut(duration: 0.25)) { theme = option }
                } label: {
                    HStack(spacing: 14) {
                        Circle()
                            .fill(LinearGradient(
                                colors: [option.accent, option.highlight],
                                startPoint: .topLeading, endPoint: .bottomTrailing
                            ))
                            .frame(width: 32, height: 32)
                            .overlay(Circle().stroke(Color.primary.opacity(0.1), lineWidth: 1))

                        VStack(alignment: .leading, spacing: 2) {
                            Text(option.name)
                                .foregroundColor(.primary)
                            Text(option.subtitle)
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }

                        Spacer()

                        if option == theme {
                            Image(systemName: "checkmark")
                                .font(.body.bold())
                                .foregroundColor(theme.highlight)
                        }
                    }
                    .contentShape(Rectangle())
                }
                .accessibilityAddTraits(option == theme ? .isSelected : [])
            }
        }
    }

    // MARK: - Subscription

    private var subscriptionSection: some View {
        Section("Subscription") {
            HStack {
                Text("Status")
                Spacer()
                Text(statusText)
                    .foregroundColor(.secondary)
            }

            if !subscriptionManager.isPremium {
                Button("Upgrade to Premium") { showPaywall = true }
            }

            if subscriptionManager.isSubscribed {
                Button("Manage subscription") { showManageSubscriptions = true }
            }

            Button {
                Task { await subscriptionManager.restorePurchases() }
            } label: {
                HStack {
                    Text("Restore purchases")
                    if subscriptionManager.isLoading {
                        Spacer()
                        ProgressView()
                    }
                }
            }
            .disabled(subscriptionManager.isLoading)
        }
    }

    private var statusText: String {
        if subscriptionManager.isGrandfathered { return "Lifetime access" }
        if subscriptionManager.isSubscribed { return "Premium" }
        let left = subscriptionManager.freeStartsLeft
        return "Free · \(left) session\(left == 1 ? "" : "s") left"
    }

    // MARK: - About

    private var aboutSection: some View {
        Section("About") {
            Link("Privacy Policy", destination: privacyURL)
            Link("Terms of Use", destination: termsURL)
            HStack {
                Text("Version")
                Spacer()
                Text(appVersion)
                    .foregroundColor(.secondary)
            }
        }
    }

    private var appVersion: String {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "?"
        let build = info?["CFBundleVersion"] as? String ?? "?"
        return "\(version) (\(build))"
    }

    // MARK: - More apps

    private var moreAppsSection: some View {
        Section("More apps by the developer") {
            ForEach(moreApps, id: \.name) { app in
                Link(destination: URL(string: app.url)!) {
                    HStack {
                        Text(app.name)
                        Spacer()
                        Image(systemName: "arrow.up.right")
                            .font(.caption)
                    }
                }
            }
        }
    }
}

struct SettingsView_Previews: PreviewProvider {
    static var previews: some View {
        SettingsView()
            .environmentObject(SubscriptionManager())
    }
}
