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
    let accent: Color    // switch "on" and lights on the body (never on the screen)
    let shutter: Color   // the big Start button
    let wheel: Color     // thumb wheels
    let glyph: Color     // icons and text on caps and the body
    let key: Color       // small square keys
}

extension AppTheme {
    var material: DeviceMaterial {
        switch self {
        case .ocean:
            return .init(body: .hex(0x1F4E7A), well: .hex(0x143A5E), button: .hex(0x1A4469),
                         accent: .hex(0x38A8FF), shutter: .hex(0xF2E9D3), wheel: .hex(0xC58B52),
                         glyph: .hex(0xF1EFE8), key: .hex(0x0F2236))
        case .sunset:
            return .init(body: .hex(0xB5552F), well: .hex(0x8A3D1E), button: .hex(0x9A4826),
                         accent: .hex(0xFFD27A), shutter: .hex(0xF1D7A4), wheel: .hex(0x6E5338),
                         glyph: .hex(0xFFF6EA), key: .hex(0x3A1C0F))
        case .forest:
            return .init(body: .hex(0x3E5A2B), well: .hex(0x2B4120), button: .hex(0x2F4A23),
                         accent: .hex(0xE0642A), shutter: .hex(0xE6C56A), wheel: .hex(0x9A7350),
                         glyph: .hex(0xF4F1E6), key: .hex(0x1D1F1C))
        case .lavender:
            return .init(body: .hex(0x5A4682), well: .hex(0x3F3061), button: .hex(0x4D3B72),
                         accent: .hex(0xF3C04A), shutter: .hex(0xEDE4FA), wheel: .hex(0xA98A6A),
                         glyph: .hex(0xF5F0FF), key: .hex(0x241A38))
        case .midnight:
            return .init(body: .hex(0x26282B), well: .hex(0x17181B), button: .hex(0x1F2124),
                         accent: .hex(0x4DA3FF), shutter: .hex(0xE8ECF2), wheel: .hex(0x5A6F8A),
                         glyph: .hex(0xF0F0F0), key: .hex(0x0E0F10))
        }
    }

    /// Face of a raised cap.
    var keyFace: Color { material.button }
    /// Recessed pocket color.
    var well: Color { material.well }
}

// MARK: - Screen layout

/// Lays out one device screen from its parts.
///
/// Held upright: the header, a control row, the display and another
/// control row, top to bottom (a little tighter on short screens like the
/// iPhone SE, so the display keeps room).
///
/// On its side (an iPhone in landscape) there is no height for that, so
/// the display takes the left at full height, like a desk clock, and the
/// controls stack in a column on the right, above the tab switch.
struct DeviceScreen<Header: View, Top: View, Display: View, Bottom: View>: View {
    @ViewBuilder var header: () -> Header
    @ViewBuilder var top: (_ compact: Bool) -> Top
    @ViewBuilder var display: () -> Display
    @ViewBuilder var bottom: (_ compact: Bool) -> Bottom

    @Environment(\.sideways) private var sideways
    @Environment(\.keyboardShowing) private var keyboardShowing

    var body: some View {
        if sideways {
            HStack(spacing: 14) {
                display()
                VStack(spacing: 8) {
                    header()
                    top(true)
                    // While typing (Notes) the bottom row moves up, clear of
                    // the keyboard, and nothing else moves. The two spacers
                    // trade places, so the text field stays the same view
                    // and keeps the keyboard.
                    Spacer(minLength: 0).frame(maxHeight: keyboardShowing ? 0 : .infinity)
                    bottom(true)
                    Spacer(minLength: 0).frame(maxHeight: keyboardShowing ? .infinity : 0)
                }
                .frame(width: DeviceLayout.sideWidth)
                .padding(.bottom, DeviceLayout.tabSwitchHeight)
                .animation(.easeOut(duration: 0.25), value: keyboardShowing)
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            // There is no height to give the keyboard: it slides over the
            // lower half instead of squeezing the screen.
            .ignoresSafeArea(.keyboard, edges: .bottom)
        } else {
            GeometryReader { geo in
                let compact = geo.size.height < 620
                VStack(spacing: compact ? 10 : 14) {
                    header()
                    top(compact)
                    display()
                    bottom(compact)
                }
                .padding(.horizontal, 18)
                .padding(.bottom, 8)
                .frame(maxWidth: 520)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }
}

extension DeviceScreen where Top == EmptyView {
    /// A screen without a control row above the display (Notes).
    init(@ViewBuilder header: @escaping () -> Header,
         @ViewBuilder display: @escaping () -> Display,
         @ViewBuilder bottom: @escaping (_ compact: Bool) -> Bottom) {
        self.init(header: header, top: { _ in EmptyView() }, display: display, bottom: bottom)
    }
}

private struct KeyboardShowingKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    /// The on-screen keyboard is up (set by MainAppView).
    var keyboardShowing: Bool {
        get { self[KeyboardShowingKey.self] }
        set { self[KeyboardShowingKey.self] = newValue }
    }
}

private struct SidewaysKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    /// The display sits beside the controls (set by MainAppView): an
    /// iPhone on its side, or a wide iPad or unfolded iPhone window.
    var sideways: Bool {
        get { self[SidewaysKey.self] }
        set { self[SidewaysKey.self] = newValue }
    }
}

/// Sizes the screens and the tab switch share in landscape.
enum DeviceLayout {
    /// Whether the display goes beside the controls in a window of this
    /// size. `compactHeight` is an iPhone on its side.
    static func sideways(_ size: CGSize, compactHeight: Bool) -> Bool {
        compactHeight || (size.width >= 700 && size.width > size.height * 1.1)
    }

    /// How much larger than on an iPhone everything is drawn, so the
    /// device fills an iPad or an unfolded iPhone instead of sitting small
    /// in the middle. 1 on every ordinary iPhone.
    static func scale(for size: CGSize, sideways: Bool) -> CGFloat {
        guard size.width > 0, size.height > 0 else { return 1 }
        let fit = sideways ? min(size.width / 760, size.height / 430)
                           : min(size.width / 430, size.height / 880)
        return min(1.8, max(1, fit))
    }

    /// Width of the controls column: the content width of the narrowest
    /// iPhone held upright, so every control row fits as it does there.
    static let sideWidth: CGFloat = 339
    /// Room the tab switch takes at the bottom of that column.
    static let tabSwitchHeight: CGFloat = 66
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

    /// The device's screen, set in a well. The screen itself has no color:
    /// the theme only colors the body around it.
    func deviceDisplay(_ material: DeviceMaterial) -> some View {
        modifier(DeviceDisplay(material: material))
    }
}

/// The screen set into the body: dark glass, the 8-bit LCD or the LED
/// panel, as chosen in Settings.
private struct DeviceDisplay: ViewModifier {
    let material: DeviceMaterial
    @CurrentDisplayStyle private var style

    func body(content: Content) -> some View {
        let radius = style.screenRadius
        content
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background { DisplayScreenBackground(style: style) }
            .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .strokeBorder(.black.opacity(0.5), lineWidth: style == .pixel ? 2 : 1)
            }
            .padding(5)
            .tactileWell(material.well, radius: radius + 4)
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
    /// The little status light. The screen has no color, so the states
    /// differ in shape: a faint dot, a bright dot, a hollow ring.
    enum Light { case idle, on, paused }

    let text: String
    var light: Light? = nil
    @CurrentDisplayStyle private var style

    private func lamp(_ light: Light, size: CGFloat, square: Bool = false) -> some View {
        let ink = style.ink
        let shape = RoundedRectangle(cornerRadius: square ? 0 : size / 2)
        return ZStack {
            switch light {
            case .idle:   shape.fill(ink.opacity(0.3))
            case .on:     shape.fill(ink).shadow(color: ink.opacity(style == .paper ? 0 : 0.8), radius: 3)
            case .paused: shape.strokeBorder(ink.opacity(0.9), lineWidth: 1.5)
            }
        }
        .frame(width: size, height: size)
    }

    var body: some View {
        switch style {
        case .glass: glassBody
        case .pixel: pixelBody
        case .led:   ledBody
        case .paper, .flip: glassBody
        }
    }

    /// A status readout like on a stereo: a small round LED and narrow capitals.
    private var ledBody: some View {
        HStack(spacing: 6) {
            if let light { lamp(light, size: 6) }
            LedText(text, size: 12, color: style.ink.opacity(0.85))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(style.ink.opacity(0.07), in: RoundedRectangle(cornerRadius: 4, style: .continuous))
        .accessibilityElement(children: .combine)
        .accessibilityLabel(text)
    }

    private var glassBody: some View {
        HStack(spacing: 6) {
            if let light { lamp(light, size: 7) }
            Text(text)
                .font(.system(size: 12, weight: .semibold, design: .rounded).monospacedDigit())
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .foregroundStyle(style.ink.opacity(0.82))
        .padding(.horizontal, 9)
        .padding(.vertical, 4)
        .background(style.ink.opacity(0.08), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }

    /// A boxed readout in the pixel font; a smaller font when space is short.
    private var pixelBody: some View {
        HStack(spacing: 6) {
            if let light { lamp(light, size: 7, square: true) }
            ViewThatFits(in: .horizontal) {
                // One size for every box, so a row of them lines up.
                PixelText(text, pixel: 1.5, color: .white.opacity(0.88))
                PixelText(text, pixel: 1, color: .white.opacity(0.88))
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .overlay(Rectangle().strokeBorder(.white.opacity(0.25), lineWidth: 1.5))
        .accessibilityElement(children: .combine)
        .accessibilityLabel(text)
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
    var accessibilityLabel: String = String(localized: "Wheel")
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
    var accessibilityLabel = String(localized: "Switch")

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
    /// What VoiceOver reads for each option, when the title is an
    /// abbreviation ("5m").
    var spokenTitles: [String]? = nil
    var icons: [String]? = nil
    let material: DeviceMaterial
    var height: CGFloat = 44
    var fontSize: CGFloat = 14
    var accessibilityLabel = String(localized: "Choice")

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
                    .padding(.vertical, 4)
                    .padding(.horizontal, 3)
                    .frame(width: slot)
                    .offset(x: slot * CGFloat(selection))

                HStack(spacing: 0) {
                    ForEach(titles.indices, id: \.self) { i in
                        label(i)
                            .foregroundStyle(material.glyph.opacity(i == selection ? 1 : 0.5))
                            // Each label keeps to its own slot: a long one
                            // ("15 dtk") shrinks instead of touching the next.
                            .padding(.horizontal, 4)
                            .frame(width: slot)
                            .frame(maxHeight: .infinity)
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
        .accessibilityValue(spoken(selection))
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
                .minimumScaleFactor(0.6)
        }
    }

    private func spoken(_ i: Int) -> String {
        if let spokenTitles, spokenTitles.indices.contains(i) { return spokenTitles[i] }
        return titles.indices.contains(i) ? titles[i] : ""
    }

    private func choose(_ i: Int) {
        guard i != selection else { return }
        TactileClick.thunk()
        withAnimation(.spring(response: 0.3, dampingFraction: 0.75)) { selection = i }
    }
}

// MARK: - 8-bit display

/// A 5×7 bitmap font drawn square by square, so the 8-bit display needs no
/// bundled font file. Covers digits, A–Z (lowercase is shown as capitals)
/// and the punctuation the app's readouts use.
enum PixelFont {
    static let rows = 7

    private static let table: [Character: [String]] = [
        "0": [".###.", "#...#", "#..##", "#.#.#", "##..#", "#...#", ".###."],
        "1": ["..#..", ".##..", "..#..", "..#..", "..#..", "..#..", ".###."],
        "2": [".###.", "#...#", "....#", "...#.", "..#..", ".#...", "#####"],
        "3": ["#####", "...#.", "..#..", "...#.", "....#", "#...#", ".###."],
        "4": ["...#.", "..##.", ".#.#.", "#..#.", "#####", "...#.", "...#."],
        "5": ["#####", "#....", "####.", "....#", "....#", "#...#", ".###."],
        "6": ["..##.", ".#...", "#....", "####.", "#...#", "#...#", ".###."],
        "7": ["#####", "....#", "...#.", "..#..", ".#...", ".#...", ".#..."],
        "8": [".###.", "#...#", "#...#", ".###.", "#...#", "#...#", ".###."],
        "9": [".###.", "#...#", "#...#", ".####", "....#", "...#.", ".##.."],
        "A": [".###.", "#...#", "#...#", "#####", "#...#", "#...#", "#...#"],
        "B": ["####.", "#...#", "#...#", "####.", "#...#", "#...#", "####."],
        "C": [".###.", "#...#", "#....", "#....", "#....", "#...#", ".###."],
        "D": ["###..", "#..#.", "#...#", "#...#", "#...#", "#..#.", "###.."],
        "E": ["#####", "#....", "#....", "####.", "#....", "#....", "#####"],
        "F": ["#####", "#....", "#....", "####.", "#....", "#....", "#...."],
        "G": [".###.", "#...#", "#....", "#.###", "#...#", "#...#", ".####"],
        "H": ["#...#", "#...#", "#...#", "#####", "#...#", "#...#", "#...#"],
        "I": ["###", ".#.", ".#.", ".#.", ".#.", ".#.", "###"],
        "J": ["..###", "...#.", "...#.", "...#.", "...#.", "#..#.", ".##.."],
        "K": ["#...#", "#..#.", "#.#..", "##...", "#.#..", "#..#.", "#...#"],
        "L": ["#....", "#....", "#....", "#....", "#....", "#....", "#####"],
        "M": ["#...#", "##.##", "#.#.#", "#.#.#", "#...#", "#...#", "#...#"],
        "N": ["#...#", "#...#", "##..#", "#.#.#", "#..##", "#...#", "#...#"],
        "O": [".###.", "#...#", "#...#", "#...#", "#...#", "#...#", ".###."],
        "P": ["####.", "#...#", "#...#", "####.", "#....", "#....", "#...."],
        "Q": [".###.", "#...#", "#...#", "#...#", "#.#.#", "#..#.", ".##.#"],
        "R": ["####.", "#...#", "#...#", "####.", "#.#..", "#..#.", "#...#"],
        "S": [".####", "#....", "#....", ".###.", "....#", "....#", "####."],
        "T": ["#####", "..#..", "..#..", "..#..", "..#..", "..#..", "..#.."],
        "U": ["#...#", "#...#", "#...#", "#...#", "#...#", "#...#", ".###."],
        "V": ["#...#", "#...#", "#...#", "#...#", "#...#", ".#.#.", "..#.."],
        "W": ["#...#", "#...#", "#...#", "#.#.#", "#.#.#", "#.#.#", ".#.#."],
        "X": ["#...#", "#...#", ".#.#.", "..#..", ".#.#.", "#...#", "#...#"],
        "Y": ["#...#", "#...#", ".#.#.", "..#..", "..#..", "..#..", "..#.."],
        "Z": ["#####", "....#", "...#.", "..#..", ".#...", "#....", "#####"],
        "Ä": [".#.#.", ".....", ".###.", "#...#", "#####", "#...#", "#...#"],
        "Ö": [".#.#.", ".....", ".###.", "#...#", "#...#", "#...#", ".###."],
        "Ü": [".#.#.", ".....", "#...#", "#...#", "#...#", "#...#", ".###."],
        "Ñ": [".##.#", "#.##.", ".....", "#...#", "##..#", "#.#.#", "#..##"],
        " ": ["...", "...", "...", "...", "...", "...", "..."],
        ":": ["..", "##", "##", "..", "##", "##", ".."],
        ".": ["..", "..", "..", "..", "..", "##", "##"],
        ",": ["..", "..", "..", "..", "##", ".#", "#."],
        "·": ["..", "..", "..", "##", "##", "..", ".."],
        "-": ["....", "....", "....", "####", "....", "....", "...."],
        "+": [".....", "..#..", "..#..", "#####", "..#..", "..#..", "....."],
        "/": ["....#", "...#.", "...#.", "..#..", ".#...", ".#...", "#...."],
        "'": ["#", "#", "#", ".", ".", ".", "."],
        "!": ["#", "#", "#", "#", "#", ".", "#"],
        "?": [".###.", "#...#", "....#", "...#.", "..#..", ".....", "..#.."],
        "&": [".##..", "#..#.", "#.#..", ".#...", "#.#.#", "#..#.", ".##.#"],
        "%": ["##...", "##..#", "...#.", "..#..", ".#...", "#..##", "...##"],
        "(": ["..#", ".#.", "#..", "#..", "#..", ".#.", "..#"],
        ")": ["#..", ".#.", "..#", "..#", "..#", ".#.", "#.."],
        "∞": [".......", ".......", ".##.##.", "#..#..#", ".##.##.", ".......", "......."],
    ]

    /// The font's letter for a character: itself, its capital, or the plain
    /// letter under an accent (É as E), as old LCDs showed it. Nil when the
    /// font has none, as for Japanese, Korean and Chinese.
    static func known(_ c: Character) -> [String]? {
        if let g = table[c] { return g }
        if c == "×" { return table["X"] }
        if c == "’" { return table["'"] }
        let upper = String(c).uppercased()
        if upper.count == 1, let g = table[Character(upper)] { return g }
        let plain = upper.folding(options: .diacriticInsensitive, locale: nil)
        return plain.count == 1 ? table[Character(plain)] : nil
    }

    /// The glyph for a character; anything the font lacks shows as "?".
    static func glyph(_ c: Character) -> [String] {
        known(c) ?? table["?"]!
    }

    /// Width in squares of one line, with one blank square between glyphs.
    static func columns(_ line: Substring) -> Int {
        guard !line.isEmpty else { return 0 }
        return line.reduce(0) { $0 + glyph($1)[0].count + 1 } - 1
    }
}

/// Text in the 8-bit font. `pixel` is the size of one square: the largest
/// it is drawn. It shrinks to fit `maxWidth` when that is given, and
/// otherwise the space it is offered, so a long translation is never cut
/// off or pushed off the screen. "\n" starts a new line.
struct PixelText: View {
    let text: String
    var pixel: CGFloat = 3
    var maxWidth: CGFloat? = nil
    var color: Color = .white
    var alignment: HorizontalAlignment = .center

    init(_ text: String, pixel: CGFloat = 3, maxWidth: CGFloat? = nil,
         color: Color = .white, alignment: HorizontalAlignment = .center) {
        self.text = text
        self.pixel = pixel
        self.maxWidth = maxWidth
        self.color = color
        self.alignment = alignment
    }

    private var lines: [Substring] { text.uppercased().split(separator: "\n", omittingEmptySubsequences: false) }

    private var canDraw: Bool {
        text.uppercased().allSatisfy { $0 == "\n" || PixelFont.known($0) != nil }
    }

    /// Square size actually used: snapped to half points so edges stay crisp.
    private var square: CGFloat {
        let widest = CGFloat(lines.map(PixelFont.columns).max() ?? 0)
        var p = pixel
        if let maxWidth, widest > 0 { p = min(p, maxWidth / widest) }
        return max(1, (p * 2).rounded(.down) / 2)
    }

    /// Smaller sizes to fall back on, largest first, in crisp half points.
    private var sizes: [CGFloat] {
        let largest = square
        return Array(stride(from: largest, through: 1, by: -0.5))
    }

    var body: some View {
        if !canDraw {
            typed
        } else if maxWidth != nil {
            drawn(square)
        } else {
            ViewThatFits(in: .horizontal) {
                ForEach(sizes, id: \.self) { drawn($0) }
            }
        }
    }

    /// The same readout in a system font, about as tall, with the same glow.
    private var typed: some View {
        Text(text)
            .font(.system(size: max(10, pixel * 7), weight: .heavy, design: .monospaced))
            .foregroundStyle(color)
            .multilineTextAlignment(alignment == .leading ? .leading : alignment == .trailing ? .trailing : .center)
            .lineLimit(text.split(separator: "\n").count)
            .minimumScaleFactor(0.5)
            .frame(maxWidth: maxWidth)
            .shadow(color: color.opacity(0.45), radius: max(1.5, pixel * 0.6))
            .accessibilityLabel(text.replacingOccurrences(of: "\n", with: " "))
    }

    private func drawn(_ p: CGFloat) -> some View {
        let lines = self.lines
        let widths = lines.map { CGFloat(PixelFont.columns($0)) * p }
        let width = widths.max() ?? 0
        let lineGap = 3 * p
        let height = CGFloat(lines.count) * CGFloat(PixelFont.rows) * p + CGFloat(max(0, lines.count - 1)) * lineGap
        // A hairline between squares, like the dots of an old LCD.
        let inset = p >= 3 ? p * 0.12 : 0

        return Canvas { context, _ in
            var path = Path()
            for (index, line) in lines.enumerated() {
                var x: CGFloat
                switch alignment {
                case .leading:  x = 0
                case .trailing: x = width - widths[index]
                default:        x = (width - widths[index]) / 2
                }
                let top = CGFloat(index) * (CGFloat(PixelFont.rows) * p + lineGap)
                for character in line {
                    let glyph = PixelFont.glyph(character)
                    for (row, bits) in glyph.enumerated() {
                        for (column, bit) in bits.enumerated() where bit == "#" {
                            path.addRect(CGRect(x: x + CGFloat(column) * p + inset / 2,
                                                y: top + CGFloat(row) * p + inset / 2,
                                                width: p - inset, height: p - inset))
                        }
                    }
                    x += CGFloat(glyph[0].count + 1) * p
                }
            }
            context.fill(path, with: .color(color))
        }
        .frame(width: width, height: height)
        // Phosphor glow.
        .shadow(color: color.opacity(0.45), radius: max(1.5, p * 0.6))
        .accessibilityElement()
        .accessibilityLabel(text.replacingOccurrences(of: "\n", with: " "))
    }
}

extension String {
    /// Breaks a readout into short lines for the 8-bit display.
    var pixelLines: String {
        replacingOccurrences(of: " · ", with: "\n").replacingOccurrences(of: ", ", with: "\n")
    }
}

/// The 8-bit screen: charcoal glass, a little lighter in the middle like
/// a backlight, with a grid of LCD dots.
struct PixelScreenBackground: View {
    var body: some View {
        ZStack {
            Color.hex(0x111213)
            RadialGradient(colors: [.white.opacity(0.09), .clear],
                           center: .center, startRadius: 10, endRadius: 320)
            Canvas { context, size in
                let step: CGFloat = 3
                var grid = Path()
                var x: CGFloat = 0
                while x < size.width { grid.addRect(CGRect(x: x, y: 0, width: 0.6, height: size.height)); x += step }
                var y: CGFloat = 0
                while y < size.height { grid.addRect(CGRect(x: 0, y: y, width: size.width, height: 0.6)); y += step }
                context.fill(grid, with: .color(.black.opacity(0.28)))
            }
            LinearGradient(colors: [.white.opacity(0.05), .clear, .black.opacity(0.25)],
                           startPoint: .top, endPoint: .bottom)
        }
        .drawingGroup()
        .allowsHitTesting(false)
    }
}

/// A clock ring drawn on a coarse grid, so it looks rasterized. The
/// clock face picks its weight: Bold is thick, Elegant thin, Ticks and
/// Dots break it into segments.
struct PixelRing: View {
    let face: ClockFace
    let progress: Double
    let size: CGFloat
    var tint: Color = .white

    var body: some View {
        let cells = 33
        let cell = size / CGFloat(cells)
        let center = CGFloat(cells - 1) / 2
        let radius: CGFloat = 14.6
        let band: CGFloat = {
            switch face {
            case .bold:    return 3.2
            case .elegant: return 1.1
            default:       return 2.0
            }
        }()
        let segments: Int? = {
            switch face {
            case .ticks: return 60
            case .dots:  return 24
            default:     return nil
            }
        }()

        Canvas { context, _ in
            var lit = Path()
            var unlit = Path()
            let gap = cell * 0.14
            for i in 0..<cells {
                for j in 0..<cells {
                    let dx = CGFloat(i) - center
                    let dy = CGFloat(j) - center
                    let distance = (dx * dx + dy * dy).squareRoot()
                    guard distance <= radius, distance > radius - band else { continue }
                    var angle = atan2(Double(dx), Double(-dy))
                    if angle < 0 { angle += 2 * .pi }
                    let share = angle / (2 * .pi)
                    if let segments {
                        // Only every other segment is drawn.
                        if Int(share * Double(segments * 2)) % 2 == 1 { continue }
                    }
                    let rect = CGRect(x: CGFloat(i) * cell + gap / 2, y: CGFloat(j) * cell + gap / 2,
                                      width: cell - gap, height: cell - gap)
                    if share < progress { lit.addRect(rect) } else { unlit.addRect(rect) }
                }
            }
            context.fill(unlit, with: .color(.white.opacity(0.12)))
            context.fill(lit, with: .color(tint))
        }
        .frame(width: size, height: size)
        .shadow(color: tint.opacity(0.5), radius: 4)
        .animation(.easeInOut(duration: 0.3), value: progress)
    }
}

// MARK: - LED display

/// Shared background for every display style, so Settings previews match.
/// None of them takes a color from the theme: the screen is black, white
/// and grey on every device body.
struct DisplayScreenBackground: View {
    let style: DisplayStyle

    var body: some View {
        switch style {
        case .glass: GlassScreenBackground()
        case .pixel: PixelScreenBackground()
        case .led:   LedScreenBackground()
        case .paper: PaperScreenBackground()
        case .flip:  FlipScreenBackground()
        }
    }
}

/// Black glass: a touch of light in the middle, a soft reflection falling
/// from the top-left corner, darker toward the bottom edge.
struct GlassScreenBackground: View {
    var body: some View {
        ZStack {
            Color.hex(0x0B0C0E)
            RadialGradient(colors: [.white.opacity(0.06), .clear],
                           center: .center, startRadius: 10, endRadius: 280)
            LinearGradient(stops: [.init(color: .white.opacity(0.09), location: 0),
                                   .init(color: .white.opacity(0.02), location: 0.28),
                                   .init(color: .clear, location: 0.5)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
            LinearGradient(colors: [.clear, .black.opacity(0.3)], startPoint: .center, endPoint: .bottom)
        }
        .allowsHitTesting(false)
    }
}

/// Smoked glass over the LEDs: almost black, a faint spill of their
/// light, and a soft reflection across the top.
struct LedScreenBackground: View {
    var body: some View {
        ZStack {
            Color.hex(0x070708)
            RadialGradient(colors: [.white.opacity(0.055), .clear],
                           center: .center, startRadius: 20, endRadius: 280)
            LinearGradient(stops: [.init(color: .white.opacity(0.08), location: 0),
                                   .init(color: .white.opacity(0.025), location: 0.3),
                                   .init(color: .clear, location: 0.55)],
                           startPoint: .top, endPoint: .bottom)
            LinearGradient(colors: [.clear, .black.opacity(0.35)], startPoint: .center, endPoint: .bottom)
        }
        .allowsHitTesting(false)
    }
}

/// Numbers on a seven-segment display, leaning a little like an LED clock.
/// Unlit segments stay faintly visible. Draws digits, ":", ".", "-" and
/// spaces; other characters are skipped.
struct SegmentText: View {
    let text: String
    var digitHeight: CGFloat = 60
    var maxWidth: CGFloat? = nil
    var color: Color = .white

    init(_ text: String, digitHeight: CGFloat = 60, maxWidth: CGFloat? = nil, color: Color = .white) {
        self.text = text
        self.digitHeight = digitHeight
        self.maxWidth = maxWidth
        self.color = color
    }

    private static let lean: CGFloat = 0.1   // horizontal shift per unit of height

    /// Segments a–g lit for each digit.
    private static let digits: [Character: String] = [
        "0": "abcdef", "1": "bc", "2": "abged", "3": "abgcd", "4": "fgbc",
        "5": "afgcd", "6": "afgedc", "7": "abc", "8": "abcdefg", "9": "abcdfg", "-": "g",
    ]

    private enum Glyph { case digit(String), colon, dot, space }

    private var glyphs: [Glyph] {
        text.compactMap { c in
            if let segments = Self.digits[c] { return .digit(segments) }
            switch c {
            case ":": return .colon
            case ".": return .dot
            case " ": return .space
            default:  return nil
            }
        }
    }

    private static func width(of glyph: Glyph, h: CGFloat) -> CGFloat {
        switch glyph {
        case .digit: return h * 0.5
        case .colon: return h * 0.16
        case .dot:   return h * 0.12
        case .space: return h * 0.3
        }
    }

    private func totalWidth(h: CGFloat) -> CGFloat {
        let glyphs = self.glyphs
        guard !glyphs.isEmpty else { return 0 }
        let gaps = CGFloat(glyphs.count - 1) * h * 0.13
        return glyphs.reduce(0) { $0 + Self.width(of: $1, h: h) } + gaps + h * Self.lean
    }

    private var height: CGFloat {
        var h = digitHeight
        if let maxWidth {
            let w = totalWidth(h: h)
            if w > maxWidth, w > 0 { h *= maxWidth / w }
        }
        return h
    }

    var body: some View {
        let h = height
        let glyphs = self.glyphs
        let t = h * 0.11                           // segment thickness
        Canvas { context, _ in
            var lit = Path()
            var ghost = Path()
            var x: CGFloat = 0
            func lean(_ p: CGPoint) -> CGPoint { CGPoint(x: p.x + (h - p.y) * Self.lean, y: p.y) }
            func segment(_ from: CGPoint, _ to: CGPoint) -> Path {
                // A long hexagon with pointed ends, a hair short of its neighbours.
                let gap = t * 0.25
                var path = Path()
                if from.y == to.y {
                    let x0 = from.x + gap, x1 = to.x - gap, y = from.y
                    path.addLines([CGPoint(x: x0, y: y), CGPoint(x: x0 + t / 2, y: y - t / 2),
                                   CGPoint(x: x1 - t / 2, y: y - t / 2), CGPoint(x: x1, y: y),
                                   CGPoint(x: x1 - t / 2, y: y + t / 2), CGPoint(x: x0 + t / 2, y: y + t / 2)].map(lean))
                } else {
                    let y0 = from.y + gap, y1 = to.y - gap, cx = from.x
                    path.addLines([CGPoint(x: cx, y: y0), CGPoint(x: cx + t / 2, y: y0 + t / 2),
                                   CGPoint(x: cx + t / 2, y: y1 - t / 2), CGPoint(x: cx, y: y1),
                                   CGPoint(x: cx - t / 2, y: y1 - t / 2), CGPoint(x: cx - t / 2, y: y0 + t / 2)].map(lean))
                }
                path.closeSubpath()
                return path
            }
            for (index, glyph) in glyphs.enumerated() {
                let w = Self.width(of: glyph, h: h)
                switch glyph {
                case .digit(let on):
                    let l = x + t / 2, r = x + w - t / 2
                    let top = t / 2, mid = h / 2, bottom = h - t / 2
                    let all: [(Character, Path)] = [
                        ("a", segment(CGPoint(x: l, y: top), CGPoint(x: r, y: top))),
                        ("b", segment(CGPoint(x: r, y: top), CGPoint(x: r, y: mid))),
                        ("c", segment(CGPoint(x: r, y: mid), CGPoint(x: r, y: bottom))),
                        ("d", segment(CGPoint(x: l, y: bottom), CGPoint(x: r, y: bottom))),
                        ("e", segment(CGPoint(x: l, y: mid), CGPoint(x: l, y: bottom))),
                        ("f", segment(CGPoint(x: l, y: top), CGPoint(x: l, y: mid))),
                        ("g", segment(CGPoint(x: l, y: mid), CGPoint(x: r, y: mid))),
                    ]
                    for (name, path) in all {
                        if on.contains(name) { lit.addPath(path) } else { ghost.addPath(path) }
                    }
                case .colon:
                    for y in [h * 0.32, h * 0.68] {
                        let c = lean(CGPoint(x: x + w / 2, y: y))
                        lit.addEllipse(in: CGRect(x: c.x - t * 0.6, y: c.y - t * 0.6, width: t * 1.2, height: t * 1.2))
                    }
                case .dot:
                    let c = lean(CGPoint(x: x + w / 2, y: h - t * 0.6))
                    lit.addEllipse(in: CGRect(x: c.x - t * 0.6, y: c.y - t * 0.6, width: t * 1.2, height: t * 1.2))
                case .space:
                    break
                }
                x += w + (index < glyphs.count - 1 ? h * 0.13 : 0)
            }
            context.fill(ghost, with: .color(color.opacity(0.07)))
            context.fill(lit, with: .color(color))
        }
        .frame(width: totalWidth(h: h), height: h)
        // LED bloom: a tight glow and a wide one.
        .shadow(color: color.opacity(0.55), radius: max(2, h * 0.04))
        .shadow(color: color.opacity(0.22), radius: max(4, h * 0.16))
        .accessibilityElement()
        .accessibilityLabel(text)
    }
}

/// Words on the LED display: narrow capitals in the display's light.
struct LedText: View {
    let text: String
    var size: CGFloat = 13
    var color: Color = .white

    init(_ text: String, size: CGFloat = 13, color: Color = .white) {
        self.text = text
        self.size = size
        self.color = color
    }

    var body: some View {
        Text(text.uppercased())
            .font(.system(size: size, weight: .semibold).width(.condensed))
            .tracking(size * 0.1)
            .foregroundStyle(color)
            .shadow(color: color.opacity(0.4), radius: size * 0.3)
            .multilineTextAlignment(.center)
    }
}

/// The clock ring as a circle of LED dashes. The clock face picks their
/// shape: Ticks has long marks every five, Dots is round, Bold is thick,
/// Elegant thin.
struct LedRing: View {
    let face: ClockFace
    let progress: Double
    let size: CGFloat
    var tint: Color = .white

    var body: some View {
        let count: Int
        let length: CGFloat
        let thickness: CGFloat
        switch face {
        case .classic: (count, length, thickness) = (60, size * 0.05, size * 0.014)
        case .ticks:   (count, length, thickness) = (60, size * 0.045, size * 0.012)
        case .dots:    (count, length, thickness) = (36, size * 0.026, size * 0.026)
        case .bold:    (count, length, thickness) = (40, size * 0.07, size * 0.03)
        case .elegant: (count, length, thickness) = (90, size * 0.04, size * 0.007)
        }
        let litCount = Int((progress * Double(count)).rounded(.down))

        return Canvas { context, canvas in
            let center = CGPoint(x: canvas.width / 2, y: canvas.height / 2)
            var lit = Path()
            var ghost = Path()
            for index in 0..<count {
                let long = face == .ticks && index % 5 == 0
                let len = long ? length * 1.6 : length
                let radius = size / 2 - length * 0.9 - 6
                let rect = CGRect(x: -thickness / 2, y: -radius - len / 2, width: thickness, height: len)
                let shape = Path(roundedRect: rect, cornerRadius: thickness / 2)
                let angle = Double(index) / Double(count) * 2 * .pi
                let transform = CGAffineTransform(translationX: center.x, y: center.y).rotated(by: angle)
                let placed = shape.applying(transform)
                if index < litCount { lit.addPath(placed) } else { ghost.addPath(placed) }
            }
            context.fill(ghost, with: .color(tint.opacity(0.1)))
            context.fill(lit, with: .color(tint))
        }
        .frame(width: size, height: size)
        .shadow(color: tint.opacity(0.5), radius: 3)
        .shadow(color: tint.opacity(0.2), radius: 9)
        .animation(.easeInOut(duration: 0.3), value: litCount)
    }
}

// MARK: - Paper display

/// A matte e-ink screen: warm light grey with a faint grain and the
/// shadow of the bezel along the top.
struct PaperScreenBackground: View {
    var body: some View {
        ZStack {
            Color.hex(0xE6E5E1)
            Canvas { context, size in
                // Fixed "random" grain, so it never shimmers between frames.
                var seed: UInt64 = 0x9E3779B97F4A7C15
                func next() -> CGFloat {
                    seed = seed &* 6364136223846793005 &+ 1442695040888963407
                    return CGFloat((seed >> 33) % 10_000) / 10_000
                }
                var grain = Path()
                // A screen squeezed to nothing has no grain (and no negative count).
                let count = max(0, Int(max(0, size.width) * max(0, size.height) / 90))
                for _ in 0..<count {
                    grain.addRect(CGRect(x: next() * size.width, y: next() * size.height, width: 0.8, height: 0.8))
                }
                context.fill(grain, with: .color(.black.opacity(0.07)))
            }
            LinearGradient(stops: [.init(color: .black.opacity(0.13), location: 0),
                                   .init(color: .clear, location: 0.06)],
                           startPoint: .top, endPoint: .bottom)
        }
        .drawingGroup()
        .allowsHitTesting(false)
    }
}

// MARK: - Flip display

/// The housing behind split-flap cards: matte black plastic.
struct FlipScreenBackground: View {
    var body: some View {
        ZStack {
            LinearGradient(colors: [.hex(0x1D1D1F), .hex(0x111112)], startPoint: .top, endPoint: .bottom)
            LinearGradient(colors: [.black.opacity(0.35), .clear], startPoint: .top, endPoint: .init(x: 0.5, y: 0.08))
        }
        .allowsHitTesting(false)
    }
}

/// One split-flap card. When its character changes, the top half of the
/// old card folds down and the new bottom half lands, as on a flip clock.
struct FlipCard: View {
    let character: String
    let width: CGFloat
    var dimmed = false

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var current: String = ""
    @State private var previous: String = ""
    @State private var topAngle: Double = 0      // old top half: 0 → -90
    @State private var bottomAngle: Double = 0   // new bottom half: 90 → 0

    private var height: CGFloat { width * 1.42 }

    var body: some View {
        ZStack {
            // Behind: the new top half and the old bottom half.
            face(current).mask(half(top: true))
            face(previous.isEmpty ? current : previous).mask(half(top: false))
            // Moving: the old top half falls away, then the new bottom half lands.
            face(previous.isEmpty ? current : previous)
                .mask(half(top: true))
                .rotation3DEffect(.degrees(topAngle), axis: (x: 1, y: 0, z: 0), anchor: .center, perspective: 0.45)
                .opacity(topAngle <= -89 ? 0 : 1)
            face(current)
                .mask(half(top: false))
                .rotation3DEffect(.degrees(bottomAngle), axis: (x: 1, y: 0, z: 0), anchor: .center, perspective: 0.45)
                .opacity(bottomAngle >= 89 ? 0 : 1)
            // The split and its hinge pins.
            Rectangle().fill(.black.opacity(0.75)).frame(height: max(1, height * 0.018))
            HStack {
                Capsule().fill(.black.opacity(0.6)).frame(width: width * 0.05, height: height * 0.09)
                Spacer()
                Capsule().fill(.black.opacity(0.6)).frame(width: width * 0.05, height: height * 0.09)
            }
            .padding(.horizontal, -width * 0.01)
        }
        .frame(width: width, height: height)
        .opacity(dimmed ? 0.55 : 1)
        .shadow(color: .black.opacity(0.5), radius: width * 0.06, y: width * 0.04)
        .onAppear {
            current = character
            previous = character
        }
        .onChange(of: character) { new in flip(to: new) }
        .accessibilityHidden(true)
    }

    private func flip(to new: String) {
        guard new != current else { return }
        previous = current
        current = new
        guard !reduceMotion else {
            previous = new
            return
        }
        topAngle = 0
        bottomAngle = 90
        withAnimation(.easeIn(duration: 0.14)) { topAngle = -90 }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.14) {
            withAnimation(.easeOut(duration: 0.16)) { bottomAngle = 0 }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.32) {
            if current == new { previous = new; topAngle = 0 }
        }
    }

    /// Clips a card to its top or bottom half.
    private func half(top: Bool) -> some View {
        VStack(spacing: 0) {
            Rectangle().opacity(top ? 1 : 0)
            Rectangle().opacity(top ? 0 : 1)
        }
    }

    private func face(_ text: String) -> some View {
        RoundedRectangle(cornerRadius: width * 0.12, style: .continuous)
            .fill(LinearGradient(colors: [.hex(0x363638), .hex(0x242426), .hex(0x1B1B1D)],
                                 startPoint: .top, endPoint: .bottom))
            .overlay {
                Text(text)
                    .font(.system(size: height * 0.74, weight: .bold, design: .rounded).monospacedDigit())
                    .foregroundStyle(Color.hex(0xF0F0EE))
                    .minimumScaleFactor(0.5)
                    .lineLimit(1)
            }
            .overlay {
                RoundedRectangle(cornerRadius: width * 0.12, style: .continuous)
                    .strokeBorder(LinearGradient(colors: [.white.opacity(0.14), .clear],
                                                 startPoint: .top, endPoint: .bottom), lineWidth: 1)
            }
    }
}

/// A row of flip cards for a time like "12:30". Digits get cards; colons
/// are two small dots. Cards shrink so the row fits `maxWidth`.
struct FlipText: View {
    let text: String
    var cardWidth: CGFloat = 40
    var maxWidth: CGFloat? = nil
    var dimmed = false

    init(_ text: String, cardWidth: CGFloat = 40, maxWidth: CGFloat? = nil, dimmed: Bool = false) {
        self.text = text
        self.cardWidth = cardWidth
        self.maxWidth = maxWidth
        self.dimmed = dimmed
    }

    private var width: CGFloat {
        let digits = CGFloat(text.filter(\.isNumber).count)
        let colons = CGFloat(text.filter { $0 == ":" }.count)
        let needed = digits * cardWidth * 1.08 + colons * cardWidth * 0.4
        guard let maxWidth, needed > maxWidth, needed > 0 else { return cardWidth }
        return cardWidth * maxWidth / needed
    }

    var body: some View {
        let w = width
        let characters = Array(text)
        HStack(spacing: w * 0.08) {
            ForEach(Array(characters.enumerated()), id: \.offset) { _, c in
                if c == ":" {
                    VStack(spacing: w * 0.32) {
                        Circle().frame(width: w * 0.14, height: w * 0.14)
                        Circle().frame(width: w * 0.14, height: w * 0.14)
                    }
                    .foregroundStyle(Color.hex(0xF0F0EE).opacity(dimmed ? 0.4 : 0.75))
                    .frame(width: w * 0.24)
                } else if c.isNumber {
                    FlipCard(character: String(c), width: w, dimmed: dimmed)
                }
            }
        }
        .accessibilityElement()
        .accessibilityLabel(text)
    }
}

/// How far along a Flip display is: a strip under the cards, shaped by the
/// clock face (a bar, ticks, dots, a thick bar or a hairline).
struct FlipProgress: View {
    let face: ClockFace
    let progress: Double
    let width: CGFloat
    var tint: Color = .hex(0xF0F0EE)

    var body: some View {
        switch face {
        case .ticks, .dots:
            let count = face == .ticks ? 30 : 20
            let lit = Int((progress * Double(count)).rounded(.down))
            HStack(spacing: 0) {
                ForEach(0..<count, id: \.self) { index in
                    Group {
                        if face == .dots {
                            Circle().frame(width: 6, height: 6)
                        } else {
                            Capsule().frame(width: 2.5, height: index % 5 == 0 ? 14 : 9)
                        }
                    }
                    .foregroundStyle(index < lit ? tint : .white.opacity(0.18))
                    .frame(maxWidth: .infinity)
                }
            }
            .frame(width: width, height: 14)
            .animation(.easeInOut(duration: 0.3), value: lit)
        default:
            let thickness: CGFloat = face == .bold ? 10 : (face == .elegant ? 2 : 5)
            ZStack(alignment: .leading) {
                Capsule().fill(.white.opacity(0.14))
                Capsule().fill(tint)
                    .frame(width: max(thickness, width * progress))
                    .opacity(progress > 0 ? 1 : 0)
            }
            .frame(width: width, height: thickness)
            .animation(.easeInOut(duration: 0.4), value: progress)
        }
    }
}
