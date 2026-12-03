//
//  Theme.swift
//  TimeTalk
//
//  The app's color themes. Every screen reads the current one with
//  `@AppStorage(AppTheme.storageKey) private var theme: AppTheme = .ocean`,
//  so changing it in Settings updates all screens at once.
//

import SwiftUI
import UIKit

enum AppTheme: String, CaseIterable, Identifiable {
    case ocean, sunset, forest, lavender, midnight

    static let storageKey = "appTheme"

    var id: String { rawValue }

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

// MARK: - Shared screen header

/// Title on the left; Premium pill (optional) and the Settings gear on the right.
/// Used at the top of every tab so the gear is always in the same place.
struct ScreenHeader: View {
    let title: String
    var showsPremium: Bool = true

    @EnvironmentObject var subscriptionManager: SubscriptionManager
    @AppStorage(AppTheme.storageKey) private var theme: AppTheme = .ocean
    @State private var showSettings = false
    @State private var showPaywall = false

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

            if showsPremium && !subscriptionManager.isPremium {
                Button {
                    showPaywall = true
                } label: {
                    Text("Premium")
                        .font(.subheadline.bold())
                        .foregroundColor(theme.accent)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 7)
                        .background(Color.white)
                        .cornerRadius(20)
                }
            }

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
        .sheet(isPresented: $showPaywall) {
            PaywallView()
                .environmentObject(subscriptionManager)
        }
    }
}
