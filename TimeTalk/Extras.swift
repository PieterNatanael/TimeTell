//
//  Extras.swift
//  TimeTalk
//
//  Supporter extras besides the color themes: clock faces for both timers,
//  alternate app icons, the choice of voice and chime sounds (ChimeSound,
//  in IntervalTimerManager.swift). Like the themes, they
//  only change how the app looks or sounds, never what it does. "Classic",
//  the default icon and the phone's own English voice are free, and so is
//  the speaking speed (an accessibility setting).
//

import SwiftUI
import UIKit
import AVFoundation

// MARK: - Clock faces

enum ClockFace: String, CaseIterable, Identifiable {
    case classic, ticks, dots, bold, elegant

    static let storageKey = "clockFace"

    var id: String { rawValue }

    var name: String {
        switch self {
        case .classic: return String(localized: "Classic")
        case .ticks:   return String(localized: "Ticks")
        case .dots:    return String(localized: "Dots")
        case .bold:    return String(localized: "Bold")
        case .elegant: return String(localized: "Elegant")
        }
    }

    var requiresSupporter: Bool { self != .classic }

    /// Font for the big elapsed time.
    var digitFont: Font {
        switch self {
        case .classic: return .system(size: 80, weight: .thin, design: .rounded)
        case .ticks:   return .system(size: 66, weight: .light, design: .monospaced)
        case .dots:    return .system(size: 76, weight: .semibold, design: .rounded)
        case .bold:    return .system(size: 76, weight: .heavy, design: .rounded)
        case .elegant: return .system(size: 78, weight: .regular, design: .serif)
        }
    }
}

/// The clock face to draw: the one chosen in Settings, or Classic when it
/// is a Supporter extra and this person isn't a Supporter (anymore).
@propertyWrapper
struct CurrentClockFace: DynamicProperty {
    @AppStorage(ClockFace.storageKey) private var chosen: ClockFace = .classic
    @AppStorage(SubscriptionManager.supporterDefaultsKey) private var isSupporter = false

    init() {}

    var wrappedValue: ClockFace {
        chosen.requiresSupporter && !isSupporter ? .classic : chosen
    }
}

// MARK: - Display style

/// How the screen in the middle of each tab is drawn.
enum DisplayStyle: String, CaseIterable, Identifiable {
    case paper, glass, pixel, led, flip

    static let storageKey = "displayStyle"

    var id: String { rawValue }

    var name: String {
        switch self {
        case .glass: return String(localized: "Glass")
        case .pixel: return String(localized: "8-bit")
        case .led:   return String(localized: "LED")
        case .paper: return String(localized: "Paper")
        case .flip:  return String(localized: "Flip")
        }
    }

    var subtitle: String {
        switch self {
        case .glass: return String(localized: "Smooth and clear")
        case .pixel: return String(localized: "Pixel digits on a retro LCD")
        case .led:   return String(localized: "Glowing clock digits")
        case .paper: return String(localized: "Calm ink, easy in daylight")
        case .flip:  return String(localized: "Cards that flip each second")
        }
    }

    /// Paper is free and the default; every other display is a Supporter extra.
    var requiresSupporter: Bool { self != .paper }

    /// Corner radius of the screen.
    var screenRadius: CGFloat {
        switch self {
        case .glass: return 18
        case .pixel: return 8
        case .led:   return 14
        case .paper: return 10
        case .flip:  return 12
        }
    }

    /// The one color of text and marks on this screen: white on the dark
    /// ones, ink on Paper. Screens never take a color from the theme, so
    /// emphasis is done with brightness and shape.
    var ink: Color { self == .paper ? .hex(0x232323) : .white }
}

/// The display style to draw: the one chosen in Settings, or Paper when it
/// is a Supporter extra and this person isn't a Supporter (anymore).
@propertyWrapper
struct CurrentDisplayStyle: DynamicProperty {
    @AppStorage(DisplayStyle.storageKey) private var chosen: DisplayStyle = .paper
    @AppStorage(SubscriptionManager.supporterDefaultsKey) private var isSupporter = false

    init() {}

    var wrappedValue: DisplayStyle {
        chosen.requiresSupporter && !isSupporter ? .paper : chosen
    }
}

/// The ring and the time in the middle of the TimeTell tab.
/// `progress` (0…1) fills toward the next announcement.
struct ClockFaceView: View {
    let face: ClockFace
    let progress: Double
    let time: String
    let caption: String
    var size: CGFloat = 280
    /// Paused: the digits fade so the state is clear without a label.
    var dimmed = false
    /// A rest part (Work & Rest): the ring is drawn fainter.
    var resting = false
    /// Which display it is drawn on.
    var style: DisplayStyle = .glass

    var body: some View {
        switch style {
        case .glass: glassBody
        case .pixel: pixelBody
        case .led:   ledBody
        case .paper: glassBody
        case .flip:  flipBody
        }
    }

    private var flipBody: some View {
        VStack(spacing: size * 0.07) {
            // The display is wider than the clock square, so the cards may use a bit more.
            FlipText(time, cardWidth: size * 0.26, maxWidth: size * 1.12, dimmed: dimmed)
            FlipProgress(face: face, progress: progress, width: size * 0.8)
                .opacity(resting ? 0.6 : 1)
            if !caption.isEmpty {
                Text(caption)
                    .font(.subheadline)
                    .foregroundColor(.white.opacity(dimmed ? 0.8 : 0.55))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .frame(maxWidth: size * 0.8)
            }
        }
        .frame(width: size, height: size)
        .animation(.easeInOut(duration: 0.2), value: dimmed)
    }

    /// Text and track color, and the lit part of the ring, on this screen.
    private var ink: Color { style.ink }
    private var lit: Color { ink.opacity(resting ? 0.6 : 1) }

    private var ledBody: some View {
        ZStack {
            LedRing(face: face, progress: progress, size: size, tint: lit)
            VStack(spacing: size * 0.05) {
                SegmentText(time, digitHeight: size * 0.22, maxWidth: size * 0.64,
                            color: ink.opacity(dimmed ? 0.45 : 1))
                if !caption.isEmpty {
                    LedText(caption, size: max(10, size * 0.045), color: ink.opacity(dimmed ? 0.8 : 0.6))
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                        .frame(maxWidth: size * 0.66)
                }
            }
        }
        .frame(width: size, height: size)
        .animation(.easeInOut(duration: 0.2), value: dimmed)
    }

    private var pixelBody: some View {
        ZStack {
            PixelRing(face: face, progress: progress, size: size, tint: lit)
            VStack(spacing: size * 0.05) {
                PixelText(time, pixel: 9, maxWidth: size * 0.6,
                          color: .white.opacity(dimmed ? 0.5 : 1))
                if !caption.isEmpty {
                    PixelText(caption.pixelLines, pixel: 2, maxWidth: size * 0.62,
                              color: .white.opacity(dimmed ? 0.8 : 0.55))
                }
            }
        }
        .frame(width: size, height: size)
        .animation(.easeInOut(duration: 0.2), value: dimmed)
    }

    private var glassBody: some View {
        ZStack {
            ring
            VStack(spacing: 8) {
                Text(time)
                    .font(face.digitFont)
                    .foregroundColor(ink.opacity(dimmed ? 0.5 : 1))
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .frame(maxWidth: size * 0.82)
                Text(caption)
                    .font(.subheadline)
                    .foregroundColor(ink.opacity(dimmed ? 0.8 : 0.55))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .frame(maxWidth: size * 0.72)
            }
        }
        .frame(width: size, height: size)
        .animation(.easeInOut(duration: 0.2), value: dimmed)
    }

    @ViewBuilder
    private var ring: some View {
        switch face {
        case .classic:
            arc(track: 25, trackOpacity: 0.15, line: 8)
        case .bold:
            arc(track: 26, trackOpacity: 0.2, line: 26)
        case .elegant:
            arc(track: 1.5, trackOpacity: 0.35, line: 4)
        case .ticks:
            marks(count: 60) { index, filled in
                Capsule()
                    .fill(filled ? lit.opacity(0.95) : ink.opacity(0.22))
                    .frame(width: index % 5 == 0 ? 4 : 2.5, height: index % 5 == 0 ? 22 : 13)
            }
        case .dots:
            marks(count: 30) { _, filled in
                Circle()
                    .fill(filled ? lit.opacity(0.95) : ink.opacity(0.2))
                    .frame(width: 11, height: 11)
            }
        }
    }

    private func arc(track: CGFloat, trackOpacity: Double, line: CGFloat) -> some View {
        ZStack {
            Circle()
                .stroke(ink.opacity(style == .paper ? trackOpacity * 0.7 : trackOpacity), lineWidth: track)
            Circle()
                .trim(from: 0, to: progress)
                .stroke(lit.opacity(0.92), style: StrokeStyle(lineWidth: line, lineCap: .round))
                // A soft glow on the dark screens; ink doesn't glow.
                .shadow(color: lit.opacity(style == .paper ? 0 : 0.35), radius: 6)
                .rotationEffect(.degrees(-90))
                .animation(.easeInOut(duration: 0.4), value: progress)
        }
    }

    /// Marks evenly around the circle; the first `progress` share are lit.
    private func marks<Mark: View>(count: Int,
                                   @ViewBuilder mark: @escaping (Int, Bool) -> Mark) -> some View {
        let lit = Int((progress * Double(count)).rounded(.down))
        return ZStack {
            ForEach(0..<count, id: \.self) { index in
                mark(index, index < lit)
                    .offset(y: -size / 2 + 12)
                    .rotationEffect(.degrees(Double(index) / Double(count) * 360))
            }
        }
        .animation(.easeInOut(duration: 0.3), value: lit)
    }
}

// MARK: - App icons

enum AppIconOption: String, CaseIterable, Identifiable {
    case standard = "Default"
    case sunset   = "Sunset"
    case forest   = "Forest"
    case lavender = "Lavender"
    case midnight = "Midnight"

    var id: String { rawValue }
    var name: String {
        switch self {
        case .standard: return String(localized: "Default")
        case .sunset:   return String(localized: "Sunset")
        case .forest:   return String(localized: "Forest")
        case .lavender: return String(localized: "Lavender")
        case .midnight: return String(localized: "Midnight")
        }
    }
    var requiresSupporter: Bool { self != .standard }

    /// Name in the asset catalog (nil = the primary icon).
    var iconName: String? { self == .standard ? nil : "AppIcon-\(rawValue)" }
    var previewName: String { "IconPreview-\(rawValue)" }

    static var current: AppIconOption {
        let name = UIApplication.shared.alternateIconName
        return allCases.first { $0.iconName == name } ?? .standard
    }

    /// If support has ended, put the default icon back. iOS ignores icon
    /// changes while the app isn't active (e.g. behind the App Store sign-in
    /// prompt at launch), so MainAppView calls this again whenever it becomes
    /// active and whenever Supporter status changes.
    @MainActor
    static func resetIfLocked(isSupporter: Bool) {
        guard !isSupporter,
              UIApplication.shared.applicationState == .active,
              UIApplication.shared.supportsAlternateIcons,
              UIApplication.shared.alternateIconName != nil else { return }
        UIApplication.shared.setAlternateIconName(nil)
    }
}

// MARK: - Voice

/// How fast the time is spoken. Free for everyone: it's an accessibility setting.
enum SpeechSpeed: String, CaseIterable, Identifiable {
    case slower, normal, faster

    static let storageKey = "TimeTell.speechSpeed"

    var id: String { rawValue }

    var name: String {
        switch self {
        case .slower: return String(localized: "Slower")
        case .normal: return String(localized: "Normal")
        case .faster: return String(localized: "Faster")
        }
    }

    /// Icon on the speed cap.
    var symbol: String {
        switch self {
        case .slower: return "tortoise.fill"
        case .normal: return "speaker.wave.2.fill"
        case .faster: return "hare.fill"
        }
    }

    /// Label under the icon on the speed cap.
    var shortName: String {
        switch self {
        case .slower: return String(localized: "SLOW")
        case .normal: return String(localized: "NORMAL")
        case .faster: return String(localized: "FAST")
        }
    }

    var rate: Float {
        switch self {
        case .slower: return AVSpeechUtteranceDefaultSpeechRate * 0.8
        case .normal: return AVSpeechUtteranceDefaultSpeechRate
        case .faster: return AVSpeechUtteranceDefaultSpeechRate * 1.15
        }
    }
}

/// Which voice speaks the time. The phone's own English voice is free;
/// choosing another English voice on the phone is a Supporter extra.
/// Apps can't ship voices, so the choice is whatever this iPhone has.
enum SpeechVoice {
    /// Identifier of the chosen voice; "" means the default.
    static let storageKey = "TimeTell.voiceID"
    static var sampleText: String { TimerManager.spokenPhrase(for: 90) ?? "" }

    /// The phrases are in the app's language, so use a voice of that language:
    /// the phone's own variant (en-GB, es-MX, …) if it is set to it.
    /// Without this a German phone would read English with a German voice.
    static let defaultVoice: AVSpeechSynthesisVoice? = {
        let code = voiceCode(for: AppLanguage.code, phone: AVSpeechSynthesisVoice.currentLanguageCode())
        return AVSpeechSynthesisVoice(language: code) ?? AVSpeechSynthesisVoice(language: "en-US")
    }()

    static func voiceCode(for language: String, phone: String) -> String {
        let usual = ["en": "en-US", "id": "id-ID", "es": "es-ES", "de": "de-DE", "fr": "fr-FR", "it": "it-IT",
                     "nl": "nl-NL", "pt": "pt-BR", "ja": "ja-JP", "ko": "ko-KR", "zh": "zh-CN"]
        let base = AppLanguage.base(of: language)
        // A Chinese phone may be set to Cantonese; the text is Mandarin.
        if base != "zh", AppLanguage.base(of: phone) == base { return phone }
        return usual[base] ?? "en-US"
    }

    /// Whether a voice can read the app's phrases.
    static func speaks(_ voiceLanguage: String, language: String = AppLanguage.code) -> Bool {
        let base = AppLanguage.base(of: language)
        if base == "zh" { return ["zh-CN", "zh-TW"].contains(voiceLanguage) }
        return AppLanguage.base(of: voiceLanguage) == base
    }

    /// Voices in the app's language to offer, without joke voices (Bells, Bubbles, …),
    /// the robotic Eloquence set or the user's Personal Voice.
    static func choices() -> [AVSpeechSynthesisVoice] {
        AVSpeechSynthesisVoice.speechVoices()
            .filter { voice in
                guard speaks(voice.language) else { return false }
                if #available(iOS 17, *),
                   voice.voiceTraits.contains(.isNoveltyVoice) || voice.voiceTraits.contains(.isPersonalVoice) {
                    return false
                }
                let id = voice.identifier
                return !id.contains("speech.synthesis.voice") && !id.contains("eloquence")
            }
            .sorted { ($0.name, $0.language, $0.quality.rawValue) < ($1.name, $1.language, $1.quality.rawValue) }
    }

    /// The chosen voice, or nil for the default: nothing chosen, not a
    /// Supporter (anymore), or the voice was deleted from the phone.
    static func chosen(id: String, isSupporter: Bool) -> AVSpeechSynthesisVoice? {
        guard isSupporter, !id.isEmpty, let voice = AVSpeechSynthesisVoice(identifier: id),
              speaks(voice.language) else { return nil }
        return voice
    }

    /// The utterance for a phrase, with the saved speed and voice.
    static func utterance(_ text: String,
                          voice: AVSpeechSynthesisVoice? = nil,
                          defaults: UserDefaults = .standard) -> AVSpeechUtterance {
        let utterance = AVSpeechUtterance(string: text)
        let saved = chosen(id: defaults.string(forKey: storageKey) ?? "",
                           isSupporter: defaults.bool(forKey: SubscriptionManager.supporterDefaultsKey))
        utterance.voice = voice ?? saved ?? defaultVoice
        let speed = SpeechSpeed(rawValue: defaults.string(forKey: SpeechSpeed.storageKey) ?? "") ?? .normal
        utterance.rate = speed.rate
        return utterance
    }

    /// "United Kingdom · Enhanced"
    static func details(for voice: AVSpeechSynthesisVoice) -> String {
        let shown = Locale(identifier: AppLanguage.code)
        let region = voice.language.split(separator: "-").dropFirst().first.map(String.init)
        var parts = [region.flatMap { shown.localizedString(forRegionCode: $0) } ?? voice.language]
        switch voice.quality {
        case .enhanced: parts.append(String(localized: "Enhanced"))
        case .premium:  parts.append(String(localized: "Premium"))
        default: break
        }
        return parts.joined(separator: " · ")
    }

    // Samples in Settings use their own synthesizer, so they never cut off the timer.
    private static let sampleSynthesizer = AVSpeechSynthesizer()

    static func playSample(voice: AVSpeechSynthesisVoice? = nil) {
        sampleSynthesizer.stopSpeaking(at: .immediate)
        sampleSynthesizer.speak(utterance(sampleText, voice: voice))
    }

    static func stopSample() {
        sampleSynthesizer.stopSpeaking(at: .immediate)
    }
}

// MARK: - Pickers (shown from Settings)

/// Grid of clock faces, each drawn for real at a small size.
struct ClockFacePickerView: View {
    @EnvironmentObject var subscriptionManager: SubscriptionManager
    @AppStorage(ClockFace.storageKey) private var chosen: ClockFace = .classic
    @CurrentClockFace private var face
    @CurrentTheme private var theme
    @CurrentDisplayStyle private var displayStyle
    @State private var showSupport = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("How the timer looks on the TimeTell and Chime tabs. Extra faces are a Supporter extra.")
                    .font(.subheadline)
                    .foregroundColor(.secondary)

                LazyVGrid(columns: [GridItem(.flexible(), spacing: 14), GridItem(.flexible())], spacing: 18) {
                    ForEach(ClockFace.allCases) { option in
                        let locked = option.requiresSupporter && !subscriptionManager.isSupporter
                        Button {
                            if locked { showSupport = true } else { chosen = option }
                        } label: {
                            VStack(spacing: 8) {
                                ClockFaceView(face: option, progress: 0.6, time: "12:30",
                                              caption: "", size: 280, style: displayStyle)
                                    .scaleEffect(0.46)   // ring strokes reach past 280 pt
                                    .frame(width: 150, height: 150)
                                    .background { DisplayScreenBackground(style: displayStyle) }
                                    .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 20, style: .continuous)
                                            .stroke(face == option ? theme.highlight : Color.clear, lineWidth: 3)
                                            .padding(-4)
                                    )
                                    .overlay(alignment: .topTrailing) { if locked { LockBadge() } }
                                Text(option.name)
                                    .font(.subheadline.bold())
                                    .foregroundColor(.primary)
                                Text(locked ? "Supporter extra" : " ")
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                            }
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(locked ? String(localized: "\(option.name) clock face, Supporter extra")
                                                  : String(localized: "\(option.name) clock face"))
                        .accessibilityAddTraits(face == option ? .isSelected : [])
                    }
                }
            }
            .padding()
        }
        .background(Color(UIColor.systemGroupedBackground))
        .navigationTitle("Clock face")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showSupport) {
            SupportView().environmentObject(subscriptionManager)
        }
    }
}

struct AppIconPickerView: View {
    @EnvironmentObject var subscriptionManager: SubscriptionManager
    @CurrentTheme private var theme
    @State private var selected = AppIconOption.current
    @State private var showSupport = false
    @State private var errorMessage: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("The icon on your Home Screen. Extra icons are a Supporter extra.")
                    .font(.subheadline)
                    .foregroundColor(.secondary)

                LazyVGrid(columns: [GridItem(.adaptive(minimum: 96), spacing: 16)], spacing: 18) {
                    ForEach(AppIconOption.allCases) { option in
                        let locked = option.requiresSupporter && !subscriptionManager.isSupporter
                        Button { choose(option, locked: locked) } label: {
                            VStack(spacing: 8) {
                                Image(option.previewName)
                                    .resizable()
                                    .frame(width: 72, height: 72)
                                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                                            .stroke(selected == option ? theme.highlight : Color.clear, lineWidth: 3)
                                            .padding(-4)
                                    )
                                    .overlay(alignment: .topTrailing) { if locked { LockBadge() } }
                                Text(option.name)
                                    .font(.caption.bold())
                                    .foregroundColor(.primary)
                            }
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(locked ? String(localized: "\(option.name) icon, Supporter extra")
                                                  : String(localized: "\(option.name) icon"))
                        .accessibilityAddTraits(selected == option ? .isSelected : [])
                    }
                }
                .padding(.top, 6)

                if let errorMessage {
                    Text(errorMessage)
                        .font(.footnote)
                        .foregroundColor(.secondary)
                }
            }
            .padding()
        }
        .background(Color(UIColor.systemGroupedBackground))
        .navigationTitle("App icon")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showSupport) {
            SupportView().environmentObject(subscriptionManager)
        }
    }

    private func choose(_ option: AppIconOption, locked: Bool) {
        guard !locked else { showSupport = true; return }
        guard UIApplication.shared.supportsAlternateIcons else {
            errorMessage = "This iPhone doesn't support changing the app icon."
            return
        }
        UIApplication.shared.setAlternateIconName(option.iconName) { error in
            DispatchQueue.main.async {
                if let error {
                    errorMessage = "Couldn't change the icon: \(error.localizedDescription)"
                } else {
                    selected = option
                }
            }
        }
    }
}

/// The phone's English voices, each with a sample button. Anyone can play
/// the samples; choosing one is a Supporter extra.
struct VoicePickerView: View {
    @EnvironmentObject var subscriptionManager: SubscriptionManager
    @AppStorage(SpeechVoice.storageKey) private var voiceID = ""
    @CurrentTheme private var theme
    @State private var voices = SpeechVoice.choices()
    @State private var showSupport = false

    private var selectedID: String {
        SpeechVoice.chosen(id: voiceID, isSupporter: subscriptionManager.isSupporter)?.identifier ?? ""
    }

    var body: some View {
        List {
            Section {
                row(title: String(localized: "Default"), details: String(localized: "Your iPhone's English voice"),
                    voice: nil, locked: false)
            }

            Section {
                ForEach(voices, id: \.identifier) { voice in
                    row(title: voice.name, details: SpeechVoice.details(for: voice),
                        voice: voice, locked: !subscriptionManager.isSupporter)
                }
            } header: {
                Text("English voices on this iPhone")
            } footer: {
                Text(String(localized: "For more natural voices, download Enhanced or Premium English voices in the Settings app under Accessibility → Spoken Content → Voices. They show up here.")
                     + (subscriptionManager.isSupporter ? "" : "\n\n" + String(localized: "Anyone can play the samples. Choosing a voice is a Supporter extra.")))
            }
        }
        .navigationTitle("Voice")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showSupport) {
            SupportView().environmentObject(subscriptionManager)
        }
        // Voices downloaded in the Settings app appear when coming back.
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.willEnterForegroundNotification)) { _ in
            voices = SpeechVoice.choices()
        }
        .onDisappear { SpeechVoice.stopSample() }
    }

    private func row(title: String, details: String, voice: AVSpeechSynthesisVoice?, locked: Bool) -> some View {
        let id = voice?.identifier ?? ""
        return HStack(spacing: 12) {
            Button {
                SpeechVoice.playSample(voice: voice ?? SpeechVoice.defaultVoice)
            } label: {
                Image(systemName: "play.circle.fill")
                    .font(.title2)
                    .foregroundColor(theme.highlight)
            }
            .buttonStyle(.borderless)
            .accessibilityLabel("Play \(title) sample")

            Button {
                if locked { showSupport = true } else { voiceID = id }
            } label: {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(title)
                            .foregroundColor(.primary)
                        Text(locked ? String(localized: "\(details) · Supporter extra") : details)
                            .font(.caption)
                            .foregroundColor(.secondary)
                            .multilineTextAlignment(.leading)
                    }
                    Spacer()
                    if locked {
                        Image(systemName: "lock.fill")
                            .foregroundColor(.secondary)
                    } else if id == selectedID {
                        Image(systemName: "checkmark")
                            .font(.body.bold())
                            .foregroundColor(theme.highlight)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.borderless)
            .accessibilityAddTraits(id == selectedID ? .isSelected : [])
            .accessibilityHint(locked ? "Supporter extra. Opens Support TimeTell." : "")
        }
    }
}

/// The chime sounds, each with a play button. Anyone can play them;
/// choosing one other than the bell is a Supporter extra.
struct ChimeSoundPickerView: View {
    @EnvironmentObject var subscriptionManager: SubscriptionManager
    @AppStorage(ChimeSound.storageKey) private var chosenID = ChimeSound.bell.rawValue
    @CurrentTheme private var theme
    @State private var showSupport = false

    private var selected: ChimeSound {
        _ = chosenID   // redraw when it changes
        return ChimeSound.current()
    }

    var body: some View {
        List {
            Section {
                ForEach(ChimeSound.allCases) { sound in
                    row(sound, locked: sound.requiresSupporter && !subscriptionManager.isSupporter)
                }
            } footer: {
                Text(String(localized: "The sound the Chime tab plays at the end of each interval.")
                     + (subscriptionManager.isSupporter ? "" : "\n\n" + String(localized: "Anyone can play the sounds. Choosing one other than the bell is a Supporter extra.")))
            }
        }
        .navigationTitle("Chime sound")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showSupport) {
            SupportView().environmentObject(subscriptionManager)
        }
        .onDisappear { ChimePreview.stop() }
    }

    private func row(_ sound: ChimeSound, locked: Bool) -> some View {
        HStack(spacing: 12) {
            Button {
                ChimePreview.play(sound)
            } label: {
                Image(systemName: "play.circle.fill")
                    .font(.title2)
                    .foregroundColor(theme.highlight)
            }
            .buttonStyle(.borderless)
            .accessibilityLabel("Play \(sound.name)")

            Button {
                if locked {
                    showSupport = true
                } else {
                    chosenID = sound.rawValue
                    ChimePreview.play(sound)
                }
            } label: {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(sound.name)
                            .foregroundColor(.primary)
                        Text(locked ? String(localized: "\(sound.details) · Supporter extra") : sound.details)
                            .font(.caption)
                            .foregroundColor(.secondary)
                            .multilineTextAlignment(.leading)
                    }
                    Spacer()
                    if locked {
                        Image(systemName: "lock.fill")
                            .foregroundColor(.secondary)
                    } else if sound == selected {
                        Image(systemName: "checkmark")
                            .font(.body.bold())
                            .foregroundColor(theme.highlight)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.borderless)
            .accessibilityAddTraits(sound == selected ? .isSelected : [])
            .accessibilityHint(locked ? "Supporter extra. Opens Support TimeTell." : "")
        }
    }
}

/// Small lock in the corner of a locked preview.
/// Every display style, each shown as a small working display.
struct DisplayStylePickerView: View {
    @EnvironmentObject var subscriptionManager: SubscriptionManager
    @AppStorage(DisplayStyle.storageKey) private var chosen: DisplayStyle = .paper
    @CurrentDisplayStyle private var current
    @CurrentClockFace private var face
    @CurrentTheme private var theme
    @State private var showSupport = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("How the screen in the middle of each tab looks. Paper is free; every other style is a Supporter extra.")
                    .font(.subheadline)
                    .foregroundColor(.secondary)

                LazyVGrid(columns: [GridItem(.flexible(), spacing: 14), GridItem(.flexible())], spacing: 18) {
                    ForEach(DisplayStyle.allCases) { option in
                        let locked = option.requiresSupporter && !subscriptionManager.isSupporter
                        Button {
                            if locked { showSupport = true } else { chosen = option }
                        } label: {
                            VStack(spacing: 8) {
                                preview(option)
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 20, style: .continuous)
                                            .stroke(current == option ? theme.highlight : Color.clear, lineWidth: 3)
                                            .padding(-4)
                                    )
                                    .overlay(alignment: .topTrailing) { if locked { LockBadge() } }
                                Text(option.name)
                                    .font(.subheadline.bold())
                                    .foregroundColor(.primary)
                                Text(locked ? String(localized: "Supporter extra") : option.subtitle)
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                                    .multilineTextAlignment(.center)
                            }
                            .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(String(localized: "\(option.name) display, \(locked ? String(localized: "Supporter extra") : option.subtitle)"))
                        .accessibilityAddTraits(current == option ? .isSelected : [])
                    }
                }
            }
            .padding()
        }
        .background(Color(UIColor.systemGroupedBackground))
        .navigationTitle("Display")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showSupport) {
            SupportView().environmentObject(subscriptionManager)
        }
    }

    /// The display as it looks on the TimeTell tab, scaled down.
    private func preview(_ option: DisplayStyle) -> some View {
        let m = theme.material
        return ClockFaceView(face: face, progress: 0.6, time: "12:30", caption: String(localized: "speaks every \(TimerManager.intervalLabel(30))"),
                             size: 280, style: option)
            .scaleEffect(0.5)
            .frame(width: 156, height: 176)
            .background { DisplayScreenBackground(style: option) }
            .clipShape(RoundedRectangle(cornerRadius: option.screenRadius * 0.75, style: .continuous))
            .padding(5)
            .background(m.body.gradient, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .accessibilityHidden(true)
    }
}

private struct LockBadge: View {
    var body: some View {
        Image(systemName: "lock.fill")
            .font(.caption2.bold())
            .foregroundColor(.white)
            .padding(5)
            .background(Color.black.opacity(0.6))
            .clipShape(Circle())
            .offset(x: 6, y: -6)
    }
}
