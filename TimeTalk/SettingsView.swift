//
//  SettingsView.swift
//  TimeTalk
//

import SwiftUI
import StoreKit

struct SettingsView: View {
    @EnvironmentObject var subscriptionManager: SubscriptionManager
    @AppStorage(AppTheme.storageKey) private var chosenTheme: AppTheme = .ocean
    @CurrentTheme private var theme
    @CurrentClockFace private var clockFace
    @AppStorage(SpeechSpeed.storageKey) private var speechSpeed: SpeechSpeed = .normal
    @AppStorage(SpeechVoice.storageKey) private var voiceID = ""
    @Environment(\.dismiss) private var dismiss

    @State private var showSupport = false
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
                voiceSection
                supportSection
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
        .sheet(isPresented: $showSupport) {
            SupportView()
                .environmentObject(subscriptionManager)
        }
        .manageSubscriptionsSheet(isPresented: $showManageSubscriptions)
        .alert(isPresented: Binding(
            get: { subscriptionManager.purchaseError != nil && !showSupport },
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
                let locked = option.requiresSupporter && !subscriptionManager.isSupporter
                Button {
                    if locked {
                        showSupport = true
                    } else {
                        withAnimation(.easeInOut(duration: 0.25)) { chosenTheme = option }
                    }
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
                            Text(locked ? "Supporter extra" : option.subtitle)
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }

                        Spacer()

                        if locked {
                            Image(systemName: "lock.fill")
                                .foregroundColor(.secondary)
                        } else if option == theme {
                            Image(systemName: "checkmark")
                                .font(.body.bold())
                                .foregroundColor(theme.highlight)
                        }
                    }
                    .contentShape(Rectangle())
                }
                .accessibilityAddTraits(option == theme ? .isSelected : [])
                .accessibilityHint(locked ? "Supporter extra. Opens Support TimeTell." : "")
            }

            NavigationLink {
                ClockFacePickerView().environmentObject(subscriptionManager)
            } label: {
                extraRow("Clock face", systemImage: "timer", value: clockFace.name)
            }

            NavigationLink {
                AppIconPickerView().environmentObject(subscriptionManager)
            } label: {
                extraRow("App icon", systemImage: "app.badge", value: AppIconOption.current.name)
            }
        }
    }

    // MARK: - Voice

    private var voiceSection: some View {
        Section {
            Picker("Speaking speed", selection: $speechSpeed) {
                ForEach(SpeechSpeed.allCases) { speed in
                    Text(speed.name).tag(speed)
                }
            }
            .pickerStyle(.segmented)

            NavigationLink {
                VoicePickerView().environmentObject(subscriptionManager)
            } label: {
                extraRow("Voice", systemImage: "person.wave.2", value: voiceName)
            }

            Button {
                SpeechVoice.playSample()
            } label: {
                Label("Play sample", systemImage: "play.circle")
            }
        } header: {
            Text("Voice")
        } footer: {
            if !subscriptionManager.isSupporter {
                Text("Speed is for everyone. Choosing another voice is a Supporter extra.")
            }
        }
    }

    private var voiceName: String {
        SpeechVoice.chosen(id: voiceID, isSupporter: subscriptionManager.isSupporter)?.name ?? "Default"
    }

    private func extraRow(_ title: String, systemImage: String, value: String) -> some View {
        HStack {
            Label(title, systemImage: systemImage)
                .foregroundColor(.primary)
            Spacer()
            Text(value)
                .foregroundColor(.secondary)
        }
    }

    // MARK: - Support

    private var supportSection: some View {
        Section {
            if subscriptionManager.isSupporter {
                HStack(spacing: 12) {
                    Image(systemName: "heart.circle.fill")
                        .font(.title)
                        .foregroundColor(theme.highlight)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("TimeTell Supporter")
                            .font(.headline)
                        Text(statusText)
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                }
                .padding(.vertical, 4)
                .accessibilityElement(children: .combine)
            }

            Button {
                showSupport = true
            } label: {
                Label(subscriptionManager.isSupporter ? "Leave another tip" : "Support TimeTell",
                      systemImage: "heart")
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
        } header: {
            Text("Support")
        } footer: {
            if !subscriptionManager.isSupporter {
                Text("Every feature is free. Supporters keep it that way, and get extra themes, clock faces, app icons and voices as thanks.")
            }
        }
    }

    private var statusText: String {
        if subscriptionManager.isGrandfathered { return "Lifetime access · thank you for buying early" }
        if subscriptionManager.isSubscribed { return "Yearly Supporter" }
        return "Thank you for your tip"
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
