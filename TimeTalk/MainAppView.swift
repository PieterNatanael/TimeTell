//
//  MainAppView.swift
//  Time Tell
//
//  Created by Pieter Yoshua Natanael on 04/12/24.
//

import SwiftUI
import UIKit

struct MainAppView: View {
    /// Which tab is showing. Shared, so Siri and Shortcuts can bring the
    /// timer they start to the front.
    @ObservedObject private var router = AppRouter.shared
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    /// Shared by the Notes tab and the TimeTell tab ("Save to Notes").
    @StateObject private var notes = WorryViewModel()
    @CurrentTheme private var theme
    @EnvironmentObject private var subscriptionManager: SubscriptionManager
    @Environment(\.scenePhase) private var scenePhase
    /// The tab switch steps aside while typing a note, so the Notes
    /// screen keeps its header and display on small phones.
    @State private var keyboardUp = false

    /// The window's size without the keyboard, so the layout and its scale
    /// stay put while typing.
    @State private var fullSize = CGSize.zero

    private var selectedTab: Int { router.tab }

    private func settled(_ size: CGSize) -> CGSize {
        keyboardUp && fullSize.width == size.width && fullSize.height >= size.height ? fullSize : size
    }

    var body: some View {
        GeometryReader { room in
            let base = settled(room.size)
            let sideways = DeviceLayout.sideways(base, compactHeight: verticalSizeClass == .compact)
            let scale = DeviceLayout.scale(for: base, sideways: sideways)
            // On an iPad or an unfolded iPhone the same device is drawn
            // larger, so it fills the window.
            // Side by side there is no height to give the keyboard: it
            // slides over the lower half and the note field moves up out
            // of its way (see DeviceScreen).
            let fit = sideways ? base : room.size
            device(sideways: sideways)
                .frame(width: fit.width / scale, height: fit.height / scale)
                .scaleEffect(scale, anchor: .topLeading)
                .frame(width: room.size.width, height: room.size.height, alignment: .topLeading)
                .onAppear { fullSize = room.size }
                .onChange(of: room.size) { size in
                    if !keyboardUp { fullSize = size }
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

    private func device(sideways: Bool) -> some View {
        // All three screens stay alive, so a running timer keeps going while
        // another tab is open (as it did with TabView).
        ZStack {
            screen(0) { ContentView() }
            screen(1) { NotesView() }
            screen(2) { IntervalTimerView() }
        }
        .environment(\.keyboardShowing, keyboardUp)
        .environment(\.sideways, sideways)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if !keyboardUp && !sideways {
                tabSwitch
                    .frame(maxWidth: 420)
                    .padding(.horizontal, 18)
                    .padding(.top, 4)
                    .padding(.bottom, 10)   // phones without a home indicator (SE) need the gap
                    .frame(maxWidth: .infinity)
                    .background(theme.material.body.shaded(0.06).ignoresSafeArea(edges: .bottom))
            }
        }
        // On its side the switch sits under the controls column, so the
        // display keeps the full height (see DeviceScreen).
        .overlay(alignment: .bottomTrailing) {
            if !keyboardUp && sideways {
                tabSwitch
                    .frame(width: DeviceLayout.sideWidth)
                    .padding(.trailing, 18)
                    .padding(.bottom, 6)
            }
        }
    }

    /// The page switch from the ButtonStyle Camera page.
    private var tabSwitch: some View {
        SlideSelector(selection: $router.tab,
                      titles: ["TimeTell", String(localized: "Notes"), String(localized: "Chime")],
                      icons: ["timer", "square.and.pencil", "bell.fill"],
                      material: theme.material, height: 54, fontSize: 14,
                      accessibilityLabel: String(localized: "Tab"))
    }

    @ViewBuilder
    private func screen<V: View>(_ tag: Int, @ViewBuilder _ content: () -> V) -> some View {
        content()
            // Each screen takes the room there is, no more. Otherwise a
            // hidden screen that can't get any smaller (the timers, with
            // the keyboard up in landscape) pushes the one showing
            // off the edge.
            .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity)
            .opacity(selectedTab == tag ? 1 : 0)
            .allowsHitTesting(selectedTab == tag)
            .accessibilityHidden(selectedTab != tag)
    }
}

/// Which tab is showing.
final class AppRouter: ObservableObject {
    static let shared = AppRouter()
    static let timeTell = 0, notes = 1, chime = 2

    @Published var tab = AppRouter.timeTell
    /// Siri or a shortcut asked for the chime. The Chime screen starts it
    /// and clears this; it waits here if the screen isn't up yet.
    @Published var chimeStartRequested = false
}

#Preview {
    MainAppView()
        .environmentObject(SubscriptionManager())
}
