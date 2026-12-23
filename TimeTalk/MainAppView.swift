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
    /// The tab switch steps aside while typing a note, so the Notes
    /// screen keeps its header and display on small phones.
    @State private var keyboardUp = false

    var body: some View {
        // All three screens stay alive, so a running timer keeps going while
        // another tab is open (as it did with TabView).
        ZStack {
            screen(0) { ContentView() }
            screen(1) { NotesView() }
            screen(2) { IntervalTimerView() }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            // The page switch from the ButtonStyle Camera page.
            if !keyboardUp {
            SlideSelector(selection: $selectedTab,
                          titles: ["TimeTell", String(localized: "Notes"), String(localized: "Chime")],
                          icons: ["timer", "square.and.pencil", "bell.fill"],
                          material: theme.material, height: 54, fontSize: 14,
                          accessibilityLabel: String(localized: "Tab"))
                .frame(maxWidth: 420)
                .padding(.horizontal, 18)
                .padding(.top, 4)
                .padding(.bottom, 10)   // phones without a home indicator (SE) need the gap
                .frame(maxWidth: .infinity)
                .background(theme.material.body.shaded(0.06).ignoresSafeArea(edges: .bottom))
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in
            keyboardUp = true
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in
            keyboardUp = false
        }
        .environmentObject(notes)
        // The device bodies are all dark materials.
        .preferredColorScheme(.dark)
        // Themes and clock faces fall back on their own; the app icon has
        // to be put back explicitly if support has ended.
        .onChange(of: scenePhase) { phase in
            if phase == .active { AppIconOption.resetIfLocked(isSupporter: subscriptionManager.isSupporter) }
        }
        .onChange(of: subscriptionManager.isSupporter) { supporter in
            AppIconOption.resetIfLocked(isSupporter: supporter)
        }
    }

    @ViewBuilder
    private func screen<V: View>(_ tag: Int, @ViewBuilder _ content: () -> V) -> some View {
        content()
            .opacity(selectedTab == tag ? 1 : 0)
            .allowsHitTesting(selectedTab == tag)
            .accessibilityHidden(selectedTab != tag)
    }
}

#Preview {
    MainAppView()
        .environmentObject(SubscriptionManager())
}
