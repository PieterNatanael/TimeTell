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
        case .ocean:    return String(localized: "Ocean")
        case .sunset:   return String(localized: "Sunset")
        case .forest:   return String(localized: "Forest")
        case .lavender: return String(localized: "Lavender")
        case .midnight: return String(localized: "Midnight")
        }
    }

    var subtitle: String {
        switch self {
        case .ocean:    return String(localized: "Deep blue, the original")
        case .sunset:   return String(localized: "Warm clay")
        case .forest:   return String(localized: "Calm moss green")
        case .lavender: return String(localized: "Soft plum")
        case .midnight: return String(localized: "Graphite, easy on the eyes at night")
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

    /// The device body: the theme's material, a touch lighter at the top
    /// like moulded plastic catching the light.
    var backgroundGradient: LinearGradient {
        LinearGradient(colors: [material.body.shaded(-0.07), material.body, material.body.shaded(0.06)],
                       startPoint: .top, endPoint: .bottom)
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

/// The model name engraved on the left, the Settings cap on the right.
/// Used at the top of every tab so the gear is always in the same place.
struct ScreenHeader: View {
    let title: String

    @EnvironmentObject var subscriptionManager: SubscriptionManager
    @CurrentTheme private var theme
    @State private var showSettings = false

    var body: some View {
        let m = theme.material
        HStack(spacing: 10) {
            EngravedText(title, size: 17, on: m.body)
                .accessibilityAddTraits(.isHeader)
                .accessibilityLabel(title)

            Spacer(minLength: 8)

            Button {
                showSettings = true
            } label: {
                Image(systemName: "gearshape.fill")
                    .font(.system(size: 19, weight: .bold))
                    .frame(width: 46, height: 46)
            }
            .buttonStyle(.tactileRound(face: m.button, glyph: m.glyph))
            .accessibilityLabel("Settings")
        }
        .padding(.top, 4)
        .sheet(isPresented: $showSettings) {
            SettingsView()
                .environmentObject(subscriptionManager)
        }
    }
}

// MARK: - Timer controls (TimeTell and Chime tabs)

/// The one big round button on both timer tabs, like a camera shutter:
/// Start, or Stop during a session.
struct StartStopButton: View {
    let isActive: Bool
    var isEnabled = true
    var size: CGFloat = 118
    let action: () -> Void

    @CurrentTheme private var theme

    var body: some View {
        let m = theme.material
        Button {
            TactileClick.shutter()
            action()
        } label: {
            VStack(spacing: 4) {
                Image(systemName: isActive ? "stop.fill" : "play.fill")
                    .font(.system(size: size * 0.3, weight: .bold))
                    .offset(x: isActive ? 0 : size * 0.03)    // optical centre of the triangle
                Text(isActive ? "STOP" : "START")
                    .font(.system(size: 12, weight: .heavy, design: .rounded))
                    .tracking(2)
            }
            .frame(width: size, height: size)
        }
        .buttonStyle(.tactileRound(face: isActive ? .hex(0xD9452B) : m.shutter,
                                   glyph: isActive ? .white : .black.opacity(0.8), depth: 6))
        .disabled(!isEnabled)
        .opacity(isEnabled ? 1 : 0.5)
        .accessibilityLabel(isActive ? "Stop" : "Start")
        .accessibilityHint(isActive ? "Ends the session and resets" : "")
    }
}

/// Round cap that pauses or resumes a running session.
struct PauseCap: View {
    let isActive: Bool
    let isPaused: Bool
    let action: () -> Void

    @CurrentTheme private var theme

    var body: some View {
        let m = theme.material
        Button(action: action) {
            Image(systemName: isPaused ? "play.fill" : "pause.fill")
                .font(.system(size: 22, weight: .bold))
                .frame(width: 60, height: 60)
        }
        .buttonStyle(.tactileRound(face: m.button, glyph: m.glyph, isOn: isPaused, accent: m.accent))
        .disabled(!isActive)
        .opacity(isActive ? 1 : 0.4)
        .accessibilityLabel(isPaused ? "Resume" : "Pause")
    }
}

extension View {
    /// Makes the clock a big pause/resume button while a session is on.
    func tapToPause(isActive: Bool, isPaused: Bool, toggle: @escaping () -> Void) -> some View {
        let run = {
            guard isActive else { return }
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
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
