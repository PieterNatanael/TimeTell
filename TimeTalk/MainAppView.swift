//
//  MainAppView.swift
//  Time Tell
//
//  Created by Pieter Yoshua Natanael on 04/12/24.
//

import SwiftUI
import UIKit

struct MainAppView: View {
    @State private var selectedTab = 0
    /// Shared by the Notes tab and the TimeTell tab ("Save to Notes").
    @StateObject private var notes = WorryViewModel()
    @CurrentTheme private var theme
    @EnvironmentObject private var subscriptionManager: SubscriptionManager
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        TabView(selection: $selectedTab) {
            ContentView()
                .tabItem {
                    Image(systemName: "timer")
                    Text("TimeTell")
                }
                .tag(0)

            NotesView()
                .tabItem {
                    Image(systemName: "square.and.pencil")
                    Text("Notes")
                }
                .tag(1)

            IntervalTimerView()
                .tabItem {
                    Image(systemName: "bell.fill")
                    Text("Chime")
                }
                .tag(2)
        }
        .environmentObject(notes)
        .preferredColorScheme(theme.colorScheme)
        .onAppear {
            applyTabBarAppearance(for: theme)
        }
        .onChange(of: theme) { newTheme in
            applyTabBarAppearance(for: newTheme)
        }
        // Themes and clock faces fall back on their own; the app icon has
        // to be put back explicitly if support has ended.
        .onChange(of: scenePhase) { phase in
            if phase == .active { AppIconOption.resetIfLocked(isSupporter: subscriptionManager.isSupporter) }
        }
        .onChange(of: subscriptionManager.isSupporter) { supporter in
            AppIconOption.resetIfLocked(isSupporter: supporter)
        }
    }

    // MARK: - Tab Bar Styling

    private func applyTabBarAppearance(for theme: AppTheme) {
        let appearance = UITabBarAppearance()
        appearance.configureWithOpaqueBackground()

        // Gradient background: a light tint of the theme color at the top,
        // fading to the base color, continuing the screen's gradient.
        appearance.backgroundColor = UIColor.clear
        appearance.backgroundImage = makeGradientImage(for: theme)
        appearance.shadowColor = .clear   // remove the default hairline separator

        // Selected icon/label: the theme color
        let selected = theme.uiHighlight
        appearance.stackedLayoutAppearance.selected.iconColor = selected
        appearance.stackedLayoutAppearance.selected.titleTextAttributes = [.foregroundColor: selected]

        // Unselected: muted gray
        let gray = UIColor.systemGray
        appearance.stackedLayoutAppearance.normal.iconColor = gray
        appearance.stackedLayoutAppearance.normal.titleTextAttributes = [.foregroundColor: gray]

        // New tab bars pick this up from the appearance proxy; the one already
        // on screen has to be updated directly for a live theme change.
        UITabBar.appearance().standardAppearance = appearance
        for scene in UIApplication.shared.connectedScenes {
            guard let windowScene = scene as? UIWindowScene else { continue }
            for window in windowScene.windows {
                for bar in Self.tabBars(in: window) {
                    // SwiftUI gives each tab item its own copy of the appearance,
                    // so the items need the new one too, not just the bar.
                    bar.standardAppearance = appearance
                    bar.items?.forEach { $0.standardAppearance = appearance }
                    bar.tintColor = selected
                }
            }
        }
    }

    private static func tabBars(in view: UIView) -> [UITabBar] {
        if let bar = view as? UITabBar { return [bar] }
        return view.subviews.flatMap { tabBars(in: $0) }
    }

    /// Builds a UIImage with a vertical gradient matching the theme:
    /// theme tint (top of tab bar) → base color (bottom).
    private func makeGradientImage(for theme: AppTheme) -> UIImage {
        let width = UIScreen.main.bounds.width
        let height: CGFloat = 83   // standard tab bar height incl. safe area
        let size = CGSize(width: width, height: height)

        UIGraphicsBeginImageContextWithOptions(size, false, UIScreen.main.scale)
        defer { UIGraphicsEndImageContext() }

        guard let context = UIGraphicsGetCurrentContext() else {
            return UIImage()
        }

        let colors = [
            theme.uiHighlight.withAlphaComponent(0.18).cgColor,
            theme.uiTabBarBase.cgColor
        ] as CFArray

        guard let gradient = CGGradient(
            colorsSpace: CGColorSpaceCreateDeviceRGB(),
            colors: colors,
            locations: [0, 1]
        ) else { return UIImage() }

        context.drawLinearGradient(
            gradient,
            start: CGPoint(x: 0, y: 0),
            end: CGPoint(x: 0, y: height),
            options: []
        )

        return UIGraphicsGetImageFromCurrentImageContext() ?? UIImage()
    }
}

#Preview {
    MainAppView()
        .environmentObject(SubscriptionManager())
}
