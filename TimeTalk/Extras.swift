//
//  Extras.swift
//  TimeTalk
//
//  Supporter extras besides the color themes: clock faces for the TimeTell
//  tab and alternate app icons. Like the themes, they only change how the
//  app looks, never what it does. "Classic" and the default icon are free.
//

import SwiftUI
import UIKit

// MARK: - Clock faces

enum ClockFace: String, CaseIterable, Identifiable {
    case classic, ticks, dots, bold, elegant

    static let storageKey = "clockFace"

    var id: String { rawValue }

    var name: String {
        switch self {
        case .classic: return "Classic"
        case .ticks:   return "Ticks"
        case .dots:    return "Dots"
        case .bold:    return "Bold"
        case .elegant: return "Elegant"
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

/// The ring and the time in the middle of the TimeTell tab.
/// `progress` (0…1) fills toward the next announcement.
struct ClockFaceView: View {
    let face: ClockFace
    let progress: Double
    let time: String
    let caption: String
    var size: CGFloat = 280

    var body: some View {
        ZStack {
            ring
            VStack(spacing: 8) {
                Text(time)
                    .font(face.digitFont)
                    .foregroundColor(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .frame(maxWidth: size * 0.82)
                Text(caption)
                    .font(.subheadline)
                    .foregroundColor(.white.opacity(0.5))
            }
        }
        .frame(width: size, height: size)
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
                    .fill(Color.white.opacity(filled ? 0.95 : 0.25))
                    .frame(width: index % 5 == 0 ? 4 : 2.5, height: index % 5 == 0 ? 22 : 13)
            }
        case .dots:
            marks(count: 30) { _, filled in
                Circle()
                    .fill(Color.white.opacity(filled ? 0.95 : 0.22))
                    .frame(width: 11, height: 11)
            }
        }
    }

    private func arc(track: CGFloat, trackOpacity: Double, line: CGFloat) -> some View {
        ZStack {
            Circle()
                .stroke(Color.white.opacity(trackOpacity), lineWidth: track)
            Circle()
                .trim(from: 0, to: progress)
                .stroke(Color.white.opacity(0.85), style: StrokeStyle(lineWidth: line, lineCap: .round))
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
    var name: String { rawValue }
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

// MARK: - Pickers (shown from Settings)

/// Grid of clock faces, each drawn for real at a small size.
struct ClockFacePickerView: View {
    @EnvironmentObject var subscriptionManager: SubscriptionManager
    @AppStorage(ClockFace.storageKey) private var chosen: ClockFace = .classic
    @CurrentClockFace private var face
    @CurrentTheme private var theme
    @State private var showSupport = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("How the timer looks on the TimeTell tab. Extra faces are a Supporter extra.")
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
                                              caption: "", size: 280)
                                    .scaleEffect(0.46)   // ring strokes reach past 280 pt
                                    .frame(width: 150, height: 150)
                                    .background(theme.backgroundGradient)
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
                        .accessibilityLabel("\(option.name) clock face\(locked ? ", Supporter extra" : "")")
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
                        .accessibilityLabel("\(option.name) icon\(locked ? ", Supporter extra" : "")")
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

/// Small lock in the corner of a locked preview.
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
