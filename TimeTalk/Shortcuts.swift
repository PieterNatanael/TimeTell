//
//  Shortcuts.swift
//  TimeTalk
//
//  TimeTell for Siri and the Shortcuts app: start a talking stopwatch,
//  countdown or clock, start the chime, or stop whatever is running,
//  without touching the screen.
//
//  The names here are a contract. People's saved shortcuts remember the
//  type names of the actions and the raw values of the modes, and Siri
//  remembers the phrases: add new ones, never rename or remove these.
//

import AppIntents

// MARK: - Mode

/// The three ways TimeTell tells time, as Siri and Shortcuts see them.
enum TimeTellModeOption: String, AppEnum {
    case stopwatch = "stopwatch"
    case countdown = "countdown"
    case clock = "clock"

    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Mode"

    static var caseDisplayRepresentations: [TimeTellModeOption: DisplayRepresentation] = [
        .stopwatch: "Stopwatch",
        .countdown: "Countdown",
        .clock: "Clock",
    ]

    var mode: TimeTellMode {
        switch self {
        case .stopwatch: return .stopwatch
        case .countdown: return .countdown
        case .clock:     return .clock
        }
    }
}

// MARK: - Actions

/// "Start a countdown in Time Tell". It opens the app, because iOS only
/// lets an app start playing sound while it is in front.
struct StartTimeTellIntent: AppIntent {
    static var title: LocalizedStringResource = "Start TimeTell"
    static var description = IntentDescription("Starts telling the time out loud: as a stopwatch, a countdown or a clock.")
    static var openAppWhenRun = true

    @Parameter(title: "Mode", description: "Leave empty to use the mode TimeTell is on.")
    var mode: TimeTellModeOption?

    @Parameter(title: "Minutes", description: "Length of a countdown. Leave empty to use the time set in TimeTell.",
               inclusiveRange: (1, 180))
    var minutes: Int?

    static var parameterSummary: some ParameterSummary {
        Summary("Start \(\.$mode)") {
            \.$minutes
        }
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        AppRouter.shared.tab = AppRouter.timeTell
        TimerManager.shared.startFresh(mode: mode?.mode, countdownSeconds: minutes.map { $0 * 60 })
        return .result()
    }
}

/// "Start the chime in Time Tell": the Chime tab's timer, with the
/// interval and rounds set there.
struct StartChimeIntent: AppIntent {
    static var title: LocalizedStringResource = "Start Chime"
    static var description = IntentDescription("Starts the Chime timer with the interval and rounds set on the Chime tab.")
    static var openAppWhenRun = true

    @MainActor
    func perform() async throws -> some IntentResult {
        AppRouter.shared.tab = AppRouter.chime
        // The Chime screen starts it, as its own Start button would.
        AppRouter.shared.chimeStartRequested = true
        return .result()
    }
}

/// "Stop Time Tell": ends the TimeTell session and the Chime session.
/// Stopping needs no screen, so the app stays where it is.
struct StopTimeTellIntent: AppIntent {
    static var title: LocalizedStringResource = "Stop TimeTell"
    static var description = IntentDescription("Stops the TimeTell timer and the Chime timer.")

    @MainActor
    func perform() async throws -> some IntentResult {
        TimerManager.shared.resetTimer()
        IntervalTimerManager.shared.stop()
        return .result()
    }
}

// MARK: - Siri phrases

/// What people can say to Siri right after installing, with nothing to
/// set up. The translations are in AppShortcuts.xcstrings.
@available(iOS 16.4, *)
struct TimeTellShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: StartTimeTellIntent(),
                    phrases: [
                        "Start the timer in \(.applicationName)",
                        "Start \(\.$mode) in \(.applicationName)",
                        "Start a \(\.$mode) in \(.applicationName)",
                    ],
                    shortTitle: "Start TimeTell",
                    systemImageName: "timer")
        AppShortcut(intent: StartChimeIntent(),
                    phrases: [
                        "Start the chime in \(.applicationName)",
                        "Start \(.applicationName) chime",
                    ],
                    shortTitle: "Start Chime",
                    systemImageName: "bell.fill")
        AppShortcut(intent: StopTimeTellIntent(),
                    phrases: [
                        "Stop \(.applicationName)",
                        "Stop the timer in \(.applicationName)",
                    ],
                    shortTitle: "Stop TimeTell",
                    systemImageName: "stop.fill")
    }
}
