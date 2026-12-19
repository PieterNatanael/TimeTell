//
//  GlassStyle.swift
//  TimeTalk
//
//  The tactile "device" look, ported from the ButtonStyle playground's
//  Camera page: every screen is the body of a little gadget, with raised
//  caps that sink when pressed, recessed wells, a display, ridged thumb
//  wheels and a rocker switch. Each AppTheme is a material for the body,
//  so the themes and their Supporter rules are unchanged.
//

import SwiftUI
import UIKit
import AudioToolbox

// MARK: - Colors

extension Color {
    static func hex(_ v: UInt32) -> Color {
        Color(red: Double((v >> 16) & 0xFF) / 255,
              green: Double((v >> 8) & 0xFF) / 255,
              blue: Double(v & 0xFF) / 255)
    }

    /// This color blended toward black (or toward white with a negative amount).
    func shaded(_ amount: Double) -> Color {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        UIColor(self).getRed(&r, green: &g, blue: &b, alpha: &a)
        let target: CGFloat = amount >= 0 ? 0 : 1
        let t = CGFloat(abs(amount))
        return Color(red: r + (target - r) * t, green: g + (target - g) * t, blue: b + (target - b) * t)
            .opacity(Double(a))
    }
}

/// What a theme's device is made of.
struct DeviceMaterial {
    let body: Color      // the shell
    let well: Color      // recessed pockets
    let button: Color    // round caps
    let accent: Color    // switch "on", the progress ring, lights
    let shutter: Color   // the big Start button
    let wheel: Color     // thumb wheels
    let glyph: Color     // icons and text on caps and the body
    let key: Color       // small square keys
    let display: Color   // the screen glass
}

extension AppTheme {
    var material: DeviceMaterial {
        switch self {
        case .ocean:
            return .init(body: .hex(0x1F4E7A), well: .hex(0x143A5E), button: .hex(0x1A4469),
                         accent: .hex(0x38A8FF), shutter: .hex(0xF2E9D3), wheel: .hex(0xC58B52),
                         glyph: .hex(0xF1EFE8), key: .hex(0x0F2236), display: .hex(0x0A1826))
        case .sunset:
            return .init(body: .hex(0xB5552F), well: .hex(0x8A3D1E), button: .hex(0x9A4826),
                         accent: .hex(0xFFD27A), shutter: .hex(0xF1D7A4), wheel: .hex(0x6E5338),
                         glyph: .hex(0xFFF6EA), key: .hex(0x3A1C0F), display: .hex(0x2A1209))
        case .forest:
            return .init(body: .hex(0x3E5A2B), well: .hex(0x2B4120), button: .hex(0x2F4A23),
                         accent: .hex(0xE0642A), shutter: .hex(0xE6C56A), wheel: .hex(0x9A7350),
                         glyph: .hex(0xF4F1E6), key: .hex(0x1D1F1C), display: .hex(0x142010))
        case .lavender:
            return .init(body: .hex(0x5A4682), well: .hex(0x3F3061), button: .hex(0x4D3B72),
                         accent: .hex(0xF3C04A), shutter: .hex(0xEDE4FA), wheel: .hex(0xA98A6A),
                         glyph: .hex(0xF5F0FF), key: .hex(0x241A38), display: .hex(0x170F26))
        case .midnight:
            return .init(body: .hex(0x26282B), well: .hex(0x17181B), button: .hex(0x1F2124),
                         accent: .hex(0x4DA3FF), shutter: .hex(0xE8ECF2), wheel: .hex(0x5A6F8A),
                         glyph: .hex(0xF0F0F0), key: .hex(0x0E0F10), display: .hex(0x08090A))
        }
    }

    /// Face of a raised cap.
    var keyFace: Color { material.button }
    /// Recessed pocket color.
    var well: Color { material.well }
}

// MARK: - Screen layout

/// Lays out one device screen (header, control rows, display), a little
/// tighter on short screens like the iPhone SE so the display keeps room.
struct DeviceScreen<Content: View>: View {
    @ViewBuilder let content: (_ compact: Bool) -> Content

    var body: some View {
        GeometryReader { geo in
            let compact = geo.size.height < 620
            VStack(spacing: compact ? 10 : 14) {
                content(compact)
            }
            .padding(.horizontal, 18)
            .padding(.bottom, 8)
            .frame(maxWidth: 520)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

// MARK: - Click

/// Sound + haptic so every control "clicks" the same way.
enum TactileClick {
    private static var lastTick: TimeInterval = 0
    private static let selection = UISelectionFeedbackGenerator()
    private static let light = UIImpactFeedbackGenerator(style: .light)
    private static let rigid = UIImpactFeedbackGenerator(style: .rigid)
    private static let heavy = UIImpactFeedbackGenerator(style: .heavy)

    /// A cap going down.
    static func press() {
        light.impactOccurred(intensity: 0.8)
        AudioServicesPlaySystemSound(1104)
    }

    /// A wheel ridge passing under the thumb.
    static func detent() {
        let now = CACurrentMediaTime()
        guard now - lastTick > 0.03 else { return }
        lastTick = now
        selection.selectionChanged()
        AudioServicesPlaySystemSound(1104)
    }

    /// A switch landing, or a wheel hitting its end.
    static func thunk() {
        rigid.impactOccurred()
        AudioServicesPlaySystemSound(1105)
    }

    /// The big Start button.
    static func shutter() {
        heavy.impactOccurred()
    }
}

// MARK: - Button style

/// A raised two-layer button: a cap sitting on a darker side.
/// Pressing slides the cap down so the side almost disappears.
struct TactileButtonStyle<S: Shape>: ButtonStyle {
    var shape: S
    var face: Color
    var glyph: Color
    var depth: CGFloat = 5
    var isOn = false
    var accent: Color = .orange

    func makeBody(configuration: Configuration) -> some View {
        let down = configuration.isPressed
        configuration.label
            .foregroundStyle(glyph)
            .background {
                shape
                    .fill(face.gradient)
                    .overlay {
                        shape.stroke(
                            LinearGradient(colors: [.white.opacity(0.28), .clear, .black.opacity(0.18)],
                                           startPoint: .top, endPoint: .bottom),
                            lineWidth: 3)
                        .clipShape(shape)
                    }
                    .overlay {
                        if isOn { shape.stroke(accent, lineWidth: 6).clipShape(shape).padding(3) }
                    }
            }
            .offset(y: down ? depth * 0.8 : 0)
            .background {
                shape
                    .fill(face.shaded(0.42))
                    .offset(y: depth)
                    .shadow(color: .black.opacity(down ? 0.2 : 0.4),
                            radius: down ? 2 : 6, y: down ? depth * 0.4 : depth + 3)
            }
            .padding(.bottom, depth)          // room for the side, so layout doesn't jump
            .contentShape(shape)
            .animation(.spring(response: 0.18, dampingFraction: 0.6), value: down)
            .onChange(of: down) { isDown in
                if isDown { TactileClick.press() }
            }
    }
}

extension ButtonStyle where Self == TactileButtonStyle<RoundedRectangle> {
    static func tactileKey(face: Color, glyph: Color, radius: CGFloat = 14, depth: CGFloat = 5) -> Self {
        TactileButtonStyle(shape: RoundedRectangle(cornerRadius: radius, style: .continuous),
                           face: face, glyph: glyph, depth: depth)
    }
}

extension ButtonStyle where Self == TactileButtonStyle<Circle> {
    static func tactileRound(face: Color, glyph: Color, depth: CGFloat = 4,
                             isOn: Bool = false, accent: Color = .orange) -> Self {
        TactileButtonStyle(shape: Circle(), face: face, glyph: glyph, depth: depth, isOn: isOn, accent: accent)
    }
}

extension ButtonStyle where Self == TactileButtonStyle<Capsule> {
    static func tactileCapsule(face: Color, glyph: Color, depth: CGFloat = 3) -> Self {
        TactileButtonStyle(shape: Capsule(), face: face, glyph: glyph, depth: depth)
    }
}

// MARK: - Wells, display, labels

/// A recessed pocket that controls sit in.
struct TactileWell<S: InsettableShape>: ViewModifier {
    var shape: S
    var color: Color

    func body(content: Content) -> some View {
        content.background {
            shape
                .fill(color.shadow(.inner(color: .black.opacity(0.55), radius: 5, y: 4)))
                .overlay {
                    // light lip along the bottom edge
                    shape.strokeBorder(
                        LinearGradient(colors: [.clear, .clear, .white.opacity(0.14)],
                                       startPoint: .top, endPoint: .bottom),
                        lineWidth: 1)
                }
        }
    }
}

extension View {
    func tactileWell(_ color: Color, radius: CGFloat = 22) -> some View {
        modifier(TactileWell(shape: RoundedRectangle(cornerRadius: radius, style: .continuous), color: color))
    }

    func tactileCapsuleWell(_ color: Color) -> some View {
        modifier(TactileWell(shape: Capsule(), color: color))
    }

    /// The device's screen: dark glass with a soft glow, set in a well.
    func deviceDisplay(_ material: DeviceMaterial) -> some View {
        self
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background {
                ZStack {
                    material.display
                    RadialGradient(colors: [material.accent.opacity(0.10), .clear],
                                   center: .center, startRadius: 10, endRadius: 260)
                    LinearGradient(colors: [.white.opacity(0.07), .clear, .clear],
                                   startPoint: .topLeading, endPoint: .bottomTrailing)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(.black.opacity(0.5), lineWidth: 1)
            }
            .padding(5)
            .tactileWell(material.well, radius: 22)
    }
}

/// Lettering pressed into the body, like a model name on a gadget.
struct EngravedText: View {
    let text: String
    var size: CGFloat = 13
    let surface: Color

    init(_ text: String, size: CGFloat = 13, on surface: Color) {
        self.text = text
        self.size = size
        self.surface = surface
    }

    var body: some View {
        Text(text.uppercased())
            .font(.system(size: size, weight: .heavy, design: .rounded))
            .tracking(size * 0.28)
            // Stamped lettering: a light ink with a dark lip above, so it
            // reads as pressed in yet stays legible.
            .foregroundStyle(surface.shaded(-0.45))
            .shadow(color: .black.opacity(0.35), radius: 0, x: 0, y: -1)
            .lineLimit(1)
            .minimumScaleFactor(0.6)
    }
}

/// Small readout in a corner of the display.
struct DisplayPill: View {
    let text: String
    var light: Color? = nil

    var body: some View {
        HStack(spacing: 6) {
            if let light {
                Circle().fill(light)
                    .frame(width: 7, height: 7)
                    .shadow(color: light.opacity(0.9), radius: 3)
            }
            Text(text)
                .font(.system(size: 12, weight: .semibold, design: .rounded).monospacedDigit())
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .foregroundStyle(.white.opacity(0.82))
        .padding(.horizontal, 9)
        .padding(.vertical, 4)
        .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }
}

// MARK: - Thumb wheel

/// A ridged roller you drag like a camera thumbwheel. Ridges are drawn on a
/// fake cylinder, tick on every detent, and keep rolling after you let go.
struct ThumbWheel: View {
    enum Axis { case horizontal, vertical }

    @Binding var value: Double                 // 0...1
    var axis: Axis = .horizontal
    var color: Color
    var pointsPerUnit: CGFloat = 600           // finger travel for the full range
    var accessibilityLabel: String = "Wheel"
    var accessibilityValue: String = ""
    /// What one VoiceOver swipe moves.
    var accessibilityStep: Double = 0.05

    @Environment(\.isEnabled) private var isEnabled
    @State private var lastTranslation: CGFloat = 0
    @State private var coast: Task<Void, Never>?
    @State private var lastDetent = 0
    /// The value this wheel last wrote. If the binding changes from outside
    /// (a preset, a mode switch), coasting stops so momentum can't leak
    /// into the new setting.
    @State private var lastWritten: Double?

    private let ridgeSpacing: CGFloat = 7
    private let glide = 0.92

    private var phase: CGFloat { CGFloat(value) * pointsPerUnit * (axis == .horizontal ? 1 : -1) }

    var body: some View {
        Canvas { ctx, size in draw(&ctx, size) }
            .overlay { cylinderShading }
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(.black.opacity(0.35), lineWidth: 1)
            }
            .shadow(color: .black.opacity(0.35), radius: 3, y: 2)
            .opacity(isEnabled ? 1 : 0.45)
            .contentShape(Rectangle())
            .gesture(drag)
            .onDisappear { coast?.cancel() }
            .accessibilityElement()
            .accessibilityLabel(accessibilityLabel)
            .accessibilityValue(accessibilityValue)
            .accessibilityAdjustableAction { dir in
                step(dir == .increment ? accessibilityStep : -accessibilityStep, user: true)
            }
    }

    private func draw(_ ctx: inout GraphicsContext, _ size: CGSize) {
        let horizontal = axis == .horizontal
        let length = horizontal ? size.width : size.height
        let thickness = horizontal ? size.height : size.width
        let r = length / 2
        let s = ridgeSpacing
        let visibleArc = CGFloat.pi * r * 0.98
        let start = (phase.truncatingRemainder(dividingBy: s)) - visibleArc / 2 - s
        let dark = color.shaded(0.45)
        let light = color.shaded(-0.35)

        ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .color(color))

        var u = start
        while u < visibleArc / 2 + s {
            let theta = u / r
            if abs(theta) < .pi / 2 {
                let pos = r + r * sin(theta)
                let squeeze = cos(theta)
                let groove = max(0.6, s * 0.38 * squeeze)
                let lip = max(0.5, 1.4 * squeeze)
                let darkRect = horizontal
                    ? CGRect(x: pos, y: 0, width: groove, height: thickness)
                    : CGRect(x: 0, y: pos, width: thickness, height: groove)
                let lightRect = horizontal
                    ? CGRect(x: pos - lip, y: 0, width: lip, height: thickness)
                    : CGRect(x: 0, y: pos - lip, width: thickness, height: lip)
                ctx.fill(Path(darkRect), with: .color(dark))
                ctx.fill(Path(lightRect), with: .color(light))
            }
            u += s
        }
    }

    private var cylinderShading: some View {
        let along: [Color] = [.black.opacity(0.65), .clear, .white.opacity(0.18), .clear, .black.opacity(0.65)]
        let across: [Color] = [.white.opacity(0.15), .clear, .clear, .black.opacity(0.3)]
        return ZStack {
            LinearGradient(colors: along,
                           startPoint: axis == .horizontal ? .leading : .top,
                           endPoint: axis == .horizontal ? .trailing : .bottom)
            LinearGradient(colors: across,
                           startPoint: axis == .horizontal ? .top : .leading,
                           endPoint: axis == .horizontal ? .bottom : .trailing)
        }
        .allowsHitTesting(false)
    }

    private var drag: some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { g in
                coast?.cancel()
                let t = axis == .horizontal ? g.translation.width : g.translation.height
                let d = t - lastTranslation
                lastTranslation = t
                let sign: CGFloat = axis == .horizontal ? 1 : -1
                step(Double(sign * d / pointsPerUnit), user: true)
            }
            .onEnded { g in
                lastTranslation = 0
                // iOS 16 has no gesture velocity; the predicted overshoot stands in for it.
                let overshoot = axis == .horizontal
                    ? g.predictedEndTranslation.width - g.translation.width
                    : g.predictedEndTranslation.height - g.translation.height
                startCoast(velocity: overshoot * 4)
            }
    }

    @discardableResult
    private func step(_ delta: Double, user: Bool) -> Bool {
        let old = value
        let new = min(1, max(0, old + delta))
        guard new != old else { return false }
        value = new
        lastWritten = new
        if user {
            let detent = Int((phase / ridgeSpacing).rounded(.down))
            if detent != lastDetent { lastDetent = detent; TactileClick.detent() }
            if new == 0 || new == 1 { TactileClick.thunk() }
        }
        return new != 0 && new != 1
    }

    private func startCoast(velocity: CGFloat) {
        guard abs(velocity) > 60 else { return }
        coast = Task { @MainActor in
            var v = velocity
            let dt = 1.0 / 120.0
            let decay = pow(glide, 60 * dt)
            while !Task.isCancelled, abs(v) > 20 {
                if let lastWritten, abs(lastWritten - value) > 1e-9 { break }
                let sign: CGFloat = axis == .horizontal ? 1 : -1
                if !step(Double(sign * v * dt / pointsPerUnit), user: true) { break }
                v *= decay
                try? await Task.sleep(nanoseconds: UInt64(dt * 1_000_000_000))
            }
        }
    }
}

// MARK: - Rocker switch

/// A tall pill switch: the track lights up in the accent color and a round
/// knob drops to the other end with a little bounce. Tap it or drag the knob.
struct RockerSwitch: View {
    @Binding var isOn: Bool
    var symbol = "bolt.fill"
    let material: DeviceMaterial
    var accessibilityLabel = "Switch"

    @Environment(\.isEnabled) private var isEnabled
    @State private var dragOffset: CGFloat = 0

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            let pad: CGFloat = 5
            let knob = w - pad * 2
            let travel = max(0, h - knob - pad * 2)
            let base = isOn ? travel : 0
            let y = min(travel, max(0, base + dragOffset))

            ZStack(alignment: .top) {
                Capsule()
                    .fill((isOn ? material.accent : material.well.shaded(0.35))
                        .shadow(.inner(color: .black.opacity(0.5), radius: 4, y: 3)))

                Image(systemName: symbol)
                    .font(.system(size: knob * 0.38, weight: .bold))
                    .foregroundStyle(.white.opacity(isOn ? 1 : 0.25))
                    .frame(width: w, height: knob + pad * 2)
                    .offset(y: isOn ? 0 : travel)

                Circle()
                    .fill(material.button.gradient)
                    .overlay(Circle().strokeBorder(
                        LinearGradient(colors: [.white.opacity(0.3), .clear], startPoint: .top, endPoint: .bottom),
                        lineWidth: 1.5))
                    .background(Circle().fill(material.button.shaded(0.42)).offset(y: 4))
                    .shadow(color: .black.opacity(0.45), radius: 5, y: 6)
                    .frame(width: knob, height: knob)
                    .offset(y: pad + y)
            }
            .contentShape(Capsule())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { dragOffset = $0.translation.height }
                    .onEnded { g in
                        let moved = abs(g.translation.height) > 6
                        let target = moved ? (base + g.translation.height) > travel / 2 : !isOn
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.6)) {
                            dragOffset = 0
                            isOn = target
                        }
                        TactileClick.thunk()
                    }
            )
        }
        .opacity(isEnabled ? 1 : 0.45)
        .animation(.spring(response: 0.3, dampingFraction: 0.6), value: isOn)
        .accessibilityElement()
        .accessibilityLabel(accessibilityLabel)
        .accessibilityValue(isOn ? "On" : "Off")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { isOn.toggle() }
    }
}

// MARK: - Slide selector

/// A recessed track with a raised thumb that slides to the chosen option.
/// Used for the tabs and for small choices like the TimeTell interval.
struct SlideSelector: View {
    @Binding var selection: Int
    let titles: [String]
    var icons: [String]? = nil
    let material: DeviceMaterial
    var height: CGFloat = 44
    var fontSize: CGFloat = 14
    var accessibilityLabel = "Choice"

    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        GeometryReader { geo in
            let slot = geo.size.width / CGFloat(max(1, titles.count))
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(material.well.shadow(.inner(color: .black.opacity(0.5), radius: 3, y: 2)))

                Capsule()
                    .fill(material.button.gradient)
                    .overlay(Capsule().strokeBorder(.white.opacity(0.22), lineWidth: 1))
                    .background(Capsule().fill(material.button.shaded(0.42)).offset(y: 3))
                    .shadow(color: .black.opacity(0.35), radius: 3, y: 3)
                    .padding(4)
                    .frame(width: slot)
                    .offset(x: slot * CGFloat(selection))

                HStack(spacing: 0) {
                    ForEach(titles.indices, id: \.self) { i in
                        label(i)
                            .foregroundStyle(material.glyph.opacity(i == selection ? 1 : 0.5))
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .contentShape(Rectangle())
                            .onTapGesture { choose(i) }
                    }
                }
            }
        }
        .frame(height: height)
        .opacity(isEnabled ? 1 : 0.45)
        .accessibilityElement()
        .accessibilityLabel(accessibilityLabel)
        .accessibilityValue(titles.indices.contains(selection) ? titles[selection] : "")
        .accessibilityAdjustableAction { dir in
            choose(dir == .increment ? min(titles.count - 1, selection + 1) : max(0, selection - 1))
        }
    }

    @ViewBuilder
    private func label(_ i: Int) -> some View {
        if let icons, icons.indices.contains(i) {
            VStack(spacing: 2) {
                Image(systemName: icons[i]).font(.system(size: fontSize + 4, weight: .semibold))
                Text(titles[i]).font(.system(size: fontSize - 3, weight: .bold, design: .rounded))
            }
        } else {
            Text(titles[i])
                .font(.system(size: fontSize, weight: .bold, design: .rounded))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
    }

    private func choose(_ i: Int) {
        guard i != selection else { return }
        TactileClick.thunk()
        withAnimation(.spring(response: 0.3, dampingFraction: 0.75)) { selection = i }
    }
}
