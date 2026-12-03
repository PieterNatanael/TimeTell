//
//  MainAppView.swift
//  Time Tell
//
//  Created by Pieter Yoshua Natanael on 04/12/24.
//

import SwiftUI

struct MainAppView: View {
    @State private var selectedTab = 0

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
        .onAppear {
            applyTabBarAppearance()
        }
    }

    // MARK: - Tab Bar Styling

    private func applyTabBarAppearance() {
        let appearance = UITabBarAppearance()
        appearance.configureWithOpaqueBackground()

        // Gradient background: light blue at top → white at bottom,
        // continuing the app's blue-to-white gradient naturally.
        appearance.backgroundColor = UIColor.clear
        appearance.backgroundImage = makeGradientImage()
        appearance.shadowColor = .clear   // remove the default hairline separator

        // Selected icon/label: the app's blue
        let blue = UIColor(red: 0, green: 0.5898, blue: 1, alpha: 1)
        appearance.stackedLayoutAppearance.selected.iconColor = blue
        appearance.stackedLayoutAppearance.selected.titleTextAttributes = [.foregroundColor: blue]

        // Unselected: muted gray
        let gray = UIColor.systemGray
        appearance.stackedLayoutAppearance.normal.iconColor = gray
        appearance.stackedLayoutAppearance.normal.titleTextAttributes = [.foregroundColor: gray]

        UITabBar.appearance().standardAppearance = appearance
    }

    /// Builds a UIImage with a vertical gradient matching the app's palette:
    /// light blue (top of tab bar) → white (bottom).
    private func makeGradientImage() -> UIImage {
        let width = UIScreen.main.bounds.width
        let height: CGFloat = 83   // standard tab bar height incl. safe area
        let size = CGSize(width: width, height: height)

        UIGraphicsBeginImageContextWithOptions(size, false, UIScreen.main.scale)
        defer { UIGraphicsEndImageContext() }

        guard let context = UIGraphicsGetCurrentContext() else {
            return UIImage()
        }

        let blue = UIColor(red: 0, green: 0.5898, blue: 1, alpha: 1)
        let colors = [
            blue.withAlphaComponent(0.18).cgColor,
            UIColor.white.cgColor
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
