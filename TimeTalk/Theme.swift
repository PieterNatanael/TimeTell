//
//  Theme.swift
//  TimeTalk
//
//  The app's color themes. Every screen reads the current one with
//  `@CurrentTheme private var theme`, so changing it in Settings updates
//  all screens at once. Sunset, Forest and Lavender are Supporter extras:
//  if someone's support ends, screens fall back to Ocean (their choice is
//  kept, so it comes back if they support again).
//

import SwiftUI
import UIKit

enum AppTheme: String, CaseIterable, Identifiable {
    case ocean, sunset, forest, lavender, midnight

    static let storageKey = "appTheme"

    var id: String { rawValue }

    /// Thank-you extras for Supporters. Ocean and Midnight are free.
    var requiresSupporter: Bool {
        switch self {
        case .sunset, .forest, .lavender: return true
        case .ocean, .midnight:           return false
        }
    }

    var name: String {
        switch self {
        case .ocean:    return "Ocean"
        case .sunset:   return "Sunset"
        case .forest:   return "Forest"
        case .lavender: return "Lavender"
        case .midnight: return "Midnight"
        }
    }

    var subtitle: String {
        switch self {
        case .ocean:    return "The original blue"
        case .sunset:   return "Warm coral"
        case .forest:   return "Calm green"
        case .lavender: return "Soft purple"
        case .midnight: return "Dark, easy on the eyes at night"
        }
    }

    /// Main color: top of the background gradient, text on white pills.
    var accent: Color { Color(uiAccent) }

    /// Color for icons, links and buttons drawn on the page background.
    /// Same as accent, except Midnight, whose navy would vanish on black.
    var highlight: Color { Color(uiHighlight) }

    /// Background for the big Start button and selected presets.
    var buttonFill: Color {
        self == .midnight ? highlight : .white
    }

    /// Text on `buttonFill`.
    var buttonText: Color {
        self == .midnight ? Color(red: 0.04, green: 0.12, blue: 0.23) : .black
    }

    /// Text on a `highlight`-filled button (e.g. Save Notes).
    var onHighlight: Color {
        self == .midnight ? buttonText : .white
    }

    /// Midnight always runs in dark mode; the others follow the system setting.
    var colorScheme: ColorScheme? {
        self == .midnight ? .dark : nil
    }

    var backgroundGradient: LinearGradient {
        LinearGradient(colors: [accent, .clear], startPoint: .top, endPoint: .bottom)
    }

    // MARK: - UIKit colors (tab bar)

    var uiAccent: UIColor {
        switch self {
        case .ocean:    return UIColor(red: 0,     green: 0.590, blue: 1,     alpha: 1) // #0096FF
        case .sunset:   return UIColor(red: 1,     green: 0.420, blue: 0.290, alpha: 1) // #FF6B4A
        case .forest:   return UIColor(red: 0.180, green: 0.686, blue: 0.431, alpha: 1) // #2EAF6E
        case .lavender: return UIColor(red: 0.545, green: 0.424, blue: 0.937, alpha: 1) // #8B6CEF
        case .midnight: return UIColor(red: 0.118, green: 0.165, blue: 0.267, alpha: 1) // #1E2A44
        }
    }

    var uiHighlight: UIColor {
        self == .midnight
            ? UIColor(red: 0.302, green: 0.639, blue: 1, alpha: 1) // #4DA3FF
            : uiAccent
    }

    /// Bottom color of the tab bar's gradient.
    var uiTabBarBase: UIColor {
        self == .midnight ? .black : .white
    }
}

// MARK: - Current theme

/// The theme to draw with: the one chosen in Settings, or Ocean when that
/// one is a Supporter extra and this person isn't a Supporter (anymore).
@propertyWrapper
struct CurrentTheme: DynamicProperty {
    @AppStorage(AppTheme.storageKey) private var chosen: AppTheme = .ocean
    @AppStorage(SubscriptionManager.supporterDefaultsKey) private var isSupporter = false

    init() {}

    var wrappedValue: AppTheme {
        chosen.requiresSupporter && !isSupporter ? .ocean : chosen
    }
}

// MARK: - Shared screen header

/// Title on the left, the Settings gear on the right.
/// Used at the top of every tab so the gear is always in the same place.
struct ScreenHeader: View {
    let title: String

    @EnvironmentObject var subscriptionManager: SubscriptionManager
    @CurrentTheme private var theme
    @State private var showSettings = false

    var body: some View {
        HStack(spacing: 10) {
            Text(title)
                .font(.largeTitle.bold())
                .foregroundColor(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .shadow(color: .white.opacity(0.25), radius: 2, x: 0, y: 0)
                .shadow(color: .white.opacity(0.10), radius: 8, x: 0, y: 0)
                .shadow(color: theme.highlight.opacity(0.18), radius: 2, x: 0, y: 1)

            Spacer(minLength: 8)

            Button {
                showSettings = true
            } label: {
                Image(systemName: "gearshape.fill")
                    .font(.title2)
                    .foregroundColor(.white)
                    .frame(width: 44, height: 44)
            }
            .accessibilityLabel("Settings")
        }
        .padding(.leading)
        .padding(.trailing, 8)
        .padding(.vertical, 8)
        .sheet(isPresented: $showSettings) {
            SettingsView()
                .environmentObject(subscriptionManager)
        }
    }
}

// MARK: - Timer controls (TimeTell and Chime tabs)

/// The one big button on both timer tabs: Start, or Stop during a session.
/// Pausing is done by tapping the clock (see `tapToPause`).
struct StartStopButton: View {
    let isActive: Bool
    var isEnabled = true
    let action: () -> Void

    @CurrentTheme private var theme

    var body: some View {
        Button(action: action) {
            Text(isActive ? "Stop" : "Start")
                .font(.title)
                .padding()
                .frame(width: 233)
                .foregroundColor(isActive ? .white : theme.buttonText)
                .background(isActive ? Color.red.opacity(0.85) : theme.buttonFill)
                .cornerRadius(25)
        }
        .disabled(!isEnabled)
        .opacity(isEnabled ? 1 : 0.4)
        .accessibilityHint(isActive ? "Ends the session and resets" : "")
    }
}

/// "Tap the clock to pause", shown for the first few sessions and never
/// again once someone has paused by tapping.
enum TapToPauseHint {
    static let startsKey = "Hints.tapToPauseStarts"
    static let showForFirstStarts = 3

    static func noteStart(defaults: UserDefaults = .standard) {
        defaults.set(defaults.integer(forKey: startsKey) + 1, forKey: startsKey)
    }

    static func notePausedByTap(defaults: UserDefaults = .standard) {
        defaults.set(showForFirstStarts + 1, forKey: startsKey)
    }

    static func shouldShow(defaults: UserDefaults = .standard) -> Bool {
        defaults.integer(forKey: startsKey) <= showForFirstStarts
    }
}

struct TapToPauseHintLabel: View {
    var body: some View {
        Label("Tap the clock to pause", systemImage: "hand.tap")
            .font(.subheadline)
            .foregroundColor(.white.opacity(0.6))
            .transition(.opacity)
    }
}

extension View {
    /// Makes the clock a big pause/resume button while a session is on.
    func tapToPause(isActive: Bool, isPaused: Bool, toggle: @escaping () -> Void) -> some View {
        let run = {
            guard isActive else { return }
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            if !isPaused { TapToPauseHint.notePausedByTap() }
            toggle()
        }
        return self
            .contentShape(Circle())
            .onTapGesture(perform: run)
            .accessibilityAddTraits(isActive ? .isButton : [])
            .accessibilityHint(isActive ? (isPaused ? "Resumes the session" : "Pauses the session") : "")
            .accessibilityAction(.default) { run() }
    }
}
