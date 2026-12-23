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
    @CurrentDisplayStyle private var displayStyle
    @AppStorage(SpeechSpeed.storageKey) private var speechSpeed: SpeechSpeed = .normal
    @AppStorage(SpeechVoice.storageKey) private var voiceID = ""
    @AppStorage(ChimeSound.storageKey) private var chimeSoundID = ChimeSound.bell.rawValue
    @AppStorage(AutoStop.storageKey) private var autoStop: AutoStop = AutoStop.defaultChoice
    @AppStorage(ScreenAwake.storageKey) private var keepScreenOn = true
    @AppStorage(ChimeOptions.countInKey) private var chimeCountIn = false
    @AppStorage(ChimeOptions.voiceKey) private var chimeVoice = true
    @Environment(\.dismiss) private var dismiss

    @State private var showSupport = false
    @State private var showManageSubscriptions = false

    private let privacyURL = TimeTellLinks.privacy
    private let termsURL   = TimeTellLinks.terms

    @Environment(\.openURL) private var openURL
    @State private var showEmailCopied = false

    var body: some View {
        NavigationStack {
            Form {
                #if DEBUG
                debugSection
                #endif
                appearanceSection
                voiceSection
                timersSection
                chimeSection
                tipsSection
                supportSection
                helpSection
                moreFromUsSection
                aboutSection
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
        .alert("Email address copied", isPresented: $showEmailCopied) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("No mail app is set up on this device. Paste \(Feedback.email) into any email app.")
        }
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
                        // A cap made of that theme's material, with its accent light.
                        Circle()
                            .fill(option.material.body.gradient)
                            .frame(width: 32, height: 32)
                            .overlay(Circle().fill(option.material.accent).frame(width: 9, height: 9)
                                .shadow(color: option.material.accent, radius: 3))
                            .overlay(Circle().stroke(LinearGradient(colors: [.white.opacity(0.45), .clear, .black.opacity(0.2)],
                                                                    startPoint: .top, endPoint: .bottom), lineWidth: 1.5))
                            .background(Circle().fill(option.material.body.shaded(0.42)).offset(y: 3))
                            .shadow(color: .black.opacity(0.25), radius: 3, y: 3)
                            .padding(.bottom, 3)

                        VStack(alignment: .leading, spacing: 2) {
                            Text(option.name)
                                .foregroundColor(.primary)
                            Text(locked ? String(localized: "Supporter extra") : option.subtitle)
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
                DisplayStylePickerView().environmentObject(subscriptionManager)
            } label: {
                extraRow("Display", systemImage: "square.grid.3x3.fill", value: displayStyle.name)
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

            NavigationLink {
                ChimeSoundPickerView().environmentObject(subscriptionManager)
            } label: {
                extraRow("Chime sound", systemImage: "bell", value: chimeSoundName)
            }
        } header: {
            Text("Voice & sound")
        } footer: {
            if !subscriptionManager.isSupporter {
                Text("Speed is for everyone. Choosing another voice or chime sound is a Supporter extra.")
            }
        }
    }

    private var chimeSoundName: String {
        _ = chimeSoundID   // redraw when it changes
        return ChimeSound.current().name
    }

    private var voiceName: String {
        SpeechVoice.chosen(id: voiceID, isSupporter: subscriptionManager.isSupporter)?.name ?? String(localized: "Default")
    }

    private func extraRow(_ title: LocalizedStringKey, systemImage: String, value: String) -> some View {
        HStack {
            Label(title, systemImage: systemImage)
                .foregroundColor(.primary)
            Spacer()
            Text(value)
                .foregroundColor(.secondary)
        }
    }

    // MARK: - Timers

    private var timersSection: some View {
        Section {
            Picker(selection: $autoStop) {
                ForEach(AutoStop.allCases) { choice in
                    Text(choice.name).tag(choice)
                }
            } label: {
                Label("Stop after", systemImage: "moon.zzz")
            }

            Toggle(isOn: $keepScreenOn) {
                Label("Keep screen on", systemImage: "sun.max")
            }
            .onChange(of: keepScreenOn) { _ in ScreenAwake.update() }
        } header: {
            Text("Timers")
        } footer: {
            Text("TimeTell and Chime sessions stop by themselves, so a forgotten timer doesn't drain your battery. Pauses don't count, and you'll hear a warning a minute before. Sessions always stop after 12 hours.\n\nTurn off Keep screen on to let your iPhone lock as usual during a session. You still hear the time.")
        }
    }

    // MARK: - Chime

    private var chimeSection: some View {
        Section {
            Toggle(isOn: $chimeVoice) {
                Label("Voice with the chime", systemImage: "waveform")
            }
            Toggle(isOn: $chimeCountIn) {
                Label("Tick the last 3 seconds", systemImage: "metronome")
            }
        } header: {
            Text("Chime")
        } footer: {
            Text("Turn off the voice to hear only the chime, without \"Round 2\" or \"Rest\".\n\nThe ticks tell you a chime is coming: three soft ticks, then the chime. Intervals shorter than 10 seconds have no ticks.")
        }
    }

    // MARK: - Tips

    private var tipsSection: some View {
        Section("Tips") {
            tip("Tap the clock to pause", systemImage: "hand.tap",
                "On the TimeTell and Chime tabs, tap the clock to pause. Tap it again to carry on. Stop ends the session.")
            tip("Three ways to tell time", systemImage: "square.stack.3d.up",
                "The Mode button on the TimeTell tab switches between Stopwatch (time passed), Countdown (time left) and Clock (the time of day).")
            tip("Hear the time now", systemImage: "hand.tap.fill",
                "Touch and hold the clock on the TimeTell tab to hear the time right away. In Clock mode a tap is enough.")
            tip("Turn your iPhone sideways", systemImage: "rectangle.landscape.rotate",
                "The display grows large, like a desk clock, with the controls beside it.")
            tip("Ask Siri", systemImage: "mic",
                "Say \"Start a countdown in Time Tell\" or \"Stop Time Tell\". You'll also find these actions in the Shortcuts app.")
        }
    }

    private func tip(_ title: LocalizedStringKey, systemImage: String, _ text: LocalizedStringKey) -> some View {
        Label {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                Text(text)
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
        } icon: {
            Image(systemName: systemImage)
                .foregroundColor(theme.highlight)
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: - Developer (Xcode builds only)

    #if DEBUG
    /// Only in Debug builds, i.e. when run from Xcode. Lets you try every
    /// Supporter extra on your own phone without buying anything.
    private var debugSection: some View {
        Section {
            Toggle(isOn: $subscriptionManager.pretendSupporter) {
                Label("Pretend to be a Supporter", systemImage: "hammer.fill")
            }
        } header: {
            Text("Developer")
        } footer: {
            Text("Only in builds run from Xcode. TestFlight and App Store builds don't have this switch. Turn it off to see the app as a non-Supporter again.")
        }
    }
    #endif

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
                Text("Every feature is free. Supporters keep it that way, and get extra themes, clock faces, app icons, voices and chime sounds as thanks.")
            }
        }
    }

    private var statusText: String {
        #if DEBUG
        if subscriptionManager.pretendSupporter && !subscriptionManager.isSubscribed
            && !subscriptionManager.isGrandfathered && !subscriptionManager.hasTipped {
            return "Pretend Supporter · Xcode build only"
        }
        #endif
        if subscriptionManager.isGrandfathered { return String(localized: "Lifetime access · thank you for buying early") }
        if subscriptionManager.isSubscribed { return String(localized: "Yearly Supporter") }
        return String(localized: "Thank you for your tip")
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

    // MARK: - Help TimeTell

    private var helpSection: some View {
        Section {
            Link(destination: TimeTellLinks.writeReview) {
                Label("Rate TimeTell", systemImage: "star")
            }
            Button {
                openURL(Feedback.mailURL()) { opened in
                    if !opened {
                        UIPasteboard.general.string = Feedback.email
                        showEmailCopied = true
                    }
                }
            } label: {
                Label("Send feedback", systemImage: "envelope")
            }
            ShareLink(item: TimeTellLinks.appStore,
                      message: Text("TimeTell speaks the time out loud. It's free on the App Store.")) {
                Label("Share TimeTell", systemImage: "square.and.arrow.up")
            }
        } header: {
            Text("Help TimeTell")
        } footer: {
            Text("A rating helps other people find TimeTell. Feedback goes straight to the developer.")
        }
    }

    // MARK: - More from us

    private var moreFromUsSection: some View {
        Section("More from us") {
            ForEach(MoreApp.all) { app in
                Button {
                    AppStorePage.shared.show(app)
                } label: {
                    MoreAppRow(app: app, accent: theme.highlight)
                }
                .accessibilityHint("Opens \(app.name) in the App Store")
            }
            Link(destination: MoreApp.allAppsURL) {
                HStack {
                    Label("See all our apps", systemImage: "square.grid.2x2")
                    Spacer()
                    Image(systemName: "arrow.up.right")
                        .font(.caption)
                }
            }
        }
    }
}

// MARK: - Links

enum TimeTellLinks {
    static let appID = 6479016269
    static let appStore = URL(string: "https://apps.apple.com/app/id\(appID)")!
    static let writeReview = URL(string: "https://apps.apple.com/app/id\(appID)?action=write-review")!
    static let privacy = URL(string: "https://gogoodmood.com/apps/en/timetell/privacy/")!
    static let terms = URL(string: "https://gogoodmood.com/apps/en/timetell/terms/")!
}

/// "Send feedback" opens an email with the app and device details filled
/// in, so a bug report arrives with what's needed to fix it.
enum Feedback {
    static let email = "pieternatanael@icloud.com"

    static func mailURL(bundle: Bundle = .main, device: UIDevice = .current) -> URL {
        let info = bundle.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "?"
        let build = info?["CFBundleVersion"] as? String ?? "?"
        let body = """



        ---
        TimeTell \(version) (\(build))
        \(device.systemName) \(device.systemVersion) · \(modelIdentifier())
        """
        var components = URLComponents()
        components.scheme = "mailto"
        components.path = email
        components.queryItems = [
            URLQueryItem(name: "subject", value: "TimeTell feedback"),
            URLQueryItem(name: "body", value: body),
        ]
        return components.url!
    }

    /// e.g. "iPhone16,1". UIDevice.model only says "iPhone".
    static func modelIdentifier() -> String {
        if let simulated = ProcessInfo.processInfo.environment["SIMULATOR_MODEL_IDENTIFIER"] {
            return simulated
        }
        var system = utsname()
        uname(&system)
        return withUnsafeBytes(of: &system.machine) { raw in
            String(decoding: raw.prefix { $0 != 0 }, as: UTF8.self)
        }
    }
}

// MARK: - More from us

struct MoreApp: Identifiable {
    /// App Store id.
    let id: Int
    let name: String
    let tagline: String
    /// Small icon in the asset catalog, so the list never loads anything from the internet.
    let imageName: String

    var url: URL { URL(string: "https://apps.apple.com/app/id\(id)")! }

    static let all = [
        MoreApp(id: 6504213303, name: "SOS Light",
                tagline: String(localized: "A simple safety companion for travel, adventure, and everyday life"),
                imageName: "MoreApps-SOSLight"),
        MoreApp(id: 6496689003, name: "LBC",
                tagline: String(localized: "AI Camera & Desktop"),
                imageName: "MoreApps-LBC"),
    ]

    static let allAppsURL = URL(string: "https://gogoodmood.com/apps/")!
}

struct MoreAppRow: View {
    let app: MoreApp
    let accent: Color

    var body: some View {
        HStack(spacing: 14) {
            Image(app.imageName)
                .resizable()
                .scaledToFill()
                .frame(width: 52, height: 52)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .stroke(Color.primary.opacity(0.1), lineWidth: 1)
                )
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2) {
                Text(app.name)
                    .font(.headline)
                    .foregroundColor(.primary)
                Text(app.tagline)
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 8)

            Text("View")
                .font(.subheadline.bold())
                .foregroundColor(accent)
                .padding(.horizontal, 14)
                .padding(.vertical, 6)
                .background(Capsule().fill(accent.opacity(0.15)))
                .background(Capsule().fill(accent.opacity(0.35)).offset(y: 2))
                .accessibilityHidden(true)
        }
        .padding(.vertical, 4)
        .contentShape(Rectangle())
    }
}

/// Shows an app's App Store page on top of TimeTell, so people can get it
/// and come straight back. Falls back to opening the App Store app.
final class AppStorePage: NSObject, SKStoreProductViewControllerDelegate {
    static let shared = AppStorePage()

    private var isLoading = false

    func show(_ app: MoreApp) {
        guard !isLoading else { return }   // ignore a double tap while the page loads
        isLoading = true
        let store = SKStoreProductViewController()
        store.delegate = self
        // Load first and only then present, so a failed lookup (offline, or
        // no App Store account) never flashes an empty sheet.
        store.loadProduct(withParameters: [SKStoreProductParameterITunesItemIdentifier: app.id]) { loaded, _ in
            DispatchQueue.main.async {
                self.isLoading = false
                if loaded, let presenter = Self.topViewController() {
                    presenter.present(store, animated: true)
                } else {
                    UIApplication.shared.open(app.url)
                }
            }
        }
    }

    func productViewControllerDidFinish(_ viewController: SKStoreProductViewController) {
        viewController.dismiss(animated: true)
    }

    private static func topViewController() -> UIViewController? {
        let window = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows)
            .first(where: \.isKeyWindow)
        var top = window?.rootViewController
        while let presented = top?.presentedViewController { top = presented }
        return top
    }
}

struct SettingsView_Previews: PreviewProvider {
    static var previews: some View {
        SettingsView()
            .environmentObject(SubscriptionManager())
    }
}
