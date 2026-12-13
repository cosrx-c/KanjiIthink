//
//  ContentView.swift
//  Sumi — kanji, one card at a time.
//
//  Design principle: munkens mat, the monk's meal — serve only what
//  nourishes. Every screen offers one thing to do; scheduling, pacing,
//  catch-up, error analysis, writing unlocks and reminders run out of sight.
//
//  Interaction: study is one full-screen vertical feed with no buttons —
//  tap reveals, swipe up for next, down for back, right for Forgot, left to
//  save, double-tap for Easy, hold for stroke order and sound, pinch to
//  close. Touch is recognized by UIKit's gesture recognizers (GestureSurface),
//  so taps, holds and swipes never fight; motion uses springs that inherit
//  the finger's velocity; haptics and speech land on the same frame as the
//  visual they belong to. Every gesture also has a keyboard key and a
//  VoiceOver action.
//
//  Look: ink, light and water. Every surface sits on one ladder — the
//  page, a sheet lying on it, a well pressed into it — told apart by light,
//  not by borders: sheets catch light along their top edge and cast two warm
//  shadows, wells hold a soft inner shadow, and the one accent blooms where
//  something is alive. Behind everything a wash of soft pastel drifts like
//  pigment in water, and its colour means something: the hour on Today, a
//  cool light while studying, amber when the day is done, a level's own hue
//  on its kanji. Whatever is alive is written in ink — rules, rings and
//  kanji draw themselves as they arrive or scroll into view. Whatever
//  floats is glass: one bar at the bottom that holds only what the moment
//  needs, and the menu that grows out of it. Dark mode is true black, with
//  surfaces lightening as they rise.
//
//  Everything lives in this file so it syncs cleanly through Swift
//  Playgrounds and GitHub:
//
//    1. Design system      ink and paper, type, materials, motion, haptics, speech
//    2. Content model      kanji, words, passages, look-alikes (JSON-backed)
//    3. Language helpers   furigana markup, kana and romaji conversion
//    4. Memory model       FSRS-6 scheduler and the study-day clock
//    5. Store              persistence, progress, statistics, import/export
//    6. Sessions           the study queue, combos, undo, context cards
//    7. Screens            the bar, Today, Kanji and Read, the study deck, the menu, onboarding
//    8. Built-in content   the starter pack (with KanjiVG strokes) as JSON
//
//  The research behind each decision is in docs/RESEARCH.md at the root
//  of the repository (next to this Sumi.swiftpm package).
//

import SwiftUI
import CoreHaptics
import CoreMotion
import AVFoundation
import UniformTypeIdentifiers
import UserNotifications
import UIKit

// MARK: - 1. Design system
//
// The look: sumi ink on washi paper. Warm off-white paper by day, true
// black by night. One indigo accent (藍) marks what can be acted on;
// vermilion (朱) only ever means "forgot", matcha only "right". English is
// set in San Francisco — with New York, Apple's serif, for a few display
// lines — and Japanese in Hiragino. Spacing sits on a 4-pt grid and moves
// in steps of 8; corner radii are concentric with the display's.

/// Spacing on a 4-pt grid.
enum Space {
    static let xxs: CGFloat = 4
    static let xs: CGFloat = 8
    static let s: CGFloat = 12
    static let m: CGFloat = 16
    static let l: CGFloat = 20
    static let xl: CGFloat = 24
    static let xxl: CGFloat = 32
    static let xxxl: CGFloat = 48
}

enum Radius {
    static let chip: CGFloat = 10
    static let control: CGFloat = 14
    static let well: CGFloat = 16
    static let tile: CGFloat = 18
    static let card: CGFloat = 24
    static let sheet: CGFloat = 32
}

/// Tracking is set per size, as Apple sets it: large display text closes
/// up, small capitals open out, body text is left alone.
enum Tracking {
    static let display: CGFloat = -0.7
    static let title: CGFloat = -0.3
    static let caption: CGFloat = 1.1
}

enum Metrics {
    /// Comfortable line length for reading (about 35 Japanese characters).
    static let readableWidth: CGFloat = 600
    /// Wider column for grids on iPad and the inner display of iPhone Duo.
    static let gridWidth: CGFloat = 900
    /// Primary actions stay thumb-sized instead of stretching across iPad.
    static let actionWidth: CGFloat = 420
    static let minTap: CGFloat = 44
    static let buttonHeight: CGFloat = 50
}

/// The floating bar at the bottom of the screen, and the room content
/// leaves for it.
enum NavMetrics {
    /// Height while it shows the places or a screen's own controls.
    static let height: CGFloat = 58
    /// Height once it has stepped back to two small circles.
    static let compact: CGFloat = 48
    static let gap: CGFloat = 8
    static let margin: CGFloat = 20
    static let maxWidth: CGFloat = 430
    /// Space a screen leaves beneath its last line or its button, so
    /// nothing comes to rest under the bar.
    static let clearance: CGFloat = 84
}

extension UIColor {
    convenience init(hex: UInt32, alpha: CGFloat = 1) {
        self.init(red: CGFloat((hex >> 16) & 0xFF) / 255,
                  green: CGFloat((hex >> 8) & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255,
                  alpha: alpha)
    }
}

extension Color {
    init(hex: UInt32) {
        self.init(uiColor: UIColor(hex: hex))
    }

    /// A color that adapts to light/dark appearance and to Increase Contrast.
    static func dynamic(_ light: UInt32, _ dark: UInt32,
                        highLight: UInt32? = nil, highDark: UInt32? = nil) -> Color {
        Color(uiColor: UIColor { traits in
            let high = traits.accessibilityContrast == .high
            if traits.userInterfaceStyle == .dark {
                return UIColor(hex: high ? (highDark ?? dark) : dark)
            }
            return UIColor(hex: high ? (highLight ?? light) : light)
        })
    }

    /// A see-through color with its own strength in light and dark.
    static func translucent(light: UInt32, lightAlpha: CGFloat, dark: UInt32, darkAlpha: CGFloat) -> Color {
        Color(uiColor: UIColor { traits in
            if traits.userInterfaceStyle == .dark {
                return UIColor(hex: dark, alpha: darkAlpha)
            }
            return UIColor(hex: light, alpha: lightAlpha)
        })
    }
}

/// Ink and paper, on one ladder of light.
///
/// Every surface is a step on it: the page, a sheet lying on the page, a
/// well pressed into whatever it sits on. By day the steps are warm
/// off-whites a few percent apart in lightness — just enough for the eye
/// to read "lying on" and "pressed in" without a border. By night the
/// ladder inverts, as it does for real objects under a lamp: the page is
/// black, and a surface lightens as it rises. Text is warm grey rather
/// than pure neutral so it sits in the paper instead of on it; every pair
/// keeps at least 4.5:1 contrast, and Increase Contrast deepens them.
enum Palette {
    /// The page: washi by day, true black by night (OLED, and calm).
    static let paper = Color.dynamic(0xF6F3EC, 0x000000, highLight: 0xFFFFFF, highDark: 0x000000)
    /// A sheet lying on the page — cards, tiles, rows.
    static let card = Color.dynamic(0xFFFEFB, 0x1B1A18, highLight: 0xFFFFFF, highDark: 0x272624)
    /// A raised control surface: chips and pills that sit on the page.
    static let surface = Color.dynamic(0xF0ECE3, 0x262523, highLight: 0xE6E0D4, highDark: 0x33312E)
    /// A recess in whatever it sits on: fields, wells, the unlearned tile.
    static let well = Color.dynamic(0xEFEBE2, 0x0F0F0E, highLight: 0xE2DCCF, highDark: 0x080808)
    static let sunken = Color.dynamic(0xE8E3D9, 0x0C0C0B, highLight: 0xDCD5C8, highDark: 0x161615)
    /// Ink at a few percent: a fill that works on any surface, the way the
    /// system's own fills are translucent.
    static let fill = Color.translucent(light: 0x2A2118, lightAlpha: 0.06, dark: 0xFFFFFF, darkAlpha: 0.08)
    static let fill2 = Color.translucent(light: 0x2A2118, lightAlpha: 0.1, dark: 0xFFFFFF, darkAlpha: 0.13)
    static let hairline = Color.dynamic(0xE3DED4, 0x2E2D2A, highLight: 0xB7B0A3, highDark: 0x4B4946)
    /// The thin edge of a sheet: a shadow line by day, a lit line by night.
    static let edge = Color.translucent(light: 0x2A2118, lightAlpha: 0.08, dark: 0xFFFFFF, darkAlpha: 0.1)
    /// Light catching the top edge of a sheet.
    static let edgeLight = Color.translucent(light: 0xFFFFFF, lightAlpha: 0.9, dark: 0xFFFFFF, darkAlpha: 0.14)
    /// Shadows carry the paper's warmth by day; by night they are black.
    static let shadow = Color.dynamic(0x3A2C1C, 0x000000)
    static let ink = Color.dynamic(0x1E1C19, 0xF3F0E9, highLight: 0x000000, highDark: 0xFFFFFF)
    static let ink2 = Color.dynamic(0x67625A, 0xA8A399, highLight: 0x433F38, highDark: 0xD2CDC3)
    static let ink3 = Color.dynamic(0x968F83, 0x7A766F, highLight: 0x67625A, highDark: 0x9C978D)
    /// 藍 — the one colour that means "you can act on this".
    static let accent = Color.dynamic(0x2D4F9E, 0x9DB3EE, highLight: 0x1E3A7A, highDark: 0xB9CAF6)
    /// The deeper end of the accent, for the bottom of a filled control.
    static let accentDeep = Color.dynamic(0x24418A, 0x7D97DC, highLight: 0x172F68, highDark: 0x9DB3EE)
    static let onAccent = Color.dynamic(0xFFFFFF, 0x0D1530)
    static let shu = Color.dynamic(0xC2412D, 0xF08A74, highLight: 0x9C2E1D, highDark: 0xF6A897)
    static let matcha = Color.dynamic(0x3F7A3A, 0x94C98A, highLight: 0x2C5E28, highDark: 0xB5DDAD)
    static let kohaku = Color.dynamic(0x9A6A0B, 0xE5B65A, highLight: 0x7A5208, highDark: 0xF0CC85)
    static let asagi = Color.dynamic(0x2A7F8F, 0x7CC4D1, highLight: 0x1B6170, highDark: 0xA6DAE3)
    static let murasaki = Color.dynamic(0x6B4E9B, 0xB79BE0, highLight: 0x523780, highDark: 0xCDB8EE)
    static let sakura = Color.dynamic(0xD6336C, 0xF27BA6, highLight: 0xAD1F52, highDark: 0xF7A3C2)
    static let canvas = paper
    /// Light that follows a finger or the pointer across a card.
    static let glow = Color.translucent(light: 0x2D4F9E, lightAlpha: 0.075, dark: 0xFFFFFF, darkAlpha: 0.075)
}

/// Japanese typefaces bundled with iOS. Kanji are always set in Hiragino so
/// they render with Japanese glyph shapes, never Chinese fallbacks — a real
/// problem on devices whose language isn't Japanese (Han unification).
enum JPFace: String, Codable, CaseIterable, Identifiable {
    case gothic, mincho, rounded

    var id: String { rawValue }

    var title: String {
        switch self {
        case .gothic: return "Gothic"
        case .mincho: return "Mincho"
        case .rounded: return "Rounded"
        }
    }

    func fontName(bold: Bool) -> String {
        switch self {
        case .gothic: return bold ? "HiraginoSans-W6" : "HiraginoSans-W3"
        case .mincho: return bold ? "HiraMinProN-W6" : "HiraMinProN-W3"
        case .rounded: return "HiraMaruProN-W4"
        }
    }
}

extension Font {
    /// Japanese text that scales with Dynamic Type.
    static func jp(_ size: CGFloat, bold: Bool = false, face: JPFace = .gothic,
                   relativeTo style: Font.TextStyle = .body) -> Font {
        .custom(face.fontName(bold: bold), size: size, relativeTo: style)
    }

    /// Japanese text at an exact size (hero glyphs that are already clamped).
    static func jpFixed(_ size: CGFloat, bold: Bool = false, face: JPFace = .gothic) -> Font {
        .custom(face.fontName(bold: bold), fixedSize: size)
    }

    /// New York, Apple's serif, for the few display lines that set the
    /// tone. It scales with Dynamic Type like any text style.
    static func display(_ style: Font.TextStyle, weight: Font.Weight = .semibold) -> Font {
        .system(style, design: .serif, weight: weight)
    }

    /// SF Pro Rounded for numbers that are meant to be read at a glance.
    static func figure(_ style: Font.TextStyle, weight: Font.Weight = .semibold) -> Font {
        .system(style, design: .rounded, weight: weight)
    }
}

extension View {
    /// Centers content in a comfortable reading column on wide screens.
    func readableColumn() -> some View {
        frame(maxWidth: Metrics.readableWidth).frame(maxWidth: .infinity)
    }

    /// Caps an action area at thumb size and centers it.
    func actionColumn() -> some View {
        frame(maxWidth: Metrics.actionWidth).frame(maxWidth: .infinity)
    }

    /// Lifts a sheet of paper off the page (see `Elevation`).
    func elevation(_ level: CGFloat = 1) -> some View {
        modifier(Elevation(level: level))
    }
}

/// A small caps caption that names a task without competing with it.
/// Tracking opens up as caps get small, as Apple's own captions do.
struct Caption: View {
    let text: String
    var color: Color = Palette.ink2
    /// Lines it may wrap onto when the type is large, rather than cutting
    /// words off; one by default.
    var lines: Int = 1

    var body: some View {
        Text(text.uppercased())
            .font(.caption.weight(.semibold))
            .tracking(Tracking.caption)
            .foregroundStyle(color)
            .lineLimit(lines)
    }
}

/// A hairline that writes itself from its leading edge — once when its
/// screen arrives, and again each time it scrolls into view. Every rule in
/// the app is this one line, so the eye learns it as the brush's.
struct InkRule: View {
    var color: Color = Palette.hairline
    var weight: CGFloat = 1
    @State private var drawn = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Capsule()
            .fill(color)
            .frame(height: weight)
            .frame(maxWidth: .infinity)
            .scaleEffect(x: drawn || reduceMotion ? 1 : 0, y: 1, anchor: .leading)
            .scrollTransition(.animated(Motion.draw)) { content, phase in
                content.scaleEffect(x: phase.isIdentity ? 1 : 0, y: 1, anchor: .leading)
            }
            .onAppear {
                withAnimation(Motion.draw.delay(0.2)) { drawn = true }
            }
            .accessibilityHidden(true)
    }
}

/// The one way a section is introduced anywhere in the app: sometimes a
/// kanji numeral, a caption, a rule that draws itself out to the margin,
/// and sometimes a quiet count at the end of it. Same place, same size,
/// same colour on every screen, so the eye learns it once.
struct SectionHeader: View {
    let title: String
    var trailing: String? = nil
    /// A kanji numeral — 一, 二, 三 — that numbers the section.
    var ordinal: String? = nil

    static let numerals = ["一", "二", "三", "四", "五", "六", "七", "八", "九", "十"]

    var body: some View {
        HStack(alignment: .center, spacing: Space.xs) {
            if let ordinal = ordinal {
                Text(ordinal)
                    .font(.jp(13, bold: true, relativeTo: .caption))
                    .foregroundStyle(Palette.accent)
                    .accessibilityHidden(true)
            }
            Caption(text: title)
                .layoutPriority(1)
            InkRule()
            if let trailing = trailing {
                Text(trailing)
                    .font(.footnote.weight(.medium))
                    .monospacedDigit()
                    .foregroundStyle(Palette.ink2)
                    .lineLimit(1)
                    .layoutPriority(1)
            }
        }
        .padding(.leading, Space.xxs)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

/// Motion in Apple's terms: springs that start from where things are,
/// inherit the finger's velocity, project momentum and resist at the edges.
///
/// Two rules decide how much motion anything gets.
///
///   · The Doherty threshold. Whatever answers a touch starts on the same
///     frame and has settled within 0.4 s, and nothing ever waits for an
///     animation to finish — a new touch takes over from the old motion.
///   · Frequency of use. The more often something happens, the plainer its
///     motion: a page turn, a reveal, a tab or the bar stepping back is
///     quick and critically damped. Overshoot, squash and keyframed
///     flourishes are kept for the rare moments that should be felt — a
///     heart, a seal pressed at the end, the day's ring closing, a run of
///     ten — so they keep their meaning (exaggeration, peak–end).
enum Motion {
    /// Critically damped — for things that simply settle.
    static let settle = Animation.spring(duration: 0.32, bounce: 0)
    /// A touch of overshoot, only after a gesture carried momentum.
    static let flick = Animation.spring(duration: 0.38, bounce: 0.15)
    /// Answers arriving on a reveal — the most frequent motion in the app,
    /// so the plainest: fast, barely any overshoot.
    static let reveal = Animation.spring(duration: 0.34, bounce: 0.06)
    /// A control answering a touch: quick, no overshoot.
    static let press = Animation.spring(duration: 0.2, bounce: 0)
    /// Glass changing shape: a little overshoot, as a drop of water has.
    static let liquid = Animation.spring(duration: 0.46, bounce: 0.2)
    /// Glass that changes size often — the bar stepping back as you read,
    /// a tab changing — is over quickly, without a wobble.
    static let glide = Animation.spring(duration: 0.3, bounce: 0)
    /// The two edges of a sliding highlight: the one in front leaves at
    /// once, the one behind follows and overshoots a little. The gap
    /// between them is the stretch.
    static let lead = Animation.spring(duration: 0.24, bounce: 0.1)
    static let trail = Animation.spring(duration: 0.42, bounce: 0.24)
    /// A line being drawn: quick off the mark, slowing as the brush lifts.
    static let draw = Animation.easeOut(duration: 0.7)

    /// A piece of a screen arriving the first time it's seen, a beat after
    /// the piece before it — the whole sequence inside the 0.4 s budget.
    static func arrival(_ order: Int) -> Animation {
        reveal.delay(0.02 + Double(order) * 0.05)
    }

    /// A page turn that continues at the finger's speed. `velocity` is
    /// relative: points per second divided by the distance left to travel.
    static func page(velocity: Double) -> Animation {
        .interpolatingSpring(duration: 0.36, bounce: 0, initialVelocity: velocity)
    }

    /// Apple's rubber-band curve: the further past the edge, the less the
    /// content follows.
    static func rubberband(_ overshoot: CGFloat, dimension: CGFloat, constant: CGFloat = 0.55) -> CGFloat {
        guard dimension > 0 else { return 0 }
        let distance = abs(overshoot)
        let resisted = (distance * dimension * constant) / (dimension + constant * distance)
        return overshoot < 0 ? -resisted : resisted
    }

    /// Where a flick comes to rest (UIScrollView's fast deceleration).
    static func project(_ velocity: CGFloat, decelerationRate: CGFloat = 0.99) -> CGFloat {
        (velocity / 1000) * decelerationRate / (1 - decelerationRate)
    }
}

/// Haptics use the system's documented meanings — selection for "this will
/// commit", impact for things snapping into place, notifications only for
/// real outcomes — plus a few Core Haptics patterns for moments that deserve
/// their own feel: a brush touching paper on every stroke, a heart that
/// pops, two dull knocks for "forgot". All of it can be switched off.
enum Haptics {
    static var enabled = true
    private static var engine: CHHapticEngine?
    private static var player: CHHapticPatternPlayer?
    private static let supportsCustom = CHHapticEngine.capabilitiesForHardware().supportsHaptics

    /// iPad has no Taptic Engine, so Settings hides the switch there.
    static var isSupported: Bool { supportsCustom }

    /// Stops a pattern in progress, such as the stroke taps when a hold ends.
    static func stop() {
        try? player?.stop(atTime: CHHapticTimeImmediate)
        player = nil
    }

    static func success() {
        guard enabled else { return }
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }

    static func error() {
        guard enabled else { return }
        UINotificationFeedbackGenerator().notificationOccurred(.error)
    }

    static func warning() {
        guard enabled else { return }
        UINotificationFeedbackGenerator().notificationOccurred(.warning)
    }

    static func tap() {
        guard enabled else { return }
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }

    static func soft() {
        guard enabled else { return }
        UIImpactFeedbackGenerator(style: .soft).impactOccurred()
    }

    static func rigid() {
        guard enabled else { return }
        UIImpactFeedbackGenerator(style: .rigid).impactOccurred(intensity: 0.7)
    }

    static func medium() {
        guard enabled else { return }
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
    }

    /// A value is about to change — the swipe will commit if released now.
    static func tick() {
        guard enabled else { return }
        UISelectionFeedbackGenerator().selectionChanged()
    }

    /// A page settling into place — barely there, like a detent.
    static func snap() {
        guard enabled else { return }
        UIImpactFeedbackGenerator(style: .soft).impactOccurred(intensity: 0.55)
    }

    /// One soft touch at the start of each stroke, in time with the drawing.
    static func strokes(count: Int, interval: TimeInterval) {
        guard count > 0 else { return }
        let events = (0..<count).map { index in
            transient(at: Double(index) * interval, intensity: 0.45, sharpness: 0.2)
        }
        play(events)
    }

    /// The heart: a quick, rising double pop.
    static func heart() {
        play([transient(at: 0, intensity: 0.55, sharpness: 0.45),
              transient(at: 0.09, intensity: 1, sharpness: 0.75)])
    }

    /// Forgot: two low, dull knocks.
    static func forgot() {
        play([transient(at: 0, intensity: 0.75, sharpness: 0.12),
              transient(at: 0.12, intensity: 0.5, sharpness: 0.08)])
    }

    /// Saved: one crisp click.
    static func saved() {
        play([transient(at: 0, intensity: 0.85, sharpness: 0.9)])
    }

    private static func transient(at time: TimeInterval, intensity: Float, sharpness: Float) -> CHHapticEvent {
        CHHapticEvent(eventType: .hapticTransient,
                      parameters: [CHHapticEventParameter(parameterID: .hapticIntensity, value: intensity),
                                   CHHapticEventParameter(parameterID: .hapticSharpness, value: sharpness)],
                      relativeTime: time)
    }

    private static func play(_ events: [CHHapticEvent]) {
        guard enabled else { return }
        guard supportsCustom else {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            return
        }
        do {
            let engine = try runningEngine()
            let next = try engine.makePlayer(with: CHHapticPattern(events: events, parameters: []))
            stop()
            try next.start(atTime: CHHapticTimeImmediate)
            player = next
        } catch {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
        }
    }

    private static func runningEngine() throws -> CHHapticEngine {
        if let engine = engine {
            try engine.start()
            return engine
        }
        let created = try CHHapticEngine()
        created.playsHapticsOnly = true
        created.isAutoShutdownEnabled = true
        created.resetHandler = {
            try? Haptics.engine?.start()
        }
        try created.start()
        engine = created
        return created
    }
}

/// Japanese speech from the best voice installed — Premium, then Enhanced,
/// then the default — or the voice chosen in Settings. Automatic playback
/// respects the Ring/Silent switch (like video feeds); a deliberate gesture
/// plays even in silent mode (like Dictionary). Callers pass kana so the
/// voice never guesses a kanji reading.
///
/// Only ever used from the main thread, so the unchecked conformance (which
/// the delegate protocol requires) is safe.
final class Speaker: NSObject, AVSpeechSynthesizerDelegate, @unchecked Sendable {
    static let shared = Speaker()
    /// Identifier of the voice picked in Settings; empty means automatic.
    static var preferredVoiceID = ""
    private let synthesizer = AVSpeechSynthesizer()
    /// The utterance in the air, so only its own ending is reported.
    private var current: AVSpeechUtterance? = nil
    /// Called on the main thread when the latest thing said ends or is stopped.
    var onFinish: (() -> Void)? = nil

    override init() {
        super.init()
        synthesizer.delegate = self
    }

    /// Installed Japanese voices, best quality first.
    static var japaneseVoices: [AVSpeechSynthesisVoice] {
        AVSpeechSynthesisVoice.speechVoices()
            .filter { $0.language == "ja-JP" }
            .sorted { lhs, rhs in
                lhs.quality.rawValue == rhs.quality.rawValue
                    ? lhs.name < rhs.name
                    : lhs.quality.rawValue > rhs.quality.rawValue
            }
    }

    static func qualityName(_ quality: AVSpeechSynthesisVoiceQuality) -> String {
        switch quality {
        case .premium: return "Premium"
        case .enhanced: return "Enhanced"
        default: return "Standard"
        }
    }

    private var voice: AVSpeechSynthesisVoice? {
        let voices = Speaker.japaneseVoices
        if !Speaker.preferredVoiceID.isEmpty,
           let chosen = voices.first(where: { $0.identifier == Speaker.preferredVoiceID }) {
            return chosen
        }
        return voices.first ?? AVSpeechSynthesisVoice(language: "ja-JP")
    }

    func say(_ text: String, deliberate: Bool = true) {
        guard !text.isEmpty else { return }
        let session = AVAudioSession.sharedInstance()
        if deliberate {
            try? session.setCategory(.playback, mode: .spokenAudio, options: [.duckOthers])
        } else {
            try? session.setCategory(.ambient, mode: .spokenAudio, options: [.mixWithOthers])
        }
        try? session.setActive(true)
        if synthesizer.isSpeaking { synthesizer.stopSpeaking(at: .immediate) }
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = voice
        utterance.rate = AVSpeechUtteranceDefaultSpeechRate * 0.92
        utterance.preUtteranceDelay = 0
        current = utterance
        synthesizer.speak(utterance)
    }

    func stop() {
        if synthesizer.isSpeaking { synthesizer.stopSpeaking(at: .word) }
    }

    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        ended(utterance)
    }

    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        ended(utterance)
    }

    private func ended(_ utterance: AVSpeechUtterance) {
        DispatchQueue.main.async {
            guard utterance === self.current else { return }
            self.current = nil
            self.onFinish?()
        }
    }
}

// MARK: Materials

extension View {
    /// Liquid Glass on iOS 26; before that, frosted glass — a thin
    /// material with a lit edge and a soft shadow. Only for the floating,
    /// functional layer (chips, pills, controls), never for content.
    @ViewBuilder
    func glassBackground<S: Shape>(_ shape: S, tint: Color? = nil, interactive: Bool = false) -> some View {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            self.glassEffect(LiquidGlass.make(tint: tint, interactive: interactive), in: shape)
        } else {
            self.modifier(FrostedGlass(shape: shape, tint: tint))
        }
        #else
        self.modifier(FrostedGlass(shape: shape, tint: tint))
        #endif
    }

}

/// Glass shapes that belong to one object. On iOS 26 they are rendered
/// together, so they can pool, part and change shape like drops of the
/// same water; before that they simply sit side by side.
struct GlassGroup<Content: View>: View {
    var spacing: CGFloat = 8
    @ViewBuilder var content: () -> Content

    var body: some View {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            GlassEffectContainer(spacing: spacing) {
                content()
            }
        } else {
            content()
        }
        #else
        content()
        #endif
    }
}

extension View {
    /// The filled capsule behind a screen's one primary action: Liquid
    /// Glass stained with the accent on iOS 26, the lit accent pill before.
    @ViewBuilder
    func prominentCapsule() -> some View {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            self.glassEffect(Glass.regular.tint(Palette.accent).interactive(), in: Capsule())
        } else {
            self.modifier(ProminentFill())
        }
        #else
        self.modifier(ProminentFill())
        #endif
    }

    /// A sheet that rests part-way up the screen. On iOS 26 the system
    /// makes it Liquid Glass with corners concentric to the display, so
    /// nothing is overridden; before that it is frosted, with the app's
    /// own sheet radius.
    @ViewBuilder
    func sheetChrome() -> some View {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            self.presentationDragIndicator(.visible)
        } else {
            self.presentationDragIndicator(.visible)
                .presentationCornerRadius(Radius.sheet)
                .presentationBackground(.regularMaterial)
        }
        #else
        self.presentationDragIndicator(.visible)
            .presentationCornerRadius(Radius.sheet)
            .presentationBackground(.regularMaterial)
        #endif
    }

    /// What the menu is printed on. Before iOS 26 it is a sheet of the
    /// app's own paper; from iOS 26 it is left clear, so the system's
    /// Liquid Glass shows through.
    @ViewBuilder
    func menuBackdrop() -> some View {
        if #available(iOS 26.0, *) {
            self
        } else {
            self.background(Palette.paper)
        }
    }

    /// Marks the view a screen will grow out of (iOS 18 and later).
    @ViewBuilder
    func zoomSource(_ id: String, in namespace: Namespace.ID?) -> some View {
        #if compiler(>=6.0)
        if #available(iOS 18.0, *), let namespace = namespace {
            self.matchedTransitionSource(id: id, in: namespace)
        } else {
            self
        }
        #else
        self
        #endif
    }

    /// Opens a pushed screen out of the tile or row that led to it, and
    /// folds it back there — one transition for every way in (iOS 18 and
    /// later; a plain push before).
    @ViewBuilder
    func zoomDestination(_ id: String, in namespace: Namespace.ID?) -> some View {
        #if compiler(>=6.0)
        if #available(iOS 18.0, *), let namespace = namespace {
            self.navigationTransition(.zoom(sourceID: id, in: namespace))
        } else {
            self
        }
        #else
        self
        #endif
    }

    /// The menu grows out of its button, as surfaces on iOS 26 do.
    @ViewBuilder
    func morphsFromSource(_ id: String, in namespace: Namespace.ID?) -> some View {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *), let namespace = namespace {
            self.navigationTransition(.zoom(sourceID: id, in: namespace))
        } else {
            self
        }
        #else
        self
        #endif
    }
}

/// The namespace shared by a zoom's two ends: the tile that is tapped and
/// the screen it becomes.
private struct ZoomNamespaceKey: EnvironmentKey {
    static let defaultValue: Namespace.ID? = nil
}

extension EnvironmentValues {
    var zoomNamespace: Namespace.ID? {
        get { self[ZoomNamespaceKey.self] }
        set { self[ZoomNamespaceKey.self] = newValue }
    }
}

#if compiler(>=6.2)
@available(iOS 26.0, *)
enum LiquidGlass {
    static func make(tint: Color?, interactive: Bool) -> Glass {
        var glass = Glass.regular
        if let tint = tint { glass = glass.tint(tint) }
        if interactive { glass = glass.interactive() }
        return glass
    }
}
#endif

/// Glass before iOS 26. Reduce Transparency makes it solid.
struct FrostedGlass<S: Shape>: ViewModifier {
    let shape: S
    var tint: Color?
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    func body(content: Content) -> some View {
        let dark = scheme == .dark
        return content
            .background {
                ZStack {
                    if reduceTransparency {
                        shape.fill(Palette.card)
                    } else {
                        shape.fill(.regularMaterial)
                    }
                    if let tint = tint {
                        shape.fill(tint.opacity(0.14))
                    }
                }
            }
            .overlay {
                shape.stroke(LinearGradient(colors: [Color.white.opacity(dark ? 0.22 : 0.75),
                                                     Color.white.opacity(dark ? 0.04 : 0.2)],
                                            startPoint: .top, endPoint: .bottom),
                             lineWidth: 0.75)
                    .allowsHitTesting(false)
            }
            .shadow(color: Color.black.opacity(dark ? 0.35 : 0.07), radius: 14, x: 0, y: 6)
    }
}

/// Two shadows, as real paper has: a tight contact shadow and a wide, soft
/// ambient one, both in the warm tone of the paper so they never go
/// muddy. Deeper in dark mode, where shadows need more to read.
struct Elevation: ViewModifier {
    var level: CGFloat = 1
    @Environment(\.colorScheme) private var scheme

    func body(content: Content) -> some View {
        let dark = scheme == .dark
        let contact: Double = (dark ? 0.55 : 0.06) * Double(level)
        let ambient: Double = (dark ? 0.6 : 0.08) * Double(level)
        return content
            .shadow(color: Palette.shadow.opacity(contact), radius: 1, x: 0, y: 1)
            .shadow(color: Palette.shadow.opacity(ambient), radius: 22 * level, x: 0, y: 10 * level)
    }
}

/// Light along the top edge of a sheet, as on paper under a lamp: a
/// bright line at the top that fades out by a third of the way down, over
/// a hairline all the way round. It is what makes a sheet read as lying on
/// the page rather than drawn on it.
struct LitEdge<S: InsettableShape>: ViewModifier {
    let shape: S
    var strength: Double = 1

    func body(content: Content) -> some View {
        content
            .overlay {
                shape.strokeBorder(Palette.edge, lineWidth: 1)
                    .allowsHitTesting(false)
            }
            .overlay {
                shape.strokeBorder(LinearGradient(colors: [Palette.edgeLight.opacity(strength), Color.clear],
                                                  startPoint: .top, endPoint: UnitPoint(x: 0.5, y: 0.4)),
                                   lineWidth: 1)
                    .allowsHitTesting(false)
            }
    }
}

/// A sheet of paper on the page: card colour, optional grain, a lit top
/// edge and two warm shadows. Rows, tiles, panels and cards are all this
/// one thing at different sizes.
struct SheetSurface: ViewModifier {
    var radius: CGFloat = Radius.card
    var level: CGFloat = 0.5
    var grain = false

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        return content
            .background {
                if grain {
                    PaperGrain(strength: 0.7)
                        .clipShape(shape)
                }
            }
            .background {
                shape.fill(Palette.card)
                    .elevation(level)
            }
            .modifier(LitEdge(shape: shape))
    }
}

/// A well pressed into whatever it sits on: a shade darker, with a soft
/// inner shadow at the top where the surface turns down, and a hairline
/// rim. Fields, the word list on a lesson card, tiles not yet learned.
struct WellSurface<S: InsettableShape>: ViewModifier {
    let shape: S
    @Environment(\.colorScheme) private var scheme

    func body(content: Content) -> some View {
        let dark = scheme == .dark
        return content
            .background {
                shape.fill(Palette.well.shadow(.inner(color: Palette.shadow.opacity(dark ? 0.7 : 0.09),
                                                      radius: 4, x: 0, y: 2)))
            }
            .overlay {
                shape.strokeBorder(Palette.edge, lineWidth: 1)
                    .allowsHitTesting(false)
            }
    }
}

extension View {
    /// Lays the view on a sheet of paper (see `SheetSurface`).
    func paperSheet(radius: CGFloat = Radius.card, level: CGFloat = 0.5, grain: Bool = false) -> some View {
        modifier(SheetSurface(radius: radius, level: level, grain: grain))
    }

    /// Presses the view into a well of the given shape (see `WellSurface`).
    func well<S: InsettableShape>(_ shape: S) -> some View {
        modifier(WellSurface(shape: shape))
    }

    func well(radius: CGFloat = Radius.well) -> some View {
        modifier(WellSurface(shape: RoundedRectangle(cornerRadius: radius, style: .continuous)))
    }

    /// Light along the top edge, over a hairline (see `LitEdge`).
    func litEdge<S: InsettableShape>(_ shape: S, strength: Double = 1) -> some View {
        modifier(LitEdge(shape: shape, strength: strength))
    }

    /// A soft glow in a colour: the bloom around something alive.
    func bloom(_ color: Color, strength: Double = 0.35, radius: CGFloat = 16) -> some View {
        shadow(color: color.opacity(strength), radius: radius, x: 0, y: radius / 2)
    }
}

// MARK: Buttons

/// Buttons answer the moment they're touched: a slight sink and dim, then
/// a spring back on release.
struct PressableStyle: ButtonStyle {
    var scale: CGFloat = 0.96

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? scale : 1)
            .opacity(configuration.isPressed ? 0.82 : 1)
            .animation(configuration.isPressed ? Animation.easeOut(duration: 0.08) : Motion.flick,
                       value: configuration.isPressed)
    }
}

/// The app's buttons: a quiet pill on a sheet for secondary actions, and
/// a filled accent pill for the one action that matters on a screen. On
/// iOS 26 both are Liquid Glass — the prominent one tinted with the
/// accent — and before that, paper and ink: the prominent pill is lit from
/// above, deepens toward its base and blooms softly onto the page. Both
/// sink slightly on touch and spring back.
struct PillStyle: ButtonStyle {
    var prominent = false
    /// Told when a finger lands on the button and when it lifts, so what
    /// the button acts on can lean toward it first (anticipation).
    var onPress: ((Bool) -> Void)? = nil

    func makeBody(configuration: Configuration) -> some View {
        pill(configuration.label)
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .opacity(configuration.isPressed ? 0.85 : 1)
            .animation(configuration.isPressed ? Motion.press : Motion.flick, value: configuration.isPressed)
            .hoverEffect(.highlight)
            .onChange(of: configuration.isPressed) { _, pressed in
                onPress?(pressed)
            }
    }

    @ViewBuilder
    private func pill(_ label: Configuration.Label) -> some View {
        if prominent {
            prominentPill(label)
        } else {
            quietPill(label)
        }
    }

    @ViewBuilder
    private func prominentPill(_ label: Configuration.Label) -> some View {
        let face = label
            .font(.headline)
            .foregroundStyle(Palette.onAccent)
            .lineLimit(1)
            .padding(.horizontal, Space.xl)
            .frame(maxWidth: .infinity)
            .frame(height: Metrics.buttonHeight + 2)
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            face.glassEffect(Glass.regular.tint(Palette.accent).interactive(), in: Capsule())
        } else {
            face.modifier(ProminentFill())
        }
        #else
        face.modifier(ProminentFill())
        #endif
    }

    @ViewBuilder
    private func quietPill(_ label: Configuration.Label) -> some View {
        let face = label
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(Palette.ink)
            .lineLimit(1)
            .padding(.horizontal, Space.l)
            .frame(minHeight: Metrics.minTap)
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            face.glassEffect(Glass.regular.interactive(), in: Capsule())
        } else {
            face.modifier(QuietFill())
        }
        #else
        face.modifier(QuietFill())
        #endif
    }
}

/// The prominent pill before Liquid Glass: accent deepening toward the
/// base, a lit top edge, a contact shadow and a bloom of its own colour.
struct ProminentFill: ViewModifier {
    @Environment(\.colorScheme) private var scheme

    func body(content: Content) -> some View {
        let dark = scheme == .dark
        return content
            .background {
                Capsule()
                    .fill(LinearGradient(colors: [Palette.accent, Palette.accentDeep],
                                         startPoint: .top, endPoint: .bottom))
            }
            .overlay {
                Capsule()
                    .strokeBorder(LinearGradient(colors: [Color.white.opacity(dark ? 0.25 : 0.4), Color.clear],
                                                 startPoint: .top, endPoint: UnitPoint(x: 0.5, y: 0.5)),
                                  lineWidth: 1)
                    .allowsHitTesting(false)
            }
            .shadow(color: Palette.shadow.opacity(dark ? 0.5 : 0.1), radius: 1, x: 0, y: 1)
            .bloom(Palette.accent, strength: dark ? 0.3 : 0.28, radius: 14)
    }
}

/// The quiet pill before Liquid Glass: a small sheet of paper.
struct QuietFill: ViewModifier {
    func body(content: Content) -> some View {
        content
            .background(Palette.card, in: Capsule())
            .litEdge(Capsule())
            .modifier(Elevation(level: 0.4))
    }
}

/// A sheet of paper that is also a button. Under a finger it sinks toward
/// the page — its shadow tightens and it shrinks a hair — and it rises
/// again on release; under the iPad pointer it lifts.
struct SheetPressStyle: ButtonStyle {
    var radius: CGFloat = Radius.card
    var grain = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .paperSheet(radius: radius, level: configuration.isPressed ? 0.15 : 0.55, grain: grain)
            .scaleEffect(configuration.isPressed ? 0.985 : 1)
            .animation(configuration.isPressed ? Motion.press : Motion.flick, value: configuration.isPressed)
            .contentShape(.hoverEffect, RoundedRectangle(cornerRadius: radius, style: .continuous))
            .hoverEffect(.lift)
    }
}

// MARK: Paper and ink

/// A small deterministic random generator (SplitMix64), so textures and
/// ink washes look the same on every launch.
struct SeededRandom: RandomNumberGenerator {
    private var state: UInt64

    init(seed: UInt64) {
        state = seed
    }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }

    /// A value in 0..<1.
    mutating func unit() -> Double {
        Double(next() >> 11) / 9_007_199_254_740_992.0
    }
}

/// Washi grain: specks and short fibres, rendered once into a small tile
/// that repeats, so the texture costs nothing to draw.
enum Grain {
    static let forLight: UIImage = make(tone: UIColor.black, strength: 1)
    static let forDark: UIImage = make(tone: UIColor.white, strength: 0.7)

    /// What a seal leaves on paper: solid ink with the pinholes and thin
    /// patches of a real stamp, so the hanko reads as pressed into the page
    /// rather than printed on the screen (solid drawing). Used as a mask.
    static let stamp: UIImage = {
        let size = CGSize(width: 160, height: 160)
        let format = UIGraphicsImageRendererFormat()
        format.opaque = false
        format.scale = 2
        return UIGraphicsImageRenderer(size: size, format: format).image { context in
            let cg = context.cgContext
            cg.setFillColor(UIColor.black.cgColor)
            cg.fill(CGRect(origin: .zero, size: size))
            var rng = SeededRandom(seed: 0x4A4E_4B4F)
            cg.setBlendMode(.clear)
            for _ in 0..<240 {
                let x = CGFloat(rng.unit()) * size.width
                let y = CGFloat(rng.unit()) * size.height
                let r = CGFloat(0.25 + rng.unit() * 0.85)
                cg.fillEllipse(in: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2))
            }
            cg.setBlendMode(.destinationOut)
            for _ in 0..<24 {
                let x = CGFloat(rng.unit()) * size.width
                let y = CGFloat(rng.unit()) * size.height
                let r = CGFloat(3 + rng.unit() * 7)
                cg.setFillColor(UIColor(white: 0, alpha: CGFloat(0.12 + rng.unit() * 0.2)).cgColor)
                cg.fillEllipse(in: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2))
            }
        }
    }()

    private static func make(tone: UIColor, strength: CGFloat) -> UIImage {
        let size = CGSize(width: 180, height: 180)
        let format = UIGraphicsImageRendererFormat()
        format.opaque = false
        format.scale = 2
        return UIGraphicsImageRenderer(size: size, format: format).image { context in
            var rng = SeededRandom(seed: 0x5EED_CAFE)
            for _ in 0..<1400 {
                let x = CGFloat(rng.unit()) * size.width
                let y = CGFloat(rng.unit()) * size.height
                let side = CGFloat(0.4 + rng.unit() * 0.9)
                let alpha = CGFloat(0.015 + rng.unit() * 0.045) * strength
                tone.withAlphaComponent(alpha).setFill()
                context.fill(CGRect(x: x, y: y, width: side, height: side))
            }
            for _ in 0..<70 {
                let x = CGFloat(rng.unit()) * size.width
                let y = CGFloat(rng.unit()) * size.height
                let angle = CGFloat(rng.unit()) * .pi
                let length = CGFloat(4 + rng.unit() * 10)
                let fibre = UIBezierPath()
                fibre.move(to: CGPoint(x: x, y: y))
                fibre.addQuadCurve(to: CGPoint(x: x + cos(angle) * length, y: y + sin(angle) * length),
                                   controlPoint: CGPoint(x: x + cos(angle + 0.6) * length * 0.5,
                                                         y: y + sin(angle + 0.6) * length * 0.5))
                fibre.lineWidth = 0.35
                tone.withAlphaComponent(CGFloat(0.03 + rng.unit() * 0.04) * strength).setStroke()
                fibre.stroke()
            }
        }
    }
}

/// The grain laid over a surface.
struct PaperGrain: View {
    var strength: Double = 1
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        Image(uiImage: scheme == .dark ? Grain.forDark : Grain.forLight)
            .resizable(resizingMode: .tile)
            .opacity(strength)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

/// The colour of the light on the paper.
///
/// A wash is nine soft tints laid across the page as a mesh, the way
/// watercolour bleeds into wet washi. The tints come from the traditional
/// palette — 桜 cherry, 洗柿 washed persimmon, 月白 moon white, 白群 pale
/// blue, 鳥の子 eggshell, 藤 wisteria, 白緑 pale green — thinned with paper
/// until every one stays light enough for ink to read on (text keeps at
/// least 4.5:1 over the deepest of them). By night the same hues sink to a
/// few percent above black.
///
/// Colour here is ambient and it means one thing at a time: the time
/// (the hour; a cool light for the day's reviews; amber once the day is
/// done), the level a screen belongs to, or — in the feed — the kind of
/// reel, so a swipe changes the light the way a new video does. It is
/// never used for text or for a control — those stay ink and the one
/// accent.
enum Wash: Hashable {
    case paper
    case dawn, day, dusk, night
    case focus, done, read
    case level(JLPTLevel)
    case reel(ReelTone)

    /// The wash for an hour of the day.
    static func hour(_ date: Date) -> Wash {
        switch Calendar.current.component(.hour, from: date) {
        case 5..<10: return .dawn
        case 10..<16: return .day
        case 16..<20: return .dusk
        default: return .night
        }
    }

    /// Nine colours, row by row from the top-left corner.
    func mesh(dark: Bool) -> [UInt32] {
        switch self {
        case .paper:
            return dark
                ? [0x000000, 0x05060B, 0x000000, 0x070A16, 0x0B0B0D, 0x0E0A06, 0x000000, 0x080A14, 0x020202]
                : [0xF6F3EC, 0xF3EEE5, 0xF6F3EC, 0xEBEDF3, 0xF1EDE5, 0xF3EADB, 0xF6F3EC, 0xEDEEF3, 0xF5F1E9]
        case .dawn:
            return dark
                ? [0x160B0C, 0x130A08, 0x060404, 0x100809, 0x050505, 0x08090D, 0x000000, 0x030406, 0x060A11]
                : [0xF9EBE2, 0xF9E5DB, 0xF6EFE5, 0xF7E3E2, 0xF6F1E9, 0xF3E9DA, 0xF4F1EA, 0xECEFF2, 0xE4EDF3]
        case .day:
            return dark
                ? [0x06110F, 0x050908, 0x020202, 0x071315, 0x040505, 0x0E0A04, 0x000000, 0x050402, 0x110D04]
                : [0xE6F0F1, 0xF0F2EC, 0xF6F3EC, 0xDFEDEF, 0xF4F3EC, 0xF8F0DA, 0xF1F2EA, 0xF6F2E6, 0xFAEFD3]
        case .dusk:
            return dark
                ? [0x170F04, 0x130A06, 0x0B0607, 0x0E0905, 0x060505, 0x0A0711, 0x000000, 0x07061B, 0x0A0922]
                : [0xFAEACF, 0xF9E5D0, 0xF7E6DB, 0xF7ECDA, 0xF5EEE6, 0xEFE3EA, 0xF2EDE8, 0xE8E4F0, 0xE1E0F1]
        case .night:
            return dark
                ? [0x0A0B1E, 0x080815, 0x030306, 0x080A1B, 0x040407, 0x0C0613, 0x000000, 0x03040A, 0x0B0615]
                : [0xE4E5F2, 0xEBE9F0, 0xF1EEEC, 0xE1E5F2, 0xF0EEEC, 0xEEE7EC, 0xECEEF2, 0xF3F0EB, 0xE9E3EC]
        case .focus:
            return dark
                ? [0x0A1128, 0x090E21, 0x070A19, 0x05070F, 0x030408, 0x020203, 0x000000, 0x000000, 0x000000]
                : [0xE2E8F4, 0xE5E9F3, 0xE8EBF2, 0xEEEFF0, 0xF2F1EE, 0xF1F0EE, 0xF6F3EC, 0xF5F2EB, 0xF6F3EC]
        case .done:
            return dark
                ? [0x000000, 0x000000, 0x000000, 0x080602, 0x060502, 0x0C0903, 0x181104, 0x1B1305, 0x1D1405]
                : [0xF6F3EC, 0xF6F2EA, 0xF6F3EC, 0xF6F0E2, 0xF6F1E6, 0xF7EEDC, 0xF9EBCD, 0xF9E9C8, 0xFAE8C5]
        case .read:
            return dark
                ? [0x130E05, 0x0B0904, 0x020201, 0x0C0A04, 0x030302, 0x000000, 0x000000, 0x000000, 0x080603]
                : [0xF7EEDA, 0xF6F1E3, 0xF6F3EC, 0xF6F0E3, 0xF6F3EC, 0xF6F3EC, 0xF6F3EC, 0xF5F2EA, 0xF3EEE2]
        case .level(let level):
            return Wash.levelMesh(level, dark: dark)
        case .reel(let tone):
            return Wash.reelMesh(tone, dark: dark)
        }
    }

    /// A kind of reel's own light, gathered in the top corner and thinning
    /// into paper where the reading happens: 桜 cherry for a new kanji,
    /// 白緑 pale green for a quick pick, 藤 wisteria for a guess, 鳥の子
    /// eggshell for a word or sentence, 水浅葱 pale aqua for a story.
    private static func reelMesh(_ tone: ReelTone, dark: Bool) -> [UInt32] {
        switch tone {
        case .meet:
            return dark
                ? [0x1B0B0D, 0x110708, 0x030202, 0x120809, 0x040303, 0x000000, 0x030202, 0x000000, 0x0C0705]
                : [0xF8E1E0, 0xF8E9E4, 0xF6F1EA, 0xF8E8E3, 0xF6F2EB, 0xF6F3EC, 0xF5F0EB, 0xF6F3EC, 0xF7ECE4]
        case .pick:
            return dark
                ? [0x07150A, 0x050C06, 0x010201, 0x061108, 0x020302, 0x000000, 0x020302, 0x000000, 0x050B05]
                : [0xDFEEE2, 0xE8F2E8, 0xF3F4EC, 0xE6F0E6, 0xF3F4EC, 0xF6F3EC, 0xF1F3EC, 0xF6F3EC, 0xEAF1E6]
        case .guess:
            return dark
                ? [0x110C24, 0x0A0816, 0x020204, 0x0C0A19, 0x030305, 0x000000, 0x030306, 0x000000, 0x08060F]
                : [0xE5E0F3, 0xECE8F2, 0xF4F1EC, 0xEAE5F2, 0xF4F1EC, 0xF6F3EC, 0xF1EEF0, 0xF6F3EC, 0xEDE9F1]
        case .say:
            return dark
                ? [0x1A1304, 0x0F0B03, 0x030201, 0x110C04, 0x040302, 0x000000, 0x030201, 0x000000, 0x0B0803]
                : [0xF9EDCF, 0xF8F0DD, 0xF6F3EA, 0xF8EFDA, 0xF6F2E9, 0xF6F3EC, 0xF6F1E7, 0xF6F3EC, 0xF8EEDD]
        case .story:
            return dark
                ? [0x051618, 0x040C0D, 0x010202, 0x050F12, 0x020303, 0x000000, 0x020304, 0x000000, 0x040A0E]
                : [0xDAEDEE, 0xE5F1F0, 0xF2F4EE, 0xE2EEF0, 0xF2F3EE, 0xF6F3EC, 0xEEF1F0, 0xF6F3EC, 0xE4EEF2]
        }
    }

    /// A level's own light: it gathers in the top corner and thins out
    /// into plain paper where the reading happens.
    private static func levelMesh(_ level: JLPTLevel, dark: Bool) -> [UInt32] {
        switch level {
        case .n5:
            return dark
                ? [0x061517, 0x040B0C, 0x010202, 0x050E10, 0x020303, 0x000000, 0x000000, 0x000000, 0x030808]
                : [0xDDEDEF, 0xE9F1EF, 0xF3F3EC, 0xE8F1F0, 0xF4F3EC, 0xF6F3EC, 0xF5F3EC, 0xF6F3EC, 0xEDF1EE]
        case .n4:
            return dark
                ? [0x0C1507, 0x070C05, 0x020301, 0x080F06, 0x030402, 0x000000, 0x000000, 0x000000, 0x050A04]
                : [0xE4EEDA, 0xEDF2E3, 0xF4F3EA, 0xECF1E2, 0xF5F3EB, 0xF6F3EC, 0xF6F3EC, 0xF6F3EC, 0xEFF2E5]
        case .n3:
            return dark
                ? [0x191204, 0x0F0B03, 0x030201, 0x100C04, 0x040302, 0x000000, 0x000000, 0x000000, 0x0A0703]
                : [0xFAEED0, 0xF9F0DB, 0xF6F2E7, 0xF9F0DC, 0xF6F2E9, 0xF6F3EC, 0xF6F3EC, 0xF6F3EC, 0xF8F1DE]
        case .n2:
            return dark
                ? [0x1A0B0E, 0x100708, 0x030202, 0x110809, 0x040303, 0x000000, 0x000000, 0x000000, 0x0B0607]
                : [0xF8E1E2, 0xF8E9E7, 0xF6F1EA, 0xF8E9E7, 0xF6F2EA, 0xF6F3EC, 0xF6F3EC, 0xF6F3EC, 0xF7ECE9]
        case .n1:
            return dark
                ? [0x100C20, 0x0A0814, 0x020204, 0x0B0916, 0x030305, 0x000000, 0x000000, 0x000000, 0x07060D]
                : [0xE4E2F2, 0xEBE9F1, 0xF4F2EC, 0xEBE9F1, 0xF5F2EC, 0xF6F3EC, 0xF6F3EC, 0xF6F3EC, 0xEEECF0]
        case .beyond:
            return dark
                ? [0x0E0E0D, 0x090908, 0x020202, 0x0A0A09, 0x030303, 0x000000, 0x000000, 0x000000, 0x060606]
                : [0xE9E7E2, 0xEEECE6, 0xF5F2EB, 0xEEECE6, 0xF5F2EB, 0xF6F3EC, 0xF6F3EC, 0xF6F3EC, 0xF0EEE8]
        }
    }
}

/// The light of each kind of reel in the feed. A review keeps the cool
/// light of study (`Wash.focus`) and a moment the amber of a day done
/// (`Wash.done`); the rest have their own.
enum ReelTone: Hashable {
    case meet, pick, guess, say, story
}

extension JLPTLevel {
    /// The level's pastel, for the small chip that names it.
    var hue: Color {
        switch self {
        case .n5: return Color.dynamic(0xCDE5E6, 0x16343A, highLight: 0xB5D9DB, highDark: 0x1D454D)
        case .n4: return Color.dynamic(0xD5E6C4, 0x22361A, highLight: 0xC2DAAC, highDark: 0x2D4722)
        case .n3: return Color.dynamic(0xF6E3B4, 0x3D2E0E, highLight: 0xEFD596, highDark: 0x503C12)
        case .n2: return Color.dynamic(0xF5D3D8, 0x3F1D25, highLight: 0xEDBDC5, highDark: 0x532631)
        case .n1: return Color.dynamic(0xD9D6EE, 0x2A2548, highLight: 0xC6C1E6, highDark: 0x37305E)
        case .beyond: return Color.dynamic(0xE2DED6, 0x2A2927, highLight: 0xD2CDC3, highDark: 0x383735)
        }
    }

    var wash: Wash { .level(self) }
}

/// Eases the wash from one light to the next, a channel at a time, so a
/// change of colour is a slow ramp and never a cut.
final class WashDriver {
    private var current: [SIMD3<Double>] = []
    private var last: Date? = nil

    /// The colours to draw now, a step closer to `target`.
    func colors(toward target: [UInt32], at date: Date, eased: Bool) -> [Color] {
        let goal: [SIMD3<Double>] = target.map { WashDriver.rgb($0) }
        if !eased || current.count != goal.count {
            current = goal
        } else {
            let elapsed: Double = date.timeIntervalSince(last ?? date)
            let dt: Double = min(max(elapsed, 0), 0.25)
            let k: Double = 1 - exp(-dt / 0.55)
            for i in current.indices {
                current[i] += (goal[i] - current[i]) * k
            }
        }
        last = date
        return current.map { Color(.sRGB, red: $0.x, green: $0.y, blue: $0.z, opacity: 1) }
    }

    static func rgb(_ hex: UInt32) -> SIMD3<Double> {
        SIMD3<Double>(Double((hex >> 16) & 0xFF) / 255,
                      Double((hex >> 8) & 0xFF) / 255,
                      Double(hex & 0xFF) / 255)
    }
}

/// Ink settling in water: the wash drifts very slowly, like pigment in a
/// tray. A mesh gradient on iOS 18, soft clouds in the corners before.
enum InkWash {
    static func points(time: TimeInterval) -> [SIMD2<Float>] {
        let t = Float(time.truncatingRemainder(dividingBy: 3_600))
        let a: Float = sin(t * 0.11) * 0.09
        let b: Float = sin(t * 0.07 + 1.3) * 0.13
        let c: Float = cos(t * 0.09 + 2.1) * 0.11
        let d: Float = sin(t * 0.08 + 4.0) * 0.09
        let e: Float = cos(t * 0.06 + 3.2) * 0.12
        return [
            SIMD2<Float>(0, 0), SIMD2<Float>(0.5 + e * 0.5, 0), SIMD2<Float>(1, 0),
            SIMD2<Float>(0, 0.5 + a), SIMD2<Float>(0.5 + b, 0.5 + c), SIMD2<Float>(1, 0.5 + d),
            SIMD2<Float>(0, 1), SIMD2<Float>(0.5 + e, 1), SIMD2<Float>(1, 1)
        ]
    }

    private struct Cloud {
        let x: Double
        let y: Double
        let index: Int
        let speed: Double
    }

    /// Where each of the mesh's outer colours gathers when there is no mesh.
    private static let clouds: [Cloud] = [
        Cloud(x: 0.05, y: 0.04, index: 0, speed: 0.07),
        Cloud(x: 0.95, y: 0.08, index: 2, speed: 0.05),
        Cloud(x: 0.05, y: 0.96, index: 6, speed: 0.06),
        Cloud(x: 0.95, y: 0.92, index: 8, speed: 0.05),
        Cloud(x: 0.5, y: 0.0, index: 1, speed: 0.04),
        Cloud(x: 0.5, y: 1.0, index: 7, speed: 0.045)
    ]

    static func drawClouds(_ context: inout GraphicsContext, size: CGSize, time: TimeInterval, colors: [Color]) {
        guard colors.count == 9 else { return }
        context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(colors[4]))
        let t = time.truncatingRemainder(dividingBy: 3_600)
        let radius = 0.62 * Double(max(size.width, size.height))
        for (order, cloud) in clouds.enumerated() {
            let phase = Double(order) * 1.7
            let cx = (cloud.x + sin(t * cloud.speed + phase) * 0.06) * Double(size.width)
            let cy = (cloud.y + cos(t * cloud.speed * 0.8 + phase) * 0.05) * Double(size.height)
            let center = CGPoint(x: cx, y: cy)
            let rect = CGRect(x: cx - radius, y: cy - radius, width: radius * 2, height: radius * 2)
            let color = colors[cloud.index]
            context.fill(Path(ellipseIn: rect),
                         with: .radialGradient(Gradient(colors: [color, color.opacity(0)]),
                                               center: center, startRadius: 0, endRadius: CGFloat(radius)))
        }
    }
}

/// The paper everything is printed on: grain, a wash of soft colour that
/// drifts like ink in water, a faint vignette that keeps the eye in the
/// middle, and a light under the finger. When the wash changes — the hour
/// turns, a session begins, the day is done — the colours ramp across over
/// a second or two, so the change is felt rather than seen. Still with
/// Reduce Motion.
struct AmbientBackground: View {
    var wash: Wash = .paper
    /// A point (in global coordinates) to light up, such as a finger.
    var focus: CGPoint? = nil
    /// Whether the wash drifts. Reading screens keep it still.
    var animated = true
    @State private var driver = WashDriver()
    @State private var settling = false
    @State private var settleToken = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var scheme

    private var drifting: Bool { animated && !reduceMotion }

    var body: some View {
        ZStack {
            Palette.paper
            TimelineView(.animation(minimumInterval: 1.0 / 30, paused: !(drifting || settling))) { timeline in
                washLayer(date: timeline.date)
            }
            vignette
            if let focus = focus {
                RadialGradient(colors: [Palette.glow, Palette.glow.opacity(0)],
                               center: .center, startRadius: 0, endRadius: 200)
                    .frame(width: 400, height: 400)
                    .position(focus)
                    .blendMode(scheme == .dark ? .plusLighter : .normal)
                    .transition(.opacity)
            }
            PaperGrain()
        }
        .ignoresSafeArea()
        .animation(.easeOut(duration: 0.35), value: focus == nil)
        .onChange(of: wash) { _, _ in settle() }
        .onChange(of: scheme) { _, _ in settle() }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// Keeps the clock running for as long as a change of colour takes,
    /// even on screens whose wash is otherwise still.
    private func settle() {
        guard !reduceMotion else { return }
        settleToken += 1
        let token = settleToken
        settling = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.6) {
            if settleToken == token { settling = false }
        }
    }

    /// Paper is never evenly lit; the edges fall off by a few percent.
    private var vignette: some View {
        RadialGradient(colors: [Color.clear, Palette.shadow.opacity(scheme == .dark ? 0 : 0.045)],
                       center: .center, startRadius: 120, endRadius: 620)
    }

    /// MeshGradient needs the iOS 18 SDK (Swift 6 toolchains) to compile and
    /// iOS 18 to run; otherwise the clouds are drawn by hand.
    @ViewBuilder
    private func washLayer(date: Date) -> some View {
        let colors: [Color] = driver.colors(toward: wash.mesh(dark: scheme == .dark), at: date, eased: !reduceMotion)
        let time: TimeInterval = drifting ? date.timeIntervalSinceReferenceDate : 0
        #if compiler(>=6.0)
        if #available(iOS 18.0, *) {
            MeshGradient(width: 3, height: 3, points: InkWash.points(time: time), colors: colors)
        } else {
            clouds(colors, time: time)
        }
        #else
        clouds(colors, time: time)
        #endif
    }

    private func clouds(_ colors: [Color], time: TimeInterval) -> some View {
        Canvas { context, size in
            InkWash.drawClouds(&context, size: size, time: time, colors: colors)
        }
    }
}

// MARK: Depth

/// Device tilt, smoothed and measured from however the phone is being held,
/// for the small parallax the Home Screen has. Updates run only while
/// something on screen uses them.
final class TiltMotion: ObservableObject {
    static let shared = TiltMotion()

    @Published private(set) var tilt = CGPoint.zero
    private let manager = CMMotionManager()
    private var reference: CGPoint? = nil
    private var users = 0

    func start() {
        users += 1
        guard users == 1, manager.isDeviceMotionAvailable else { return }
        manager.deviceMotionUpdateInterval = 1.0 / 30
        manager.startDeviceMotionUpdates(to: OperationQueue.main) { [weak self] motion, _ in
            guard let self = self, let gravity = motion?.gravity else { return }
            self.update(CGPoint(x: gravity.x, y: gravity.y))
        }
    }

    func stop() {
        users = max(users - 1, 0)
        guard users == 0 else { return }
        manager.stopDeviceMotionUpdates()
        reference = nil
        tilt = .zero
    }

    private func update(_ gravity: CGPoint) {
        // The reference drifts toward the current pose, so only movement
        // counts — holding the phone at an angle isn't a tilt.
        var ref = reference ?? gravity
        ref.x += (gravity.x - ref.x) * 0.02
        ref.y += (gravity.y - ref.y) * 0.02
        reference = ref
        let targetX = max(-1, min(1, (gravity.x - ref.x) * 4))
        let targetY = max(-1, min(1, (gravity.y - ref.y) * 4))
        let next = CGPoint(x: tilt.x + (targetX - tilt.x) * 0.25, y: tilt.y + (targetY - tilt.y) * 0.25)
        if abs(next.x - tilt.x) > 0.002 || abs(next.y - tilt.y) > 0.002 {
            tilt = next
        }
    }
}

/// A card leans a few degrees with the phone, and a sheen slides across
/// it like light on paper. Off with Reduce Motion.
struct DeviceTilt: ViewModifier {
    var enabled: Bool
    var cornerRadius: CGFloat
    @ObservedObject private var motion = TiltMotion.shared
    @State private var started = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var scheme

    init(enabled: Bool, cornerRadius: CGFloat) {
        self.enabled = enabled
        self.cornerRadius = cornerRadius
    }

    func body(content: Content) -> some View {
        let active = enabled && !reduceMotion
        let tx: CGFloat = active ? motion.tilt.x : 0
        let ty: CGFloat = active ? motion.tilt.y : 0
        return content
            .overlay {
                sheen(tx, ty)
                    .allowsHitTesting(false)
            }
            .rotation3DEffect(.degrees(Double(ty) * 2.5), axis: (x: 1, y: 0, z: 0), perspective: 0.5)
            .rotation3DEffect(.degrees(Double(-tx) * 2.5), axis: (x: 0, y: 1, z: 0), perspective: 0.5)
            .animation(Motion.settle, value: active)
            .onAppear { sync() }
            .onDisappear { release() }
            .onChange(of: enabled) { _, _ in sync() }
    }

    /// Motion updates run only while this view wants them — not for cards
    /// lower in the deck, and not while a finger is on the card, so a hold
    /// is never jogged by the card moving under it.
    private func sync() {
        let wanted = enabled && !reduceMotion
        if wanted && !started {
            started = true
            motion.start()
        } else if !wanted {
            release()
        }
    }

    private func release() {
        guard started else { return }
        started = false
        motion.stop()
    }

    private func sheen(_ tx: CGFloat, _ ty: CGFloat) -> some View {
        let dark = scheme == .dark
        let light: Color = dark ? Color.white.opacity(0.06) : Color.white.opacity(0.5)
        let shade: Color = dark ? Color.black.opacity(0.0) : Color.black.opacity(0.025)
        return LinearGradient(colors: [light, Color.clear, shade],
                              startPoint: UnitPoint(x: 0.2 + tx * 0.4, y: 0 + ty * 0.3),
                              endPoint: UnitPoint(x: 0.8 + tx * 0.4, y: 1 + ty * 0.3))
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
    }
}

// MARK: Brush

/// Draws strokes up to `progress` (counted in strokes): finished strokes in
/// ink, the one being written in the accent with a bloom and a wet brush
/// tip, the rest as a faint guide.
enum StrokePainter {
    static func draw(_ context: inout GraphicsContext, size: CGSize, strokes: [Path], progress: Double,
                     guide: Bool = true, lineWidth: CGFloat = 3.6) {
        let scale = min(size.width, size.height) / 109
        let dx = (size.width - 109 * scale) / 2
        let dy = (size.height - 109 * scale) / 2
        let transform = CGAffineTransform(translationX: dx, y: dy).scaledBy(x: scale, y: scale)
        let width = lineWidth * scale
        let style = StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round)
        let bloom = StrokeStyle(lineWidth: width * 3.4, lineCap: .round, lineJoin: .round)
        for (index, stroke) in strokes.enumerated() {
            let scaled = stroke.applying(transform)
            if guide {
                context.stroke(scaled, with: .color(Palette.ink3.opacity(0.3)), style: style)
            }
            let fraction = min(max(progress - Double(index), 0), 1)
            guard fraction > 0 else { continue }
            if fraction < 1 {
                let wet = scaled.trimmedPath(from: 0, to: CGFloat(fraction))
                context.stroke(wet, with: .color(Palette.accent.opacity(0.16)), style: bloom)
                context.stroke(wet, with: .color(Palette.accent), style: style)
                if let tip = wet.currentPoint {
                    let r = width * 2.2
                    let dot = CGRect(x: tip.x - r, y: tip.y - r, width: r * 2, height: r * 2)
                    context.fill(Path(ellipseIn: dot),
                                 with: .radialGradient(Gradient(colors: [Palette.accent.opacity(0.5),
                                                                         Palette.accent.opacity(0)]),
                                                       center: tip, startRadius: 0, endRadius: r))
                }
            } else {
                context.stroke(scaled, with: .color(Palette.ink), style: style)
            }
        }
    }
}

/// The app's mark: 墨, written stroke by stroke as it appears, the wet
/// stroke in the accent. It can also follow `progress` (0…1) from a gesture.
struct SumiMark: View {
    var size: CGFloat = 120
    var progress: Double? = nil
    var delay: Double = 0.25
    var guide = false
    @State private var start = Date()
    @State private var writing = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    static let strokes: [Path] = sumiMarkPaths.map { SVGPath.parse($0) }
    private static let perStroke = 0.16

    private var animating: Bool { progress == nil && writing && !reduceMotion }

    var body: some View {
        TimelineView(.animation(minimumInterval: nil, paused: !animating)) { timeline in
            Canvas { context, canvasSize in
                StrokePainter.draw(&context, size: canvasSize, strokes: SumiMark.strokes,
                                   progress: currentProgress(at: timeline.date), guide: guide, lineWidth: 4.4)
            }
        }
        .frame(width: size, height: size)
        .onAppear {
            start = Date()
            let total = delay + Double(SumiMark.strokes.count) * SumiMark.perStroke + 0.3
            DispatchQueue.main.asyncAfter(deadline: .now() + total) { writing = false }
        }
        .accessibilityHidden(true)
    }

    private func currentProgress(at date: Date) -> Double {
        let count = Double(SumiMark.strokes.count)
        if let progress = progress { return min(max(progress, 0), 1) * count }
        if reduceMotion || !writing { return count }
        let elapsed = date.timeIntervalSince(start) - delay
        return min(max(elapsed / SumiMark.perStroke, 0), count)
    }
}

extension StrokePainter {
    /// One frame of a stroke-order strip: every stroke up to `upTo` in ink,
    /// the newest in the accent, with a dot where the brush first touches.
    static func drawStep(_ context: inout GraphicsContext, size: CGSize, strokes: [Path], upTo: Int,
                         lineWidth: CGFloat = 5.4) {
        let scale = min(size.width, size.height) / 109
        let dx = (size.width - 109 * scale) / 2
        let dy = (size.height - 109 * scale) / 2
        let transform = CGAffineTransform(translationX: dx, y: dy).scaledBy(x: scale, y: scale)
        let width = lineWidth * scale
        let style = StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round)
        let count = min(max(upTo, 0), strokes.count)
        for index in 0..<count {
            let scaled = strokes[index].applying(transform)
            let newest = index == count - 1
            context.stroke(scaled, with: .color(newest ? Palette.accent : Palette.ink.opacity(0.82)), style: style)
            if newest {
                let begin = scaled.trimmedPath(from: 0, to: 0.001)
                if let point = begin.currentPoint {
                    let r = width * 1.15
                    let dot = CGRect(x: point.x - r, y: point.y - r, width: r * 2, height: r * 2)
                    context.fill(Path(ellipseIn: dot), with: .color(Palette.accent))
                }
            }
        }
    }
}

/// One cell of a stroke-order strip (筆順): the kanji as far as one stroke,
/// pressed into the page like a square of practice paper.
struct StrokeStep: View {
    let strokes: [Path]
    let upTo: Int
    var side: CGFloat = 62

    var body: some View {
        Canvas { context, size in
            StrokePainter.drawStep(&context, size: size, strokes: strokes, upTo: upTo)
        }
        .padding(8)
        .frame(width: side, height: side)
        .well(radius: Radius.control)
        .overlay(alignment: .topLeading) {
            Text("\(upTo)")
                .font(.system(size: 9, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(Palette.ink3)
                .padding(.leading, 6)
                .padding(.top, 4)
        }
        .accessibilityHidden(true)
    }
}

/// The menu button's mark: three strokes — which is also the kanji 三,
/// "three". They even out under a finger.
struct MenuGlyph: View {
    var pressed = false

    var body: some View {
        VStack(spacing: 4.5) {
            stroke(pressed ? 20 : 14)
            stroke(pressed ? 20 : 10)
            stroke(20)
        }
        .frame(width: 22, height: 22)
        .animation(pressed ? Motion.press : Motion.flick, value: pressed)
        .accessibilityHidden(true)
    }

    private func stroke(_ width: CGFloat) -> some View {
        Capsule()
            .fill(Palette.ink)
            .frame(width: width, height: 2.2)
    }
}

/// A small sliding switch between two or three choices: a well pressed
/// into the page, and a sheet of paper for a thumb that slides to whatever
/// is picked. One control for every either-or in the app.
struct SlidePill<Value: Hashable>: View {
    struct Option: Identifiable {
        let value: Value
        let title: String

        var id: Value { value }
    }

    let label: String
    let options: [Option]
    @Binding var selection: Value
    /// Segments hug their titles instead of sharing the width.
    var compact = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 0) {
            ForEach(Array(options.enumerated()), id: \.element.id) { index, option in
                segment(option)
                    .thumbSegment(index)
            }
        }
        .modifier(LiquidThumb(selected: selectedIndex) {
            Capsule()
                .fill(Palette.card)
                .elevation(0.3)
                .litEdge(Capsule())
        })
        .padding(3)
        .well(Capsule())
        .accessibilityElement(children: .contain)
        .accessibilityLabel(label)
    }

    private var selectedIndex: Int {
        options.firstIndex(where: { $0.value == selection }) ?? 0
    }

    private func segment(_ option: Option) -> some View {
        let selected: Bool = option.value == selection
        let width: CGFloat? = compact ? nil : CGFloat.infinity
        return Button {
            guard !selected else { return }
            Haptics.tick()
            withAnimation(reduceMotion ? Animation.easeOut(duration: 0.15) : Motion.liquid) {
                selection = option.value
            }
        } label: {
            Text(option.title)
                .font(.subheadline.weight(selected ? .semibold : .medium))
                .foregroundStyle(selected ? Palette.ink : Palette.ink2)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .padding(.horizontal, compact ? Space.m : Space.xs)
                .frame(maxWidth: width)
                .frame(height: 34)
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// Where each segment of a switch, or each place in the bar, lies — so a
/// single highlight can travel between them.
struct ThumbSegmentKey: PreferenceKey {
    static let defaultValue: [Int: Anchor<CGRect>] = [:]

    static func reduce(value: inout [Int: Anchor<CGRect>], nextValue: () -> [Int: Anchor<CGRect>]) {
        value.merge(nextValue()) { _, new in new }
    }
}

extension View {
    /// Marks one segment a `LiquidThumb` can come to rest on.
    func thumbSegment(_ index: Int) -> some View {
        anchorPreference(key: ThumbSegmentKey.self, value: .bounds) { anchor in [index: anchor] }
    }
}

/// A highlight that travels between segments like a drop of water. The
/// edge in the direction of travel leaves first and the other follows and
/// overshoots a little, so the highlight stretches on the way and gathers
/// itself where it lands (squash and stretch, follow-through). Both edges
/// are springs that start from wherever they are, so a second tap half-way
/// simply turns it round (interruptible motion). With Reduce Motion it
/// moves without stretching.
struct LiquidThumb<Thumb: View>: ViewModifier {
    let selected: Int
    @ViewBuilder var thumb: () -> Thumb
    @State private var shown: Int? = nil
    @State private var forward = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .backgroundPreferenceValue(ThumbSegmentKey.self) { anchors in
                GeometryReader { geo in
                    if let anchor = anchors[shown ?? selected] {
                        let rect: CGRect = geo[anchor]
                        let leading: CGFloat = max(rect.minX, 0)
                        let trailing: CGFloat = max(geo.size.width - rect.maxX, 0)
                        thumb()
                            .padding(.leading, leading)
                            .animation(leadingEdge, value: leading)
                            .padding(.trailing, trailing)
                            .animation(trailingEdge, value: trailing)
                            .frame(width: geo.size.width, height: rect.height)
                            .offset(y: rect.minY)
                    }
                }
            }
            .onChange(of: selected) { old, new in
                forward = new > old
                shown = new
            }
    }

    private var leadingEdge: Animation {
        if reduceMotion { return Motion.settle }
        return forward ? Motion.trail : Motion.lead
    }

    private var trailingEdge: Animation {
        if reduceMotion { return Motion.settle }
        return forward ? Motion.lead : Motion.trail
    }
}

/// A line arriving in reading order, a beat after the line above it
/// (staggering): the eye is led down instead of meeting a block. It plays
/// once, when the line first appears, and inside the 0.4 s budget.
struct Unveil: ViewModifier {
    var order: Int = 0
    var rise: CGFloat = 6
    var soften: CGFloat = 3
    @State private var shown = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        let visible: Bool = shown || reduceMotion
        return content
            .opacity(visible ? 1 : 0)
            .offset(y: visible ? 0 : rise)
            .blur(radius: visible ? 0 : soften)
            .onAppear {
                guard !shown else { return }
                withAnimation(Motion.reveal.delay(0.03 + Double(order) * 0.05)) { shown = true }
            }
    }
}

/// Tiles settling into a grid one after another the first time it is
/// shown — a ripple from the first tile on, each a hair after the last,
/// all of it inside the 0.4 s budget (staggering). Tiles that appear later,
/// as the grid scrolls, are simply there.
struct Cascade: ViewModifier {
    let shown: Bool
    let index: Int
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        let visible: Bool = shown || reduceMotion
        return content
            .opacity(visible ? 1 : 0)
            .scaleEffect(visible ? 1 : 0.88)
            .offset(y: visible ? 0 : 10)
            .animation(Motion.reveal.delay(Double(min(index, 24)) * 0.012), value: shown)
    }
}

/// The short line that draws itself between a question and its answer.
struct RevealRule: View {
    @State private var drawn = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Capsule()
            .fill(Palette.ink3.opacity(0.45))
            .frame(width: 44, height: 1.5)
            .scaleEffect(x: drawn || reduceMotion ? 1 : 0, y: 1, anchor: .center)
            .onAppear {
                withAnimation(Motion.draw) { drawn = true }
            }
            .accessibilityHidden(true)
    }
}

/// A screen's pieces settle into place one after another the first time it
/// appears: a short rise out of a soft blur, a beat apart. Never repeated
/// on a return visit, and absent with Reduce Motion.
struct Arrive: ViewModifier {
    let shown: Bool
    var order: Int = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        let visible: Bool = shown || reduceMotion
        return content
            .opacity(visible ? 1 : 0)
            .offset(y: visible ? 0 : 10)
            .blur(radius: visible ? 0 : 4)
            .animation(Motion.arrival(order), value: shown)
    }
}

/// A small piece of content coming into focus as it scrolls into view: it
/// rises a few points out of a soft blur, tied 1:1 to the scroll, so it can
/// be scrubbed back and forth. With Reduce Motion it only fades. For rows
/// and chips, never for a whole section.
struct ScrollReveal: ViewModifier {
    var rise: CGFloat = 14
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        let travel: CGFloat = reduceMotion ? 0 : rise
        let soften: CGFloat = reduceMotion ? 0 : 2.5
        return content
            .scrollTransition(.interactive, axis: .vertical) { view, phase in
                view
                    .opacity(1 - abs(phase.value) * 0.7)
                    .offset(y: CGFloat(phase.value) * travel)
                    .blur(radius: CGFloat(abs(phase.value)) * soften)
            }
    }
}

extension View {
    func scrollReveal(rise: CGFloat = 14) -> some View {
        modifier(ScrollReveal(rise: rise))
    }
}

/// The 田-shaped guide of Japanese practice paper (練習用紙).
struct GuideGrid: View {
    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            Path { p in
                p.move(to: CGPoint(x: w / 2, y: 0))
                p.addLine(to: CGPoint(x: w / 2, y: h))
                p.move(to: CGPoint(x: 0, y: h / 2))
                p.addLine(to: CGPoint(x: w, y: h / 2))
            }
            .stroke(Palette.hairline, style: StrokeStyle(lineWidth: 1, dash: [3, 5]))
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Page dots, as on the Home Screen: the current page stretches into a
/// capsule, the others stay small. Vertical, for vertical paging.
struct PageDots: View {
    let count: Int
    let current: Int

    var body: some View {
        VStack(spacing: 6) {
            ForEach(0..<count, id: \.self) { index in
                Capsule()
                    .fill(index == current ? Palette.ink : Palette.ink3.opacity(0.45))
                    .frame(width: 6, height: index == current ? 20 : 6)
            }
        }
        .animation(Motion.flick, value: current)
        .accessibilityElement()
        .accessibilityLabel("Page \(current + 1) of \(count)")
    }
}

/// "Swipe up to …" with a light sweeping across it, the way the Lock Screen
/// once invited people to slide to unlock. Static with Reduce Motion.
struct ShimmerText: View {
    let text: String
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var phase: CGFloat = -1
    @State private var nudge = false

    var body: some View {
        label
            .foregroundStyle(Palette.ink2)
            .overlay {
                if !reduceMotion {
                    sweep
                }
            }
            .onAppear {
                if !reduceMotion {
                    phase = 1
                    nudge = true
                }
            }
    }

    private var label: some View {
        HStack(spacing: Space.xs) {
            Image(systemName: "chevron.compact.up")
                .font(.title3.weight(.semibold))
                .offset(y: nudge ? -2 : 1)
                .animation(.easeInOut(duration: 1.2).repeatForever(autoreverses: true), value: nudge)
            Text(text)
        }
        .font(.subheadline.weight(.semibold))
        .lineLimit(1)
        .minimumScaleFactor(0.8)
    }

    private var sweep: some View {
        GeometryReader { geo in
            LinearGradient(colors: [Color.clear, Palette.ink, Color.clear],
                           startPoint: .leading, endPoint: .trailing)
                .frame(width: geo.size.width * 0.45)
                .offset(x: phase * geo.size.width * 1.4)
                // Scoped to the sweep, so the endless repeat can never leak
                // into the layout of whatever the text sits in.
                .animation(.linear(duration: 2.6).repeatForever(autoreverses: false), value: phase)
        }
        .mask(label)
        .allowsHitTesting(false)
    }
}

/// The heart that pops on a double-tap — where the finger landed, not in
/// the middle of the card (origin awareness). It launches tall and narrow,
/// lands wide and flat and springs back to its shape without losing volume
/// (squash and stretch, solid drawing); it tilts as it lands (secondary
/// action); then it drifts up along a curve and fades (arcs,
/// follow-through), while a ring of colour spreads from where it began.
struct HeartBurst: View {
    /// Where the double-tap landed, in the card; the middle when unknown.
    var at: CGPoint? = nil
    @State private var go = false

    private struct Pose {
        var scale = 0.2
        var stretchX = 1.0
        var stretchY = 1.0
        var tilt = Angle.zero
        var rise = 0.0
        var sway = 0.0
        var opacity = 0.0
        var ring = 0.0
    }

    var body: some View {
        GeometryReader { geo in
            KeyframeAnimator(initialValue: Pose(), trigger: go) { pose in
                heart(pose)
                    .position(origin(in: geo.size))
            } keyframes: { _ in
                KeyframeTrack(\.scale) {
                    SpringKeyframe(1.15, duration: 0.2, spring: .bouncy)
                    SpringKeyframe(1.0, duration: 0.24, spring: .smooth)
                    LinearKeyframe(1.0, duration: 0.18)
                    CubicKeyframe(0.82, duration: 0.3)
                }
                KeyframeTrack(\.stretchX) {
                    CubicKeyframe(0.84, duration: 0.1)
                    CubicKeyframe(1.17, duration: 0.09)
                    SpringKeyframe(1.0, duration: 0.3, spring: .bouncy)
                }
                KeyframeTrack(\.stretchY) {
                    CubicKeyframe(1.18, duration: 0.1)
                    CubicKeyframe(0.85, duration: 0.09)
                    SpringKeyframe(1.0, duration: 0.3, spring: .bouncy)
                }
                KeyframeTrack(\.tilt) {
                    CubicKeyframe(Angle.degrees(-10), duration: 0.12)
                    CubicKeyframe(Angle.degrees(6), duration: 0.14)
                    SpringKeyframe(Angle.zero, duration: 0.3, spring: .smooth)
                }
                KeyframeTrack(\.rise) {
                    LinearKeyframe(0.0, duration: 0.5)
                    CubicKeyframe(52.0, duration: 0.42)
                }
                KeyframeTrack(\.sway) {
                    LinearKeyframe(0.0, duration: 0.5)
                    CubicKeyframe(12.0, duration: 0.2)
                    CubicKeyframe(5.0, duration: 0.22)
                }
                KeyframeTrack(\.opacity) {
                    LinearKeyframe(1.0, duration: 0.06)
                    LinearKeyframe(1.0, duration: 0.54)
                    LinearKeyframe(0.0, duration: 0.32)
                }
                KeyframeTrack(\.ring) {
                    CubicKeyframe(1.0, duration: 0.65)
                }
            }
        }
        .onAppear { go = true }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// The tap point, kept far enough inside the card for the heart to fit.
    private func origin(in size: CGSize) -> CGPoint {
        guard let at = at else { return CGPoint(x: size.width / 2, y: size.height / 2) }
        let x: CGFloat = min(max(at.x, 70), max(size.width - 70, 70))
        let y: CGFloat = min(max(at.y, 90), max(size.height - 80, 90))
        return CGPoint(x: x, y: y)
    }

    private func heart(_ pose: Pose) -> some View {
        let spread = CGFloat(pose.ring)
        let fade: Double = 0.45 * (1 - pose.ring)
        return ZStack {
            Circle()
                .stroke(Palette.sakura.opacity(fade), lineWidth: 1 + 7 * (1 - spread))
                .frame(width: 120, height: 120)
                .scaleEffect(0.5 + 1.5 * spread)
            Image(systemName: "heart.fill")
                .font(.system(size: 92, weight: .regular))
                .foregroundStyle(LinearGradient(colors: [Palette.sakura, Color.pink],
                                                startPoint: .top, endPoint: .bottom))
                .shadow(color: Palette.sakura.opacity(0.35), radius: 18, x: 0, y: 8)
                .scaleEffect(x: CGFloat(pose.stretchX), y: CGFloat(pose.stretchY), anchor: .bottom)
                .scaleEffect(CGFloat(pose.scale))
                .rotationEffect(pose.tilt)
                .offset(x: CGFloat(pose.sway), y: -CGFloat(pose.rise))
                .opacity(pose.opacity)
        }
    }
}

/// KanjiVG stroke paths for 墨 (the app's mark), in stroke order.
/// © Ulrich Apel and contributors, CC BY-SA 3.0.
let sumiMarkPaths: [String] = [
    "M27.61,14.13c0.41,0.41,0.92,1.58,1.15,2.09c1.53,3.46,2.64,10.9,3.62,17.8c0.21,1.48,0.42,2.93,0.62,4.31",
    "M29.87,15.79c13.42-1.47,34.16-3.02,45.52-3.76c4.17-0.27,6.52,0.51,5.48,5.15c-0.85,3.8-2.39,9.71-4.18,14.89c-0.54,1.58-1.09,3.07-1.61,4.39",
    "M32.32,26.76c10.31-1.13,35.06-3.26,45.56-3.63",
    "M33.97,36.76c10.78-0.88,27.81-2.52,40.87-3.19",
    "M52.77,16.19c0.89,0.89,1.35,2.19,1.35,3.48c0,9.08-0.11,31.68-0.11,34.72",
    "M34.88,45.31c2.08,0.62,4.24,0.49,6.37,0.37c7.32-0.41,17.01-1.64,25.88-2.21c2.12-0.14,4.21-0.34,6.31,0.04",
    "M26.13,56.71c2.71,0.86,5.74,0.41,8.49,0.24c12.57-0.81,26.02-2.27,43-2.43c2.43-0.02,4.85,0.2,7.25,0.66",
    "M23.06,65.49c-1.14,4.87-6.59,10.54-8.06,11.76",
    "M38.02,63.69c2.14,1.4,4.35,4.68,5.2,7.68",
    "M61.25,61.4c2.65,1.49,5,5.1,6,7.93",
    "M83.46,61.32c4,2.13,9.85,8.78,10.85,12.11",
    "M33.19,81.83c1.93,0.75,4.81,0.43,6.8,0.24c9.46-0.9,21.3-1.96,30.88-2.39c2.34-0.11,4.73-0.36,7.03,0.19",
    "M53.14,68.77c0.79,0.79,1.07,2.23,1.07,3.75c0,10.62-0.07,7.66-0.07,21.7",
    "M20.24,96.64c2.77,0.99,6.13,0.93,9.01,0.66c15.72-1.49,37.08-2.69,51.25-3.34c3.26-0.15,6.36,0.08,9.52,0.75"
]

// MARK: Touch

/// Every gesture a card understands, recognized by UIKit.
///
/// SwiftUI's gesture modifiers fight one another once a view carries more
/// than two or three: a drag that starts at zero distance swallows taps, a
/// tap can cancel a hold, a double-tap delays or loses the single tap, and
/// the outcome changes between iOS releases. UIKit's recognizers settle the
/// same conflicts deterministically — the first gesture to commit wins, and
/// the delegate says which pairs may run together — and they're what the
/// system's own apps are built on. The surface is a clear view laid over
/// the content: it reports what the fingers did, and SwiftUI decides what
/// it means.
///
///   tap / double-tap   both recognize at once; the second tap of a double
///                      is filtered out, so a single tap acts immediately
///   hold               0.3 s within 12 pt; once it begins, a pan can't start
///   pan                one finger, after the system's 10 pt hysteresis;
///                      once it begins, taps and the hold fail
///   pinch              may join a pan, which then yields
///   hover              the iPad pointer, never blocking anything
struct GestureSurface: UIViewRepresentable {
    struct Handlers {
        /// Touch down and up (or cancel), with the location in the surface.
        var pressChanged: (Bool, CGPoint) -> Void = { _, _ in }
        var tap: (CGPoint) -> Void = { _ in }
        var doubleTap: (CGPoint) -> Void = { _ in }
        var holdBegan: () -> Void = {}
        var holdEnded: () -> Void = {}
        /// Total translation (in points on screen) and the finger's location
        /// in the surface.
        var panChanged: (CGSize, CGPoint) -> Void = { _, _ in }
        /// Total translation and velocity (points per second).
        var panEnded: (CGSize, CGSize) -> Void = { _, _ in }
        /// The pinch's scale, 1 meaning no change.
        var pinchChanged: (CGFloat) -> Void = { _ in }
        var pinchEnded: (CGFloat) -> Void = { _ in }
        /// The pointer's location while it's over the surface, nil when it leaves.
        var hover: (CGPoint?) -> Void = { _ in }
        /// Changes when the surface starts serving a different card, so a
        /// tap on the old card can never pair with a tap on the new one.
        var epoch = 0
    }

    var handlers: Handlers
    var pinches = true

    func makeCoordinator() -> Coordinator { Coordinator(handlers: handlers) }

    func makeUIView(context: Context) -> TouchView {
        let view = TouchView()
        view.backgroundColor = .clear
        view.isMultipleTouchEnabled = true
        view.isAccessibilityElement = false
        view.accessibilityElementsHidden = true
        context.coordinator.install(on: view, pinches: pinches)
        return view
    }

    func updateUIView(_ uiView: TouchView, context: Context) {
        if context.coordinator.handlers.epoch != handlers.epoch {
            context.coordinator.forgetTaps()
        }
        context.coordinator.handlers = handlers
    }

    /// Reports the raw press — finger down, finger up — for the content's
    /// own feedback, whatever gesture the touch turns into.
    final class TouchView: UIView {
        var pressChanged: ((Bool, CGPoint) -> Void)?
        private var pressed = false

        override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
            super.touchesBegan(touches, with: event)
            guard !pressed, let touch = touches.first else { return }
            pressed = true
            pressChanged?(true, touch.location(in: self))
        }

        override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
            super.touchesEnded(touches, with: event)
            release(touches, event)
        }

        override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
            super.touchesCancelled(touches, with: event)
            release(touches, event)
        }

        private func release(_ touches: Set<UITouch>, _ event: UIEvent?) {
            guard pressed else { return }
            let remaining = (event?.touches(for: self) ?? []).filter {
                $0.phase != .ended && $0.phase != .cancelled
            }
            guard remaining.isEmpty else { return }
            pressed = false
            let point = touches.first?.location(in: self) ?? .zero
            pressChanged?(false, point)
        }
    }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        var handlers: Handlers
        private var lastTap = Date.distantPast

        init(handlers: Handlers) {
            self.handlers = handlers
        }

        /// A new card: the next tap starts afresh.
        func forgetTaps() {
            lastTap = .distantPast
        }

        func install(on view: TouchView, pinches: Bool) {
            view.pressChanged = { [weak self] down, point in
                self?.handlers.pressChanged(down, point)
            }

            let double = UITapGestureRecognizer(target: self, action: #selector(doubleTapped(_:)))
            double.numberOfTapsRequired = 2
            double.cancelsTouchesInView = false
            double.delegate = self
            view.addGestureRecognizer(double)

            let single = UITapGestureRecognizer(target: self, action: #selector(tapped(_:)))
            single.cancelsTouchesInView = false
            single.delegate = self
            view.addGestureRecognizer(single)

            let hold = UILongPressGestureRecognizer(target: self, action: #selector(held(_:)))
            hold.minimumPressDuration = 0.3
            hold.allowableMovement = 12
            hold.cancelsTouchesInView = false
            hold.delegate = self
            view.addGestureRecognizer(hold)

            let pan = UIPanGestureRecognizer(target: self, action: #selector(panned(_:)))
            pan.maximumNumberOfTouches = 1
            pan.delegate = self
            view.addGestureRecognizer(pan)

            if pinches {
                let pinch = UIPinchGestureRecognizer(target: self, action: #selector(pinched(_:)))
                pinch.delegate = self
                view.addGestureRecognizer(pinch)
            }

            let hover = UIHoverGestureRecognizer(target: self, action: #selector(hovered(_:)))
            hover.delegate = self
            view.addGestureRecognizer(hover)
        }

        @objc private func tapped(_ gesture: UITapGestureRecognizer) {
            // The second tap of a double-tap arrives here too. It belongs to
            // the double-tap, so it's dropped; the first tap already acted.
            let now = Date()
            let sinceLast = now.timeIntervalSince(lastTap)
            lastTap = now
            guard sinceLast > 0.3 else { return }
            handlers.tap(gesture.location(in: gesture.view))
        }

        @objc private func doubleTapped(_ gesture: UITapGestureRecognizer) {
            handlers.doubleTap(gesture.location(in: gesture.view))
        }

        @objc private func held(_ gesture: UILongPressGestureRecognizer) {
            switch gesture.state {
            case .began:
                handlers.holdBegan()
            case .ended, .cancelled, .failed:
                handlers.holdEnded()
            default:
                break
            }
        }

        // Translation and velocity are measured on screen, not in the
        // surface, so a card that moves with the finger doesn't zero them.
        @objc private func panned(_ gesture: UIPanGestureRecognizer) {
            let t = gesture.translation(in: nil)
            let translation = CGSize(width: t.x, height: t.y)
            switch gesture.state {
            case .began, .changed:
                handlers.panChanged(translation, gesture.location(in: gesture.view))
            case .ended, .cancelled, .failed:
                let v = gesture.velocity(in: nil)
                handlers.panEnded(translation, CGSize(width: v.x, height: v.y))
            default:
                break
            }
        }

        @objc private func pinched(_ gesture: UIPinchGestureRecognizer) {
            switch gesture.state {
            case .began, .changed:
                handlers.pinchChanged(gesture.scale)
            case .ended, .cancelled, .failed:
                handlers.pinchEnded(gesture.scale)
            default:
                break
            }
        }

        @objc private func hovered(_ gesture: UIHoverGestureRecognizer) {
            switch gesture.state {
            case .began, .changed:
                handlers.hover(gesture.location(in: gesture.view))
            default:
                handlers.hover(nil)
            }
        }

        func gestureRecognizer(_ first: UIGestureRecognizer,
                               shouldRecognizeSimultaneouslyWith second: UIGestureRecognizer) -> Bool {
            if first is UIHoverGestureRecognizer || second is UIHoverGestureRecognizer { return true }
            if first is UITapGestureRecognizer && second is UITapGestureRecognizer { return true }
            if first is UIPinchGestureRecognizer && second is UIPanGestureRecognizer { return true }
            if first is UIPanGestureRecognizer && second is UIPinchGestureRecognizer { return true }
            return false
        }
    }
}

/// Today, as a seal: a ring that fills with ink as the day's cards are
/// done, drawn round the kanji for the day of the week — 日 月 火 水 木 金
/// 土, seven of the first kanji anyone learns. A goal to close, the way
/// the Activity rings are, never a streak to lose.
///
/// Progress made while a session covers the seal is held back and drawn in
/// when you come back to it, so you watch your work land (goal gradient,
/// peak–end). The moment the ring closes is the day's peak and is allowed
/// more than anything else on the screen: the seal swells and settles, a
/// ring of light spreads from it and the phone answers on the same beat
/// (exaggeration). Tapped, it says the day aloud and dips like a stamp
/// being pressed (squash and stretch).
struct DaySeal: View {
    let progress: Double
    let date: Date
    var size: CGFloat = 46
    /// Whether the seal can be seen. While it can't, the ring waits.
    var visible = true
    @State private var shown = 0.0
    @State private var strikes = 0
    @State private var closings = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let glyphs = ["日", "月", "火", "水", "木", "金", "土"]
    private static let names = ["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"]
    /// How the day is said — tap the seal to hear it.
    private static let readings = ["にちようび", "げつようび", "かようび", "すいようび", "もくようび", "きんようび", "どようび"]

    private struct Squash {
        var x = 1.0
        var y = 1.0
    }

    private struct Pop {
        var scale = 1.0
        var ripple = 1.0
    }

    private static func index(_ date: Date) -> Int {
        let weekday = Calendar(identifier: .gregorian).component(.weekday, from: date)
        return min(max(weekday - 1, 0), 6)
    }

    private var target: Double { min(max(progress, 0), 1) }

    var body: some View {
        let day = DaySeal.index(date)
        let closed: Bool = shown >= 1
        KeyframeAnimator(initialValue: Pop(), trigger: closings) { pop in
            KeyframeAnimator(initialValue: Squash(), trigger: strikes) { squash in
                seal(day: day, closed: closed)
                    .scaleEffect(x: CGFloat(squash.x), y: CGFloat(squash.y), anchor: .bottom)
            } keyframes: { _ in
                KeyframeTrack(\.x) {
                    CubicKeyframe(1.12, duration: 0.07)
                    CubicKeyframe(0.96, duration: 0.1)
                    SpringKeyframe(1.0, duration: 0.25, spring: .bouncy)
                }
                KeyframeTrack(\.y) {
                    CubicKeyframe(0.86, duration: 0.07)
                    CubicKeyframe(1.05, duration: 0.1)
                    SpringKeyframe(1.0, duration: 0.25, spring: .bouncy)
                }
            }
            .scaleEffect(CGFloat(pop.scale))
            .background {
                Circle()
                    .stroke(Palette.accent.opacity(0.5 * (1 - pop.ripple)), lineWidth: 2)
                    .scaleEffect(1 + 0.9 * CGFloat(pop.ripple))
            }
        } keyframes: { _ in
            KeyframeTrack(\.scale) {
                SpringKeyframe(1.24, duration: 0.18, spring: .bouncy)
                SpringKeyframe(0.95, duration: 0.14, spring: .smooth)
                SpringKeyframe(1.0, duration: 0.3, spring: .bouncy)
            }
            KeyframeTrack(\.ripple) {
                MoveKeyframe(0.0)
                CubicKeyframe(1.0, duration: 0.8)
            }
        }
        .frame(width: size, height: size)
        .contentShape(Circle())
        .onTapGesture { say(day) }
        .onAppear { arrive() }
        .onChange(of: progress) { _, _ in
            if visible { land() }
        }
        .onChange(of: visible) { _, now in
            guard now else { return }
            // Let whatever covered the seal finish leaving first.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { land() }
        }
        .accessibilityElement()
        .accessibilityLabel(target >= 1
                            ? "\(DaySeal.names[day]). Today's ring is closed"
                            : "\(DaySeal.names[day]). Today \(Int((target * 100).rounded())) percent done")
        .accessibilityAction(named: "Hear the day in Japanese") { say(day) }
    }

    private func seal(day: Int, closed: Bool) -> some View {
        let line: CGFloat = size * 0.075
        return ZStack {
            Circle()
                .stroke(Palette.ink.opacity(0.1), lineWidth: line)
            Circle()
                .trim(from: 0, to: CGFloat(shown))
                .stroke(Palette.accent.gradient, style: StrokeStyle(lineWidth: line, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .bloom(Palette.accent, strength: closed ? 0.5 : 0, radius: size * 0.2)
            Text(DaySeal.glyphs[day])
                .font(.jpFixed(size * 0.42, bold: true, face: .mincho))
                .foregroundStyle(closed ? Palette.accent : Palette.ink)
        }
        .frame(width: size, height: size)
        .animation(Motion.flick, value: closed)
    }

    /// The ring draws round to where the day stands when the seal appears.
    private func arrive() {
        guard shown == 0 else { return }
        if reduceMotion {
            shown = target
        } else {
            withAnimation(.easeOut(duration: 0.9).delay(0.3)) { shown = target }
        }
    }

    /// Brings the ring up to date where it can be seen.
    private func land() {
        let goal = target
        guard goal != shown else { return }
        let closing: Bool = shown < 1 && goal >= 1
        withAnimation(reduceMotion ? Animation.easeOut(duration: 0.2) : Animation.easeInOut(duration: 0.7)) {
            shown = goal
        }
        guard closing else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + (reduceMotion ? 0.2 : 0.62)) {
            if !reduceMotion { closings += 1 }
            Haptics.success()
        }
    }

    /// The day of the week, aloud: 日曜日, 月曜日… The seal dips like a
    /// stamp as it's struck.
    private func say(_ day: Int) {
        Speaker.shared.say(DaySeal.readings[day])
        Haptics.tap()
        if !reduceMotion { strikes += 1 }
    }
}

// MARK: Shared pieces

/// A vermilion seal (判子) used to mark a finished session — in Japan a
/// stamp is how something is signed off as done. It is pressed, not faded
/// in: it falls, lands wide and flat and springs back to its shape (squash
/// and stretch); its ink has the pinholes of a real stamp (solid drawing);
/// a ring of ink spreads into the paper from the impact (secondary action);
/// and at the end of a session the phone answers on the frame it lands.
struct Hanko: View {
    var glyph = "済"
    var size: CGFloat = 96
    /// A success tap in the hand as the stamp lands.
    var thud = false
    @State private var go = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private struct Pose {
        var scale = 1.6
        var stretchX = 1.0
        var stretchY = 1.0
        var turn = -15.0
        var opacity = 0.0
        var ink = 1.0
    }

    /// Where the stamp comes to rest — and where it starts with Reduce Motion.
    private static let rest = Pose(scale: 1, stretchX: 1, stretchY: 1, turn: -8, opacity: 1, ink: 1)

    var body: some View {
        KeyframeAnimator(initialValue: reduceMotion ? Hanko.rest : Pose(), trigger: go) { pose in
            seal
                .scaleEffect(x: CGFloat(pose.stretchX), y: CGFloat(pose.stretchY), anchor: .bottom)
                .scaleEffect(CGFloat(pose.scale))
                .rotationEffect(.degrees(pose.turn))
                .opacity(pose.opacity)
                .background {
                    Circle()
                        .stroke(Palette.shu.opacity(0.32 * (1 - pose.ink)),
                                lineWidth: max(1, size * 0.05 * CGFloat(1 - pose.ink)))
                        .scaleEffect(0.9 + 0.95 * CGFloat(pose.ink))
                }
        } keyframes: { _ in
            KeyframeTrack(\.scale) {
                CubicKeyframe(1.0, duration: 0.16)
            }
            KeyframeTrack(\.stretchX) {
                LinearKeyframe(1.0, duration: 0.16)
                CubicKeyframe(1.12, duration: 0.06)
                CubicKeyframe(0.97, duration: 0.08)
                SpringKeyframe(1.0, duration: 0.22, spring: .smooth)
            }
            KeyframeTrack(\.stretchY) {
                LinearKeyframe(1.0, duration: 0.16)
                CubicKeyframe(0.89, duration: 0.06)
                CubicKeyframe(1.03, duration: 0.08)
                SpringKeyframe(1.0, duration: 0.22, spring: .smooth)
            }
            KeyframeTrack(\.turn) {
                CubicKeyframe(-8.0, duration: 0.2)
            }
            KeyframeTrack(\.opacity) {
                LinearKeyframe(1.0, duration: 0.1)
            }
            KeyframeTrack(\.ink) {
                LinearKeyframe(1.0, duration: 0.16)
                MoveKeyframe(0.0)
                CubicKeyframe(1.0, duration: 0.85)
            }
        }
        .frame(width: size, height: size)
        .onAppear {
            guard !reduceMotion else {
                if thud { Haptics.success() }
                return
            }
            go = true
            if thud {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.16) { Haptics.success() }
            }
        }
        .accessibilityHidden(true)
    }

    private var seal: some View {
        ZStack {
            Circle().strokeBorder(Palette.shu, lineWidth: size * 0.06)
            Text(glyph)
                .font(.jpFixed(size * 0.5, bold: true, face: .mincho))
                .foregroundStyle(Palette.shu)
        }
        .frame(width: size, height: size)
        .mask {
            Image(uiImage: Grain.stamp)
                .resizable()
        }
    }
}

/// Horizontal shake used when an answer is wrong.
struct Shake: GeometryEffect {
    var travel: CGFloat = 8
    var animatableData: CGFloat

    func effectValue(size: CGSize) -> ProjectionTransform {
        ProjectionTransform(CGAffineTransform(translationX: travel * sin(animatableData * .pi * 4), y: 0))
    }
}

/// Wraps child views onto new lines like text. Used for furigana runs,
/// chips and reading lists.
struct FlowLayout: Layout {
    var spacing: CGFloat = 0
    var lineSpacing: CGFloat = 0
    /// Each line centred in the width instead of starting at the leading edge.
    var centered = false

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        var x: CGFloat = 0
        var y: CGFloat = 0
        var rowHeight: CGFloat = 0
        var widest: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x > 0 && x + size.width > maxWidth {
                y += rowHeight + lineSpacing
                x = 0
                rowHeight = 0
            }
            x += size.width
            widest = max(widest, x)
            x += spacing
            rowHeight = max(rowHeight, size.height)
        }
        return CGSize(width: min(widest, maxWidth), height: y + rowHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        if centered {
            placeCentered(in: bounds, subviews: subviews)
            return
        }
        var x = bounds.minX
        var y = bounds.minY
        var rowHeight: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x > bounds.minX && x + size.width > bounds.maxX {
                y += rowHeight + lineSpacing
                x = bounds.minX
                rowHeight = 0
            }
            view.place(at: CGPoint(x: x, y: y), anchor: .topLeading, proposal: ProposedViewSize(size))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
    }

    /// Lines broken as above, each then centred in the width.
    private func placeCentered(in bounds: CGRect, subviews: Subviews) {
        var rows: [[Int]] = [[]]
        var sizes: [CGSize] = []
        var x: CGFloat = 0
        for (index, view) in subviews.enumerated() {
            let size = view.sizeThatFits(.unspecified)
            sizes.append(size)
            if x > 0 && x + size.width > bounds.width + 0.5 {
                rows.append([])
                x = 0
            }
            rows[rows.count - 1].append(index)
            x += size.width + spacing
        }
        var y = bounds.minY
        for row in rows where !row.isEmpty {
            let widths: CGFloat = row.reduce(0) { $0 + sizes[$1].width }
            let width: CGFloat = widths + spacing * CGFloat(row.count - 1)
            let height: CGFloat = row.map { sizes[$0].height }.max() ?? 0
            var rowX: CGFloat = bounds.minX + max((bounds.width - width) / 2, 0)
            for index in row {
                subviews[index].place(at: CGPoint(x: rowX, y: y), anchor: .topLeading,
                                      proposal: ProposedViewSize(sizes[index]))
                rowX += sizes[index].width + spacing
            }
            y += height + lineSpacing
        }
    }
}

// MARK: - 2. Content model
//
// Content is plain JSON (see docs/CONTENT_SCHEMA.md) so new levels can be
// added by importing a file — no code changes. Decoding is lenient: optional
// fields can be left out of a pack.

enum JLPTLevel: Int, Codable, CaseIterable, Identifiable, Comparable {
    case n5 = 5, n4 = 4, n3 = 3, n2 = 2, n1 = 1, beyond = 0

    var id: Int { rawValue }

    var label: String { self == .beyond ? "Beyond" : "N\(rawValue)" }

    var name: String {
        switch self {
        case .n5: return "Beginner"
        case .n4: return "Elementary"
        case .n3: return "Intermediate"
        case .n2: return "Upper intermediate"
        case .n1: return "Advanced"
        case .beyond: return "Jōyō and beyond"
        }
    }

    /// Study order: N5 first, "beyond" last.
    var order: Int { self == .beyond ? 6 : 6 - rawValue }

    static func < (lhs: JLPTLevel, rhs: JLPTLevel) -> Bool { lhs.order < rhs.order }
}

/// How the character was formed (六書). Knowing the type changes how you
/// study it: pictures are remembered as images, sound+meaning compounds by
/// their phonetic part.
enum KanjiKind: String, Codable {
    case pictograph, indicative, compound, phonetic, borrowed

    var title: String {
        switch self {
        case .pictograph: return "Picture"
        case .indicative: return "Symbol"
        case .compound: return "Combined idea"
        case .phonetic: return "Sound + meaning"
        case .borrowed: return "Borrowed"
        }
    }

    var japanese: String {
        switch self {
        case .pictograph: return "象形"
        case .indicative: return "指事"
        case .compound: return "会意"
        case .phonetic: return "形声"
        case .borrowed: return "仮借"
        }
    }

    var explanation: String {
        switch self {
        case .pictograph: return "Started life as a drawing of the thing itself."
        case .indicative: return "An abstract sign that points at an idea."
        case .compound: return "Meaningful parts combine into a new idea."
        case .phonetic: return "One part hints at the meaning, another at the on'yomi. About 4 in 5 kanji work this way."
        case .borrowed: return "Borrowed for its sound to write a word that had no kanji of its own."
        }
    }
}

struct Part: Codable, Hashable {
    var glyph: String
    var meaning: String
}

struct Word: Codable, Hashable, Identifiable {
    var word: String
    /// Hiragana. Alternatives are separated by "/" (e.g. "にほん/にっぽん").
    var reading: String
    var meaning: String

    var id: String { word + "|" + reading }
    var readings: [String] { reading.split(separator: "/").map { String($0) } }
    var primaryReading: String { readings.first ?? reading }
}

struct Kanji: Codable, Hashable, Identifiable {
    var glyph: String
    var level: JLPTLevel
    var strokes: Int
    var meanings: [String]
    var on: [String]
    var kun: [String]
    var kind: KanjiKind?
    var parts: [Part]
    var phonetic: String?
    var mnemonic: String
    var words: [Word]
    var sentence: String
    var translation: String
    var usage: String?
    /// KanjiVG stroke paths in stroke order (109 x 109 coordinate space).
    var strokePaths: [String]

    var id: String { glyph }
    var primaryMeaning: String { meanings.first ?? "" }
    var meaningList: String { meanings.joined(separator: ", ") }

    enum CodingKeys: String, CodingKey {
        case glyph, level, strokes, meanings, on, kun, kind, parts, phonetic
        case mnemonic, words, sentence, translation, usage, strokePaths
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        glyph = try c.decode(String.self, forKey: .glyph)
        level = (try? c.decode(JLPTLevel.self, forKey: .level)) ?? .beyond
        strokes = (try? c.decode(Int.self, forKey: .strokes)) ?? 0
        meanings = (try? c.decode([String].self, forKey: .meanings)) ?? []
        on = (try? c.decode([String].self, forKey: .on)) ?? []
        kun = (try? c.decode([String].self, forKey: .kun)) ?? []
        kind = try? c.decode(KanjiKind.self, forKey: .kind)
        parts = (try? c.decode([Part].self, forKey: .parts)) ?? []
        phonetic = try? c.decode(String.self, forKey: .phonetic)
        mnemonic = (try? c.decode(String.self, forKey: .mnemonic)) ?? ""
        words = (try? c.decode([Word].self, forKey: .words)) ?? []
        sentence = (try? c.decode(String.self, forKey: .sentence)) ?? ""
        translation = (try? c.decode(String.self, forKey: .translation)) ?? ""
        usage = try? c.decode(String.self, forKey: .usage)
        strokePaths = (try? c.decode([String].self, forKey: .strokePaths)) ?? []
    }
}

struct PassageLine: Codable, Hashable {
    var speaker: String?
    var jp: String
    var en: String
}

struct PassageNote: Codable, Hashable {
    /// The lens the note looks through: Culture, Register, Discourse,
    /// Conversation, Intercultural, Word building…
    var lens: String
    var text: String

    var symbol: String {
        switch lens.lowercased() {
        case "culture": return "globe.asia.australia"
        case "register": return "person.2"
        case "discourse": return "text.alignleft"
        case "conversation": return "bubble.left.and.bubble.right"
        case "intercultural": return "hands.sparkles"
        case "word building": return "square.stack.3d.up"
        default: return "lightbulb"
        }
    }
}

struct Question: Codable, Hashable {
    var prompt: String
    var options: [String]
    var answer: Int
    var explanation: String?
}

struct Passage: Codable, Hashable, Identifiable {
    var id: String
    var title: String
    var titleEN: String
    var genre: String
    var topic: String
    var level: JLPTLevel
    var lines: [PassageLine]
    var notes: [PassageNote]?
    var question: Question?
}

struct Confusion: Codable, Hashable, Identifiable {
    var glyphs: [String]
    var tip: String

    var id: String { glyphs.joined() }
}

struct ContentPack: Codable {
    var name: String
    var kanji: [Kanji]
    var passages: [Passage]?
    var confusions: [Confusion]?
}

/// Built-in content plus any imported packs. Later packs override earlier
/// ones glyph by glyph, so a pack can also correct the starter content.
struct ContentLibrary {
    var kanji: [Kanji] = []
    var byGlyph: [String: Kanji] = [:]
    var passages: [Passage] = []
    var confusions: [Confusion] = []

    init(packs: [ContentPack]) {
        var kanjiOrder: [String] = []
        var kanjiTable: [String: Kanji] = [:]
        var passageOrder: [String] = []
        var passageTable: [String: Passage] = [:]
        var confusionOrder: [String] = []
        var confusionTable: [String: Confusion] = [:]
        for pack in packs {
            for k in pack.kanji where !k.glyph.isEmpty {
                if kanjiTable[k.glyph] == nil { kanjiOrder.append(k.glyph) }
                kanjiTable[k.glyph] = k
            }
            for p in pack.passages ?? [] {
                if passageTable[p.id] == nil { passageOrder.append(p.id) }
                passageTable[p.id] = p
            }
            for c in pack.confusions ?? [] {
                if confusionTable[c.id] == nil { confusionOrder.append(c.id) }
                confusionTable[c.id] = c
            }
        }
        byGlyph = kanjiTable
        kanji = kanjiOrder.compactMap { kanjiTable[$0] }
        passages = passageOrder.compactMap { passageTable[$0] }
        confusions = confusionOrder.compactMap { confusionTable[$0] }
    }

    func kanjiList(for level: JLPTLevel?) -> [Kanji] {
        guard let level = level else { return kanji }
        return kanji.filter { $0.level == level }
    }

    func confusions(for glyph: String) -> [Confusion] {
        confusions.filter { $0.glyphs.contains(glyph) }
    }

    var levelsWithContent: [JLPTLevel] {
        JLPTLevel.allCases.filter { level in kanji.contains { $0.level == level } }
    }
}

enum BuiltIn {
    static let pack: ContentPack = {
        do {
            return try JSONDecoder().decode(ContentPack.self, from: Data(builtInContentJSON.utf8))
        } catch {
            assertionFailure("Built-in content failed to decode: \(error)")
            return ContentPack(name: "Core", kanji: [], passages: [], confusions: [])
        }
    }()
}

// MARK: - 3. Language helpers

extension Character {
    var isKanji: Bool {
        guard let scalar = unicodeScalars.first else { return false }
        return (0x4E00...0x9FFF).contains(scalar.value) || (0x3400...0x4DBF).contains(scalar.value)
    }
}

/// Furigana markup: `{今日|きょう}は{雨|あめ}です。`
struct RubyUnit: Hashable, Identifiable {
    var base: String
    var reading: String?

    var id: String { base + "|" + (reading ?? "") }
    var hasKanji: Bool { base.contains { $0.isKanji } }
}

struct RubyToken: Identifiable {
    var id: Int
    var units: [RubyUnit]
}

enum Ruby {
    static func parse(_ markup: String) -> [RubyUnit] {
        var result: [RubyUnit] = []
        var plain = ""
        var i = markup.startIndex
        while i < markup.endIndex {
            if markup[i] == "{",
               let close = markup[i...].firstIndex(of: "}"),
               let bar = markup[i..<close].firstIndex(of: "|") {
                if !plain.isEmpty {
                    result.append(RubyUnit(base: plain, reading: nil))
                    plain = ""
                }
                let base = String(markup[markup.index(after: i)..<bar])
                let reading = String(markup[markup.index(after: bar)..<close])
                result.append(RubyUnit(base: base, reading: reading))
                i = markup.index(after: close)
            } else {
                plain.append(markup[i])
                i = markup.index(after: i)
            }
        }
        if !plain.isEmpty { result.append(RubyUnit(base: plain, reading: nil)) }
        return result
    }

    /// Text without readings, as it would be printed.
    static func plain(_ markup: String) -> String {
        parse(markup).map(\.base).joined()
    }

    /// Text with every annotated word replaced by its reading — what the
    /// speech voice receives, so it can't misread a kanji.
    static func spoken(_ markup: String) -> String {
        parse(markup).map { $0.reading ?? $0.base }.joined()
    }

    /// Characters that may not start a line, and ones that may not end it
    /// (Japanese line-breaking rules, 禁則処理).
    private static let noLineStart: Set<Character> = [
        "。", "、", "」", "』", "）", "！", "？", "ー", "・", "：", "…",
        "ぁ", "ぃ", "ぅ", "ぇ", "ぉ", "っ", "ゃ", "ゅ", "ょ",
        "ァ", "ィ", "ゥ", "ェ", "ォ", "ッ", "ャ", "ュ", "ョ",
        ")", "!", "?", ".", ","
    ]
    private static let noLineEnd: Set<Character> = ["「", "『", "（", "("]

    /// Groups units into unbreakable tokens: annotated words stay whole,
    /// plain text breaks between characters, and punctuation clings to its
    /// neighbour so a line never starts with 。 or ends with 「.
    static func tokens(_ markup: String) -> [RubyToken] {
        var groups: [[RubyUnit]] = []
        var pendingOpen: [RubyUnit] = []

        func push(_ unit: RubyUnit, attach: Bool) {
            if attach, !groups.isEmpty, pendingOpen.isEmpty {
                groups[groups.count - 1].append(unit)
            } else {
                groups.append(pendingOpen + [unit])
                pendingOpen = []
            }
        }

        for unit in parse(markup) {
            if unit.reading != nil {
                push(unit, attach: false)
                continue
            }
            for ch in unit.base {
                let single = RubyUnit(base: String(ch), reading: nil)
                if noLineEnd.contains(ch) {
                    pendingOpen.append(single)
                } else {
                    push(single, attach: noLineStart.contains(ch))
                }
            }
        }
        if !pendingOpen.isEmpty { groups.append(pendingOpen) }
        return groups.enumerated().map { RubyToken(id: $0.offset, units: $0.element) }
    }
}

enum Kana {
    static func toHiragana(_ text: String) -> String {
        var scalars = String.UnicodeScalarView()
        for u in text.unicodeScalars {
            if (0x30A1...0x30F6).contains(u.value), let h = Unicode.Scalar(u.value - 0x60) {
                scalars.append(h)
            } else {
                scalars.append(u)
            }
        }
        return String(scalars)
    }

    /// Normalises an answer for comparison: hiragana only, no spaces or
    /// okurigana markers.
    static func normalize(_ text: String) -> String {
        var s = toHiragana(text.trimmingCharacters(in: .whitespacesAndNewlines))
        for junk in [" ", "　", ".", "-", "・"] {
            s = s.replacingOccurrences(of: junk, with: "")
        }
        return s
    }

    /// Removes dakuten and handakuten (が → か, ぱ → は).
    static func stripVoicing(_ text: String) -> String {
        let decomposed = text.decomposedStringWithCanonicalMapping
        let kept = decomposed.unicodeScalars.filter { $0.value != 0x3099 && $0.value != 0x309A }
        var view = String.UnicodeScalarView()
        view.append(contentsOf: kept)
        return String(view).precomposedStringWithCanonicalMapping
    }

    private static let oRow: Set<Character> = Set("おこそとのほもよろをごぞどぼぽょ")
    private static let uRow: Set<Character> = Set("うくすつぬふむゆるぐずづぶぷゅ")
    private static let eRow: Set<Character> = Set("えけせてねへめれげぜでべぺ")

    /// Collapses long vowels (とうきょう → ときょ) so near-misses can be spotted.
    static func collapseLongVowels(_ text: String) -> String {
        var out = ""
        for ch in text {
            if let last = out.last {
                if ch == "う" && (oRow.contains(last) || uRow.contains(last)) { continue }
                if ch == "お" && oRow.contains(last) { continue }
                if ch == "い" && eRow.contains(last) { continue }
            }
            out.append(ch)
        }
        return out
    }
}

/// Live romaji → hiragana conversion, so learners without a Japanese
/// keyboard can still produce kana (Hepburn, Kunrei and IME spellings).
enum Romaji {
    private static let table: [String: String] = [
        "a": "あ", "i": "い", "u": "う", "e": "え", "o": "お",
        "ka": "か", "ki": "き", "ku": "く", "ke": "け", "ko": "こ",
        "sa": "さ", "si": "し", "shi": "し", "su": "す", "se": "せ", "so": "そ",
        "ta": "た", "ti": "ち", "chi": "ち", "tu": "つ", "tsu": "つ", "te": "て", "to": "と",
        "na": "な", "ni": "に", "nu": "ぬ", "ne": "ね", "no": "の",
        "ha": "は", "hi": "ひ", "hu": "ふ", "fu": "ふ", "he": "へ", "ho": "ほ",
        "ma": "ま", "mi": "み", "mu": "む", "me": "め", "mo": "も",
        "ya": "や", "yu": "ゆ", "yo": "よ",
        "ra": "ら", "ri": "り", "ru": "る", "re": "れ", "ro": "ろ",
        "wa": "わ", "wo": "を", "wi": "うぃ", "we": "うぇ",
        "ga": "が", "gi": "ぎ", "gu": "ぐ", "ge": "げ", "go": "ご",
        "za": "ざ", "zi": "じ", "ji": "じ", "zu": "ず", "ze": "ぜ", "zo": "ぞ",
        "da": "だ", "di": "ぢ", "du": "づ", "de": "で", "do": "ど",
        "ba": "ば", "bi": "び", "bu": "ぶ", "be": "べ", "bo": "ぼ",
        "pa": "ぱ", "pi": "ぴ", "pu": "ぷ", "pe": "ぺ", "po": "ぽ",
        "kya": "きゃ", "kyu": "きゅ", "kyo": "きょ",
        "sha": "しゃ", "shu": "しゅ", "sho": "しょ", "she": "しぇ",
        "sya": "しゃ", "syu": "しゅ", "syo": "しょ",
        "cha": "ちゃ", "chu": "ちゅ", "cho": "ちょ", "che": "ちぇ",
        "cya": "ちゃ", "cyu": "ちゅ", "cyo": "ちょ",
        "tya": "ちゃ", "tyu": "ちゅ", "tyo": "ちょ",
        "nya": "にゃ", "nyu": "にゅ", "nyo": "にょ",
        "hya": "ひゃ", "hyu": "ひゅ", "hyo": "ひょ",
        "mya": "みゃ", "myu": "みゅ", "myo": "みょ",
        "rya": "りゃ", "ryu": "りゅ", "ryo": "りょ",
        "gya": "ぎゃ", "gyu": "ぎゅ", "gyo": "ぎょ",
        "ja": "じゃ", "ju": "じゅ", "jo": "じょ", "je": "じぇ",
        "jya": "じゃ", "jyu": "じゅ", "jyo": "じょ",
        "zya": "じゃ", "zyu": "じゅ", "zyo": "じょ",
        "dya": "ぢゃ", "dyu": "ぢゅ", "dyo": "ぢょ",
        "bya": "びゃ", "byu": "びゅ", "byo": "びょ",
        "pya": "ぴゃ", "pyu": "ぴゅ", "pyo": "ぴょ",
        "fa": "ふぁ", "fi": "ふぃ", "fe": "ふぇ", "fo": "ふぉ",
        "va": "ゔぁ", "vi": "ゔぃ", "vu": "ゔ", "ve": "ゔぇ", "vo": "ゔぉ",
        "thi": "てぃ", "dhi": "でぃ",
        "xa": "ぁ", "xi": "ぃ", "xu": "ぅ", "xe": "ぇ", "xo": "ぉ",
        "la": "ぁ", "li": "ぃ", "lu": "ぅ", "le": "ぇ", "lo": "ぉ",
        "xya": "ゃ", "xyu": "ゅ", "xyo": "ょ", "lya": "ゃ", "lyu": "ゅ", "lyo": "ょ",
        "xtu": "っ", "ltu": "っ", "xtsu": "っ", "ltsu": "っ", "xwa": "ゎ"
    ]
    private static let vowels: Set<Character> = ["a", "i", "u", "e", "o"]

    private static func isLatin(_ c: Character) -> Bool { c.isASCII && c.isLetter }

    /// - Parameter final: when false (live typing), a trailing incomplete
    ///   syllable such as "k" or "n" is left as typed.
    static func toHiragana(_ input: String, final: Bool = false) -> String {
        let chars = Array(input.lowercased())
        var out = ""
        var i = 0
        while i < chars.count {
            let c = chars[i]
            guard isLatin(c) else {
                out.append(c == "-" ? "ー" : c)
                i += 1
                continue
            }
            let next: Character? = i + 1 < chars.count ? chars[i + 1] : nil

            if c == "n" {
                if next == "'" {
                    out.append("ん"); i += 2; continue
                }
                if next == "n" {
                    let after: Character? = i + 2 < chars.count ? chars[i + 2] : nil
                    if let after = after, vowels.contains(after) || after == "y" {
                        out.append("ん"); i += 1; continue
                    }
                    if after == nil && !final {
                        out.append("nn"); i += 2; continue
                    }
                    out.append("ん"); i += 2; continue
                }
                if let next = next, !vowels.contains(next), next != "y" {
                    out.append("ん"); i += 1; continue
                }
                if next == nil {
                    out.append(final ? "ん" : "n"); i += 1; continue
                }
            }

            if let next = next, next == c, !vowels.contains(c) {
                out.append("っ"); i += 1; continue
            }
            if c == "t", next == "c", i + 2 < chars.count, chars[i + 2] == "h" {
                out.append("っ"); i += 1; continue
            }

            var matched = false
            for length in stride(from: 4, through: 1, by: -1) where i + length <= chars.count {
                let key = String(chars[i..<(i + length)])
                if let kana = table[key] {
                    out.append(kana)
                    i += length
                    matched = true
                    break
                }
            }
            if !matched {
                out.append(c)
                i += 1
            }
        }
        return out
    }
}

/// Splits a kun'yomi like "ひと.つ" into its stem and okurigana.
func splitKun(_ reading: String) -> (stem: String, okurigana: String) {
    let parts = reading.split(separator: ".", maxSplits: 1).map { String($0) }
    return (parts.first ?? reading, parts.count > 1 ? parts[1] : "")
}

// MARK: - 4. Memory model

/// Each kanji is learned as up to three separate memories. Readings are
/// tested inside real words (a kanji alone rarely has one "right" reading),
/// and writing unlocks only once recognition is stable — receptive
/// knowledge comes before productive knowledge.
enum Facet: String, Codable, CaseIterable, Identifiable {
    case meaning, reading, writing

    var id: String { rawValue }

    var title: String {
        switch self {
        case .meaning: return "Meaning"
        case .reading: return "Reading"
        case .writing: return "Writing"
        }
    }

    var symbol: String {
        switch self {
        case .meaning: return "eye"
        case .reading: return "keyboard"
        case .writing: return "pencil.tip"
        }
    }

    var question: String {
        switch self {
        case .meaning: return "What does this kanji mean?"
        case .reading: return "How is this word read?"
        case .writing: return "Write the kanji from memory."
        }
    }
}

enum Phase: String, Codable {
    case learning, review, relearning
}

enum Rating: Int, Codable, CaseIterable, Identifiable {
    case again = 1, hard, good, easy

    var id: Int { rawValue }

    var title: String {
        switch self {
        case .again: return "Again"
        case .hard: return "Hard"
        case .good: return "Good"
        case .easy: return "Easy"
        }
    }

    /// Two-button wording: a plain pass/fail is all FSRS needs, and it
    /// removes a decision from every single card.
    var simpleTitle: String {
        switch self {
        case .again: return "Forgot"
        case .good: return "Remembered"
        default: return title
        }
    }

    var tint: Color {
        switch self {
        case .again: return Palette.shu
        case .hard: return Palette.kohaku
        case .good: return Palette.matcha
        case .easy: return Palette.accent
        }
    }
}

struct Card: Codable, Hashable, Identifiable {
    var glyph: String
    var facet: Facet
    var phase: Phase = .learning
    var step: Int = 0
    var stability: Double = 0
    var difficulty: Double = 0
    var due: Date
    var lastReview: Date?
    var reps: Int = 0
    var lapses: Int = 0
    var leech: Bool = false

    var id: String { Card.key(glyph, facet) }

    static func key(_ glyph: String, _ facet: Facet) -> String { glyph + "#" + facet.rawValue }
}

/// FSRS-6 (Free Spaced Repetition Scheduler), the model Anki adopted in 2023.
/// It predicts the probability you can still recall a card and schedules the
/// next review for when that probability falls to your target retention.
/// Parameters are the published FSRS-6 defaults (trained on ~10k users).
struct FSRS {
    var w: [Double] = FSRS.defaultWeights
    var desiredRetention: Double = 0.9
    var maximumInterval: Double = 3650

    static let defaultWeights: [Double] = [
        0.212, 1.2931, 2.3065, 8.2956, 6.4133, 0.8334, 3.0194, 0.001, 1.8722, 0.1666,
        0.796, 1.4835, 0.0614, 0.2629, 1.6483, 0.6014, 1.8729, 0.5425, 0.0912, 0.0658, 0.1542
    ]

    var decay: Double { -w[20] }
    var factor: Double { pow(0.9, 1 / decay) - 1 }

    /// Probability of recall after `elapsedDays` with stability `s`.
    func retrievability(elapsedDays t: Double, stability s: Double) -> Double {
        guard s > 0 else { return 0 }
        return pow(1 + factor * max(t, 0) / s, decay)
    }

    /// Days until recall probability drops to the desired retention.
    func interval(for s: Double) -> Double {
        let raw = s / factor * (pow(desiredRetention, 1 / decay) - 1)
        return min(max(raw.rounded(), 1), maximumInterval)
    }

    /// Reviews per day relative to 90% retention. Shown in Settings so the
    /// cost of a higher target is visible before it's chosen.
    func workloadMultiplier() -> Double {
        let at90 = pow(0.9, 1 / decay) - 1
        let here = pow(desiredRetention, 1 / decay) - 1
        return at90 / here
    }

    func initialStability(_ r: Rating) -> Double { max(w[r.rawValue - 1], 0.1) }

    func initialDifficulty(_ r: Rating) -> Double {
        clampDifficulty(w[4] - exp(w[5] * Double(r.rawValue - 1)) + 1)
    }

    func nextDifficulty(_ d: Double, _ r: Rating) -> Double {
        let delta = -w[6] * (Double(r.rawValue) - 3)
        let damped = d + delta * (10 - d) / 9
        let target = w[4] - exp(w[5] * 3) + 1
        return clampDifficulty(w[7] * target + (1 - w[7]) * damped)
    }

    func recallStability(_ d: Double, _ s: Double, _ r: Double, _ rating: Rating) -> Double {
        let hardPenalty = rating == .hard ? w[15] : 1
        let easyBonus = rating == .easy ? w[16] : 1
        let growth = exp(w[8]) * (11 - d) * pow(s, -w[9]) * (exp((1 - r) * w[10]) - 1)
        return s * (1 + growth * hardPenalty * easyBonus)
    }

    func forgetStability(_ d: Double, _ s: Double, _ r: Double) -> Double {
        let longTerm = w[11] * pow(d, -w[12]) * (pow(s + 1, w[13]) - 1) * exp((1 - r) * w[14])
        let shortTerm = s / exp(w[17] * w[18])
        return max(min(longTerm, shortTerm), 0.01)
    }

    /// Same-day reviews (in-session repeats) use the short-term formula.
    func shortTermStability(_ s: Double, _ rating: Rating) -> Double {
        var increase = exp(w[17] * (Double(rating.rawValue) - 3 + w[18])) * pow(max(s, 0.01), -w[19])
        if rating.rawValue >= 3 { increase = max(increase, 1) }
        return max(s * increase, 0.01)
    }

    private func clampDifficulty(_ d: Double) -> Double { min(max(d, 1), 10) }
}

/// The study day starts at a configurable hour (4 AM by default, like Anki),
/// so a late-night session still counts as "today" and reviews scheduled
/// for a day all arrive together in the morning.
struct StudyClock {
    var dayStartHour: Int
    var calendar = Calendar.current

    func dayStart(_ date: Date) -> Date {
        let shifted = date.addingTimeInterval(-Double(dayStartHour) * 3600)
        let midnight = calendar.startOfDay(for: shifted)
        return calendar.date(byAdding: .hour, value: dayStartHour, to: midnight) ?? midnight
    }

    func isSameDay(_ a: Date, _ b: Date) -> Bool { dayStart(a) == dayStart(b) }

    func date(byAddingDays days: Int, to date: Date) -> Date {
        calendar.date(byAdding: .day, value: days, to: dayStart(date)) ?? date.addingTimeInterval(Double(days) * 86_400)
    }

    func key(_ date: Date) -> String {
        let shifted = date.addingTimeInterval(-Double(dayStartHour) * 3600)
        let c = calendar.dateComponents([.year, .month, .day], from: shifted)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    func daysBetween(_ a: Date, _ b: Date) -> Int {
        calendar.dateComponents([.day], from: dayStart(a), to: dayStart(b)).day ?? 0
    }
}

struct ReviewScheduler {
    var fsrs: FSRS
    var clock: StudyClock

    /// Learning steps: answer once in the lesson quiz, again after ~4 hours
    /// (an early consolidation check), then FSRS takes over.
    func apply(_ rating: Rating, to card: Card, now: Date, fuzz: Bool = true) -> Card {
        var c = card
        if card.reps == 0 || card.lastReview == nil {
            c.stability = fsrs.initialStability(rating)
            c.difficulty = fsrs.initialDifficulty(rating)
        } else {
            let last = card.lastReview ?? now
            if clock.isSameDay(last, now) {
                c.stability = fsrs.shortTermStability(card.stability, rating)
            } else {
                let elapsed = max(now.timeIntervalSince(last) / 86_400, 0)
                let r = fsrs.retrievability(elapsedDays: elapsed, stability: card.stability)
                c.stability = rating == .again
                    ? fsrs.forgetStability(card.difficulty, card.stability, r)
                    : fsrs.recallStability(card.difficulty, card.stability, r, rating)
            }
            c.difficulty = fsrs.nextDifficulty(card.difficulty, rating)
        }
        c.reps += 1
        c.lastReview = now

        switch card.phase {
        case .learning:
            switch rating {
            case .again:
                c.step = 0
                c.due = now.addingTimeInterval(60)
            case .hard:
                c.due = now.addingTimeInterval(card.step == 0 ? 3600 : 4 * 3600)
            case .good:
                if card.step == 0 {
                    c.step = 1
                    c.due = now.addingTimeInterval(4 * 3600)
                } else {
                    graduate(&c, now: now, fuzz: fuzz)
                }
            case .easy:
                graduate(&c, now: now, fuzz: fuzz)
            }
        case .review:
            if rating == .again {
                c.lapses += 1
                c.phase = .relearning
                c.step = 0
                c.due = now.addingTimeInterval(60)
            } else {
                graduate(&c, now: now, fuzz: fuzz)
            }
        case .relearning:
            if rating == .again {
                c.due = now.addingTimeInterval(60)
            } else {
                graduate(&c, now: now, fuzz: fuzz)
            }
        }
        return c
    }

    private func graduate(_ c: inout Card, now: Date, fuzz: Bool) {
        c.phase = .review
        c.step = 0
        var days = fsrs.interval(for: c.stability)
        // A little jitter keeps cards learned together from staying clumped.
        if fuzz && days >= 3 { days = (days * Double.random(in: 0.95...1.05)).rounded() }
        c.due = clock.date(byAddingDays: Int(days), to: now)
    }

    /// The interval each button would give, shown under the button so the
    /// consequence of every choice is visible before it's made.
    func previewLabel(_ rating: Rating, for card: Card, now: Date) -> String {
        let next = apply(rating, to: card, now: now, fuzz: false)
        if next.phase == .review {
            return Format.days(clock.daysBetween(now, next.due))
        }
        let seconds = next.due.timeIntervalSince(now)
        if seconds < 3600 { return "\(max(1, Int(seconds / 60))) min" }
        return "\(Int((seconds / 3600).rounded())) hr"
    }
}

/// How settled a kanji is in memory, from its weakest core facet.
enum Stage: Int, CaseIterable, Identifiable, Comparable {
    case new, learning, familiar, known, mastered

    var id: Int { rawValue }

    static func < (lhs: Stage, rhs: Stage) -> Bool { lhs.rawValue < rhs.rawValue }

    var title: String {
        switch self {
        case .new: return "New"
        case .learning: return "Learning"
        case .familiar: return "Familiar"
        case .known: return "Known"
        case .mastered: return "Mastered"
        }
    }

    var detail: String {
        switch self {
        case .new: return "Not started yet"
        case .learning: return "Still settling in"
        case .familiar: return "Holds for days"
        case .known: return "Holds for weeks"
        case .mastered: return "Holds for months"
        }
    }

    var tint: Color {
        switch self {
        case .new: return Palette.ink3
        case .learning: return Palette.kohaku
        case .familiar: return Palette.asagi
        case .known: return Palette.accent
        case .mastered: return Palette.murasaki
        }
    }

    static func from(_ cards: [Card]) -> Stage {
        guard !cards.isEmpty else { return .new }
        if cards.contains(where: { $0.phase != .review }) { return .learning }
        let weakest = cards.map(\.stability).min() ?? 0
        switch weakest {
        case ..<1: return .learning
        case ..<21: return .familiar
        case ..<90: return .known
        default: return .mastered
        }
    }
}

enum Format {
    static func days(_ d: Int) -> String {
        if d <= 0 { return "today" }
        if d == 1 { return "1 day" }
        if d < 30 { return "\(d) days" }
        if d < 365 { return "\(Int((Double(d) / 30).rounded())) mo" }
        let years = Double(d) / 365
        return years < 10 ? String(format: "%.1f yr", years) : "\(Int(years)) yr"
    }

    static func minutes(_ seconds: Double) -> String {
        let m = Int((seconds / 60).rounded())
        return m < 1 ? "under a minute" : (m == 1 ? "1 min" : "\(m) min")
    }

    /// Rough time estimate for a queue, phrased for a glance.
    static func estimate(seconds: Double) -> String {
        let m = Int((seconds / 60).rounded())
        return m < 1 ? "Under a minute" : "About \(m) min"
    }

    static func percent(_ value: Double) -> String { "\(Int((value * 100).rounded()))%" }

    static func hour(_ h: Int) -> String {
        switch h {
        case 0: return "Midnight"
        case 12: return "Noon"
        case 1..<12: return "\(h) AM"
        default: return "\(h - 12) PM"
        }
    }
}

// MARK: - 5. Store

enum FuriganaMode: String, Codable, CaseIterable, Identifiable {
    case adaptive, always, off

    var id: String { rawValue }

    var title: String {
        switch self {
        case .adaptive: return "New kanji only"
        case .always: return "Always"
        case .off: return "Never"
        }
    }

    var detail: String {
        switch self {
        case .adaptive: return "Readings appear only above kanji you haven't learned yet, and fade as you learn them."
        case .always: return "Readings appear above every kanji."
        case .off: return "No readings. Tap a word to look it up."
        }
    }
}

/// Light, dark, or whatever the system is set to.
enum Appearance: String, Codable, CaseIterable, Identifiable {
    case system, light, dark

    var id: String { rawValue }

    var title: String {
        switch self {
        case .system: return "Automatic"
        case .light: return "Light"
        case .dark: return "Dark"
        }
    }

    var scheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }
}

struct AppSettings: Codable, Equatable {
    var newPerDay = 10
    var batchSize = 5
    var retention = 0.9
    /// Writing cards were removed; kept so older saves still decode.
    var writing = true
    var typeReadings = false
    var autoSpeak = true
    var haptics = true
    var furigana: FuriganaMode = .adaptive
    var face: JPFace = .gothic
    var appearance: Appearance = .system
    var dayStartHour = 4
    var reminder = false
    var reminderHour = 19
    var reminderMinute = 0
    var askedReminder = false
    /// The Japanese voice picked in Settings; empty means the best installed.
    var voiceID = ""
    /// Gesture teaching: the feed teaches one gesture per card for the first
    /// five cards; the hold tip on kanji pages shows until it's used once.
    var coachStep = 0
    var coachTips = false

    init() {}

    enum CodingKeys: String, CodingKey {
        case newPerDay, batchSize, retention, writing, typeReadings, autoSpeak, haptics, furigana, face, appearance
        case dayStartHour, reminder, reminderHour, reminderMinute, askedReminder, voiceID, coachStep, coachTips
    }

    /// Missing keys fall back to defaults, so adding a setting in a future
    /// version never wipes someone's saved preferences.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = AppSettings()
        newPerDay = (try? c.decode(Int.self, forKey: .newPerDay)) ?? d.newPerDay
        batchSize = (try? c.decode(Int.self, forKey: .batchSize)) ?? d.batchSize
        retention = (try? c.decode(Double.self, forKey: .retention)) ?? d.retention
        writing = (try? c.decode(Bool.self, forKey: .writing)) ?? d.writing
        typeReadings = (try? c.decode(Bool.self, forKey: .typeReadings)) ?? d.typeReadings
        autoSpeak = (try? c.decode(Bool.self, forKey: .autoSpeak)) ?? d.autoSpeak
        haptics = (try? c.decode(Bool.self, forKey: .haptics)) ?? d.haptics
        furigana = (try? c.decode(FuriganaMode.self, forKey: .furigana)) ?? d.furigana
        face = (try? c.decode(JPFace.self, forKey: .face)) ?? d.face
        appearance = (try? c.decode(Appearance.self, forKey: .appearance)) ?? d.appearance
        dayStartHour = (try? c.decode(Int.self, forKey: .dayStartHour)) ?? d.dayStartHour
        reminder = (try? c.decode(Bool.self, forKey: .reminder)) ?? d.reminder
        reminderHour = (try? c.decode(Int.self, forKey: .reminderHour)) ?? d.reminderHour
        reminderMinute = (try? c.decode(Int.self, forKey: .reminderMinute)) ?? d.reminderMinute
        askedReminder = (try? c.decode(Bool.self, forKey: .askedReminder)) ?? d.askedReminder
        voiceID = (try? c.decode(String.self, forKey: .voiceID)) ?? d.voiceID
        coachStep = (try? c.decode(Int.self, forKey: .coachStep)) ?? d.coachStep
        coachTips = (try? c.decode(Bool.self, forKey: .coachTips)) ?? d.coachTips
    }
}

struct DayStat: Codable, Hashable {
    var reviews = 0
    var correct = 0
    var learned = 0
    var seconds: Double = 0
}

/// Why an answer went wrong. Asking turns a mistake into something noticed,
/// evaluated and acted on — the noting → evaluation → adjustment cycle of
/// Language Management Theory — instead of a silent red mark.
enum MissReason: String, Codable, CaseIterable, Identifiable {
    case lookalike, reading, meaning, slip

    var id: String { rawValue }

    var title: String {
        switch self {
        case .lookalike: return "Look-alike"
        case .reading: return "Reading"
        case .meaning: return "Meaning"
        case .slip: return "Slip"
        }
    }

    var longTitle: String {
        switch self {
        case .lookalike: return "Mixed it up with a look-alike"
        case .reading: return "Forgot the reading"
        case .meaning: return "Forgot the meaning"
        case .slip: return "Just a slip"
        }
    }

    var symbol: String {
        switch self {
        case .lookalike: return "square.on.square"
        case .reading: return "speaker.wave.2"
        case .meaning: return "text.book.closed"
        case .slip: return "hand.tap"
        }
    }

    var advice: String {
        switch self {
        case .lookalike: return "Open the kanji and compare its look-alikes side by side. Contrast is what keeps similar shapes apart in memory."
        case .reading: return "Say each word aloud as you review it. Sound and spelling bind together through your own voice."
        case .meaning: return "Rewrite the memory hook in your own words. Cues you create yourself are recalled better than ones you're given."
        case .slip: return "Slips happen when answering fast. Pause for a beat before you commit."
        }
    }
}

struct LogEntry: Codable, Hashable {
    var date: Date
    var card: String
    var rating: Int
    var ms: Int
    var miss: MissReason?
}

struct SaveFile: Codable {
    var version = 1
    var cards: [String: Card] = [:]
    var settings = AppSettings()
    var days: [String: DayStat] = [:]
    var log: [LogEntry] = []
    var notes: [String: String] = [:]
    var priority: [String] = []
    var readPassages: [String] = []
    var onboarded = false
    var packs: [ContentPack] = []
    var saved: [String] = []
    var bestCombo = 0
    /// How much each kind of reel is wanted, learned from what is lingered
    /// on and what is flicked past (1 = neutral, 0.5…1.8).
    var taste: [String: Double] = [:]
    /// Moments already shown, so none of them repeats.
    var moments: [String] = []
    /// The study day the feed last greeted you on.
    var greetedDay = ""

    init() {}

    enum CodingKeys: String, CodingKey {
        case version, cards, settings, days, log, notes, priority, readPassages, onboarded, packs
        case saved, bestCombo, taste, moments, greetedDay
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        version = try c.decode(Int.self, forKey: .version)
        cards = (try? c.decode([String: Card].self, forKey: .cards)) ?? [:]
        settings = (try? c.decode(AppSettings.self, forKey: .settings)) ?? AppSettings()
        days = (try? c.decode([String: DayStat].self, forKey: .days)) ?? [:]
        log = (try? c.decode([LogEntry].self, forKey: .log)) ?? []
        notes = (try? c.decode([String: String].self, forKey: .notes)) ?? [:]
        priority = (try? c.decode([String].self, forKey: .priority)) ?? []
        readPassages = (try? c.decode([String].self, forKey: .readPassages)) ?? []
        onboarded = (try? c.decode(Bool.self, forKey: .onboarded)) ?? false
        packs = (try? c.decode([ContentPack].self, forKey: .packs)) ?? []
        saved = (try? c.decode([String].self, forKey: .saved)) ?? []
        bestCombo = (try? c.decode(Int.self, forKey: .bestCombo)) ?? 0
        taste = (try? c.decode([String: Double].self, forKey: .taste)) ?? [:]
        moments = (try? c.decode([String].self, forKey: .moments)) ?? []
        greetedDay = (try? c.decode(String.self, forKey: .greetedDay)) ?? ""
    }
}

struct ForecastDay: Identifiable {
    var id: Int { offset }
    var offset: Int
    var label: String
    var count: Int
}

struct HeatCell: Identifiable {
    var id: Int
    var count: Int
    var isFuture: Bool
}

enum ImportedFile {
    case pack(ContentPack)
    case backup(SaveFile)
}

final class Store: ObservableObject {
    @Published var data: SaveFile {
        didSet { scheduleSave() }
    }
    @Published private(set) var library: ContentLibrary

    static let leechThreshold = 6
    static let backlogThreshold = 100
    static let catchUpBatch = 50

    private let fileURL: URL
    private var pendingSave: DispatchWorkItem?

    init() {
        if Showcase.isOn {
            // A simulator asked for a screen to look at: sample progress in
            // a scratch file, so a real save is never read or written.
            let pack = BuiltIn.pack
            fileURL = FileManager.default.temporaryDirectory.appendingPathComponent("sumi-showcase.json")
            data = Showcase.sample(kanji: pack.kanji)
            library = ContentLibrary(packs: [pack])
            return
        }
        let directory = (try? FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                                      appropriateFor: nil, create: true))
            ?? FileManager.default.temporaryDirectory
        let url = directory.appendingPathComponent("sumi-progress.json")
        var loaded = SaveFile()
        if let raw = try? Data(contentsOf: url) {
            if let decoded = try? JSONDecoder().decode(SaveFile.self, from: raw) {
                loaded = decoded
            } else {
                // Never overwrite progress we couldn't read: keep a copy aside.
                let stamp = Int(Date().timeIntervalSince1970)
                try? raw.write(to: directory.appendingPathComponent("sumi-progress-unreadable-\(stamp).json"))
            }
        }
        fileURL = url
        data = loaded
        library = ContentLibrary(packs: [BuiltIn.pack] + loaded.packs)
    }

    // MARK: Persistence

    private func scheduleSave() {
        pendingSave?.cancel()
        let snapshot = data
        let url = fileURL
        let work = DispatchWorkItem {
            if let raw = try? JSONEncoder().encode(snapshot) {
                try? raw.write(to: url, options: .atomic)
            }
        }
        pendingSave = work
        DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + 0.5, execute: work)
    }

    func saveNow() {
        pendingSave?.cancel()
        if let raw = try? JSONEncoder().encode(data) {
            try? raw.write(to: fileURL, options: .atomic)
        }
    }

    // MARK: Derived state

    var settings: AppSettings { data.settings }
    var clock: StudyClock { StudyClock(dayStartHour: data.settings.dayStartHour) }
    var fsrs: FSRS { FSRS(desiredRetention: data.settings.retention) }
    var scheduler: ReviewScheduler { ReviewScheduler(fsrs: fsrs, clock: clock) }
    var todayKey: String { clock.key(Date()) }
    var today: DayStat { data.days[todayKey] ?? DayStat() }

    func card(_ glyph: String, _ facet: Facet) -> Card? { data.cards[Card.key(glyph, facet)] }

    func stage(of glyph: String) -> Stage {
        Stage.from([Facet.meaning, .reading].compactMap { card(glyph, $0) })
    }

    func isStarted(_ glyph: String) -> Bool { card(glyph, .meaning) != nil }

    /// "Known enough to read without help" — drives adaptive furigana.
    func isKnown(_ glyph: String) -> Bool { stage(of: glyph) >= .familiar }

    func dueCards(at now: Date = Date()) -> [Card] {
        data.cards.values.filter { card in
            card.due <= now
                && library.byGlyph[card.glyph] != nil
                && card.facet != .writing
        }
    }

    var dueCount: Int { dueCards().count }

    var isBacklogged: Bool { dueCount > Store.backlogThreshold }

    var nextDue: Date? {
        let now = Date()
        return data.cards.values
            .filter { $0.due > now && $0.facet != .writing }
            .map(\.due)
            .min()
    }

    var lessonsLeftToday: Int { max(0, data.settings.newPerDay - today.learned) }

    /// Unstarted kanji in study order: anything the learner asked for first,
    /// then by level, with each kanji's parts taught before the kanji that
    /// contain them (休 after 木, 男 after 田).
    var lessonQueue: [Kanji] {
        let pending = library.kanji.filter { !isStarted($0.glyph) }
        let pendingSet = Set(pending.map(\.glyph))
        let first = data.priority.filter { pendingSet.contains($0) }.compactMap { library.byGlyph[$0] }
        let firstSet = Set(first.map(\.glyph))
        let rest = pending.enumerated()
            .filter { !firstSet.contains($0.element.glyph) }
            .sorted { a, b in
                a.element.level == b.element.level ? a.offset < b.offset : a.element.level < b.element.level
            }
            .map { $0.element }
        return first + Store.partsFirst(rest)
    }

    static func partsFirst(_ list: [Kanji]) -> [Kanji] {
        var index: [String: Kanji] = [:]
        for k in list where index[k.glyph] == nil { index[k.glyph] = k }
        var placed = Set<String>()
        var result: [Kanji] = []
        func place(_ k: Kanji, depth: Int) {
            guard !placed.contains(k.glyph) else { return }
            if depth < 4 {
                for part in k.parts where part.glyph != k.glyph {
                    if let dependency = index[part.glyph] { place(dependency, depth: depth + 1) }
                }
            }
            if !placed.contains(k.glyph) {
                placed.insert(k.glyph)
                result.append(k)
            }
        }
        for k in list { place(k, depth: 0) }
        return result
    }

    var leeches: [Kanji] {
        let glyphs = Set(data.cards.values.filter(\.leech).map(\.glyph))
        return library.kanji.filter { glyphs.contains($0.glyph) }
    }

    func note(for glyph: String) -> String { data.notes[glyph] ?? "" }

    // MARK: Recording answers

    @discardableResult
    func record(_ rating: Rating, glyph: String, facet: Facet, ms: Int, miss: MissReason?, now: Date = Date()) -> Card {
        let key = Card.key(glyph, facet)
        let existing = data.cards[key]
        let base = existing ?? Card(glyph: glyph, facet: facet, due: now)
        var updated = scheduler.apply(rating, to: base, now: now)
        if rating == .again && updated.lapses >= Store.leechThreshold { updated.leech = true }
        if rating != .again && updated.leech && updated.phase == .review && updated.stability >= 21 { updated.leech = false }

        var d = data
        d.cards[key] = updated
        let dayKey = clock.key(now)
        var stat = d.days[dayKey] ?? DayStat()
        stat.reviews += 1
        if rating != .again { stat.correct += 1 }
        stat.seconds += min(Double(ms) / 1000, 60)
        if existing == nil && facet == .meaning { stat.learned += 1 }
        d.days[dayKey] = stat
        d.log.append(LogEntry(date: now, card: key, rating: rating.rawValue, ms: ms, miss: miss))
        if d.log.count > 6000 { d.log.removeFirst(d.log.count - 6000) }
        d.priority.removeAll { $0 == glyph }
        data = d
        return updated
    }

    /// Lets someone skip what they already know. Items get a generous
    /// starting memory and are spread over the next few weeks, so anything
    /// that isn't really known surfaces quickly and returns to normal study.
    func markKnown(_ glyphs: [String]) {
        let now = Date()
        var d = data
        for glyph in glyphs {
            guard let kanji = library.byGlyph[glyph] else { continue }
            for facet in [Facet.meaning, .reading] {
                if facet == .reading && kanji.words.isEmpty { continue }
                var c = Card(glyph: glyph, facet: facet, due: now)
                c.phase = .review
                c.stability = 30
                c.difficulty = 3
                c.reps = 1
                c.lastReview = now
                c.due = clock.date(byAddingDays: Int.random(in: 3...28), to: now)
                d.cards[c.id] = c
            }
            d.priority.removeAll { $0 == glyph }
        }
        data = d
    }

    func resetProgress(for glyph: String) {
        var d = data
        for facet in Facet.allCases { d.cards[Card.key(glyph, facet)] = nil }
        data = d
    }

    func prioritize(_ glyph: String) {
        var d = data
        d.priority.removeAll { $0 == glyph }
        d.priority.insert(glyph, at: 0)
        data = d
    }

    func setNote(_ text: String, for glyph: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        data.notes[glyph] = trimmed.isEmpty ? nil : trimmed
    }

    func markRead(_ passageID: String) {
        guard !data.readPassages.contains(passageID) else { return }
        data.readPassages.append(passageID)
    }

    func resetAllProgress() {
        var fresh = SaveFile()
        fresh.settings = data.settings
        fresh.packs = data.packs
        fresh.onboarded = true
        data = fresh
    }

    // MARK: What the feed needs to know

    /// New kanji still to come today: the day's pace, as long as there is
    /// something left to learn.
    var lessonsAvailableToday: Int {
        let left = lessonsLeftToday
        guard left > 0 else { return 0 }
        var unstarted = 0
        for k in library.kanji where !isStarted(k.glyph) {
            unstarted += 1
            if unstarted >= left { break }
        }
        return unstarted
    }

    /// Today's ink: the share of what's asked of you today that's done.
    /// Full when nothing is waiting — including once there is nothing left
    /// to learn at all.
    var todayProgress: Double {
        let done = today.reviews
        let remaining = dueCount + lessonsAvailableToday * 2
        guard done + remaining > 0 else { return 1 }
        return Double(done) / Double(done + remaining)
    }

    /// How likely a kanji is to be recalled right now: the weaker of its
    /// meaning and its reading. 1 for a kanji not started yet.
    func recall(of glyph: String, at now: Date = Date()) -> Double {
        let model = fsrs
        var weakest = 1.0
        for facet in [Facet.meaning, Facet.reading] {
            guard let c = card(glyph, facet), let last = c.lastReview else { continue }
            let r = model.retrievability(elapsedDays: now.timeIntervalSince(last) / 86_400, stability: c.stability)
            weakest = min(weakest, r)
        }
        return weakest
    }

    /// Kanji already met, in study order.
    var seenKanji: [Kanji] { library.kanji.filter { isStarted($0.glyph) } }

    /// "Seen today", "Last seen 3 days ago" — a reel's quiet reason.
    func seenLine(for glyph: String) -> String {
        let dates = [Facet.meaning, Facet.reading].compactMap { card(glyph, $0)?.lastReview }
        guard let last = dates.max() else { return "Coming up" }
        let days = clock.daysBetween(last, Date())
        if days <= 0 { return "Seen today" }
        if days == 1 { return "Last seen yesterday" }
        return "Last seen \(days) days ago"
    }

    /// How much a kind of reel is wanted (see `SaveFile.taste`).
    func taste(_ key: String) -> Double { data.taste[key] ?? 1 }

    /// Leans the feed a little toward a kind of reel, or away from it.
    func nudgeTaste(_ key: String, by factor: Double) {
        let now = taste(key)
        let next = min(max(now * factor, 0.5), 1.8)
        guard abs(next - now) > 0.001 else { return }
        data.taste[key] = next
    }

    func hasMoment(_ key: String) -> Bool { data.moments.contains(key) }

    func markMoment(_ key: String) {
        guard !data.moments.contains(key) else { return }
        var list = data.moments
        list.append(key)
        if list.count > 400 { list.removeFirst(list.count - 400) }
        data.moments = list
    }

    /// Kanji held well enough to read without help.
    var knownCount: Int { library.kanji.filter { isKnown($0.glyph) }.count }

    // MARK: Statistics

    func stageCounts(level: JLPTLevel? = nil) -> [Stage: Int] {
        var counts: [Stage: Int] = [:]
        for k in library.kanjiList(for: level) {
            counts[stage(of: k.glyph), default: 0] += 1
        }
        return counts
    }

    func accuracy(days: Int) -> Double? {
        let now = Date()
        var reviews = 0
        var correct = 0
        for offset in 0..<days {
            let date = Calendar.current.date(byAdding: .day, value: -offset, to: now) ?? now
            if let stat = data.days[clock.key(date)] {
                reviews += stat.reviews
                correct += stat.correct
            }
        }
        return reviews == 0 ? nil : Double(correct) / Double(reviews)
    }

    func reviews(days: Int) -> Int {
        let now = Date()
        return (0..<days).reduce(0) { total, offset in
            let date = Calendar.current.date(byAdding: .day, value: -offset, to: now) ?? now
            return total + (data.days[clock.key(date)]?.reviews ?? 0)
        }
    }

    func forecast(days: Int = 7) -> [ForecastDay] {
        let now = Date()
        let start = clock.dayStart(now)
        let cards = data.cards.values.filter { $0.facet != .writing }
        let formatter = DateFormatter()
        formatter.setLocalizedDateFormatFromTemplate("EEE")
        return (0..<days).map { offset in
            let dayStart = clock.date(byAddingDays: offset, to: start)
            let dayEnd = clock.date(byAddingDays: offset + 1, to: start)
            let count = cards.filter { card in
                offset == 0 ? card.due < dayEnd : (card.due >= dayStart && card.due < dayEnd)
            }.count
            let label = offset == 0 ? "Today" : formatter.string(from: dayStart)
            return ForecastDay(offset: offset, label: label, count: count)
        }
    }

    /// Weeks as columns, Monday-first rows.
    func heatmap(weeks: Int) -> [[HeatCell]] {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date().addingTimeInterval(-Double(data.settings.dayStartHour) * 3600))
        let weekday = (calendar.component(.weekday, from: today) + 5) % 7
        let thisWeek = calendar.date(byAdding: .day, value: -weekday, to: today) ?? today
        var columns: [[HeatCell]] = []
        for w in 0..<weeks {
            let weekStart = calendar.date(byAdding: .day, value: -7 * (weeks - 1 - w), to: thisWeek) ?? thisWeek
            var column: [HeatCell] = []
            for d in 0..<7 {
                let date = calendar.date(byAdding: .day, value: d, to: weekStart) ?? weekStart
                let future = date > today
                let key = String(format: "%04d-%02d-%02d",
                                 calendar.component(.year, from: date),
                                 calendar.component(.month, from: date),
                                 calendar.component(.day, from: date))
                column.append(HeatCell(id: w * 7 + d, count: future ? 0 : (data.days[key]?.reviews ?? 0), isFuture: future))
            }
            columns.append(column)
        }
        return columns
    }

    /// Monday-to-Sunday flags for the current week.
    var weekRhythm: [Bool] {
        heatmap(weeks: 1).first?.map { $0.count > 0 } ?? Array(repeating: false, count: 7)
    }

    var missTally: [(reason: MissReason, count: Int)] {
        var counts: [MissReason: Int] = [:]
        for entry in data.log.suffix(1500) {
            if let miss = entry.miss { counts[miss, default: 0] += 1 }
        }
        return MissReason.allCases
            .map { (reason: $0, count: counts[$0] ?? 0) }
            .filter { $0.count > 0 }
            .sorted { $0.count > $1.count }
    }

    func coverage(of passage: Passage) -> Double {
        let glyphs = passage.lines.flatMap { Ruby.plain($0.jp).filter { $0.isKanji } }
        guard !glyphs.isEmpty else { return 1 }
        let known = glyphs.filter { isKnown(String($0)) }.count
        return Double(known) / Double(glyphs.count)
    }

    /// The unread passage closest to "almost all familiar" — comprehensible
    /// input with a little left to stretch for.
    var suggestedPassage: Passage? {
        let unread = library.passages.filter { !data.readPassages.contains($0.id) }
        return unread.max { coverage(of: $0) < coverage(of: $1) }
    }

    // MARK: Import and export

    func exportData() -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return (try? encoder.encode(data)) ?? Data()
    }

    func inspect(_ raw: Data) throws -> ImportedFile {
        if let pack = try? JSONDecoder().decode(ContentPack.self, from: raw), !pack.kanji.isEmpty || !(pack.passages ?? []).isEmpty {
            return .pack(pack)
        }
        let backup = try JSONDecoder().decode(SaveFile.self, from: raw)
        return .backup(backup)
    }

    func install(_ pack: ContentPack) {
        var d = data
        d.packs.removeAll { $0.name == pack.name }
        d.packs.append(pack)
        data = d
        rebuildLibrary()
    }

    func removePack(named name: String) {
        data.packs.removeAll { $0.name == name }
        rebuildLibrary()
    }

    func restore(_ backup: SaveFile) {
        var restored = backup
        restored.onboarded = true
        data = restored
        rebuildLibrary()
    }

    private func rebuildLibrary() {
        library = ContentLibrary(packs: [BuiltIn.pack] + data.packs)
    }
}

struct BackupDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }
    var data: Data

    init(data: Data) { self.data = data }

    init(configuration: ReadConfiguration) throws {
        data = configuration.file.regularFileContents ?? Data()
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

// MARK: - 6. Sessions

/// One reel of a feed.
struct StudyItem: Identifiable, Hashable {
    enum Kind: Hashable {
        /// Recall a kanji's meaning or a word's reading (Remember).
        case card
        /// A sentence that puts a kanji to work (Say it).
        case context
        /// A kanji met for the first time (Meet).
        case teach
        /// Tap one of three (Quick pick).
        case pick
        /// Its parts first, the kanji a beat later (Guess).
        case guess
        /// A word, spoken (Say it).
        case word
        /// One line of a text — a part of a mini-series (Story).
        case story
        /// Something worth stopping for (Moments).
        case moment
    }

    let id = UUID()
    let glyph: String
    let facet: Facet
    let wordIndex: Int
    var kind: Kind = .card
    /// A first retrieval of a new kanji, soon after it was met.
    var check = false
    /// Whether an answer here goes into the schedule. Everything the feed
    /// offers beyond the day's work is ungraded, so scrolling longer can
    /// only ever add exposure.
    var graded = true
    var pick: Pick? = nil
    var passageID: String? = nil
    var line = 0
    var moment: Moment? = nil
    /// One quiet line under the reel: why it is here.
    var reason = ""

    /// What the feed learns your taste by.
    var tasteKey: String {
        switch kind {
        case .card: return graded ? "remember" : "practice"
        case .context: return "sentence"
        case .teach: return "meet"
        case .pick: return "pick." + (pick?.style.key ?? "meaning")
        case .guess: return "guess"
        case .word: return "word"
        case .story: return "story"
        case .moment: return "moment"
        }
    }
}

/// A question whose answers are on the reel: tap one.
struct Pick: Hashable {
    enum Style: Hashable {
        /// A kanji: which meaning?
        case meaning
        /// A meaning: which kanji?
        case kanji
        /// A word, heard: which one?
        case sound
        /// Look-alikes: which one means this?
        case lookalike
        /// A text's own question.
        case story

        var key: String {
            switch self {
            case .meaning: return "meaning"
            case .kanji: return "kanji"
            case .sound: return "sound"
            case .lookalike: return "lookalike"
            case .story: return "story"
            }
        }
    }

    var style: Style
    var prompt: String
    /// What sits large above the answers: a kanji, a meaning — nothing
    /// when the question is heard.
    var subject: String
    var options: [String]
    var answer: Int
    /// Kana said aloud, for a question that is heard.
    var spoken = ""
    /// Shown once answered: a tip, an explanation.
    var note = ""
}

/// The rare reels: things worth stopping for.
enum Moment: Hashable {
    /// The day's reviews and new kanji are all done.
    case dayDone
    /// A new best run of first-try answers.
    case best(Int)
    /// A round number of kanji now held for days.
    case known(Int)
    /// A text that can now mostly be read: its id, and how much (percent).
    case canRead(String, Int)

    /// Remembered once shown, so a moment never repeats.
    func key(day: String) -> String {
        switch self {
        case .dayDone: return "done-" + day
        case .best(let n): return "best-\(n)"
        case .known(let n): return "known-\(n)"
        case .canRead(let id, let percent): return "read-\(id)-\(percent)"
        }
    }
}

/// Which feed is showing: everything, or only what you've saved — as
/// short-video apps have For You and Following.
enum FeedScope: String, Hashable {
    case forYou, saved
}

enum SessionMode: Hashable {
    case review, lesson, practice, feed
}

struct SessionLaunch: Identifiable, Hashable {
    let id = UUID()
    var mode: SessionMode
    var items: [StudyItem]
    var lessonGlyphs: [String] = []
    /// Kanji with an example sentence. Reviews show the sentence right after
    /// a miss, and now and then after a run of successes.
    var contextGlyphs: Set<String> = []
}

struct SessionResult {
    var answered = 0
    var firstTry = 0
    var bestCombo = 0
    var missed: [String] = []
    /// Kanji forgotten at some point before, remembered first time today —
    /// the best news a session can hold, kept for its end (peak–end).
    var recovered: [String] = []
    var started = Date()
}

/// One vertical feed for everything: the endless home feed, or a finite
/// run of reels — a kanji's Watch, or an older lesson or review. Every
/// move can be taken back with a swipe down.
///
/// The order inside follows what's known about memory:
///   · retrieval, not re-reading — every card asks before it tells
///   · expanding retrieval — a new kanji is recalled soon after it's shown,
///     then again a little later, other reels in between (interleaving)
///   · a miss comes back a few reels later, while the correction is fresh,
///     preceded by the kanji in a sentence (elaborative feedback)
///   · the same kanji never appears twice in a row
final class SessionModel: ObservableObject {
    let mode: SessionMode
    @Published private(set) var queue: [StudyItem]
    @Published private(set) var completed = 0
    @Published private(set) var total: Int
    @Published private(set) var result = SessionResult()
    @Published private(set) var canUndo = false
    @Published private(set) var combo = 0

    private var contextGlyphs: Set<String>
    private var contextShown = Set<String>()
    private var sinceContext = 0
    private var failed = Set<String>()
    private var history: [Snapshot] = []
    /// What the home feed shows next; nil for a finite run.
    private var planner: FeedPlanner? = nil
    /// The best run before this feed began, so beating it is noticed once.
    private var bestBefore: Int? = nil
    private var bestNoticed = false

    private struct Snapshot {
        var save: SaveFile
        var queue: [StudyItem]
        var completed: Int
        var total: Int
        var result: SessionResult
        var failed: Set<String>
        var combo: Int
        var contextShown: Set<String>
        var sinceContext: Int
        var planner: FeedPlanner?
    }

    init(mode: SessionMode, items: [StudyItem], contextGlyphs: Set<String> = []) {
        self.mode = mode
        self.contextGlyphs = contextGlyphs
        let teach = items.filter { $0.kind == .teach }
        let cards = items.filter { $0.kind == .card }
        if mode == .lesson && !teach.isEmpty {
            self.queue = SessionModel.lessonWeave(teach: teach, cards: cards)
        } else if items.contains(where: { $0.kind != .card }) {
            // Already arranged, reel by reel (a kanji's Watch).
            self.queue = items
        } else {
            self.queue = SessionModel.interleave(cards)
        }
        self.total = items.filter { SessionModel.counts($0) }.count
    }

    /// The endless feed. It starts empty and keeps itself a few reels
    /// ahead (`refill`).
    init(feed scope: FeedScope) {
        self.mode = .feed
        self.contextGlyphs = []
        self.queue = []
        self.total = 0
        let clock: Double = max(Date().timeIntervalSince1970 * 1000, 1)
        let seed: UInt64 = Showcase.isOn ? 0x5EED_F00D : UInt64(clock)
        self.planner = FeedPlanner(scope: scope, seed: seed)
    }

    var scope: FeedScope? { planner?.scope }
    var current: StudyItem? { queue.first }
    var upcoming: StudyItem? { queue.count > 1 ? queue[1] : nil }
    var afterNext: StudyItem? { queue.count > 2 ? queue[2] : nil }
    var fourth: StudyItem? { queue.count > 3 ? queue[3] : nil }
    /// The page "back" would restore — the one on screen before the last move.
    var previousItem: StudyItem? { history.last?.queue.first }
    /// The home feed never finishes; a finite run does when it's empty.
    var isFinished: Bool { queue.isEmpty && mode != .feed }
    var progress: Double { total == 0 ? 1 : Double(completed) / Double(total) }

    /// What a progress line counts: everything but the pages in between.
    private static func counts(_ item: StudyItem) -> Bool {
        item.kind != .context && item.kind != .moment
    }

    private static func key(_ item: StudyItem) -> String { item.glyph + "#" + item.facet.rawValue }

    private func remember(_ store: Store) {
        history.append(Snapshot(save: store.data, queue: queue, completed: completed, total: total,
                                result: result, failed: failed, combo: combo,
                                contextShown: contextShown, sinceContext: sinceContext, planner: planner))
        let limit: Int = mode == .feed ? 30 : 60
        if history.count > limit { history.removeFirst(history.count - limit) }
        canUndo = true
    }

    /// Keeps the feed five reels ahead of you.
    func refill(store: Store) {
        guard mode == .feed, var plan = planner else { return }
        if contextGlyphs.isEmpty {
            contextGlyphs = Set(store.library.kanji.filter { !$0.sentence.isEmpty }.map(\.glyph))
        }
        if bestBefore == nil { bestBefore = store.data.bestCombo }
        var next = queue
        var added = 0
        while next.count < 5 && added < 8 {
            guard let item = plan.next(store: store, queued: next) else { break }
            next.append(item)
            added += 1
        }
        planner = plan
        if added > 0 { queue = next }
    }

    /// Records an answer to a card or a pick. Graded answers go into the
    /// schedule; a miss comes back a few reels later, so it's retrieved
    /// again while the correction is fresh.
    func commit(_ rating: Rating, ms: Int, miss: MissReason?, store: Store) {
        guard let item = queue.first, item.kind == .card || item.kind == .pick else { return }
        remember(store)
        let before = store.card(item.glyph, item.facet)
        let graded: Bool = item.graded && mode != .practice
        if graded {
            store.record(rating, glyph: item.glyph, facet: item.facet, ms: ms, miss: miss)
        }
        var next = Array(queue.dropFirst())
        var r = result
        r.answered += 1
        let key = SessionModel.key(item)
        if rating == .again {
            failed.insert(key)
            if !item.glyph.isEmpty && !r.missed.contains(item.glyph) { r.missed.append(item.glyph) }
            combo = 0
            if item.kind == .card || item.graded {
                // The sentence first — the kanji at work, while the miss is
                // fresh — then the same question again a few reels later.
                if graded, let context = contextPage(for: item) { next.insert(context, at: 0) }
                let reason: String = item.graded ? "Missed a moment ago — once more" : item.reason
                let again = StudyItem(glyph: item.glyph, facet: item.facet, wordIndex: item.wordIndex,
                                      kind: item.kind, check: item.check, graded: item.graded, pick: item.pick,
                                      passageID: item.passageID, line: item.line, moment: item.moment,
                                      reason: reason)
                let position = min(next.count, Int.random(in: 3...6))
                next.insert(again, at: position)
            }
        } else {
            if !failed.contains(key) {
                r.firstTry += 1
                combo += 1
                r.bestCombo = max(r.bestCombo, combo)
                if graded && (before?.lapses ?? 0) > 0 && !r.recovered.contains(item.glyph) {
                    r.recovered.append(item.glyph)
                }
                sinceContext += 1
                // Now and then, a sentence for a kanji just recalled —
                // variety for attention, context for meaning.
                if mode == .review && sinceContext >= 10, let context = contextPage(for: item) {
                    next.insert(context, at: 0)
                }
            }
            completed += 1
        }
        result = r
        queue = next
        if store.data.bestCombo < r.bestCombo { store.data.bestCombo = r.bestCombo }
        if mode == .feed {
            noticeBest()
            noticeDayDone(store: store)
            refill(store: store)
        }
    }

    /// An ungraded sentence page for a kanji, once per session. Lessons
    /// already show the sentence on the kanji's own page.
    private func contextPage(for item: StudyItem) -> StudyItem? {
        guard mode == .review || mode == .feed, contextGlyphs.contains(item.glyph),
              !contextShown.contains(item.glyph) else {
            return nil
        }
        contextShown.insert(item.glyph)
        sinceContext = 0
        var page = StudyItem(glyph: item.glyph, facet: item.facet, wordIndex: item.wordIndex, kind: .context)
        if mode == .feed {
            page.graded = false
            page.reason = "The kanji you just missed, at work"
        }
        return page
    }

    /// Beating your best run (of five or more) is a moment, once per feed.
    private func noticeBest() {
        guard !bestNoticed, let before = bestBefore, before >= 5, combo > before else { return }
        bestNoticed = true
        var item = StudyItem(glyph: "", facet: .meaning, wordIndex: 0, kind: .moment, graded: false,
                             moment: .best(combo))
        item.reason = "Your best run yet"
        queue.insert(item, at: min(1, queue.count))
    }

    /// Once nothing graded is left today, the next reel says so — the day's
    /// one celebration. Everything after it is extra.
    private func noticeDayDone(store: Store) {
        guard planner?.scope == .forYou, store.today.reviews > 0 else { return }
        let key = Moment.dayDone.key(day: store.todayKey)
        guard !store.hasMoment(key), store.dueCount == 0, store.lessonsAvailableToday == 0 else { return }
        let waiting = queue.contains { $0.graded && ($0.kind == .card || $0.kind == .pick || $0.kind == .teach) }
        guard !waiting, !(planner?.hasScheduled ?? false) else { return }
        store.markMoment(key)
        var item = StudyItem(glyph: "", facet: .meaning, wordIndex: 0, kind: .moment, graded: false,
                             moment: .dayDone)
        item.reason = "Today's reviews and new kanji"
        // After the reel already waiting beneath, so nothing swaps under
        // the finger that just turned the page.
        queue.insert(item, at: min(1, queue.count))
    }

    /// Moves past a reel that asks nothing — a new kanji's page, a word, a
    /// sentence, a guess, a line of a story, a moment — or a pick left
    /// unanswered.
    func advancePage(store: Store) {
        guard let item = queue.first, item.kind != .card else { return }
        remember(store)
        var next = queue
        next.removeFirst()
        if SessionModel.counts(item) { completed += 1 }
        queue = next
        if mode == .feed { refill(store: store) }
    }

    /// "I already know this one" on a new kanji: it's marked known and its
    /// checks disappear, including those not yet in the feed.
    func skipKnown(_ glyph: String, store: Store) {
        remember(store)
        store.markKnown([glyph])
        let before = queue.count
        queue.removeAll { $0.glyph == glyph }
        planner?.forget(glyph)
        total = max(total - (before - queue.count), completed)
        if mode == .feed { refill(store: store) }
    }

    /// Brings back the previous page exactly as it was. Only progress goes
    /// back — answers, the day's tally, the log — never a setting or a save
    /// made elsewhere in the meantime.
    @discardableResult
    func undo(store: Store) -> Bool {
        guard let last = history.popLast() else { return false }
        if mode != .practice { store.restoreProgress(last.save) }
        queue = last.queue
        completed = last.completed
        total = last.total
        result = last.result
        failed = last.failed
        combo = last.combo
        contextShown = last.contextShown
        sinceContext = last.sinceContext
        planner = last.planner
        canUndo = !history.isEmpty
        return true
    }

    /// A reel that can't be shown (its content is missing) is passed over.
    func skipCurrent(store: Store) {
        guard !queue.isEmpty else { return }
        queue.removeFirst()
        total = max(completed + queue.filter { SessionModel.counts($0) }.count, completed)
        if mode == .feed { refill(store: store) }
    }

    /// Mixes facets so the same kanji never appears twice in a row
    /// (interleaving beats blocked practice for discrimination).
    static func interleave(_ items: [StudyItem]) -> [StudyItem] {
        var pool = items
        var out: [StudyItem] = []
        while !pool.isEmpty {
            let previous = out.last?.glyph
            if let index = pool.firstIndex(where: { $0.glyph != previous }) {
                out.append(pool.remove(at: index))
            } else {
                out.append(pool.removeFirst())
            }
        }
        return out
    }

    /// A lesson as expanding retrieval. Each new kanji is recalled one page
    /// after it's shown, then again a little later, with other kanji in
    /// between; whatever is left is drained in rotation at the end.
    ///
    ///   New 日 · New 月 · Check 日 (meaning) · New 火 · Check 月 (meaning) ·
    ///   Check 日 (reading) · New 水 · Check 火 · Check 月 (reading) …
    static func lessonWeave(teach: [StudyItem], cards: [StudyItem]) -> [StudyItem] {
        var lanes: [[StudyItem]] = teach.map { page in cards.filter { $0.glyph == page.glyph } }
        var out: [StudyItem] = []
        func take(_ lane: Int) {
            guard lanes.indices.contains(lane), !lanes[lane].isEmpty else { return }
            out.append(lanes[lane].removeFirst())
        }
        for (index, page) in teach.enumerated() {
            out.append(page)
            take(index - 1)
            take(index - 2)
        }
        while lanes.contains(where: { !$0.isEmpty }) {
            for lane in lanes.indices { take(lane) }
        }
        let taught = Set(teach.map(\.glyph))
        out += cards.filter { !taught.contains($0.glyph) }
        return out
    }
}

// MARK: The feed's planner

/// Decides what the feed shows next, one reel at a time, a few reels
/// ahead of you.
///
///   · Work first. Due reviews, most at risk first, two or three at a time
///     — the count varies, so even the rhythm can't be predicted — with one
///     lighter reel between runs. Reviews come before new kanji.
///   · New kanji one at a time, at the day's pace: a Meet reel, its meaning
///     checked two reels later, its reading a few reels after that
///     (expanding retrieval). At most two are in flight.
///   · Then, for as long as you scroll: light reels about kanji you've met,
///     none of them graded, so scrolling longer only ever adds exposure.
///     Their kinds lean toward what you linger on and away from what you
///     flick past; their kanji lean toward the ones you hold least well.
///
/// A value type, so a swipe back can take it back with everything else.
struct FeedPlanner {
    struct Scheduled: Hashable {
        var at: Int
        var item: StudyItem
    }

    let scope: FeedScope
    /// Reels handed out so far.
    private(set) var served = 0
    private var recentGlyphs: [String] = []
    private var recentKinds: [String] = []
    private var workRun = 0
    private var workTarget = 2
    private var scheduled: [Scheduled] = []
    private var story: String? = nil
    private var storyLine = 0
    private var lightSinceStory = 0
    private var rng: SeededRandom

    init(scope: FeedScope, seed: UInt64) {
        self.scope = scope
        self.rng = SeededRandom(seed: seed)
    }

    /// A new kanji's checks are still to come.
    var hasScheduled: Bool { !scheduled.isEmpty }

    /// The next reel, or nil when there is nothing at all to show.
    mutating func next(store: Store, queued: [StudyItem]) -> StudyItem? {
        guard let item = choose(store: store, queued: queued) else { return nil }
        served += 1
        if !item.glyph.isEmpty {
            recentGlyphs.append(item.glyph)
            if recentGlyphs.count > 8 { recentGlyphs.removeFirst() }
        }
        recentKinds.append(item.tasteKey)
        if recentKinds.count > 4 { recentKinds.removeFirst() }
        return item
    }

    /// "I already know this": the kanji's checks are no longer needed.
    mutating func forget(_ glyph: String) {
        scheduled.removeAll { $0.item.glyph == glyph }
    }

    private mutating func choose(store: Store, queued: [StudyItem]) -> StudyItem? {
        if served == 0, let wanted = Showcase.reel, let item = showcase(wanted, store: store) {
            return item
        }
        if let index = scheduled.firstIndex(where: { $0.at <= served }) {
            let due = scheduled.remove(at: index)
            if store.library.byGlyph[due.item.glyph] != nil {
                if recentGlyphs.last != due.item.glyph { return due.item }
                // Never the same kanji twice in a row: one reel later.
                scheduled.append(Scheduled(at: served + 1, item: due.item))
            }
        }
        if scope == .forYou, let work = work(store: store, queued: queued) {
            return work
        }
        workRun = 0
        workTarget = rng.unit() < 0.5 ? 2 : 3
        return light(store: store, queued: queued)
    }

    // MARK: The day's work

    private mutating func work(store: Store, queued: [StudyItem]) -> StudyItem? {
        guard workRun < workTarget else { return nil }
        let now = Date()
        var waiting = Set<String>()
        for item in queued where item.graded && (item.kind == .card || item.kind == .pick) {
            waiting.insert(Card.key(item.glyph, item.facet))
        }
        let due = store.dueCards(at: now).filter { !waiting.contains($0.id) }
        if !due.isEmpty {
            guard let card = mostAtRisk(due, store: store, now: now) else { return nil }
            workRun += 1
            return review(card, store: store)
        }
        guard let k = nextToLearn(store: store, queued: queued) else { return nil }
        workRun += 1
        return introduce(k, store: store)
    }

    /// The card you're most likely to have forgotten, never the kanji just
    /// shown. Ties go to the first in card order, so a run is repeatable.
    private func mostAtRisk(_ due: [Card], store: Store, now: Date) -> Card? {
        let last = recentGlyphs.last
        let model = store.fsrs
        var best: Card? = nil
        var lowest = Double.infinity
        for card in due where card.glyph != last {
            var r = 0.0
            if let seen = card.lastReview {
                r = model.retrievability(elapsedDays: now.timeIntervalSince(seen) / 86_400, stability: card.stability)
            }
            if r < lowest || (r == lowest && card.id < (best?.id ?? "")) {
                lowest = r
                best = card
            }
        }
        return best
    }

    /// Readings rotate through a kanji's words from one review to the next,
    /// so the reading is tied to vocabulary, not to one memorized pair.
    private func review(_ card: Card, store: Store) -> StudyItem {
        let count = store.library.byGlyph[card.glyph]?.words.count ?? 0
        var item = StudyItem(glyph: card.glyph, facet: card.facet, wordIndex: count > 0 ? card.reps % count : 0)
        switch card.phase {
        case .review: item.reason = "Due today"
        case .learning: item.reason = "Met earlier today"
        case .relearning: item.reason = "Missed last time"
        }
        return item
    }

    /// The next kanji in study order, if today's pace allows another and
    /// fewer than two are still waiting for their first check.
    private func nextToLearn(store: Store, queued: [StudyItem]) -> Kanji? {
        var inFlight = Set(scheduled.map { $0.item.glyph })
        for item in queued where (item.kind == .teach && item.graded) || item.check {
            inFlight.insert(item.glyph)
        }
        let unrecorded = inFlight.filter { !store.isStarted($0) }.count
        guard unrecorded < 2, store.lessonsAvailableToday - unrecorded > 0 else { return nil }
        let last = recentGlyphs.last
        return store.lessonQueue.first { !inFlight.contains($0.glyph) && $0.glyph != last }
    }

    /// A new kanji's page; its meaning is checked two reels later (a pick,
    /// with look-alikes among the answers), its reading about five later.
    private mutating func introduce(_ k: Kanji, store: Store) -> StudyItem {
        let pending = Set(scheduled.map { $0.item.glyph }).filter { !store.isStarted($0) }.count
        let number = store.today.learned + pending + 1
        var meet = StudyItem(glyph: k.glyph, facet: .meaning, wordIndex: 0, kind: .teach)
        meet.reason = "\(number) of \(store.data.settings.newPerDay) today"
        var check: StudyItem
        if let pick = meaningPick(k, store: store, graded: true) {
            check = pick
        } else {
            check = StudyItem(glyph: k.glyph, facet: .meaning, wordIndex: 0)
        }
        check.check = true
        check.reason = "Check · met a moment ago"
        scheduled.append(Scheduled(at: served + 2, item: check))
        if !k.words.isEmpty {
            var reading = StudyItem(glyph: k.glyph, facet: .reading, wordIndex: 0, check: true)
            reading.reason = "Check · met a few reels ago"
            scheduled.append(Scheduled(at: served + 5, item: reading))
        }
        return meet
    }

    // MARK: The endless rest

    private mutating func light(store: Store, queued: [StudyItem]) -> StudyItem? {
        let pool: [Kanji] = scope == .saved ? store.savedKanji : store.seenKanji
        guard !pool.isEmpty else { return preview(store: store) }
        lightSinceStory += 1
        if let id = story, lightSinceStory >= 3, let item = storyNext(id, store: store) {
            lightSinceStory = 0
            return item
        }
        if scope == .forYou && served % 10 == 9, let moment = pendingMoment(store: store, queued: queued) {
            return moment
        }
        var kinds: [(String, Double)] = [
            ("word", 1.0), ("sentence", 0.8), ("pick.meaning", 0.9), ("pick.kanji", 0.6),
            ("pick.sound", 0.8), ("pick.lookalike", 0.45), ("guess", 0.7),
            ("practice", scope == .saved ? 1.0 : 0.5)
        ]
        if scope == .forYou && story == nil && pool.count >= 5 {
            kinds.append(("story", 0.7))
        }
        for _ in 0..<8 {
            var weights: [(String, Double)] = []
            for (key, base) in kinds {
                weights.append((key, base * store.taste(key) * repetition(key)))
            }
            guard let key = weighted(weights) else { break }
            if let item = build(key, pool: pool, store: store) { return item }
            kinds.removeAll { $0.0 == key }
            if kinds.isEmpty { break }
        }
        // Whatever else fails, there is always a word to say.
        guard let k = chooseKanji(pool, store: store, where: { !$0.words.isEmpty }) else {
            return preview(store: store)
        }
        return wordReel(k, store: store)
    }

    /// Never the same kind three times running, and rarely twice.
    private func repetition(_ key: String) -> Double {
        let lastTwo = Array(recentKinds.suffix(2))
        if lastTwo.count == 2 && lastTwo[0] == key && lastTwo[1] == key { return 0 }
        return recentKinds.last == key ? 0.35 : 1
    }

    private mutating func build(_ key: String, pool: [Kanji], store: Store) -> StudyItem? {
        let library = store.library
        switch key {
        case "word":
            guard let k = chooseKanji(pool, store: store, where: { !$0.words.isEmpty }) else { return nil }
            return wordReel(k, store: store)
        case "sentence":
            guard let k = chooseKanji(pool, store: store, where: { !$0.sentence.isEmpty }) else { return nil }
            let item = StudyItem(glyph: k.glyph, facet: .meaning, wordIndex: 0, kind: .context, graded: false)
            return reasoned(item, k, store)
        case "pick.meaning":
            guard let k = chooseKanji(pool, store: store, where: { _ in true }) else { return nil }
            let pick = meaningPick(k, store: store, graded: false)
            return reasoned(pick, k, store)
        case "pick.kanji":
            guard let k = chooseKanji(pool, store: store, where: { !$0.primaryMeaning.isEmpty }) else { return nil }
            let pick = kanjiPick(k, store: store)
            return reasoned(pick, k, store)
        case "pick.sound":
            guard let k = chooseKanji(pool, store: store, where: { !$0.words.isEmpty }) else { return nil }
            let pick = soundPick(k, store: store)
            return reasoned(pick, k, store)
        case "pick.lookalike":
            guard let k = chooseKanji(pool, store: store, where: { !library.confusions(for: $0.glyph).isEmpty }) else {
                return nil
            }
            let pick = lookalikePick(k, store: store)
            return reasoned(pick, k, store)
        case "guess":
            guard let k = chooseKanji(pool, store: store, where: { FeedPlanner.hasParts($0) }) else { return nil }
            return reasoned(guessReel(k), k, store)
        case "practice":
            guard let k = chooseKanji(pool, store: store, where: { _ in true }) else { return nil }
            let reel = practiceReel(k)
            return reasoned(reel, k, store)
        case "story":
            return startStory(store: store)
        default:
            return nil
        }
    }

    private func reasoned(_ item: StudyItem?, _ k: Kanji, _ store: Store) -> StudyItem? {
        guard var item = item else { return nil }
        if item.reason.isEmpty { item.reason = lightReason(k.glyph, store: store) }
        return item
    }

    private func lightReason(_ glyph: String, store: Store) -> String {
        if scope == .forYou && store.isSaved(glyph) { return "Saved" }
        if let c = store.card(glyph, .meaning), c.lapses > 0 { return "You've missed this one before" }
        return store.seenLine(for: glyph)
    }

    /// A kanji for a light reel, leaning toward the ones held least well —
    /// weaker recall, past misses, still settling, saved — and away from
    /// the last few shown. Never the one just shown.
    private mutating func chooseKanji(_ pool: [Kanji], store: Store, where accept: (Kanji) -> Bool) -> Kanji? {
        let recent = Set(recentGlyphs.suffix(4))
        let last = recentGlyphs.last
        var weights: [(Kanji, Double)] = []
        for k in pool where accept(k) && k.glyph != last {
            var w = 1 + 2 * (1 - store.recall(of: k.glyph))
            if let c = store.card(k.glyph, .meaning) {
                if c.lapses > 0 { w += 0.5 }
                if c.phase != .review { w += 0.6 }
            }
            if store.isSaved(k.glyph) { w += 0.6 }
            if recent.contains(k.glyph) { w *= 0.05 }
            weights.append((k, w))
        }
        return weighted(weights)
    }

    private mutating func weighted<T>(_ items: [(T, Double)]) -> T? {
        let total = items.reduce(0.0) { sum, pair in sum + max(pair.1, 0) }
        guard total > 0 else { return nil }
        var x = rng.unit() * total
        for (value, weight) in items {
            x -= max(weight, 0)
            if x <= 0 { return value }
        }
        return items.last?.0
    }

    private mutating func randomIndex(below count: Int) -> Int {
        guard count > 1 else { return 0 }
        return min(Int(rng.unit() * Double(count)), count - 1)
    }

    static func hasParts(_ k: Kanji) -> Bool { k.parts.contains { $0.glyph != k.glyph } }

    // MARK: Reels

    private mutating func wordReel(_ k: Kanji, store: Store) -> StudyItem {
        var item = StudyItem(glyph: k.glyph, facet: .reading, wordIndex: randomIndex(below: k.words.count),
                             kind: .word, graded: false)
        item.reason = lightReason(k.glyph, store: store)
        return item
    }

    private func guessReel(_ k: Kanji) -> StudyItem {
        StudyItem(glyph: k.glyph, facet: .meaning, wordIndex: 0, kind: .guess, graded: false)
    }

    /// Recall outside the schedule: answers here never change intervals.
    private mutating func practiceReel(_ k: Kanji) -> StudyItem {
        let reading: Bool = !k.words.isEmpty && rng.unit() < 0.5
        return StudyItem(glyph: k.glyph, facet: reading ? .reading : .meaning,
                         wordIndex: randomIndex(below: k.words.count), kind: .card, graded: false)
    }

    private mutating func meaningPick(_ k: Kanji, store: Store, graded: Bool) -> StudyItem? {
        let right = k.primaryMeaning.capitalizedFirst
        guard !right.isEmpty else { return nil }
        let lures = lureKanji(for: k, store: store).map { $0.primaryMeaning.capitalizedFirst }
        guard lures.count == 2 else { return nil }
        let arranged = arrange(right, lures)
        var item = StudyItem(glyph: k.glyph, facet: .meaning, wordIndex: 0, kind: .pick, graded: graded)
        item.pick = Pick(style: .meaning, prompt: "What does it mean?", subject: k.glyph,
                         options: arranged.options, answer: arranged.answer, note: k.mnemonic)
        return item
    }

    private mutating func kanjiPick(_ k: Kanji, store: Store) -> StudyItem? {
        let lures = lureKanji(for: k, store: store).map(\.glyph)
        guard lures.count == 2, !k.primaryMeaning.isEmpty else { return nil }
        let arranged = arrange(k.glyph, lures)
        var item = StudyItem(glyph: k.glyph, facet: .meaning, wordIndex: 0, kind: .pick, graded: false)
        item.pick = Pick(style: .kanji, prompt: "Which kanji is it?", subject: k.primaryMeaning.capitalizedFirst,
                         options: arranged.options, answer: arranged.answer, note: k.mnemonic)
        return item
    }

    /// A word is said; three are written. The other two never sound the
    /// same as the one heard.
    private mutating func soundPick(_ k: Kanji, store: Store) -> StudyItem? {
        guard !k.words.isEmpty else { return nil }
        let at = randomIndex(below: k.words.count)
        let word = k.words[at]
        let heard = Set(word.readings.map { Kana.normalize($0) })
        var lures: [String] = []
        var others = store.library.kanji.filter { $0.glyph != k.glyph && !$0.words.isEmpty }
        others.shuffle(using: &rng)
        for other in others where lures.count < 2 {
            let candidate = other.words[randomIndex(below: other.words.count)]
            let sounds = Set(candidate.readings.map { Kana.normalize($0) })
            guard candidate.word != word.word, !lures.contains(candidate.word), heard.isDisjoint(with: sounds) else {
                continue
            }
            lures.append(candidate.word)
        }
        guard lures.count == 2 else { return nil }
        let arranged = arrange(word.word, lures)
        var item = StudyItem(glyph: k.glyph, facet: .reading, wordIndex: at, kind: .pick, graded: false)
        item.pick = Pick(style: .sound, prompt: "Which word did you hear?", subject: "",
                         options: arranged.options, answer: arranged.answer, spoken: word.primaryReading,
                         note: "\(word.word) · \(word.primaryReading) · \(word.meaning)")
        return item
    }

    /// The shapes that are easy to mix up, side by side: which one is it?
    private mutating func lookalikePick(_ k: Kanji, store: Store) -> StudyItem? {
        guard let group = store.library.confusions(for: k.glyph).first(where: { $0.glyphs.count >= 2 }) else {
            return nil
        }
        var glyphs: [String] = [k.glyph] + group.glyphs.filter { $0 != k.glyph }.prefix(3)
        glyphs.shuffle(using: &rng)
        guard glyphs.count >= 2, let answer = glyphs.firstIndex(of: k.glyph), !k.primaryMeaning.isEmpty else {
            return nil
        }
        var item = StudyItem(glyph: k.glyph, facet: .meaning, wordIndex: 0, kind: .pick, graded: false)
        item.pick = Pick(style: .lookalike, prompt: "Which one means “\(k.primaryMeaning)”?", subject: "",
                         options: glyphs, answer: answer, note: group.tip)
        return item
    }

    /// Two wrong answers worth getting wrong: look-alikes first, then other
    /// kanji of the same level, never two with the same meaning.
    private mutating func lureKanji(for k: Kanji, store: Store) -> [Kanji] {
        var candidates: [Kanji] = []
        for group in store.library.confusions(for: k.glyph) {
            for glyph in group.glyphs where glyph != k.glyph {
                if let other = store.library.byGlyph[glyph] { candidates.append(other) }
            }
        }
        var others = store.library.kanji.filter { $0.glyph != k.glyph }
        others.shuffle(using: &rng)
        candidates += others.filter { $0.level == k.level }
        candidates += others.filter { $0.level != k.level }
        var meanings: Set<String> = [k.primaryMeaning.lowercased()]
        var chosen: [Kanji] = []
        for other in candidates where chosen.count < 2 {
            let meaning = other.primaryMeaning.lowercased()
            guard !meaning.isEmpty, !meanings.contains(meaning) else { continue }
            meanings.insert(meaning)
            chosen.append(other)
        }
        return chosen
    }

    private mutating func arrange(_ right: String, _ lures: [String]) -> (options: [String], answer: Int) {
        var options = lures
        let at = min(Int(rng.unit() * Double(lures.count + 1)), lures.count)
        options.insert(right, at: at)
        return (options, at)
    }

    // MARK: Stories

    /// A text as a mini-series: the one you can read most of first.
    private mutating func startStory(store: Store) -> StudyItem? {
        let passages = store.library.passages.filter { !$0.lines.isEmpty }
        guard !passages.isEmpty else { return nil }
        let unread = passages.filter { !store.data.readPassages.contains($0.id) }
        let choice: Passage
        if let best = unread.max(by: { store.coverage(of: $0) < store.coverage(of: $1) }) {
            choice = best
        } else {
            choice = passages[randomIndex(below: passages.count)]
        }
        story = choice.id
        storyLine = 0
        lightSinceStory = 0
        return storyNext(choice.id, store: store)
    }

    /// The next part of the story running — and after its last line, its
    /// question.
    private mutating func storyNext(_ id: String, store: Store) -> StudyItem? {
        guard let passage = store.library.passages.first(where: { $0.id == id }) else {
            story = nil
            return nil
        }
        if storyLine < passage.lines.count {
            var item = StudyItem(glyph: "", facet: .meaning, wordIndex: 0, kind: .story, graded: false,
                                 passageID: id, line: storyLine)
            item.reason = "Part \(storyLine + 1) of \(passage.lines.count)"
            storyLine += 1
            return item
        }
        story = nil
        guard let q = passage.question, q.options.count >= 2, q.options.indices.contains(q.answer) else {
            return nil
        }
        var item = StudyItem(glyph: "", facet: .meaning, wordIndex: 0, kind: .pick, graded: false, passageID: id)
        item.pick = Pick(style: .story, prompt: q.prompt, subject: Ruby.plain(passage.title),
                         options: q.options, answer: q.answer, note: q.explanation ?? "")
        item.reason = "The story's question"
        return item
    }

    // MARK: Moments and glimpses

    private func pendingMoment(store: Store, queued: [StudyItem]) -> StudyItem? {
        guard !queued.contains(where: { $0.kind == .moment }) else { return nil }
        let day = store.todayKey
        let known = store.knownCount
        if let mark = [100, 75, 50, 25, 10].first(where: { known >= $0 }) {
            let moment = Moment.known(mark)
            if !store.hasMoment(moment.key(day: day)) { return momentReel(moment, reason: "A milestone") }
        }
        for passage in store.library.passages {
            let percent = Int((store.coverage(of: passage) * 100).rounded())
            guard let mark = [100, 75, 50].first(where: { percent >= $0 }) else { continue }
            let moment = Moment.canRead(passage.id, mark)
            if !store.hasMoment(moment.key(day: day)) { return momentReel(moment, reason: "A text within reach") }
        }
        return nil
    }

    private func momentReel(_ moment: Moment, reason: String) -> StudyItem {
        var item = StudyItem(glyph: "", facet: .meaning, wordIndex: 0, kind: .moment, graded: false, moment: moment)
        item.reason = reason
        return item
    }

    /// Nothing met yet: a glimpse of what's coming — a guess at the next
    /// kanji, or its page — ungraded (trying first helps it stick).
    private mutating func preview(store: Store) -> StudyItem? {
        let last = recentGlyphs.last
        let upcoming = store.lessonQueue.prefix(4).filter { $0.glyph != last }
        guard let k = upcoming.first(where: { FeedPlanner.hasParts($0) }) ?? upcoming.first else { return nil }
        var item: StudyItem
        if FeedPlanner.hasParts(k) && rng.unit() < 0.6 {
            item = guessReel(k)
        } else {
            item = StudyItem(glyph: k.glyph, facet: .meaning, wordIndex: 0, kind: .teach, graded: false)
        }
        item.reason = "Coming up"
        return item
    }

    // MARK: A kanji's Watch, and the pictures

    /// Every reel about one kanji, in an order that tells it — its page,
    /// a pick, its words, its parts, a sentence, look-alikes, then recall.
    /// A finite feed, and nothing in it is graded.
    static func watch(_ glyph: String, store: Store) -> [StudyItem] {
        guard let k = store.library.byGlyph[glyph] else { return [] }
        var plan = FeedPlanner(scope: .saved, seed: UInt64(truncatingIfNeeded: glyph.hashValue))
        var items: [StudyItem] = [StudyItem(glyph: glyph, facet: .meaning, wordIndex: 0, kind: .teach, graded: false)]
        if let pick = plan.meaningPick(k, store: store, graded: false) { items.append(pick) }
        for at in k.words.indices.prefix(3) {
            items.append(StudyItem(glyph: glyph, facet: .reading, wordIndex: at, kind: .word, graded: false))
            if at == 0 && FeedPlanner.hasParts(k) { items.append(plan.guessReel(k)) }
            if at == 1, let sound = plan.soundPick(k, store: store) { items.append(sound) }
        }
        if !k.sentence.isEmpty {
            items.append(StudyItem(glyph: glyph, facet: .meaning, wordIndex: 0, kind: .context, graded: false))
        }
        if let look = plan.lookalikePick(k, store: store) { items.append(look) }
        if let which = plan.kanjiPick(k, store: store) { items.append(which) }
        items.append(StudyItem(glyph: glyph, facet: .meaning, wordIndex: 0, kind: .card, graded: false))
        if !k.words.isEmpty {
            items.append(StudyItem(glyph: glyph, facet: .reading, wordIndex: 0, kind: .card, graded: false))
        }
        return items.map { (item: StudyItem) -> StudyItem in
            var named = item
            if named.reason.isEmpty { named.reason = "All about " + glyph }
            return named
        }
    }

    /// The reel a `feed-…` scene asks to open on (see `Showcase`).
    private mutating func showcase(_ wanted: String, store: Store) -> StudyItem? {
        let seen = store.seenKanji
        let rich = seen.first { $0.strokes > 3 && FeedPlanner.hasParts($0) && !$0.words.isEmpty } ?? seen.first
        guard let k = rich else { return nil }
        var item: StudyItem?
        switch wanted {
        case "meet":
            guard let next = store.lessonQueue.first else { return nil }
            var meet = StudyItem(glyph: next.glyph, facet: .meaning, wordIndex: 0, kind: .teach)
            meet.reason = "1 of \(store.data.settings.newPerDay) today"
            return meet
        case "pick", "picked": item = meaningPick(k, store: store, graded: false)
        case "which": item = kanjiPick(k, store: store)
        case "sound": item = soundPick(k, store: store)
        case "lookalike":
            let library = store.library
            guard let look = seen.first(where: { !library.confusions(for: $0.glyph).isEmpty }) else { return nil }
            let pick = lookalikePick(look, store: store)
            return reasoned(pick, look, store)
        case "guess", "guessed": item = guessReel(k)
        case "word": item = wordReel(k, store: store)
        case "sentence": item = StudyItem(glyph: k.glyph, facet: .meaning, wordIndex: 0, kind: .context, graded: false)
        case "story": return startStory(store: store)
        case "done": return momentReel(.dayDone, reason: "Today's reviews and new kanji")
        default: return nil
        }
        return reasoned(item, k, store)
    }
}

extension Store {
    /// Takes progress back to an earlier snapshot — answers, the day's
    /// tally, the log, the moments — leaving whatever was chosen elsewhere
    /// in the meantime (settings, saves, notes, packs, texts read) as it is.
    func restoreProgress(_ save: SaveFile) {
        var d = data
        d.cards = save.cards
        d.days = save.days
        d.log = save.log
        d.priority = save.priority
        d.bestCombo = save.bestCombo
        d.moments = save.moments
        data = d
    }

    /// A kanji's Watch: every reel about it, in a finite feed.
    func watchLaunch(_ glyph: String) -> SessionLaunch? {
        let items = FeedPlanner.watch(glyph, store: self)
        return items.isEmpty ? nil : SessionLaunch(mode: .practice, items: items)
    }
}

// MARK: Text helpers

extension String {
    var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() }
}

extension Character {
    /// Kana, kanji, CJK punctuation and full-width forms.
    var isJapanese: Bool {
        guard let v = unicodeScalars.first?.value else { return false }
        return (0x3000...0x30FF).contains(v) || (0x31F0...0x31FF).contains(v)
            || (0x3400...0x4DBF).contains(v) || (0x4E00...0x9FFF).contains(v)
            || (0xFF00...0xFFEF).contains(v) || (0x2E80...0x2FDF).contains(v)
    }
}

/// Point size of each text style at the default Dynamic Type setting.
func pointSize(for style: Font.TextStyle) -> CGFloat {
    switch style {
    case .largeTitle: return 34
    case .title: return 28
    case .title2: return 22
    case .title3: return 20
    case .callout: return 16
    case .subheadline: return 15
    case .footnote: return 13
    case .caption: return 12
    case .caption2: return 11
    default: return 17
    }
}

/// English text with embedded Japanese. Japanese runs switch to Hiragino so
/// kanji inside an English sentence still get Japanese glyph shapes.
func MixedText(_ string: String, style: Font.TextStyle = .body, bold: Bool = false) -> Text {
    let size = pointSize(for: style)
    var result = Text("")
    var run = ""
    var runIsJapanese = false

    func flush() {
        guard !run.isEmpty else { return }
        let font: Font = runIsJapanese
            ? .jp(size, bold: bold, relativeTo: style)
            : .system(style, weight: bold ? .semibold : .regular)
        result = result + Text(run).font(font)
        run = ""
    }

    for ch in string {
        let japanese = ch.isJapanese
        if japanese != runIsJapanese && !run.isEmpty { flush() }
        runIsJapanese = japanese
        run.append(ch)
    }
    flush()
    return result
}

/// A Japanese word with one kanji picked out — typographic input
/// enhancement, so attention lands on the character being learned.
func jpText(_ string: String, highlight: String? = nil, size: CGFloat,
            face: JPFace = .gothic, fixed: Bool = true) -> Text {
    var result = Text("")
    for ch in string {
        let s = String(ch)
        let isTarget = highlight == s
        let font: Font = fixed
            ? .jpFixed(size, bold: isTarget, face: face)
            : .jp(size, bold: isTarget, face: face)
        result = result + Text(s).font(font).foregroundColor(isTarget ? Palette.accent : Palette.ink)
    }
    return result
}

/// Japanese text with furigana. Readings sit at half the base size (the
/// JIS convention), lines are loosely spaced (~1.9× with ruby) and line
/// breaks follow kinsoku rules.
struct RubyText: View {
    @EnvironmentObject var store: Store
    let markup: String
    var size: CGFloat = 20
    var highlight: String? = nil
    var mode: FuriganaMode? = nil
    var onTap: ((RubyUnit) -> Void)? = nil
    /// Each line centred, as on a reel; otherwise set from the leading edge.
    var centered = false
    @ScaledMetric(relativeTo: .body) private var scale: CGFloat = 1

    var body: some View {
        let base = size * min(max(scale, 0.85), 1.8)
        FlowLayout(spacing: 0, lineSpacing: base * 0.3, centered: centered) {
            ForEach(Ruby.tokens(markup)) { token in
                HStack(alignment: .bottom, spacing: 0) {
                    ForEach(Array(token.units.enumerated()), id: \.offset) { _, unit in
                        unitView(unit, base: base)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: centered ? .center : .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Ruby.plain(markup))
    }

    @ViewBuilder
    private func unitView(_ unit: RubyUnit, base: CGFloat) -> some View {
        let column = VStack(spacing: base * 0.05) {
            Text(showsReading(unit) ? (unit.reading ?? " ") : " ")
                .font(.jpFixed(base * 0.5))
                .foregroundStyle(Palette.ink2)
                .lineLimit(1)
                .fixedSize()
            jpText(unit.base, highlight: highlight, size: base)
                .lineLimit(1)
                .fixedSize()
        }
        if let onTap = onTap, unit.hasKanji {
            column
                .contentShape(Rectangle())
                .onTapGesture { onTap(unit) }
        } else {
            column
        }
    }

    private func showsReading(_ unit: RubyUnit) -> Bool {
        guard unit.reading != nil, unit.hasKanji else { return false }
        switch mode ?? store.data.settings.furigana {
        case .always: return true
        case .off: return false
        case .adaptive: return unit.base.contains { $0.isKanji && !store.isKnown(String($0)) }
        }
    }
}


// MARK: - 7. Screens

enum Route: Hashable {
    case library
    case kanji(String)
    case passage(String)
}

final class Router: ObservableObject {
    enum Tab: Hashable {
        case today, kanji, read

        /// Left to right in the bar.
        var order: Int {
            switch self {
            case .today: return 0
            case .kanji: return 1
            case .read: return 2
            }
        }

        var title: String {
            switch self {
            case .today: return "Today"
            case .kanji: return "Kanji"
            case .read: return "Read"
            }
        }

        var symbol: String {
            switch self {
            case .today: return "sun.max"
            case .kanji: return "character.book.closed"
            case .read: return "book"
            }
        }
    }

    @Published var tab: Tab = .today {
        didSet {
            if tab != oldValue { settle() }
        }
    }
    /// Each tab keeps its own stack, as iOS does.
    @Published var path: [Route] = [] {
        didSet {
            if path != oldValue { settle() }
        }
    }
    @Published var kanjiPath: [Route] = [] {
        didSet {
            if kanjiPath != oldValue { settle() }
        }
    }
    @Published var readPath: [Route] = [] {
        didSet {
            if readPath != oldValue { settle() }
        }
    }
    /// A finite feed on screen, if any — a kanji's Watch (shown full-screen).
    @Published var session: SessionLaunch? = nil
    /// Which feed Today shows: everything, or only what's saved.
    @Published var feedScope: FeedScope = .forYou

    // The bar and the menu.

    /// The reader has scrolled down, so the bar has stepped back.
    @Published var compact = false
    /// The places are showing over a screen's own controls. Left alone
    /// they step back again after a few seconds — unless VoiceOver is
    /// running, when nothing should change on a timer.
    @Published var peek = false {
        didSet {
            peekTimer?.cancel()
            peekTimer = nil
            guard peek, !UIAccessibility.isVoiceOverRunning else { return }
            let timer = DispatchWorkItem { [weak self] in
                self?.peek = false
            }
            peekTimer = timer
            DispatchQueue.main.asyncAfter(deadline: .now() + 5, execute: timer)
        }
    }
    private var peekTimer: DispatchWorkItem? = nil
    @Published var menuOpen = false
    @Published var keyboardUp = false

    // What a screen's controls in the bar act on.

    /// English under each line of a text.
    @Published var translation = false
    /// A text is being read aloud.
    @Published var listening = false
    /// Counts up each time the bar asks for a kanji to be written.
    @Published var strokeToken = 0
    /// The furigana setting to go back to when readings are switched on again.
    private var furiganaBefore: FuriganaMode = .adaptive

    /// The screen on top of the tab that's showing; nil at a tab's root.
    var route: Route? {
        switch tab {
        case .today: return path.last
        case .kanji: return kanjiPath.last
        case .read: return readPath.last
        }
    }

    /// Pushes onto the stack of the tab that's showing.
    func open(_ route: Route) {
        switch tab {
        case .today: path.append(route)
        case .kanji: kanjiPath.append(route)
        case .read: readPath.append(route)
        }
    }

    /// Back to the first screen of the tab that's showing.
    func popToRoot() {
        switch tab {
        case .today: path = []
        case .kanji: kanjiPath = []
        case .read: readPath = []
        }
    }

    /// A scrolling screen says which way it is moving: the bar steps back
    /// while reading down and returns on the way up.
    func scrolled(down: Bool) {
        if down && peek { peek = false }
        guard route == nil, compact != down else { return }
        compact = down
    }

    /// Readings above the kanji, on or off — remembering which kind of
    /// "on" was chosen in the menu.
    func toggleFurigana(_ store: Store) {
        let current = store.data.settings.furigana
        if current == .off {
            store.data.settings.furigana = furiganaBefore
        } else {
            furiganaBefore = current
            store.data.settings.furigana = .off
        }
    }

    /// Arriving somewhere new, the bar starts whole again.
    private func settle() {
        if compact { compact = false }
        if peek { peek = false }
    }
}

extension Store {
    func isSaved(_ glyph: String) -> Bool { data.saved.contains(glyph) }

    func toggleSaved(_ glyph: String) {
        if let index = data.saved.firstIndex(of: glyph) {
            data.saved.remove(at: index)
        } else {
            data.saved.insert(glyph, at: 0)
        }
    }

    var savedKanji: [Kanji] { data.saved.compactMap { library.byGlyph[$0] } }

    /// One line about how well a kanji is held in memory.
    func memoryLine(for glyph: String) -> String? {
        guard let c = self.card(glyph, .meaning) ?? self.card(glyph, .reading), let last = c.lastReview else { return nil }
        let now = Date()
        let recall = fsrs.retrievability(elapsedDays: now.timeIntervalSince(last) / 86_400, stability: c.stability)
        let next = c.due <= now ? "Due now" : "Next review \(c.due.formatted(.relative(presentation: .named)))"
        return "\(next) · \(Format.percent(recall)) recall"
    }
}

/// "on・on　kun(okurigana)" — one quiet line of readings.
func readingLine(_ kanji: Kanji) -> String {
    let kun = kanji.kun.map { reading -> String in
        let split = splitKun(reading.replacingOccurrences(of: "-", with: ""))
        return split.okurigana.isEmpty ? split.stem : "\(split.stem)(\(split.okurigana))"
    }
    return [kanji.on.joined(separator: "・"), kun.joined(separator: "・")]
        .filter { !$0.isEmpty }
        .joined(separator: "　")
}

/// The app's root. It owns its store and router, so `WindowGroup {
/// ContentView() }` is all an App needs.
struct ContentView: View {
    @StateObject private var store = Store()
    @StateObject private var router = Router()
    @Environment(\.scenePhase) private var scenePhase
    @Namespace private var zoomSpace
    @State private var menuDetent: PresentationDetent = Showcase.tall ? .large : .medium

    init() {
        NavigationType.install()
    }

    private var needsOnboarding: Binding<Bool> {
        Binding(get: { !store.data.onboarded }, set: { if !$0 { store.data.onboarded = true } })
    }

    var body: some View {
        tabView
            .overlay {
                chrome
            }
            .tint(Palette.accent)
            .preferredColorScheme(store.data.settings.appearance.scheme)
            .environment(\.zoomNamespace, zoomSpace)
            .environmentObject(store)
            .environmentObject(router)
            .sheet(isPresented: $router.menuOpen) {
                MenuSheet()
                    .environmentObject(store)
                    .environmentObject(router)
                    .presentationDetents([.medium, .large], selection: $menuDetent)
                    .sheetChrome()
                    .morphsFromSource("menu", in: zoomSpace)
            }
            .fullScreenCover(isPresented: needsOnboarding) {
                OnboardingView().environmentObject(store)
            }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active {
                    Reminders.sync(store)
                } else if phase == .background {
                    store.saveNow()
                    Reminders.schedule(store)
                }
            }
            .onAppear(perform: applyPreferences)
            .onAppear { Showcase.open(router, store) }
            .onChange(of: store.data.settings) { _, _ in applyPreferences() }
            .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in
                router.keyboardUp = true
            }
            .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in
                router.keyboardUp = false
            }
    }

    /// Three places, each with its own stack. The system's tab bar is
    /// hidden on every screen; the app's own bar (`NavBar`) floats over
    /// them all and does its work, so a place is still one tap away and
    /// each keeps where you were.
    private var tabView: some View {
        TabView(selection: $router.tab) {
            NavigationStack(path: $router.path) {
                FeedView()
                    .toolbar(.hidden, for: .tabBar)
                    .navigationDestination(for: Route.self) { destination($0) }
            }
            .tabItem { Label("Today", systemImage: "sun.max") }
            .tag(Router.Tab.today)

            NavigationStack(path: $router.kanjiPath) {
                LibraryView()
                    .toolbar(.hidden, for: .tabBar)
                    .navigationDestination(for: Route.self) { destination($0) }
            }
            .tabItem { Label("Kanji", systemImage: "character.book.closed") }
            .tag(Router.Tab.kanji)

            NavigationStack(path: $router.readPath) {
                ReadView()
                    .toolbar(.hidden, for: .tabBar)
                    .navigationDestination(for: Route.self) { destination($0) }
            }
            .tabItem { Label("Read", systemImage: "book") }
            .tag(Router.Tab.read)
        }
        .fullScreenCover(item: $router.session) { launch in
            StudyCover(launch: launch)
                .environmentObject(store)
                .environmentObject(router)
        }
    }

    /// The bar, floating a little above the bottom edge — lower than the
    /// safe area asks, where iOS 26 puts its own — and out of the way
    /// whenever the keyboard is up.
    private var chrome: some View {
        GeometryReader { geo in
            ZStack(alignment: .bottom) {
                Color.clear
                    .allowsHitTesting(false)
                if !router.keyboardUp {
                    NavBar()
                        .padding(.bottom, max(geo.safeAreaInsets.bottom - 14, 10))
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
            .ignoresSafeArea(.container, edges: .bottom)
        }
        .ignoresSafeArea(.keyboard, edges: .bottom)
        .animation(Motion.settle, value: router.keyboardUp)
    }

    /// Haptics and the voice are used outside SwiftUI views, so they mirror
    /// the saved settings.
    private func applyPreferences() {
        Haptics.enabled = store.data.settings.haptics
        Speaker.preferredVoiceID = store.data.settings.voiceID
    }

    /// A pushed screen opens out of the tile or row that was tapped and
    /// folds back into it (iOS 18 and later).
    @ViewBuilder
    private func destination(_ route: Route) -> some View {
        switch route {
        case .library:
            LibraryView()
                .toolbar(.hidden, for: .tabBar)
        case .kanji(let glyph):
            KanjiView(glyph: glyph)
                .toolbar(.hidden, for: .tabBar)
                .zoomDestination("kanji:" + glyph, in: zoomSpace)
        case .passage(let id):
            PassageView(passageID: id)
                .toolbar(.hidden, for: .tabBar)
                .zoomDestination("passage:" + id, in: zoomSpace)
        }
    }
}

struct ContentView_Previews: PreviewProvider {
    static var previews: some View {
        ContentView()
    }
}

// MARK: Build stamp

/// Which build this is, shown at the bottom of the menu, so the app on a
/// phone or in Swift Playgrounds can be checked against GitHub at a
/// glance. The revision goes up with each published change; GitHub's
/// build fills in its build number and commit, so a copy built anywhere
/// else says "local build".
enum BuildInfo {
    static let revision = 11
    static let commit = "local"

    static var number: String {
        (Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String) ?? "1"
    }

    static var line: String {
        commit == "local"
            ? "Revision \(revision) · local build"
            : "Revision \(revision) · build \(number) · \(commit)"
    }
}

// MARK: Showcase
//
// A way for a simulator to open the app on a given screen with sample
// progress, so that every build can be looked at before it is installed:
// the try/… builds on GitHub photograph each screen this way. It is driven
// by environment variables that only a simulator launch can set (SUMI_SCENE,
// SUMI_HOUR). On a device they are never set, none of this runs, and
// nothing is seeded.

enum Showcase {
    /// The screen asked for, if any.
    static let scene: String? = ProcessInfo.processInfo.environment["SUMI_SCENE"]

    static var isOn: Bool { scene != nil }

    /// Scenes named "…-end" open scrolled to the end of their screen.
    static var anchor: UnitPoint? {
        (scene ?? "").hasSuffix("-end") ? UnitPoint.bottom : nil
    }

    /// The kind of reel a `feed-…` scene asks the feed to open on:
    /// meet, pick, picked, which, sound, lookalike, guess, guessed, word,
    /// sentence, story, done. (`feed` and `feed-answer` open on whatever
    /// the feed would show first; `feed-saved` on the Saved feed.)
    static var reel: String? {
        guard let name = scene, name.hasPrefix("feed-") else { return nil }
        let kind = String(name.dropFirst(5))
        return kind == "answer" || kind == "saved" ? nil : kind
    }

    /// Scenes that want the menu pulled up to its full height.
    static var tall: Bool {
        let name = (scene ?? "").replacingOccurrences(of: "-end", with: "")
        return name == "menu-full" || name == "about"
    }

    /// A fixed hour of today, so each of the day's washes can be looked at.
    static var now: Date? {
        guard isOn, let raw = ProcessInfo.processInfo.environment["SUMI_HOUR"], let hour = Int(raw) else { return nil }
        return Calendar.current.date(bySettingHour: min(max(hour, 0), 23), minute: 41, second: 0, of: Date())
    }

    /// Progress a few weeks in: some kanji known, some settling, some
    /// due — or nothing due at all, for the scenes that show a finished day.
    static func sample(kanji: [Kanji]) -> SaveFile {
        var file = SaveFile()
        let name = scene ?? ""
        file.onboarded = name != "onboarding"
        guard file.onboarded else { return file }
        let now = Date()
        let day: TimeInterval = 86_400
        let quiet = name == "feed-done"
        for (index, k) in kanji.prefix(30).enumerated() {
            for facet in [Facet.meaning, Facet.reading] {
                if facet == .reading && k.words.isEmpty { continue }
                var card = Card(glyph: k.glyph, facet: facet, due: now)
                card.reps = 4
                card.difficulty = 4
                card.lastReview = now.addingTimeInterval(-3 * day)
                if index < 14 {
                    card.phase = .review
                    card.stability = 60
                    card.due = now.addingTimeInterval(Double(6 + index) * day)
                } else if index < 24 {
                    card.phase = .review
                    card.stability = 9
                    let dueNow = index < 20 && !quiet
                    card.due = now.addingTimeInterval(dueNow ? -3_600 : Double(index - 12) * day)
                } else {
                    card.phase = .learning
                    card.stability = 0.4
                    card.due = now.addingTimeInterval(2 * day)
                }
                file.cards[card.id] = card
            }
        }
        var today = DayStat()
        today.reviews = quiet ? 34 : 18
        today.correct = today.reviews - 3
        today.learned = quiet ? file.settings.newPerDay : 0
        today.seconds = 260
        file.days[StudyClock(dayStartHour: file.settings.dayStartHour).key(now)] = today
        let glyphs = kanji.prefix(30).map(\.glyph)
        file.saved = [1, 6, 15].filter { $0 < glyphs.count }.map { glyphs[$0] }
        file.bestCombo = 8
        file.settings.coachStep = 5
        file.settings.coachTips = true
        file.settings.askedReminder = true
        file.settings.autoSpeak = false
        return file
    }

    /// Goes to the screen asked for, once the first screen is up.
    static func open(_ router: Router, _ store: Store) {
        guard let asked = Showcase.scene else { return }
        let scene = asked.replacingOccurrences(of: "-end", with: "")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
            switch scene {
            case "kanji":
                router.tab = .kanji
            case "kanji-compact":
                router.tab = .kanji
                router.compact = true
            case "page", "page-peek":
                router.tab = .kanji
                if let glyph = store.library.kanji.first(where: { store.isStarted($0.glyph) && $0.strokes > 3 })?.glyph {
                    router.kanjiPath = [.kanji(glyph)]
                }
                if scene == "page-peek" {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { router.peek = true }
                }
            case "read":
                router.tab = .read
            case "text", "text-english":
                router.tab = .read
                if let passage = store.library.passages.first {
                    router.readPath = [.passage(passage.id)]
                }
                router.translation = scene == "text-english"
            case "menu", "menu-full", "about":
                router.menuOpen = true
            case "feed-saved":
                router.feedScope = .saved
            case "watch":
                if let glyph = store.library.kanji.first(where: { store.isStarted($0.glyph) && $0.strokes > 3 })?.glyph {
                    router.session = store.watchLaunch(glyph)
                }
            case "recap":
                // A Watch with nothing left in it opens on its last page.
                router.session = SessionLaunch(mode: .practice, items: [])
            default:
                break
            }
        }
    }
}

// MARK: The bar
//
// One floating bar, in the thumb's reach, that holds only what the moment
// needs. At the top of a tab it is the three places and the menu. Scroll
// down to read and it steps back to two small circles; scroll up, or tap
// one, and it returns. Open a kanji or a text and the places fold into a
// single circle while the screen's own controls unfold beside it — save,
// write, practice; listen, furigana, English — which is the pattern iOS 26
// uses for a minimized tab bar and its accessory. Study covers it entirely.
// It is Liquid Glass on iOS 26 and frosted glass before, and the only
// glass on screen besides the buttons.

/// Large titles in New York, so the system's own navigation bar speaks in
/// the app's display face — and keeps everything it does for free: the
/// title that folds into the bar, the scroll edge, the back gesture.
enum NavigationType {
    static func install() {
        let base = UIFontDescriptor.preferredFontDescriptor(withTextStyle: .largeTitle)
        guard let serif = base.withDesign(.serif)?.withSymbolicTraits(.traitBold) else { return }
        let font = UIFontMetrics(forTextStyle: .largeTitle).scaledFont(for: UIFont(descriptor: serif, size: 34))
        let ink = UIColor { traits in
            UIColor(hex: traits.userInterfaceStyle == .dark ? 0xF3F0E9 : 0x1E1C19)
        }
        UINavigationBar.appearance().largeTitleTextAttributes = [
            .font: font,
            .foregroundColor: ink,
            .kern: -0.5
        ]
    }
}

/// How a scrolling screen tells the bar which way it is moving. From
/// iOS 18 the scroll view reports its own travel (`onScrollTravel`); on
/// iOS 17 a clear layer behind the content watches where it is on screen
/// (`ScrollProbe`). Only one of the two is ever live.
enum ScrollReporting {
    static var native: Bool {
        #if compiler(>=6.0)
        if #available(iOS 18.0, *) { return true }
        #endif
        return false
    }
}

/// A clear layer behind a scroll view's content that reports where the
/// content's top edge is on screen as it moves (iOS 17).
struct ScrollProbe: View {
    let action: (CGFloat) -> Void

    var body: some View {
        if ScrollReporting.native {
            Color.clear
        } else {
            GeometryReader { geo in
                Color.clear
                    .onChange(of: geo.frame(in: .global).minY) { _, y in
                        action(y)
                    }
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }
}

extension View {
    /// Reports how far a scroll view has travelled from its top — 0 at
    /// rest, falling as the reader scrolls down (iOS 18 and later). Goes on
    /// the scroll view itself.
    @ViewBuilder
    func onScrollTravel(_ action: @escaping (CGFloat) -> Void) -> some View {
        #if compiler(>=6.0)
        if #available(iOS 18.0, *) {
            self.onScrollGeometryChange(for: CGFloat.self) { geometry in
                -(geometry.contentOffset.y + geometry.contentInsets.top)
            } action: { _, travel in
                action(travel)
            }
        } else {
            self
        }
        #else
        self
        #endif
    }
}

/// Works out which way a scroll view is moving from its marker, with
/// enough hysteresis that a resting finger never flickers the bar: a
/// direction counts only after 22 points of travel, and nothing counts
/// within 28 points of the top.
final class ScrollSense {
    private var rest: CGFloat? = nil
    private var pivot: CGFloat = 0
    private var fresh = true
    private(set) var down = false

    /// Forgets the direction (the screen has come back into view).
    func resume() {
        down = false
        fresh = true
    }

    /// The new direction when it changes; nil while it holds. `fixed` is
    /// where the content rests, when the caller knows it.
    func update(_ y: CGFloat, rest fixed: CGFloat? = nil) -> Bool? {
        if let fixed = fixed, self.rest == nil {
            self.rest = fixed
            pivot = y
            fresh = false
        }
        guard let rest = self.rest else {
            self.rest = y
            pivot = y
            fresh = false
            return nil
        }
        if fresh {
            pivot = y
            fresh = false
        }
        var next = down
        if rest - y < 28 {
            next = false
            pivot = y
        } else if down {
            if y < pivot {
                pivot = y
            } else if y > pivot + 22 {
                next = false
                pivot = y
            }
        } else {
            if y > pivot {
                pivot = y
            } else if y < pivot - 22 {
                next = true
                pivot = y
            }
        }
        guard next != down else { return nil }
        down = next
        return next
    }
}

/// One thing in the bar: a symbol over a small label. The places and a
/// screen's own controls share it, so the bar reads as one object whatever
/// it holds, and nothing in it is ever an unlabelled icon.
struct BarItem: View {
    let title: String
    let symbol: String
    var active = false
    /// Japanese shown in place of a symbol (あ for furigana).
    var glyph: String? = nil
    /// Counts up whenever the item is chosen; the symbol gives a small
    /// bounce each time (secondary action).
    var bounce = 0

    var body: some View {
        VStack(spacing: 3) {
            ZStack {
                if let glyph = glyph {
                    Text(glyph)
                        .font(.jpFixed(17, bold: true))
                } else {
                    Image(systemName: symbol)
                        .font(.system(size: 18, weight: .medium))
                        .symbolVariant(active ? .fill : .none)
                        .contentTransition(.symbolEffect(.replace))
                        .symbolEffect(.bounce, value: bounce)
                }
            }
            .frame(height: 22)
            Text(title)
                .font(.system(size: 10, weight: .semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
        .foregroundStyle(active ? Palette.accent : Palette.ink2)
        .frame(maxWidth: .infinity)
        .frame(height: NavMetrics.height - 10)
        .contentShape(Rectangle())
        .contentShape(.hoverEffect, Capsule())
        .hoverEffect(.highlight)
    }
}

/// The menu button's own press: the three strokes even out and the
/// button sinks a little.
struct MenuPressStyle: ButtonStyle {
    let side: CGFloat

    func makeBody(configuration: Configuration) -> some View {
        MenuGlyph(pressed: configuration.isPressed)
            .frame(width: side, height: side)
            .contentShape(Circle())
            .scaleEffect(configuration.isPressed ? 0.92 : 1)
            .animation(configuration.isPressed ? Motion.press : Motion.flick, value: configuration.isPressed)
    }
}

struct NavBar: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var router: Router
    @Environment(\.zoomNamespace) private var zoomNamespace
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var bounces: [Router.Tab: Int] = [:]

    /// What the bar is holding right now.
    private enum Mode: Equatable {
        case places
        case compact
        case kanji(String)
        case passage(String)
    }

    private var mode: Mode {
        guard !router.peek, let route = router.route else {
            return router.compact && router.route == nil ? .compact : .places
        }
        switch route {
        case .kanji(let glyph): return .kanji(glyph)
        case .passage(let id): return .passage(id)
        case .library: return router.compact ? .compact : .places
        }
    }

    private var height: CGFloat { mode == .compact ? NavMetrics.compact : NavMetrics.height }

    /// True while a screen's own controls have the room.
    private var detail: Bool {
        switch mode {
        case .kanji, .passage: return true
        case .places, .compact: return false
        }
    }

    var body: some View {
        GlassGroup(spacing: NavMetrics.gap - 2) {
            HStack(spacing: NavMetrics.gap) {
                leading
                    .frame(maxWidth: detail ? nil : CGFloat.infinity, alignment: .leading)
                trailing
                    .frame(maxWidth: detail ? CGFloat.infinity : nil, alignment: .trailing)
            }
        }
        .frame(maxWidth: NavMetrics.maxWidth)
        .padding(.horizontal, NavMetrics.margin)
        // A change of what the bar holds — a screen pushed, the places
        // peeking — is rare and gets the liquid spring. The bar stepping
        // back while you read and a change of place happen all the time,
        // so they glide, with no wobble (frequency of use).
        .animation(reduceMotion ? Animation.easeOut(duration: 0.2) : Motion.liquid, value: router.route)
        .animation(reduceMotion ? Animation.easeOut(duration: 0.2) : Motion.liquid, value: router.peek)
        .animation(reduceMotion ? Animation.easeOut(duration: 0.2) : Motion.glide, value: router.compact)
        .animation(reduceMotion ? Animation.easeOut(duration: 0.2) : Motion.glide, value: router.tab)
        .accessibilityElement(children: .contain)
    }

    // MARK: Places

    /// The places as a capsule, or folded into one circle.
    private var leading: some View {
        let wide: Bool = mode == .places
        let width: CGFloat = wide ? CGFloat.infinity : height
        return ZStack {
            if wide {
                places
                    .transition(NavBar.swap)
            } else {
                placeDot
                    .transition(NavBar.swap)
            }
        }
        .frame(maxWidth: width)
        .frame(height: height)
        .clipShape(Capsule())
        .glassBackground(Capsule(), interactive: true)
    }

    /// What's inside the glass changes hands quickly — out at once, in as
    /// the new shape forms — so nothing is seen being squeezed.
    private static let swap = AnyTransition.asymmetric(
        insertion: AnyTransition.opacity.animation(Animation.easeIn(duration: 0.22).delay(0.12)),
        removal: AnyTransition.opacity.animation(Animation.easeOut(duration: 0.1)))

    /// The three places. The highlight under the current one travels to
    /// the next like a drop of water (see `LiquidThumb`).
    private var places: some View {
        HStack(spacing: 0) {
            place(.today)
                .thumbSegment(0)
            place(.kanji)
                .thumbSegment(1)
            place(.read)
                .thumbSegment(2)
        }
        .modifier(LiquidThumb(selected: router.tab.order) {
            Capsule()
                .fill(Palette.accent.opacity(0.12))
        })
        .padding(.horizontal, 5)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Tabs")
    }

    private func place(_ tab: Router.Tab) -> some View {
        let selected: Bool = router.tab == tab
        return Button {
            select(tab)
        } label: {
            BarItem(title: tab.title, symbol: tab.symbol, active: selected, bounce: bounces[tab] ?? 0)
        }
        .buttonStyle(PressableStyle(scale: 0.94))
        .accessibilityLabel(tab.title)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityShowsLargeContentViewer {
            Label(tab.title, systemImage: tab.symbol)
        }
    }

    /// The current place alone. Tapping it brings the places back.
    private var placeDot: some View {
        Button {
            Haptics.tick()
            if router.route == nil {
                router.compact = false
            } else {
                router.peek = true
            }
        } label: {
            Image(systemName: router.tab.symbol)
                .font(.system(size: 18, weight: .medium))
                .symbolVariant(.fill)
                .foregroundStyle(Palette.accent)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .contentShape(Circle())
        }
        .buttonStyle(PressableStyle(scale: 0.9))
        .accessibilityLabel("\(router.tab.title). Show tabs")
        .accessibilityShowsLargeContentViewer {
            Label(router.tab.title, systemImage: router.tab.symbol)
        }
    }

    /// Tapping the place you're in goes back to its first screen, as a tab
    /// bar does.
    private func select(_ tab: Router.Tab) {
        Haptics.tick()
        if router.tab == tab {
            router.popToRoot()
        } else {
            bounces[tab, default: 0] += 1
            router.tab = tab
        }
        router.peek = false
    }

    // MARK: The other end

    @ViewBuilder
    private var trailing: some View {
        switch mode {
        case .places, .compact:
            menuButton
                .transition(.scale(scale: 0.8).combined(with: .opacity))
        case .kanji(let glyph):
            kanjiControls(glyph)
                .transition(.scale(scale: 0.9, anchor: .trailing).combined(with: .opacity))
        case .passage(let id):
            passageControls(id)
                .transition(.scale(scale: 0.9, anchor: .trailing).combined(with: .opacity))
        }
    }

    private var menuButton: some View {
        Button {
            Haptics.soft()
            router.menuOpen = true
        } label: {
            EmptyView()
        }
        .buttonStyle(MenuPressStyle(side: height))
        .glassBackground(Circle(), interactive: true)
        .zoomSource("menu", in: zoomNamespace)
        .accessibilityLabel("Menu")
        .accessibilityHint("Settings, your data and how Sumi works")
        .accessibilityShowsLargeContentViewer {
            Label("Menu", systemImage: "line.3.horizontal")
        }
    }

    /// A kanji's controls: save and write share a capsule; the one thing
    /// to do next — watch every reel about it, or line it up to learn —
    /// has its own, in the accent.
    private func kanjiControls(_ glyph: String) -> some View {
        let saved: Bool = store.isSaved(glyph)
        let started: Bool = store.isStarted(glyph)
        let queued: Bool = store.data.priority.first == glyph
        let next: String = started ? "Watch" : (queued ? "Queued" : "Learn next")
        return HStack(spacing: NavMetrics.gap) {
            HStack(spacing: 0) {
                Button {
                    withAnimation(Motion.flick) { store.toggleSaved(glyph) }
                    Haptics.saved()
                } label: {
                    BarItem(title: saved ? "Saved" : "Save", symbol: "bookmark", active: saved,
                            bounce: saved ? 1 : 0)
                }
                .buttonStyle(PressableStyle(scale: 0.92))
                .accessibilityLabel(saved ? "Remove from saved" : "Save")
                Button {
                    Haptics.tap()
                    router.strokeToken += 1
                } label: {
                    BarItem(title: "Strokes", symbol: "pencil.tip", bounce: router.strokeToken)
                }
                .buttonStyle(PressableStyle(scale: 0.92))
                .accessibilityLabel("Play stroke order and sound")
            }
            .padding(.horizontal, 5)
            .frame(width: 128, height: NavMetrics.height)
            .glassBackground(Capsule(), interactive: true)

            Button {
                if started {
                    if let launch = store.watchLaunch(glyph) {
                        Haptics.soft()
                        router.session = launch
                    }
                } else {
                    Haptics.tap()
                    store.prioritize(glyph)
                }
            } label: {
                Text(next)
                    .font(.headline)
                    .foregroundStyle(Palette.onAccent)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .padding(.horizontal, Space.xs)
                    .frame(maxWidth: .infinity)
                    .frame(height: NavMetrics.height)
                    .contentShape(Capsule())
            }
            .buttonStyle(PressableStyle(scale: 0.97))
            .prominentCapsule()
            .disabled(!started && queued)
            // Unfolding from the edge, the next step arrives a beat after
            // the tools (staggering).
            .modifier(Unveil(order: 1, rise: 0, soften: 0))
        }
    }

    /// A text's controls — how much help to read with: hear it, show or
    /// hide the readings, show or hide the English.
    private func passageControls(_ id: String) -> some View {
        let furigana: Bool = store.data.settings.furigana != .off
        return HStack(spacing: 0) {
            Button {
                listen(id)
            } label: {
                BarItem(title: router.listening ? "Stop" : "Listen",
                        symbol: router.listening ? "stop" : "speaker.wave.2",
                        active: router.listening, bounce: router.listening ? 1 : 0)
            }
            .buttonStyle(PressableStyle(scale: 0.92))
            .modifier(Unveil(order: 0, rise: 4, soften: 0))
            Button {
                Haptics.tick()
                withAnimation(Motion.settle) { router.toggleFurigana(store) }
            } label: {
                BarItem(title: "Furigana", symbol: "textformat", active: furigana, glyph: "あ")
            }
            .buttonStyle(PressableStyle(scale: 0.92))
            .modifier(Unveil(order: 1, rise: 4, soften: 0))
            .accessibilityLabel("Furigana")
            .accessibilityValue(furigana ? "On" : "Off")
            Button {
                Haptics.tick()
                withAnimation(Motion.settle) { router.translation.toggle() }
            } label: {
                BarItem(title: "English", symbol: "character.bubble", active: router.translation,
                        bounce: router.translation ? 1 : 0)
            }
            .buttonStyle(PressableStyle(scale: 0.92))
            .modifier(Unveil(order: 2, rise: 4, soften: 0))
            .accessibilityLabel("English translation")
            .accessibilityValue(router.translation ? "On" : "Off")
        }
        .padding(.horizontal, 5)
        .frame(maxWidth: .infinity)
        .frame(height: NavMetrics.height)
        .glassBackground(Capsule(), interactive: true)
    }

    private func listen(_ id: String) {
        if router.listening {
            Speaker.shared.stop()
            router.listening = false
            return
        }
        guard let passage = store.library.passages.first(where: { $0.id == id }) else { return }
        Haptics.tap()
        let router = self.router
        Speaker.shared.onFinish = { [weak router] in
            router?.listening = false
        }
        Speaker.shared.say(passage.lines.map { Ruby.spoken($0.jp) }.joined(separator: "\n"))
        router.listening = true
    }
}

// MARK: Home

/// Kanji whose page has already written itself since the app opened. The
/// second visit opens on the finished glyph: what is seen often should
/// move less (frequency of use).
enum Greeted {
    static var kanji = Set<String>()
}

/// Everything about one kanji, told top to bottom like a short story: the
/// glyph on its own sheet of practice paper, written as you arrive; then
/// numbered sections — what it means and how it sounds, a way to remember
/// it, how it is written stroke by stroke, real words, a real sentence.
/// Each section is announced by a rule that draws itself as it scrolls
/// into view. Anything with a sound plays when tapped.
struct KanjiArticle: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var router: Router
    let glyph: String
    var detailed = false
    var autoplayStrokes = false
    @State private var holding = false
    @State private var autoplaying = false
    @State private var arriving = false
    @State private var arrived = false
    @State private var burst = false
    @State private var burstToken = 0
    @State private var editingHook = false
    @State private var hookDraft = ""
    @FocusState var hookFocused: Bool
    @ScaledMetric(relativeTo: .largeTitle) private var glyphSize: CGFloat = 150
    @ScaledMetric(relativeTo: .caption2) private var labelWidth: CGFloat = 36
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// The sections a kanji can have, in reading order.
    private enum Chapter: Int {
        case meaning, hook, strokes, words, sentence, notes
    }

    var body: some View {
        if let kanji = store.library.byGlyph[glyph] {
            VStack(alignment: .leading, spacing: Space.xxl) {
                hero(kanji)
                identity(kanji)
                hook(kanji)
                if !kanji.strokePaths.isEmpty { strokeOrder(kanji) }
                if !kanji.words.isEmpty { words(kanji) }
                if !kanji.sentence.isEmpty { sentence(kanji) }
                if detailed { notes(kanji) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .onChange(of: autoplayStrokes) { _, active in
                if active { autoplay(kanji) }
            }
            .onChange(of: router.strokeToken) { _, _ in
                autoplay(kanji)
            }
            .onAppear { arrive(kanji) }
        }
    }

    /// The kanji numeral for a section: its place among the sections this
    /// kanji actually has.
    private func ordinal(_ chapter: Chapter, _ kanji: Kanji) -> String {
        var present: [Chapter] = [.meaning, .hook]
        if !kanji.strokePaths.isEmpty { present.append(.strokes) }
        if !kanji.words.isEmpty { present.append(.words) }
        if !kanji.sentence.isEmpty { present.append(.sentence) }
        present.append(.notes)
        let index = present.firstIndex(of: chapter) ?? 0
        return SectionHeader.numerals[min(index, SectionHeader.numerals.count - 1)]
    }

    // MARK: Hero

    private func hero(_ kanji: Kanji) -> some View {
        VStack(spacing: Space.m) {
            heroSheet(kanji)
                .visualEffect { content, proxy in
                    let y = proxy.frame(in: .scrollView).minY
                    let pulled: CGFloat = y < 0 ? y : 0
                    return content
                        .scaleEffect(max(0.82, 1 + pulled / 900), anchor: .top)
                        .offset(y: -pulled * 0.25)
                        .opacity(Double(max(0.35, 1 + pulled / 500)))
                }
            metaChips(kanji)
            if !kanji.strokePaths.isEmpty && !store.data.settings.coachTips {
                Text("Hold for strokes and sound · double-tap to save")
                    .font(.footnote)
                    .foregroundStyle(Palette.ink2)
                    .multilineTextAlignment(.center)
            }
        }
        .frame(maxWidth: .infinity)
        .id("hero")
    }

    /// Seconds per stroke for the writing that greets you: quick enough
    /// that even twenty strokes arrive in a breath.
    private func greetingPace(_ kanji: Kanji) -> Double {
        min(StrokeOrderView.perStroke, 1.3 / Double(max(kanji.strokePaths.count, 1)))
    }

    /// The glyph on practice paper, lifted off the page. Hold to watch it
    /// written and hear it; double-tap to save it.
    private func heroSheet(_ kanji: Kanji) -> some View {
        let side = min(glyphSize, 200)
        let shape = RoundedRectangle(cornerRadius: Radius.sheet, style: .continuous)
        let saveName: String = store.isSaved(kanji.glyph) ? "Remove from saved" : "Save"
        let greeting: Bool = arriving && !holding && !autoplaying
        return ZStack {
            GuideGrid()
                .padding(Space.l)
            StrokeGlyph(kanji: kanji, size: side, playing: holding || autoplaying || arriving, loops: holding,
                        pace: greeting ? greetingPace(kanji) : StrokeOrderView.perStroke)
            if burst {
                SaveBurst(saved: store.isSaved(kanji.glyph))
                    .id(burstToken)
            }
        }
        .frame(width: side * 1.5, height: side * 1.5)
        .background {
            ZStack {
                Palette.card
                PaperGrain(strength: 0.8)
            }
        }
        .clipShape(shape)
        .litEdge(shape)
        .background {
            shape.fill(Palette.card)
                .elevation(1)
        }
        .modifier(DeviceTilt(enabled: true, cornerRadius: Radius.sheet))
        .contentShape(shape)
        .onTapGesture(count: 2) { toggleSave(kanji) }
        .onLongPressGesture(minimumDuration: 0.3, maximumDistance: 12, perform: {
            startHold(kanji)
        }, onPressingChanged: { pressing in
            if !pressing && holding {
                holding = false
                Haptics.stop()
            }
        })
        .accessibilityAction(named: "Play stroke order and sound") { autoplay(kanji) }
        .accessibilityAction(named: saveName) { toggleSave(kanji) }
    }

    /// Level, strokes and how the character was formed. The level sits on
    /// its own pastel, the same one that lights the page.
    private func metaChips(_ kanji: Kanji) -> some View {
        HStack(spacing: Space.xs) {
            metaChip(kanji.level.label, fill: kanji.level.hue, ink: Palette.ink)
            if kanji.strokes > 0 {
                metaChip(kanji.strokes == 1 ? "1 stroke" : "\(kanji.strokes) strokes")
            }
            if let kind = kanji.kind {
                metaChip("\(kind.japanese) \(kind.title)")
            }
            if store.isSaved(kanji.glyph) {
                Image(systemName: "bookmark.fill")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Palette.accent)
                    .frame(width: 30, height: 28)
                    .background(Palette.accent.opacity(0.12), in: Capsule())
                    .transition(.scale.combined(with: .opacity))
                    .accessibilityLabel("Saved")
            }
        }
        .animation(Motion.flick, value: store.isSaved(kanji.glyph))
    }

    private func metaChip(_ text: String, fill: Color = Palette.fill, ink: Color = Palette.ink2) -> some View {
        MixedText(text, style: .caption, bold: true)
            .foregroundStyle(ink)
            .lineLimit(1)
            .padding(.horizontal, Space.s)
            .frame(height: 28)
            .background(fill, in: Capsule())
    }

    // MARK: Meaning and readings

    private func identity(_ kanji: Kanji) -> some View {
        VStack(alignment: .leading, spacing: Space.m) {
            SectionHeader(title: "Meaning", ordinal: ordinal(.meaning, kanji))
            Text(kanji.meaningList.capitalizedFirst)
                .font(.display(.largeTitle, weight: .bold))
                .tracking(Tracking.display)
                .foregroundStyle(Palette.ink)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            VStack(alignment: .leading, spacing: Space.s) {
                if !kanji.on.isEmpty {
                    readingRow("On", kanji.on.joined(separator: "・"))
                }
                if !kanji.kun.isEmpty {
                    readingRow("Kun", kunLine(kanji))
                }
            }
        }
    }

    /// One reading family: a small label, then the readings; tap to hear.
    private func readingRow(_ label: String, _ value: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: Space.s) {
            Text(label.uppercased())
                .font(.caption2.weight(.bold))
                .tracking(0.8)
                .foregroundStyle(Palette.accent)
                .frame(width: labelWidth, alignment: .leading)
            Text(value)
                .font(.jp(19, face: store.data.settings.face, relativeTo: .body))
                .foregroundStyle(Palette.ink)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: Space.s)
            Image(systemName: "speaker.wave.2")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Palette.ink3)
                .accessibilityHidden(true)
        }
        .contentShape(Rectangle())
        .onTapGesture { Speaker.shared.say(value) }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityHint("Plays the readings")
    }

    private func kunLine(_ kanji: Kanji) -> String {
        kanji.kun.map { reading -> String in
            let split = splitKun(reading.replacingOccurrences(of: "-", with: ""))
            return split.okurigana.isEmpty ? split.stem : "\(split.stem)(\(split.okurigana))"
        }
        .joined(separator: "・")
    }

    // MARK: Hook

    private func hook(_ kanji: Kanji) -> some View {
        let own = store.note(for: kanji.glyph)
        return VStack(alignment: .leading, spacing: Space.s) {
            SectionHeader(title: own.isEmpty ? "Memory hook" : "Your hook", ordinal: ordinal(.hook, kanji))
            VStack(alignment: .leading, spacing: Space.m) {
                if !kanji.parts.isEmpty {
                    FlowLayout(spacing: Space.xs, lineSpacing: Space.xs) {
                        ForEach(kanji.parts, id: \.self) { part in
                            partChip(part)
                        }
                    }
                }
                if editingHook {
                    hookEditor(kanji)
                } else {
                    MixedText(own.isEmpty ? kanji.mnemonic : own, style: .body)
                        .foregroundStyle(Palette.ink)
                        .lineSpacing(5)
                        .fixedSize(horizontal: false, vertical: true)
                    Button(own.isEmpty ? "Write your own" : "Edit your own") {
                        hookDraft = own
                        withAnimation(Motion.settle) { editingHook = true }
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { hookFocused = true }
                    }
                    .font(.subheadline.weight(.semibold))
                    .buttonStyle(.borderless)
                }
            }
            .padding(Space.l)
            .padding(.leading, Space.xxs)
            .frame(maxWidth: .infinity, alignment: .leading)
            .modifier(SheetSurface())
            .overlay(alignment: .leading) {
                Capsule()
                    .fill(Palette.accent.gradient)
                    .frame(width: 3)
                    .padding(.vertical, Space.l)
                    .padding(.leading, Space.xs)
                    .allowsHitTesting(false)
            }
        }
    }

    private func partChip(_ part: Part) -> some View {
        HStack(spacing: Space.xxs) {
            Text(part.glyph)
                .font(.jp(17, bold: true, face: store.data.settings.face, relativeTo: .body))
                .foregroundStyle(Palette.ink)
            Text(part.meaning)
                .font(.footnote.weight(.medium))
                .foregroundStyle(Palette.ink2)
        }
        .padding(.horizontal, Space.s)
        .frame(minHeight: 32)
        .background(Palette.fill, in: Capsule())
        .accessibilityElement(children: .combine)
    }

    private func hookEditor(_ kanji: Kanji) -> some View {
        VStack(alignment: .leading, spacing: Space.s) {
            TextField("A picture or story that makes it stick for you", text: $hookDraft, axis: .vertical)
                .lineLimit(2...6)
                .focused($hookFocused)
                .padding(Space.s)
                .well(radius: Radius.control)
                .overlay {
                    RoundedRectangle(cornerRadius: Radius.control, style: .continuous)
                        .stroke(Palette.accent.opacity(hookFocused ? 0.6 : 0), lineWidth: 1.5)
                }
                .animation(Motion.settle, value: hookFocused)
            HStack {
                Button("Cancel") {
                    withAnimation(Motion.settle) { editingHook = false }
                }
                .foregroundStyle(Palette.ink2)
                Spacer()
                Button("Save") {
                    store.setNote(hookDraft, for: kanji.glyph)
                    withAnimation(Motion.settle) { editingHook = false }
                    Haptics.tap()
                }
                .fontWeight(.semibold)
            }
            .font(.subheadline)
            .buttonStyle(.borderless)
            .frame(minHeight: Metrics.minTap)
        }
        .transition(.blurFade)
    }

    // MARK: Stroke order

    /// The kanji built up one stroke at a time, as a strip to run a finger
    /// along (筆順) — the way a dictionary prints it. Each cell adds one
    /// stroke, the newest in the accent with a dot where the brush lands.
    private func strokeOrder(_ kanji: Kanji) -> some View {
        let strokes: [Path] = kanji.strokePaths.map { SVGPath.parse($0) }
        let count = strokes.count
        return VStack(alignment: .leading, spacing: Space.s) {
            SectionHeader(title: "Stroke order", trailing: count == 1 ? "1 stroke" : "\(count) strokes",
                          ordinal: ordinal(.strokes, kanji))
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: Space.xs) {
                    ForEach(1...max(count, 1), id: \.self) { step in
                        StrokeStep(strokes: strokes, upTo: step)
                            .scrollTransition(.interactive, axis: .horizontal) { content, phase in
                                content
                                    .opacity(1 - abs(phase.value) * 0.6)
                                    .scaleEffect(CGFloat(1 - abs(phase.value) * 0.12))
                            }
                    }
                }
                .padding(.horizontal, Space.l)
                .padding(.vertical, Space.xxs)
            }
            .frame(height: 70)
            .padding(.horizontal, -Space.l)
            .accessibilityElement()
            .accessibilityLabel("Stroke order in \(count) steps")
            .accessibilityHint("Use Write in the bar to watch it drawn")
        }
    }

    // MARK: Words and sentence

    private func words(_ kanji: Kanji) -> some View {
        VStack(alignment: .leading, spacing: Space.s) {
            SectionHeader(title: "Words", trailing: "\(kanji.words.count)", ordinal: ordinal(.words, kanji))
            VStack(spacing: 0) {
                ForEach(Array(kanji.words.enumerated()), id: \.element.id) { pair in
                    wordRow(pair.element, kanji: kanji)
                    if pair.offset < kanji.words.count - 1 {
                        Divider()
                            .padding(.leading, Space.l)
                    }
                }
            }
            .modifier(SheetSurface())
        }
    }

    /// Word and reading stacked on the left, meaning on the right: the eye
    /// runs down the Japanese column, and nothing has to truncate.
    private func wordRow(_ word: Word, kanji: Kanji) -> some View {
        HStack(alignment: .center, spacing: Space.m) {
            VStack(alignment: .leading, spacing: 2) {
                jpText(word.word, highlight: kanji.glyph, size: 21, face: store.data.settings.face, fixed: false)
                Text(word.readings.joined(separator: " / "))
                    .font(.jp(13, relativeTo: .footnote))
                    .foregroundStyle(Palette.ink2)
            }
            .fixedSize(horizontal: true, vertical: false)
            Spacer(minLength: Space.s)
            Text(word.meaning)
                .font(.subheadline)
                .foregroundStyle(Palette.ink2)
                .multilineTextAlignment(.trailing)
                .fixedSize(horizontal: false, vertical: true)
            Image(systemName: "speaker.wave.2")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Palette.ink3)
                .accessibilityHidden(true)
        }
        .padding(.horizontal, Space.l)
        .padding(.vertical, Space.s)
        .frame(minHeight: Metrics.minTap + 8)
        .contentShape(Rectangle())
        .onTapGesture { Speaker.shared.say(word.primaryReading) }
        .hoverEffect(.highlight)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityHint("Plays the pronunciation")
    }

    private func sentence(_ kanji: Kanji) -> some View {
        VStack(alignment: .leading, spacing: Space.s) {
            SectionHeader(title: "In a sentence", ordinal: ordinal(.sentence, kanji))
            VStack(alignment: .leading, spacing: Space.s) {
                RubyText(markup: kanji.sentence, size: 20, highlight: kanji.glyph)
                Text(kanji.translation)
                    .font(.subheadline)
                    .foregroundStyle(Palette.ink2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(Space.l)
            .frame(maxWidth: .infinity, alignment: .leading)
            .modifier(SheetSurface())
            .contentShape(Rectangle())
            .onTapGesture { Speaker.shared.say(Ruby.spoken(kanji.sentence)) }
            .accessibilityAddTraits(.isButton)
            .accessibilityHint("Plays the sentence")
        }
    }

    // MARK: Notes

    @ViewBuilder
    private func notes(_ kanji: Kanji) -> some View {
        let confusions = store.library.confusions(for: kanji.glyph)
        let usage = kanji.usage ?? ""
        let memory = store.memoryLine(for: kanji.glyph)
        if !usage.isEmpty || !confusions.isEmpty || memory != nil || kanji.kind != nil {
            VStack(alignment: .leading, spacing: Space.m) {
                SectionHeader(title: "Notes", ordinal: ordinal(.notes, kanji))
                if let kind = kanji.kind {
                    noteLine(symbol: "seal", text: "\(kind.japanese) · \(kind.title). \(kind.explanation)")
                }
                if !usage.isEmpty {
                    noteLine(symbol: "text.bubble", text: usage)
                }
                ForEach(confusions) { confusion in
                    noteLine(symbol: "square.on.square", text: confusion.tip)
                }
                if let memory = memory {
                    noteLine(symbol: "brain.head.profile", text: memory)
                }
            }
        }
    }

    private func noteLine(symbol: String, text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: Space.s) {
            Image(systemName: symbol)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Palette.ink3)
                .frame(width: 20)
            MixedText(text, style: .subheadline)
                .foregroundStyle(Palette.ink2)
                .lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true)
        }
        .scrollReveal(rise: 10)
    }

    // MARK: Actions

    /// The first time the page appears the glyph is written once, quickly
    /// and in silence — the kanji introducing itself. Sound and the taps
    /// that mark each stroke are kept for when they're asked for.
    private func arrive(_ kanji: Kanji) {
        if autoplayStrokes {
            autoplay(kanji)
            return
        }
        guard !arrived, !reduceMotion, !kanji.strokePaths.isEmpty,
              !Greeted.kanji.contains(kanji.glyph) else { return }
        arrived = true
        Greeted.kanji.insert(kanji.glyph)
        let time = greetingPace(kanji) * Double(kanji.strokePaths.count) + 0.4
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
            arriving = true
            DispatchQueue.main.asyncAfter(deadline: .now() + time) {
                arriving = false
            }
        }
    }

    /// Hold: the strokes draw while the word is spoken, a soft tap marking
    /// each stroke — the same as in the study feed.
    private func startHold(_ kanji: Kanji) {
        if let reading = kanji.words.first?.primaryReading { Speaker.shared.say(reading) }
        if !store.data.settings.coachTips { store.data.settings.coachTips = true }
        guard !kanji.strokePaths.isEmpty else { return }
        arriving = false
        holding = true
        Haptics.strokes(count: kanji.strokePaths.count, interval: StrokeOrderView.perStroke)
    }

    private func autoplay(_ kanji: Kanji) {
        if let reading = kanji.words.first?.primaryReading { Speaker.shared.say(reading) }
        guard !kanji.strokePaths.isEmpty else { return }
        arriving = false
        autoplaying = false
        // A beat, so a second request restarts the writing from its first stroke.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
            autoplaying = true
            Haptics.strokes(count: kanji.strokePaths.count, interval: StrokeOrderView.perStroke)
            let token = router.strokeToken
            DispatchQueue.main.asyncAfter(deadline: .now() + StrokeOrderView.duration(for: kanji.strokePaths.count)) {
                if router.strokeToken == token { autoplaying = false }
            }
        }
    }

    private func toggleSave(_ kanji: Kanji) {
        withAnimation(Motion.flick) { store.toggleSaved(kanji.glyph) }
        Haptics.saved()
        burstToken += 1
        let token = burstToken
        burst = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
            if burstToken == token {
                withAnimation(.easeOut(duration: 0.2)) { burst = false }
            }
        }
    }
}

// MARK: Library

extension Store {
    /// The level being worked on: the first one that still holds a kanji
    /// not yet known. Its pastel lights the library.
    var currentLevel: JLPTLevel {
        let levels = library.levelsWithContent
        for level in levels {
            if library.kanjiList(for: level).contains(where: { stage(of: $0.glyph) < .known }) {
                return level
            }
        }
        return levels.last ?? .n5
    }
}

/// Every kanji, level by level. Each level is introduced by its name on a
/// chip of its own pastel and a rule that is also its progress — the part
/// already known drawn in the accent. A tile pressed into the page hasn't
/// been started; one lying on it has, and its ink deepens as it settles.
struct LibraryView: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var router: Router
    @Environment(\.zoomNamespace) private var zoomNamespace
    @State private var shelf: Shelf = .all
    @State private var query = ""
    @State private var sense = ScrollSense()
    @FocusState private var searching: Bool
    /// The tiles have settled in once; they don't do it again.
    @State private var cascade = false

    enum Shelf: String, CaseIterable, Identifiable {
        case all = "All"
        case saved = "Saved"
        var id: String { rawValue }
    }

    private let columns = [GridItem(.adaptive(minimum: 64, maximum: 92), spacing: Space.xs)]

    private var trimmed: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }

    /// Search accepts the kanji, an English meaning, or a reading in kana or
    /// romaji.
    private var kanjiResults: [Kanji] {
        let q = trimmed
        guard !q.isEmpty else { return store.library.kanji }
        let lower = q.lowercased()
        let kana = Kana.normalize(Romaji.toHiragana(lower, final: true))
        let hasKana = !kana.isEmpty && kana.allSatisfy { $0.isJapanese }
        return store.library.kanji.filter { k in
            if k.glyph == q || k.words.contains(where: { $0.word.contains(q) }) { return true }
            if k.meanings.contains(where: { $0.lowercased().contains(lower) }) { return true }
            guard hasKana else { return false }
            if (k.on + k.kun).contains(where: { Kana.normalize($0).hasPrefix(kana) }) { return true }
            return k.words.contains { word in word.readings.contains { Kana.normalize($0).hasPrefix(kana) } }
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.xl) {
                VStack(alignment: .leading, spacing: Space.s) {
                    searchField
                    shelfRow
                }
                Group {
                    switch shelf {
                    case .all:
                        kanjiSection
                    case .saved:
                        savedSection
                    }
                }
                .transition(.blurFade)
            }
            .padding(.horizontal, Space.l)
            .padding(.top, Space.xs)
            .padding(.bottom, NavMetrics.clearance + Space.l)
            .frame(maxWidth: Metrics.gridWidth)
            .frame(maxWidth: .infinity)
            .background(alignment: .top) {
                ScrollProbe { y in
                    if let down = sense.update(y) { router.scrolled(down: down) }
                }
            }
        }
        .onScrollTravel { y in
            if let down = sense.update(y, rest: 0) { router.scrolled(down: down) }
        }
        .scrollDismissesKeyboard(.immediately)
        .defaultScrollAnchor(Showcase.anchor)
        .background {
            AmbientBackground(wash: store.currentLevel.wash, animated: false)
        }
        .navigationTitle("Kanji")
        .onAppear {
            sense.resume()
            if !cascade { cascade = true }
        }
    }

    /// A well to type into: the kanji itself, a meaning, or a reading.
    private var searchField: some View {
        HStack(spacing: Space.xs) {
            Image(systemName: "magnifyingglass")
                .font(.body.weight(.medium))
                .foregroundStyle(searching ? Palette.accent : Palette.ink3)
                .accessibilityHidden(true)
            TextField("Kanji, meaning or reading", text: $query)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.search)
                .focused($searching)
            if !query.isEmpty {
                Button {
                    query = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.body)
                        .foregroundStyle(Palette.ink3)
                        .frame(width: 30, height: Metrics.minTap)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Clear search")
                .transition(.scale(scale: 0.6).combined(with: .opacity))
            }
        }
        .padding(.leading, Space.m)
        .padding(.trailing, query.isEmpty ? Space.m : Space.xs)
        .frame(height: Metrics.minTap + 2)
        .well(Capsule())
        .overlay {
            Capsule()
                .stroke(Palette.accent.opacity(searching ? 0.6 : 0), lineWidth: 1.5)
                .allowsHitTesting(false)
        }
        .animation(Motion.settle, value: searching)
        .animation(Motion.settle, value: query.isEmpty)
    }

    /// All or saved, and how many are showing.
    private var shelfRow: some View {
        let options: [SlidePill<Shelf>.Option] = [
            SlidePill<Shelf>.Option(value: .all, title: "All"),
            SlidePill<Shelf>.Option(value: .saved, title: "Saved")
        ]
        let count: Int = shelf == .all ? kanjiResults.count : store.savedKanji.count
        return HStack(spacing: Space.s) {
            SlidePill<Shelf>(label: "Show", options: options, selection: $shelf, compact: true)
                .fixedSize()
            Spacer(minLength: Space.s)
            Text(count == 1 ? "1 kanji" : "\(count) kanji")
                .font(.footnote.weight(.medium))
                .monospacedDigit()
                .foregroundStyle(Palette.ink2)
                .contentTransition(.numericText(value: Double(count)))
                .animation(Motion.settle, value: count)
        }
    }

    @ViewBuilder
    private var kanjiSection: some View {
        let results = kanjiResults
        if results.isEmpty {
            ContentUnavailableView.search(text: trimmed)
        } else {
            VStack(alignment: .leading, spacing: Space.xxl) {
                ForEach(store.library.levelsWithContent) { level in
                    let inLevel = results.filter { $0.level == level }
                    if !inLevel.isEmpty {
                        levelBlock(level, kanji: inLevel)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var savedSection: some View {
        let results = kanjiResults
        let saved = store.savedKanji.filter { trimmed.isEmpty || results.contains($0) }
        if saved.isEmpty {
            ContentUnavailableView("Nothing saved yet", systemImage: "bookmark",
                                   description: Text("Swipe left on a reel, or double-tap a kanji, to keep it here."))
        } else {
            VStack(alignment: .leading, spacing: Space.xl) {
                grid(saved)
                Button("Watch saved") {
                    // The Saved feed on Today: only these, endless, ungraded.
                    router.feedScope = .saved
                    router.path = []
                    router.tab = .today
                }
                .buttonStyle(PillStyle(prominent: true))
                .frame(maxWidth: Metrics.actionWidth)
                .frame(maxWidth: .infinity)
            }
        }
    }

    /// Each tile opens into its kanji and, on the way back, the kanji
    /// folds into its tile again. The first time the library is shown the
    /// tiles settle in one after another, and the kanji you'll learn next
    /// stands apart from all the others (Von Restorff).
    private func grid(_ kanji: [Kanji]) -> some View {
        let next: String? = store.lessonQueue.first?.glyph
        return LazyVGrid(columns: columns, spacing: Space.xs) {
            ForEach(Array(kanji.enumerated()), id: \.element.id) { index, k in
                Button {
                    searching = false
                    router.open(.kanji(k.glyph))
                } label: {
                    GlyphCell(kanji: k, isNext: k.glyph == next)
                }
                .buttonStyle(PressableStyle(scale: 0.92))
                .contentShape(.contextMenuPreview, RoundedRectangle(cornerRadius: Radius.tile, style: .continuous))
                .contextMenu {
                    tileMenu(k)
                } preview: {
                    KanjiPeek(kanji: k, face: store.data.settings.face)
                }
                .zoomSource("kanji:" + k.glyph, in: zoomNamespace)
                .scrollTransition(.interactive, axis: .vertical) { content, phase in
                    content
                        .opacity(1 - abs(phase.value) * 0.65)
                        .scaleEffect(CGFloat(1 - abs(phase.value) * 0.14))
                        .blur(radius: CGFloat(abs(phase.value)) * 2)
                        .offset(y: CGFloat(phase.value) * 12)
                }
                .modifier(Cascade(shown: cascade, index: index))
            }
        }
    }

    /// Holding a tile lifts a glance at the kanji out of it, with the two
    /// things most often done to one — for anyone who'd rather not open
    /// the page.
    @ViewBuilder
    private func tileMenu(_ k: Kanji) -> some View {
        let saved: Bool = store.isSaved(k.glyph)
        Button {
            store.toggleSaved(k.glyph)
            Haptics.saved()
        } label: {
            Label(saved ? "Remove from saved" : "Save", systemImage: saved ? "bookmark.slash" : "bookmark")
        }
        if store.isStarted(k.glyph) {
            Button {
                if let launch = store.watchLaunch(k.glyph) { router.session = launch }
            } label: {
                Label("Watch", systemImage: "play.square.stack")
            }
        } else {
            Button {
                store.prioritize(k.glyph)
            } label: {
                Label("Learn next", systemImage: "plus.circle")
            }
        }
    }

    /// A level: its name on its own pastel, how much of it is known, and
    /// a rule across the page that is also that progress.
    private func levelBlock(_ level: JLPTLevel, kanji: [Kanji]) -> some View {
        let all = store.library.kanjiList(for: level)
        let known = all.filter { store.stage(of: $0.glyph) >= .known }.count
        let share: CGFloat = all.isEmpty ? 0 : CGFloat(known) / CGFloat(all.count)
        return VStack(alignment: .leading, spacing: Space.m) {
            VStack(alignment: .leading, spacing: Space.s) {
                HStack(alignment: .center, spacing: Space.s) {
                    Text(level.label)
                        .font(.display(.title3, weight: .bold))
                        .tracking(Tracking.title)
                        .foregroundStyle(Palette.ink)
                        .padding(.horizontal, Space.s)
                        .frame(minHeight: 34)
                        .background(level.hue, in: Capsule())
                    Text(level.name)
                        .font(.headline)
                        .foregroundStyle(Palette.ink)
                        .lineLimit(1)
                    Spacer(minLength: Space.s)
                    Text("\(known) of \(all.count) known")
                        .font(.footnote.weight(.medium))
                        .monospacedDigit()
                        .foregroundStyle(Palette.ink2)
                        .lineLimit(1)
                        .contentTransition(.numericText(value: Double(known)))
                }
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.isHeader)
                ProgressRule(share: share)
            }
            grid(kanji)
        }
    }
}

/// A rule across the page that is also a measure: the whole line is the
/// level, the part in the accent is what's known. It draws itself from
/// the leading edge as it scrolls into view.
struct ProgressRule: View {
    let share: CGFloat

    var body: some View {
        GeometryReader { geo in
            let filled: CGFloat = share > 0 ? max(geo.size.width * min(share, 1), 6) : 0
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(Palette.ink.opacity(0.08))
                Capsule()
                    .fill(Palette.accent.gradient)
                    .frame(width: filled)
                    .scrollTransition(.animated(Motion.draw)) { content, phase in
                        content.scaleEffect(x: phase.isIdentity ? 1 : 0, y: 1, anchor: .leading)
                    }
            }
        }
        .frame(height: 3)
        .animation(Motion.settle, value: share)
        .accessibilityHidden(true)
    }
}

/// Short texts. The one you can already read most of comes first, set
/// large on a sheet of its own with its opening line; the rest follow as
/// rows. The ring on each shows how much of it you can read today.
struct ReadView: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var router: Router
    @Environment(\.zoomNamespace) private var zoomNamespace
    @State private var sense = ScrollSense()

    /// Unread before read, then the most readable first.
    private var results: [Passage] {
        let read = Set(store.data.readPassages)
        return store.library.passages.sorted { lhs, rhs in
            let lhsRead = read.contains(lhs.id)
            let rhsRead = read.contains(rhs.id)
            if lhsRead != rhsRead { return !lhsRead }
            return store.coverage(of: lhs) > store.coverage(of: rhs)
        }
    }

    var body: some View {
        let texts = results
        ScrollView {
            VStack(alignment: .leading, spacing: Space.xl) {
                Text("Texts you can mostly read come first. Tap any word to look it up.")
                    .font(.subheadline)
                    .foregroundStyle(Palette.ink2)
                    .fixedSize(horizontal: false, vertical: true)
                if let first = texts.first {
                    Button {
                        router.open(.passage(first.id))
                    } label: {
                        PassageFeature(passage: first)
                    }
                    .buttonStyle(SheetPressStyle(radius: Radius.sheet, grain: true))
                    .zoomSource("passage:" + first.id, in: zoomNamespace)
                } else {
                    ContentUnavailableView("No texts yet", systemImage: "book",
                                           description: Text("Texts arrive with content packs. Import one from the menu."))
                }
                if texts.count > 1 {
                    VStack(alignment: .leading, spacing: Space.s) {
                        SectionHeader(title: "More to read", trailing: "\(texts.count - 1)")
                            .padding(.bottom, Space.xxs)
                        ForEach(Array(texts.dropFirst())) { passage in
                            Button {
                                router.open(.passage(passage.id))
                            } label: {
                                PassageRow(passage: passage)
                            }
                            .buttonStyle(SheetPressStyle())
                            .zoomSource("passage:" + passage.id, in: zoomNamespace)
                            .scrollReveal(rise: 10)
                        }
                    }
                }
            }
            .padding(.horizontal, Space.l)
            .padding(.top, Space.xs)
            .padding(.bottom, NavMetrics.clearance + Space.l)
            .frame(maxWidth: Metrics.readableWidth + 80)
            .frame(maxWidth: .infinity)
            .background(alignment: .top) {
                ScrollProbe { y in
                    if let down = sense.update(y) { router.scrolled(down: down) }
                }
            }
        }
        .onScrollTravel { y in
            if let down = sense.update(y, rest: 0) { router.scrolled(down: down) }
        }
        .defaultScrollAnchor(Showcase.anchor)
        .background {
            AmbientBackground(wash: .read, animated: false)
        }
        .navigationTitle("Read")
        .onAppear { sense.resume() }
    }
}

/// A kanji in the library, on its own small tile. A kanji not yet started
/// is pressed into the paper; once started, its tile lies on top, and its
/// ink deepens as it settles in memory — faint at first, full black once
/// known — so progress is visible without a single chart.
struct GlyphCell: View {
    @EnvironmentObject var store: Store
    let kanji: Kanji
    /// The kanji the next lesson will teach: the one tile drawn in the
    /// accent among dozens of quiet ones, so the eye finds where the work
    /// continues without a word of explanation (Von Restorff).
    var isNext = false
    @Environment(\.colorScheme) private var scheme

    private func inkOpacity(_ stage: Stage) -> Double {
        switch stage {
        case .new: return 0.24
        case .learning: return 0.48
        case .familiar: return 0.72
        case .known, .mastered: return 1
        }
    }

    var body: some View {
        let stage = store.stage(of: kanji.glyph)
        let raised = stage != .new
        let shape = RoundedRectangle(cornerRadius: Radius.tile, style: .continuous)
        Text(kanji.glyph)
            .font(.jp(30, face: store.data.settings.face, relativeTo: .title))
            .foregroundStyle(Palette.ink.opacity(isNext ? 0.66 : inkOpacity(stage)))
            .frame(maxWidth: .infinity, minHeight: 66)
            .background {
                if raised {
                    shape.fill(Palette.card)
                        .elevation(0.35)
                } else {
                    shape.fill(Palette.well.shadow(.inner(color: Palette.shadow.opacity(scheme == .dark ? 0.7 : 0.08),
                                                          radius: 3, x: 0, y: 1)))
                }
            }
            .litEdge(shape, strength: raised ? 1 : 0)
            .overlay {
                if isNext {
                    shape.strokeBorder(Palette.accent.opacity(0.75), lineWidth: 1.5)
                        .allowsHitTesting(false)
                }
            }
            .overlay(alignment: .bottom) {
                if isNext {
                    Text("NEXT")
                        .font(.system(size: 9, weight: .bold))
                        .tracking(0.9)
                        .foregroundStyle(Palette.accent)
                        .padding(.bottom, 5)
                        .accessibilityHidden(true)
                }
            }
            .overlay(alignment: .topTrailing) {
                if store.isSaved(kanji.glyph) {
                    Image(systemName: "bookmark.fill")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(Palette.accent)
                        .padding(7)
                        .accessibilityHidden(true)
                }
            }
            .contentShape(.hoverEffect, shape)
            .hoverEffect(.lift)
            .contentShape(Rectangle())
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(kanji.glyph), \(kanji.primaryMeaning)")
            .accessibilityValue(isNext ? "Next to learn" : stage.title)
            .accessibilityAddTraits(.isButton)
    }
}

/// A kanji at a glance — the preview that lifts out of a library tile
/// under a long press: the glyph, what it means, how it sounds, and the
/// level it belongs to.
struct KanjiPeek: View {
    let kanji: Kanji
    var face: JPFace = .gothic

    var body: some View {
        VStack(spacing: Space.m) {
            Text(kanji.glyph)
                .font(.jpFixed(112, face: face))
                .foregroundStyle(Palette.ink)
            VStack(spacing: Space.xxs) {
                Text(kanji.meaningList.capitalizedFirst)
                    .font(.display(.title2, weight: .bold))
                    .tracking(Tracking.title)
                    .foregroundStyle(Palette.ink)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                Text(readingLine(kanji))
                    .font(.jp(16, relativeTo: .body))
                    .foregroundStyle(Palette.ink2)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
            }
            Text(kanji.level.label)
                .font(.caption.weight(.bold))
                .foregroundStyle(Palette.ink)
                .padding(.horizontal, Space.s)
                .frame(height: 24)
                .background(kanji.level.hue, in: Capsule())
        }
        .padding(Space.xl)
        .frame(width: 260)
        .background(Palette.card)
    }
}

/// The text to read next, set like the opening of a book: its title in
/// Mincho, its first line, and — bleeding off the corner, a few percent
/// dark — the first kanji of its title at the size of a poster.
struct PassageFeature: View {
    @EnvironmentObject var store: Store
    let passage: Passage

    private var mark: String {
        let title = Ruby.plain(passage.title)
        if let first = title.first(where: { $0.isKanji }) { return String(first) }
        return String(title.prefix(1))
    }

    private func coverageLine(_ value: Double) -> String {
        if value >= 0.999 { return "You can read all of its kanji" }
        if value <= 0 { return "Every kanji here is new" }
        return "You can read \(Format.percent(value)) of its kanji"
    }

    var body: some View {
        let coverage = store.coverage(of: passage)
        let read: Bool = store.data.readPassages.contains(passage.id)
        let shape = RoundedRectangle(cornerRadius: Radius.sheet, style: .continuous)
        VStack(alignment: .leading, spacing: Space.m) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: Space.xs) {
                    Caption(text: read ? "Read again" : "Read next", color: Palette.accent)
                    Text("·")
                        .foregroundStyle(Palette.ink3)
                    Caption(text: "\(passage.level.label) · \(passage.genre)")
                    Spacer(minLength: 0)
                }
                VStack(alignment: .leading, spacing: Space.xxs) {
                    Caption(text: read ? "Read again" : "Read next", color: Palette.accent, lines: 2)
                    Caption(text: "\(passage.level.label) · \(passage.genre)", lines: 2)
                }
            }
            VStack(alignment: .leading, spacing: Space.xxs) {
                Text(Ruby.plain(passage.title))
                    .font(.jp(28, bold: true, face: .mincho, relativeTo: .title))
                    .foregroundStyle(Palette.ink)
                    .fixedSize(horizontal: false, vertical: true)
                Text(passage.titleEN)
                    .font(.display(.title3, weight: .regular))
                    .foregroundStyle(Palette.ink2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let line = passage.lines.first {
                Text(Ruby.plain(line.jp))
                    .font(.jp(16, relativeTo: .body))
                    .foregroundStyle(Palette.ink2)
                    .lineSpacing(5)
                    .lineLimit(2)
            }
            HStack(spacing: Space.s) {
                CoverageRing(value: coverage)
                Text(coverageLine(coverage))
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(Palette.ink2)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: Space.s)
                Image(systemName: "arrow.right")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Palette.accent)
                    .accessibilityHidden(true)
            }
            .padding(.top, Space.xxs)
        }
        .padding(Space.xl)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(alignment: .topTrailing) {
            Text(mark)
                .font(.jpFixed(168, bold: true, face: .mincho))
                .foregroundStyle(Palette.ink.opacity(0.045))
                .offset(x: 34, y: -46)
                .accessibilityHidden(true)
        }
        .clipShape(shape)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }
}

/// A reading text as a row: genre, title, translation, and a ring showing
/// how much of its kanji you already know. The sheet it lies on comes
/// from the button that holds it.
struct PassageRow: View {
    @EnvironmentObject var store: Store
    let passage: Passage

    var body: some View {
        HStack(alignment: .center, spacing: Space.m) {
            VStack(alignment: .leading, spacing: Space.xxs) {
                HStack(spacing: Space.xs) {
                    // Level first, so a long genre is what gives way.
                    Caption(text: "\(passage.level.label) · \(passage.genre)")
                    if store.data.readPassages.contains(passage.id) {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(Palette.matcha)
                            .accessibilityLabel("Read")
                    }
                }
                Text(Ruby.plain(passage.title))
                    .font(.jp(20, bold: true, relativeTo: .title3))
                    .foregroundStyle(Palette.ink)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                Text(passage.titleEN)
                    .font(.subheadline)
                    .foregroundStyle(Palette.ink2)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
            }
            Spacer(minLength: Space.s)
            CoverageRing(value: store.coverage(of: passage))
            Image(systemName: "chevron.right")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Palette.ink3)
                .accessibilityHidden(true)
        }
        .padding(Space.l)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

/// A small ring for "how much of this is known". It draws itself round
/// when it arrives.
struct CoverageRing: View {
    let value: Double
    @State private var drawn = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let share = CGFloat(min(max(value, 0), 1))
        ZStack {
            Circle()
                .stroke(Palette.ink.opacity(0.08), lineWidth: 4)
            Circle()
                .trim(from: 0, to: drawn || reduceMotion ? share : 0)
                .stroke(Palette.accent.gradient, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                .rotationEffect(.degrees(-90))
            Text(Format.percent(value))
                .font(.figure(.caption2, weight: .bold))
                .monospacedDigit()
                .foregroundStyle(Palette.ink2)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .dynamicTypeSize(...DynamicTypeSize.xLarge)
        }
        .frame(width: 46, height: 46)
        .onAppear {
            withAnimation(.easeOut(duration: 0.8).delay(0.2)) { drawn = true }
        }
        .accessibilityElement()
        .accessibilityLabel("\(Format.percent(value)) of its kanji known")
    }
}

/// A kanji's page. The light on the paper is its level's; save, write
/// and practice sit in the bar, in the thumb's reach, and only the rare
/// actions stay behind the ellipsis.
struct KanjiView: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var router: Router
    let glyph: String
    @State private var confirmReset = false
    @State private var sense = ScrollSense()

    private var level: JLPTLevel { store.library.byGlyph[glyph]?.level ?? .n5 }

    /// The toolbar puts its own circle round a symbol on iOS 26.
    private var moreSymbol: String {
        if #available(iOS 26.0, *) { return "ellipsis" }
        return "ellipsis.circle"
    }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                KanjiArticle(glyph: glyph, detailed: true)
                    .padding(.horizontal, Space.l)
                    .padding(.top, Space.s)
                    .padding(.bottom, NavMetrics.clearance + Space.l)
                    .readableColumn()
                    .background(alignment: .top) {
                        ScrollProbe { y in
                            if let down = sense.update(y) { router.scrolled(down: down) }
                        }
                    }
            }
            .onScrollTravel { y in
                if let down = sense.update(y, rest: 0) { router.scrolled(down: down) }
            }
            .scrollDismissesKeyboard(.interactively)
            .defaultScrollAnchor(Showcase.anchor)
            .background {
                AmbientBackground(wash: level.wash, animated: false)
            }
            // Strokes in the bar writes the kanji at the top of the page. If
            // the page has been scrolled, it comes back to the kanji first,
            // so the answer to the tap is always in view (origin awareness).
            .onChange(of: router.strokeToken) { _, _ in
                withAnimation(Motion.settle) { proxy.scrollTo("hero", anchor: .top) }
            }
        }
        .navigationTitle(glyph)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    menuItems
                } label: {
                    Label("More", systemImage: moreSymbol)
                }
            }
        }
        .confirmationDialog("Reset \(glyph)?", isPresented: $confirmReset, titleVisibility: .visible) {
            Button("Reset progress", role: .destructive) { store.resetProgress(for: glyph) }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Its reviews are cleared and it returns to your lessons.")
        }
        .onAppear { sense.resume() }
    }

    /// What isn't in the bar: the things done once, if ever.
    @ViewBuilder
    private var menuItems: some View {
        if store.isStarted(glyph) {
            Button(role: .destructive) {
                confirmReset = true
            } label: {
                Label("Reset progress", systemImage: "arrow.counterclockwise")
            }
        } else {
            Button {
                store.markKnown([glyph])
            } label: {
                Label("I already know it", systemImage: "checkmark")
            }
        }
    }
}

// MARK: Reading

/// A text to read. Its controls — listen, furigana, English — are in the
/// bar, in the thumb's reach, so the page is nothing but the text; each
/// line comes into focus as it scrolls up to be read. The light on the
/// paper is its level's.
struct PassageView: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var router: Router
    let passageID: String
    @State private var lookup: RubyUnit? = nil
    @State private var choice: Int? = nil
    @State private var sense = ScrollSense()

    private var passage: Passage? { store.library.passages.first { $0.id == passageID } }

    var body: some View {
        if let passage = passage {
            ScrollView {
                VStack(alignment: .leading, spacing: Space.xxl) {
                    header(passage)
                    lines(passage)
                    if let notes = passage.notes, !notes.isEmpty { notesView(notes) }
                    if let question = passage.question { questionView(question, passage: passage) }
                }
                .padding(.horizontal, Space.l)
                .padding(.top, Space.s)
                .padding(.bottom, NavMetrics.clearance + Space.l)
                .readableColumn()
                .background(alignment: .top) {
                    ScrollProbe { y in
                        if let down = sense.update(y) { router.scrolled(down: down) }
                    }
                }
            }
            .onScrollTravel { y in
                if let down = sense.update(y, rest: 0) { router.scrolled(down: down) }
            }
            .defaultScrollAnchor(Showcase.anchor)
            .background {
                AmbientBackground(wash: passage.level.wash, animated: false)
            }
            .navigationBarTitleDisplayMode(.inline)
            .sheet(item: $lookup) { unit in
                WordSheet(unit: unit)
                    .environmentObject(store)
                    .presentationDetents([.medium])
                    .sheetChrome()
            }
            .onAppear { sense.resume() }
            .onDisappear {
                if passage.question == nil { store.markRead(passage.id) }
                if router.listening {
                    Speaker.shared.stop()
                    router.listening = false
                }
            }
        } else {
            ContentUnavailableView("Text not found", systemImage: "doc.text")
        }
    }

    /// Genre and level, the title, its English — closed by a rule that
    /// draws itself, the way a title page is.
    private func header(_ passage: Passage) -> some View {
        VStack(alignment: .leading, spacing: Space.m) {
            VStack(alignment: .leading, spacing: Space.s) {
                HStack(spacing: Space.xs) {
                    Text(passage.level.label)
                        .font(.caption.weight(.bold))
                        .foregroundStyle(Palette.ink)
                        .padding(.horizontal, Space.xs)
                        .frame(height: 22)
                        .background(passage.level.hue, in: Capsule())
                    Caption(text: passage.genre, color: Palette.accent)
                }
                RubyText(markup: passage.title, size: 30)
                Text(passage.titleEN)
                    .font(.display(.title3, weight: .regular))
                    .foregroundStyle(Palette.ink2)
            }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            InkRule()
        }
    }

    private func lines(_ passage: Passage) -> some View {
        VStack(alignment: .leading, spacing: Space.xl) {
            ForEach(Array(passage.lines.enumerated()), id: \.offset) { _, line in
                VStack(alignment: .leading, spacing: Space.xs) {
                    if let speaker = line.speaker {
                        Text(Ruby.plain(speaker))
                            .font(.jp(13, bold: true, relativeTo: .caption))
                            .foregroundStyle(Palette.accent)
                    }
                    RubyText(markup: line.jp, size: 21, onTap: { lookup = $0 })
                    if router.translation {
                        Text(line.en)
                            .font(.subheadline)
                            .foregroundStyle(Palette.ink2)
                            .lineSpacing(2)
                            .fixedSize(horizontal: false, vertical: true)
                            .transition(.blurFade)
                    }
                }
                .scrollReveal(rise: 12)
            }
        }
    }

    private func notesView(_ notes: [PassageNote]) -> some View {
        VStack(alignment: .leading, spacing: Space.s) {
            SectionHeader(title: "Notes")
            VStack(alignment: .leading, spacing: Space.l) {
                ForEach(notes, id: \.self) { note in
                    HStack(alignment: .firstTextBaseline, spacing: Space.s) {
                        Image(systemName: note.symbol)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Palette.accent)
                            .frame(width: 22)
                        VStack(alignment: .leading, spacing: Space.xxs) {
                            Text(note.lens)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(Palette.ink)
                            MixedText(note.text, style: .subheadline)
                                .foregroundStyle(Palette.ink2)
                                .lineSpacing(2)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
            }
            .padding(Space.l)
            .frame(maxWidth: .infinity, alignment: .leading)
            .modifier(SheetSurface())
        }
    }

    private func questionView(_ question: Question, passage: Passage) -> some View {
        VStack(alignment: .leading, spacing: Space.m) {
            SectionHeader(title: "Check your reading")
            MixedText(question.prompt, style: .headline, bold: true)
                .fixedSize(horizontal: false, vertical: true)
            VStack(spacing: Space.xs) {
                ForEach(Array(question.options.enumerated()), id: \.offset) { index, option in
                    optionButton(option, index: index, question: question, passage: passage)
                }
            }
            if let picked = choice, let explanation = question.explanation {
                MixedText((picked == question.answer ? "Right. " : "Not quite. ") + explanation, style: .subheadline)
                    .foregroundStyle(Palette.ink2)
                    .lineSpacing(2)
                    .fixedSize(horizontal: false, vertical: true)
                    .transition(.blurFade)
            }
        }
    }

    /// An answer on its own sheet. Once one is chosen, the right answer
    /// turns green with a check, a wrong pick turns red, the rest step back.
    private func optionButton(_ option: String, index: Int, question: Question, passage: Passage) -> some View {
        let answered = choice != nil
        let isRight = index == question.answer
        let picked = choice == index
        let tint: Color = answered && isRight ? Palette.matcha : (picked ? Palette.shu : Palette.ink)
        let symbol: String = answered && isRight ? "checkmark.circle.fill" : (picked ? "xmark.circle.fill" : "circle")
        return Button {
            guard choice == nil else { return }
            withAnimation(Motion.flick) { choice = index }
            store.markRead(passage.id)
            if isRight { Haptics.success() } else { Haptics.error() }
        } label: {
            HStack(spacing: Space.s) {
                Image(systemName: symbol)
                    .font(.title3)
                    .foregroundStyle(answered ? tint : Palette.ink3)
                    .contentTransition(.symbolEffect(.replace))
                MixedText(option, style: .body)
                    .foregroundStyle(Palette.ink)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, Space.m)
            .padding(.vertical, Space.s)
            .frame(maxWidth: .infinity, minHeight: Metrics.buttonHeight, alignment: .leading)
            .background {
                RoundedRectangle(cornerRadius: Radius.control, style: .continuous)
                    .fill(answered && (isRight || picked) ? tint.opacity(0.1) : Palette.card)
            }
            .overlay {
                RoundedRectangle(cornerRadius: Radius.control, style: .continuous)
                    .stroke(answered && (isRight || picked) ? tint.opacity(0.5) : Palette.edge, lineWidth: 1)
            }
            .opacity(answered && !isRight && !picked ? 0.55 : 1)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressableStyle(scale: 0.98))
        .disabled(answered)
        .accessibilityAddTraits(picked ? .isSelected : [])
    }
}

/// Lookup for a tapped word: its reading, the kanji in it, and a way to
/// queue an unlearned kanji next — reading feeds straight back into study.
struct WordSheet: View {
    @EnvironmentObject var store: Store
    let unit: RubyUnit

    private var glyphs: [String] {
        var seen: [String] = []
        for ch in unit.base where ch.isKanji {
            let g = String(ch)
            if !seen.contains(g) { seen.append(g) }
        }
        return seen
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.l) {
                VStack(alignment: .leading, spacing: Space.xxs) {
                    Text(unit.base)
                        .font(.jp(34, bold: true, face: store.data.settings.face, relativeTo: .largeTitle))
                    if let reading = unit.reading {
                        Text(reading)
                            .font(.jp(18, relativeTo: .title3))
                            .foregroundStyle(Palette.ink2)
                    }
                }
                .contentShape(Rectangle())
                .onTapGesture { Speaker.shared.say(unit.reading ?? unit.base) }
                ForEach(glyphs, id: \.self) { glyph in
                    row(glyph)
                }
            }
            .padding(Space.l)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    @ViewBuilder
    private func row(_ glyph: String) -> some View {
        if let kanji = store.library.byGlyph[glyph] {
            let started = store.isStarted(glyph)
            HStack(spacing: Space.m) {
                Text(glyph)
                    .font(.jp(28, face: store.data.settings.face, relativeTo: .title))
                VStack(alignment: .leading, spacing: 2) {
                    Text(kanji.meaningList.capitalizedFirst)
                        .font(.body)
                    Text(store.stage(of: glyph).title)
                        .font(.caption)
                        .foregroundStyle(Palette.ink2)
                }
                Spacer()
                if !started {
                    Button(store.data.priority.contains(glyph) ? "Queued" : "Learn next") {
                        store.prioritize(glyph)
                    }
                    .buttonStyle(.bordered)
                    .disabled(store.data.priority.contains(glyph))
                }
            }
        } else {
            HStack(spacing: Space.m) {
                Text(glyph)
                    .font(.jp(28, relativeTo: .title))
                Text("Not in your library yet")
                    .font(.subheadline)
                    .foregroundStyle(Palette.ink2)
            }
        }
    }
}

// MARK: Menu

/// A few rows that belong together, on one quiet panel — a tint of ink
/// rather than a sheet of paper, because the menu itself is the surface.
struct MenuGroup<Content: View>: View {
    var title: String? = nil
    var footer: String? = nil
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: Space.xs) {
            if let title = title {
                SectionHeader(title: title)
                    .padding(.bottom, Space.xxs)
            }
            VStack(spacing: 0) {
                content()
            }
            .background(Palette.fill, in: RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
            if let footer = footer {
                Text(footer)
                    .font(.footnote)
                    .foregroundStyle(Palette.ink2)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, Space.xxs)
                    .padding(.top, Space.xxs)
            }
        }
    }
}

/// One row of the menu: a plain title on the left, whatever answers it on
/// the right, and a hairline beneath unless it is the last of its group.
struct MenuRow<Trailing: View>: View {
    let title: String
    var tint: Color = Palette.ink
    var last = false
    @ViewBuilder var trailing: () -> Trailing

    var body: some View {
        HStack(spacing: Space.s) {
            Text(title)
                .font(.body)
                .foregroundStyle(tint)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: Space.s)
            trailing()
        }
        .padding(.horizontal, Space.m)
        .frame(minHeight: 52)
        .contentShape(Rectangle())
        .overlay(alignment: .bottom) {
            if !last {
                Rectangle()
                    .fill(Palette.hairline)
                    .frame(height: 1)
                    .padding(.leading, Space.m)
            }
        }
    }
}

/// The menu: the pop-up behind the 三 button. It opens half-way, with the
/// few things worth changing in the middle of a session — how the app
/// looks, readings, sound — and scrolls or pulls up into everything else:
/// pace, reminders, your data, how Sumi works. On iOS 26 it is a sheet of
/// Liquid Glass that grows out of its button; before, a frosted sheet.
struct MenuSheet: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    @State private var importing = false
    @State private var exporting = false
    @State private var exportDocument: BackupDocument? = nil
    @State private var pendingBackup: SaveFile? = nil
    @State private var confirmReset = false
    @State private var alertMessage: String? = nil
    @State private var showKnownPicker = false
    @State private var voices: [AVSpeechSynthesisVoice] = Speaker.japaneseVoices
    @State private var arrived = false
    @State private var showsAbout = Showcase.scene == "about"

    private var paceOptions: [Int] {
        Array(Set([0, 3, 5, 10, 15, 20, 30, store.data.settings.newPerDay])).sorted()
    }

    private var reminderBinding: Binding<Bool> {
        Binding(get: { store.data.settings.reminder }, set: { on in
            if on {
                Reminders.enable(store) { granted in
                    if !granted { alertMessage = "Allow notifications for Sumi in the Settings app to get reminders." }
                }
            } else {
                Reminders.disable(store)
            }
        })
    }

    private var reminderTime: Binding<Date> {
        Binding(get: {
            Calendar.current.date(bySettingHour: store.data.settings.reminderHour,
                                  minute: store.data.settings.reminderMinute, second: 0, of: Date()) ?? Date()
        }, set: { date in
            let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
            store.data.settings.reminderHour = parts.hour ?? 19
            store.data.settings.reminderMinute = parts.minute ?? 0
            Reminders.schedule(store)
        })
    }

    private var backupBinding: Binding<Bool> {
        Binding(get: { pendingBackup != nil }, set: { if !$0 { pendingBackup = nil } })
    }

    private var alertBinding: Binding<Bool> {
        Binding(get: { alertMessage != nil }, set: { if !$0 { alertMessage = nil } })
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Space.xl) {
                    masthead
                        .modifier(Arrive(shown: arrived, order: 0))
                    lookGroup
                        .modifier(Arrive(shown: arrived, order: 1))
                    soundGroup
                        .modifier(Arrive(shown: arrived, order: 2))
                    studyGroup
                    dataGroup
                    aboutGroup
                    resetGroup
                }
                .padding(.horizontal, Space.l)
                .padding(.top, Space.xl)
                .padding(.bottom, Space.xxxl)
                .readableColumn()
            }
            .scrollIndicators(.hidden)
            .defaultScrollAnchor(Showcase.anchor)
            .menuBackdrop()
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(isPresented: $showsAbout) { AboutView() }
            .onAppear { arrived = true }
            .onChange(of: store.data.settings.voiceID) { _, id in previewVoice(id) }
            .sheet(isPresented: $showKnownPicker) {
                KnownPickerView().environmentObject(store)
            }
            .fileImporter(isPresented: $importing, allowedContentTypes: [.json]) { result in
                handleImport(result)
            }
            .confirmationDialog("Reset all progress?", isPresented: $confirmReset, titleVisibility: .visible) {
                Button("Reset everything", role: .destructive) { store.resetAllProgress() }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("Every review and note is erased. This can't be undone.")
            }
            .confirmationDialog("Restore this backup?", isPresented: backupBinding, titleVisibility: .visible) {
                Button("Replace my progress", role: .destructive) {
                    if let backup = pendingBackup { store.restore(backup) }
                    pendingBackup = nil
                }
                Button("Cancel", role: .cancel) { pendingBackup = nil }
            } message: {
                Text("Your current progress on this device will be replaced.")
            }
            .alert(alertMessage ?? "", isPresented: alertBinding) {
                Button("OK", role: .cancel) {}
            }
        }
        .preferredColorScheme(store.data.settings.appearance.scheme)
    }

    // MARK: Masthead

    /// The mark, writing itself, and one line about where you are.
    private var masthead: some View {
        HStack(alignment: .center, spacing: Space.m) {
            SumiMark(size: 46, delay: 0.3)
            VStack(alignment: .leading, spacing: 2) {
                Text("Sumi")
                    .font(.display(.title, weight: .bold))
                    .tracking(Tracking.title)
                    .foregroundStyle(Palette.ink)
                Text(progressLine)
                    .font(.subheadline)
                    .monospacedDigit()
                    .foregroundStyle(Palette.ink2)
            }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            Spacer(minLength: Space.s)
            Button {
                dismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(Palette.ink2)
                    .frame(width: 34, height: 34)
                    .background(Palette.fill2, in: Circle())
                    .frame(width: Metrics.minTap, height: Metrics.minTap)
                    .contentShape(Circle())
            }
            .buttonStyle(PressableStyle(scale: 0.9))
            .accessibilityLabel("Close")
            .keyboardShortcut(.cancelAction)
        }
    }

    private var progressLine: String {
        let started = store.library.kanji.filter { store.isStarted($0.glyph) }.count
        let total = store.library.kanji.count
        return "\(started) of \(total) kanji started"
    }

    // MARK: Groups

    /// How the app looks and how much help reading comes with: the two
    /// things most often changed, as two sliding switches.
    private var lookGroup: some View {
        let appearance: [SlidePill<Appearance>.Option] = [
            SlidePill<Appearance>.Option(value: .system, title: "Auto"),
            SlidePill<Appearance>.Option(value: .light, title: "Light"),
            SlidePill<Appearance>.Option(value: .dark, title: "Dark")
        ]
        let furigana: [SlidePill<FuriganaMode>.Option] = [
            SlidePill<FuriganaMode>.Option(value: .adaptive, title: "New kanji"),
            SlidePill<FuriganaMode>.Option(value: .always, title: "Always"),
            SlidePill<FuriganaMode>.Option(value: .off, title: "Never")
        ]
        return MenuGroup(footer: store.data.settings.furigana.detail) {
            choice("Appearance") {
                SlidePill<Appearance>(label: "Appearance", options: appearance,
                                      selection: $store.data.settings.appearance)
            }
            Rectangle()
                .fill(Palette.hairline)
                .frame(height: 1)
                .padding(.leading, Space.m)
            choice("Furigana") {
                SlidePill<FuriganaMode>(label: "Furigana", options: furigana,
                                        selection: $store.data.settings.furigana)
            }
            MenuRow(title: "Typeface", last: true) {
                Picker("Typeface", selection: $store.data.settings.face) {
                    ForEach(JPFace.allCases) { face in
                        Text(face.title).tag(face)
                    }
                }
                .labelsHidden()
                .tint(Palette.ink2)
            }
            .overlay(alignment: .top) {
                Rectangle()
                    .fill(Palette.hairline)
                    .frame(height: 1)
                    .padding(.leading, Space.m)
            }
        }
    }

    /// A titled switch that needs the row's full width.
    private func choice<Control: View>(_ title: String, @ViewBuilder control: () -> Control) -> some View {
        VStack(alignment: .leading, spacing: Space.xs) {
            Text(title)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(Palette.ink2)
                .accessibilityHidden(true)
            control()
        }
        .padding(.horizontal, Space.m)
        .padding(.vertical, Space.s)
    }

    private var soundGroup: some View {
        MenuGroup(title: "Sound and touch",
                  footer: "For the most natural Japanese, download an Enhanced or Premium voice in Settings › Accessibility › Spoken Content › Voices.") {
            toggle("Play audio", isOn: $store.data.settings.autoSpeak, last: voices.isEmpty && !Haptics.isSupported)
            if !voices.isEmpty {
                MenuRow(title: "Voice", last: !Haptics.isSupported) {
                    Picker("Voice", selection: $store.data.settings.voiceID) {
                        Text("Automatic").tag("")
                        ForEach(voices, id: \.identifier) { voice in
                            Text(voiceName(voice)).tag(voice.identifier)
                        }
                    }
                    .labelsHidden()
                    .tint(Palette.ink2)
                }
            }
            if Haptics.isSupported {
                toggle("Haptics", isOn: $store.data.settings.haptics, last: true)
            }
        }
    }

    private var studyGroup: some View {
        MenuGroup(title: "Study",
                  footer: "Reviews always come before new kanji. With Type readings on, you answer reading cards on the keyboard instead of saying them in your head. The reminder says exactly how many cards are waiting, and is never sent when there's nothing to do.") {
            MenuRow(title: "New kanji a day") {
                Picker("New kanji a day", selection: $store.data.settings.newPerDay) {
                    ForEach(paceOptions, id: \.self) { n in
                        Text(n == 0 ? "Paused" : "\(n)").tag(n)
                    }
                }
                .labelsHidden()
                .tint(Palette.ink2)
            }
            toggle("Type readings", isOn: $store.data.settings.typeReadings)
            toggle("Daily reminder", isOn: reminderBinding, last: !store.data.settings.reminder)
            if store.data.settings.reminder {
                MenuRow(title: "Time", last: true) {
                    DatePicker("Time", selection: reminderTime, displayedComponents: .hourAndMinute)
                        .labelsHidden()
                }
                .transition(.blurFade)
            }
        }
        .animation(Motion.settle, value: store.data.settings.reminder)
    }

    private var dataGroup: some View {
        MenuGroup(title: "Kanji and data") {
            action("Mark kanji I already know") { showKnownPicker = true }
            action("Import a content pack or backup") { importing = true }
            action("Export a backup", last: store.data.packs.isEmpty) {
                exportDocument = BackupDocument(data: store.exportData())
                exporting = true
            }
            .fileExporter(isPresented: $exporting, document: exportDocument, contentType: .json,
                          defaultFilename: "Sumi backup") { result in
                if case .failure(let error) = result { alertMessage = error.localizedDescription }
            }
            ForEach(store.data.packs, id: \.name) { pack in
                MenuRow(title: pack.name, last: pack.name == store.data.packs.last?.name) {
                    Text("\(pack.kanji.count) kanji")
                        .font(.subheadline)
                        .monospacedDigit()
                        .foregroundStyle(Palette.ink2)
                    Button {
                        withAnimation(Motion.settle) { store.removePack(named: pack.name) }
                    } label: {
                        Image(systemName: "minus.circle")
                            .font(.body)
                            .foregroundStyle(Palette.shu)
                            .frame(width: 34, height: Metrics.minTap)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Remove \(pack.name)")
                }
            }
        }
    }

    private var aboutGroup: some View {
        MenuGroup {
            NavigationLink {
                AboutView()
            } label: {
                MenuRow(title: "How Sumi works") { chevron }
            }
            .buttonStyle(.plain)
            NavigationLink {
                PrivacyView()
            } label: {
                MenuRow(title: "Privacy", last: true) { chevron }
            }
            .buttonStyle(.plain)
        }
    }

    private var resetGroup: some View {
        VStack(spacing: Space.l) {
            MenuGroup {
                Button {
                    confirmReset = true
                } label: {
                    MenuRow(title: "Reset progress", tint: Palette.shu, last: true) { EmptyView() }
                }
                .buttonStyle(.plain)
            }
            VStack(spacing: Space.xxs) {
                Text("Sumi 1.0 · Stroke order from KanjiVG")
                Text(BuildInfo.line)
                    .monospacedDigit()
            }
            .font(.footnote)
            .foregroundStyle(Palette.ink2)
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            .accessibilityElement(children: .combine)
        }
    }

    // MARK: Rows

    private var chevron: some View {
        Image(systemName: "chevron.right")
            .font(.footnote.weight(.semibold))
            .foregroundStyle(Palette.ink3)
            .accessibilityHidden(true)
    }

    private func toggle(_ title: String, isOn: Binding<Bool>, last: Bool = false) -> some View {
        Toggle(title, isOn: isOn)
            .tint(Palette.accent)
            .foregroundStyle(Palette.ink)
            .padding(.horizontal, Space.m)
            .frame(minHeight: 52)
            .overlay(alignment: .bottom) {
                if !last {
                    Rectangle()
                        .fill(Palette.hairline)
                        .frame(height: 1)
                        .padding(.leading, Space.m)
                }
            }
    }

    private func action(_ title: String, last: Bool = false, perform: @escaping () -> Void) -> some View {
        Button(action: perform) {
            MenuRow(title: title, last: last) { chevron }
        }
        .buttonStyle(.plain)
    }

    private func voiceName(_ voice: AVSpeechSynthesisVoice) -> String {
        "\(voice.name) · \(Speaker.qualityName(voice.quality))"
    }

    /// Picking a voice plays it, as in Spoken Content settings.
    private func previewVoice(_ id: String) {
        Speaker.preferredVoiceID = id
        Speaker.shared.say("こんにちは")
    }

    private func handleImport(_ result: Result<URL, Error>) {
        switch result {
        case .failure(let error):
            alertMessage = error.localizedDescription
        case .success(let url):
            let access = url.startAccessingSecurityScopedResource()
            defer { if access { url.stopAccessingSecurityScopedResource() } }
            do {
                let raw = try Data(contentsOf: url)
                let file = try store.inspect(raw)
                // Let the document picker finish dismissing before presenting.
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
                    switch file {
                    case .pack(let pack):
                        store.install(pack)
                        alertMessage = "Added “\(pack.name)”."
                    case .backup(let backup):
                        pendingBackup = backup
                    }
                }
            } catch {
                alertMessage = "That file isn't a Sumi content pack or backup."
            }
        }
    }
}

/// Lets experienced learners skip what they already know.
struct KnownPickerView: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    var onConfirm: (() -> Void)? = nil
    @State private var selected: Set<String> = []
    private let columns = [GridItem(.adaptive(minimum: 60, maximum: 88), spacing: Space.xs)]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Space.xl) {
                    Text("Tap the kanji you can already read. Each one is checked later in a review.")
                        .font(.subheadline)
                        .foregroundStyle(Palette.ink2)
                        .fixedSize(horizontal: false, vertical: true)
                    ForEach(store.library.levelsWithContent) { level in
                        let candidates = store.library.kanjiList(for: level).filter { !store.isStarted($0.glyph) }
                        if !candidates.isEmpty {
                            levelGrid(level, candidates)
                        }
                    }
                }
                .padding(.horizontal, Space.l)
                .padding(.vertical, Space.m)
                .frame(maxWidth: Metrics.gridWidth)
                .frame(maxWidth: .infinity)
            }
            .background(Palette.paper)
            .navigationTitle("Kanji you know")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(selected.isEmpty ? "Done" : "Mark \(selected.count)") {
                        if !selected.isEmpty {
                            store.markKnown(Array(selected))
                            onConfirm?()
                        }
                        dismiss()
                    }
                    .fontWeight(.semibold)
                }
            }
        }
    }

    private func levelGrid(_ level: JLPTLevel, _ candidates: [Kanji]) -> some View {
        let allSelected = candidates.allSatisfy { selected.contains($0.glyph) }
        return VStack(alignment: .leading, spacing: Space.s) {
            HStack {
                Text(level.label)
                    .font(.headline)
                Spacer()
                Button(allSelected ? "Clear" : "Select all") {
                    for k in candidates {
                        if allSelected { selected.remove(k.glyph) } else { selected.insert(k.glyph) }
                    }
                }
                .font(.subheadline)
                .buttonStyle(.borderless)
            }
            LazyVGrid(columns: columns, spacing: Space.xs) {
                ForEach(candidates) { k in
                    let isOn = selected.contains(k.glyph)
                    Button {
                        if isOn { selected.remove(k.glyph) } else { selected.insert(k.glyph) }
                    } label: {
                        Text(k.glyph)
                            .font(.jp(30, face: store.data.settings.face, relativeTo: .title))
                            .foregroundStyle(isOn ? Palette.onAccent : Palette.ink)
                            .frame(maxWidth: .infinity, minHeight: 60)
                            .background(isOn ? Palette.accent : Palette.card,
                                        in: RoundedRectangle(cornerRadius: Radius.control, style: .continuous))
                            .litEdge(RoundedRectangle(cornerRadius: Radius.control, style: .continuous),
                                     strength: isOn ? 0 : 1)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("\(k.glyph), \(k.primaryMeaning)")
                    .accessibilityAddTraits(isOn ? .isSelected : [])
                }
            }
        }
    }
}

struct AboutView: View {
    private struct Point: Identifiable {
        let symbol: String
        let title: String
        let text: String
        var id: String { title }
    }

    private let points: [Point] = [
        Point(symbol: "clock.arrow.circlepath", title: "Reviews arrive just before you'd forget",
              text: "A memory model (FSRS-6) estimates how well you hold each kanji and schedules the next review for when recall drops to about 90%."),
        Point(symbol: "brain", title: "You always answer first",
              text: "Recalling an answer strengthens memory far more than re-reading it."),
        Point(symbol: "hand.thumbsup", title: "Three honest answers",
              text: "Swiping up means you knew it. Swipe right when you didn't, or double-tap when it was effortless and the next review moves further out."),
        Point(symbol: "infinity", title: "Endless, and safe to scroll",
              text: "The feed never ends, but only the day's reviews and new kanji are graded. Once they're done the day's seal is pressed, and everything after it is extra: it never changes your schedule."),
        Point(symbol: "sparkles", title: "It learns what you like",
              text: "Seven kinds of reel take turns. The kinds you linger on, replay or save come round more often, the ones you flick past less, and kanji you hold least well turn up most."),
        Point(symbol: "text.word.spacing", title: "Readings live in words",
              text: "A kanji alone rarely has one right reading, so readings are practiced inside real words."),
        Point(symbol: "character.book.closed", title: "Meaning first, then the reading",
              text: "Each kanji is met twice: what it means, and how it sounds inside a real word — the two skills reading actually needs."),
        Point(symbol: "flame", title: "Small wins, no pressure",
              text: "Runs of first-try answers build a combo. Miss one and it quietly resets; there are no streaks to lose."),
        Point(symbol: "book", title: "Real Japanese",
              text: "Every kanji comes with words and a sentence, and short texts show furigana only above kanji you haven't learned."),
        Point(symbol: "lightbulb", title: "Mistakes are noticed for you",
              text: "Near misses get a hint and a second try. Kanji you keep forgetting automatically get more support.")
    ]

    private let gestures: [Point] = [
        Point(symbol: "hand.tap", title: "Tap", text: "Reveal, hear it again, or pick an answer"),
        Point(symbol: "arrow.up", title: "Swipe up", text: "Next (a review counts as known)"),
        Point(symbol: "arrow.down", title: "Swipe down", text: "Back to the previous reel"),
        Point(symbol: "arrow.right", title: "Swipe right", text: "Forgot"),
        Point(symbol: "arrow.left", title: "Swipe left", text: "Save for later"),
        Point(symbol: "heart", title: "Double-tap", text: "Easy — “I know this” on a new kanji, a heart on anything else"),
        Point(symbol: "hand.point.up.left", title: "Hold", text: "Stroke order and sound"),
        Point(symbol: "character.book.closed", title: "Tap the kanji below a reel", text: "Its page"),
        Point(symbol: "xmark.circle", title: "Tap ✕ or pinch", text: "Close a Watch")
    ]

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { outer in
            ScrollView {
                VStack(alignment: .leading, spacing: Space.xxl) {
                    header
                    gestureCard
                    memory(viewport: outer.size.height)
                    ForEach(points) { point in
                        pointRow(point)
                            .scrollReveal(rise: 18)
                    }
                    credits
                }
                .padding(.horizontal, Space.l)
                .padding(.vertical, Space.l)
                .readableColumn()
            }
        }
        .background(Palette.paper)
        .navigationTitle("How Sumi works")
        .navigationBarTitleDisplayMode(.inline)
    }

    /// The spacing effect, drawn by the scroll itself: the curve writes
    /// forward as its page moves up, and back again as it moves down.
    private func memory(viewport: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: Space.s) {
            SectionHeader(title: "Why a little each day works")
            GeometryReader { geo in
                let y: CGFloat = geo.frame(in: .scrollView).minY
                let from: CGFloat = viewport * 0.92
                let span: CGFloat = max(viewport * 0.5, 1)
                let drawn = Double(min(max((from - y) / span, 0), 1))
                MemoryCurve(progress: reduceMotion ? 1 : drawn)
            }
            .frame(height: 170)
            .padding(Space.l)
            .modifier(SheetSurface())
            Text("Memory fades after each review — and fades more slowly every time. Sumi brings a kanji back just before it would slip.")
                .font(.footnote)
                .foregroundStyle(Palette.ink2)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var header: some View {
        VStack(spacing: Space.m) {
            SumiMark(size: 120, delay: 0.3)
            Text("Ink, a little each day.")
                .font(.display(.title, weight: .bold))
                .tracking(Tracking.title)
                .foregroundStyle(Palette.ink)
                .multilineTextAlignment(.center)
            Text("Sumi keeps the schedule, the pacing and the bookkeeping out of sight, so each screen asks for one thing.")
                .font(.body)
                .foregroundStyle(Palette.ink2)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, Space.s)
    }

    private var gestureCard: some View {
        VStack(alignment: .leading, spacing: Space.s) {
            SectionHeader(title: "Gestures")
            VStack(spacing: 0) {
                ForEach(gestures) { gesture in
                    gestureRow(gesture)
                    if gesture.id != gestures.last?.id {
                        Divider()
                            .padding(.leading, 56)
                    }
                }
            }
            .modifier(SheetSurface())
            Text("Every gesture also has a VoiceOver action and a keyboard key: Space or Return, the arrow keys, E for easy, P for strokes and Esc to close.")
                .font(.footnote)
                .foregroundStyle(Palette.ink2)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func gestureRow(_ gesture: Point) -> some View {
        HStack(spacing: Space.m) {
            Image(systemName: gesture.symbol)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Palette.accent)
                .frame(width: 28)
            Text(gesture.title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Palette.ink)
            Spacer(minLength: Space.s)
            Text(gesture.text)
                .font(.subheadline)
                .foregroundStyle(Palette.ink2)
                .multilineTextAlignment(.trailing)
        }
        .padding(.horizontal, Space.m)
        .frame(minHeight: Metrics.minTap + 4)
        .accessibilityElement(children: .combine)
    }

    private func pointRow(_ point: Point) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: Space.m) {
            Image(systemName: point.symbol)
                .font(.title3.weight(.medium))
                .foregroundStyle(Palette.accent)
                .frame(width: 28)
            VStack(alignment: .leading, spacing: Space.xxs) {
                Text(point.title)
                    .font(.headline)
                    .foregroundStyle(Palette.ink)
                Text(point.text)
                    .font(.subheadline)
                    .foregroundStyle(Palette.ink2)
                    .lineSpacing(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var credits: some View {
        VStack(alignment: .leading, spacing: Space.s) {
            Text("Stroke order data: KanjiVG by Ulrich Apel and contributors (kanjivg.tagaini.net), licensed CC BY-SA 3.0.")
            Text("JLPT levels are a study guide. The JLPT hasn't published official kanji lists since 2010; Sumi isn't affiliated with the Japan Foundation or JEES.")
        }
        .font(.footnote)
        .foregroundStyle(Palette.ink2)
        .fixedSize(horizontal: false, vertical: true)
        .padding(.top, Space.s)
    }
}

struct PrivacyView: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.l) {
                Text("Sumi doesn't collect, track or share any data. There are no accounts, ads or analytics.")
                Text("Your progress is stored only on this device. Files you import stay inside the app, and backups you export go only where you choose.")
                Text("Reminders are scheduled on this device. Speech is generated on-device by iOS.")
                Text("To erase everything, use Reset progress in Settings or delete the app.")
            }
            .font(.body)
            .fixedSize(horizontal: false, vertical: true)
            .padding(Space.l)
            .readableColumn()
        }
        .background(Palette.paper)
        .navigationTitle("Privacy")
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: Onboarding

/// A short story told with the app's own gesture: swipe up. Four pages —
/// the mark writes itself, memory is drawn, the gestures introduce
/// themselves, then a pace is picked — and on the last page the whole sheet
/// lifts away under the finger like the Lock Screen, uncovering Home.
struct OnboardingView: View {
    @EnvironmentObject var store: Store
    @State private var page = 0
    @State private var drag: CGFloat = 0
    @State private var height: CGFloat = 900
    @State private var pace: Int? = 10
    @State private var showPicker = false
    @State private var markedKnown = false
    @State private var leaving = false
    @State private var gone = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// The light moves through a day as the story is told — dawn, day,
    /// dusk, night — each page ramping into the next.
    private var pageWash: Wash {
        switch page {
        case 0: return .dawn
        case 1: return .day
        case 2: return .dusk
        default: return .night
        }
    }

    private static let pageCount = 4
    private var lastPage: Int { OnboardingView.pageCount - 1 }
    /// On the last page, a swipe up moves the whole sheet, not the pages.
    private var exiting: Bool { page == lastPage && drag < 0 }

    var body: some View {
        GeometryReader { geo in
            ZStack {
                AmbientBackground(wash: pageWash)
                ForEach(0..<OnboardingView.pageCount, id: \.self) { index in
                    panel(index, position: position(of: index, height: geo.size.height))
                        .frame(width: geo.size.width, height: geo.size.height)
                        .offset(y: panelOffset(index, height: geo.size.height))
                        .accessibilityHidden(index != page)
                }
                PageDots(count: OnboardingView.pageCount, current: page)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .trailing)
                    .padding(.trailing, Space.s)
            }
            .offset(y: exiting ? drag : 0)
            .opacity(gone ? 0 : 1)
            .contentShape(Rectangle())
            .gesture(storyGesture)
            .onAppear { height = geo.size.height }
            .onChange(of: geo.size.height) { _, newHeight in height = newHeight }
        }
        .background(keys)
        .accessibilityScrollAction { edge in
            switch edge {
            case .bottom: forward()
            case .top: back()
            default: break
            }
        }
        .presentationBackground(Color.clear)
        .interactiveDismissDisabled()
        .preferredColorScheme(store.data.settings.appearance.scheme)
        .sheet(isPresented: $showPicker, onDismiss: {
            if markedKnown { begin() }
        }) {
            KnownPickerView(onConfirm: { markedKnown = true })
                .environmentObject(store)
        }
    }

    // MARK: Paging

    /// 0 when a page is centred, −1 one page above, +1 one page below.
    private func position(of index: Int, height: CGFloat) -> CGFloat {
        let shift: CGFloat = exiting ? 0 : drag
        return CGFloat(index - page) + shift / max(height, 1)
    }

    private func panelOffset(_ index: Int, height: CGFloat) -> CGFloat {
        let shift: CGFloat = exiting ? 0 : drag
        return CGFloat(index - page) * height + shift
    }

    private var storyGesture: some Gesture {
        DragGesture(minimumDistance: 10)
            .onChanged { value in
                guard !leaving else { return }
                let t = value.translation.height
                drag = page == 0 && t > 0 ? Motion.rubberband(t, dimension: height) : t
            }
            .onEnded { value in
                guard !leaving else { return }
                let projected = value.translation.height + Motion.project(value.velocity.height)
                let threshold = height * 0.22
                if projected < -threshold && value.velocity.height < 300 {
                    if page == lastPage {
                        begin(velocity: value.velocity.height)
                    } else {
                        turn(to: page + 1, velocity: value.velocity.height)
                    }
                } else if projected > threshold && page > 0 && value.velocity.height > -300 {
                    turn(to: page - 1, velocity: value.velocity.height)
                } else {
                    withAnimation(Motion.flick) { drag = 0 }
                }
            }
    }

    /// Changes page without a jump: the drag is re-expressed relative to the
    /// new page, then springs to rest at the finger's speed.
    private func turn(to target: Int, velocity: CGFloat = 0) {
        guard target >= 0, target <= lastPage, target != page else { return }
        drag += CGFloat(target - page) * height
        page = target
        let remaining = -drag
        let relative = remaining == 0 ? 0 : Double(velocity / remaining)
        Haptics.snap()
        withAnimation(reduceMotion ? Animation.easeOut(duration: 0.25) : Motion.page(velocity: max(relative, 0))) {
            drag = 0
        }
    }

    private func forward() {
        if page == lastPage { begin() } else { turn(to: page + 1) }
    }

    private func back() {
        turn(to: page - 1)
    }

    private var keys: some View {
        ZStack {
            Button("") { forward() }
                .keyboardShortcut(.defaultAction)
            Button("") { forward() }
                .keyboardShortcut(.downArrow, modifiers: [])
            Button("") { back() }
                .keyboardShortcut(.upArrow, modifiers: [])
        }
        .opacity(0)
        .accessibilityHidden(true)
    }

    // MARK: Pages

    @ViewBuilder
    private func panel(_ index: Int, position: CGFloat) -> some View {
        switch index {
        case 0: markPage(position)
        case 1: memoryPage(position)
        case 2: handsPage(position)
        default: pacePage(position)
        }
    }

    /// How present a page is: 1 when centred, 0 a page away.
    private func presence(_ position: CGFloat) -> Double {
        Double(max(0, 1 - abs(position)))
    }

    /// Elements drift at their own speeds as pages move (parallax).
    private func drift(_ position: CGFloat, _ rate: CGFloat) -> CGFloat {
        reduceMotion ? 0 : -position * height * rate
    }

    private func headline(_ title: String, body: String, position: CGFloat) -> some View {
        VStack(spacing: Space.s) {
            Text(title)
                .font(.display(.largeTitle, weight: .bold))
                .tracking(Tracking.display)
                .foregroundStyle(Palette.ink)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            Text(body)
                .font(.body)
                .foregroundStyle(Palette.ink2)
                .multilineTextAlignment(.center)
                .lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, Space.xl)
        .readableColumn()
        .offset(y: drift(position, -0.08))
        .opacity(presence(position))
    }

    private func markPage(_ position: CGFloat) -> some View {
        VStack(spacing: Space.xxl) {
            Spacer()
            SumiMark(size: 168, delay: 0.5)
                .offset(y: drift(position, 0.25))
                .scaleEffect(1 - abs(position) * 0.15)
            VStack(spacing: Space.xs) {
                Text("Sumi")
                    .font(.display(.largeTitle, weight: .bold))
                    .tracking(Tracking.display)
                    .foregroundStyle(Palette.ink)
                Text("Kanji, one swipe at a time.")
                    .font(.title3)
                    .foregroundStyle(Palette.ink2)
                    .multilineTextAlignment(.center)
            }
            .opacity(presence(position))
            Spacer()
            ShimmerText(text: "Swipe up")
                .padding(.bottom, Space.xxl)
                .opacity(presence(position))
                .accessibilityHidden(true)
        }
        .padding(.horizontal, Space.l)
    }

    private func memoryPage(_ position: CGFloat) -> some View {
        VStack(spacing: Space.xxl) {
            Spacer()
            MemoryCurve(progress: presence(position))
                .frame(height: 170)
                .frame(maxWidth: 420)
                .padding(.horizontal, Space.xl)
                .offset(y: drift(position, 0.3))
            headline("Just before you'd forget",
                     body: "Each kanji comes back at the moment it starts to fade, so every review counts. A few minutes a day is enough.",
                     position: position)
            Spacer()
        }
    }

    private func handsPage(_ position: CGFloat) -> some View {
        VStack(spacing: Space.xxl) {
            Spacer()
            headline("Your hands already know how",
                     body: "No buttons. Swipe through it like any feed.",
                     position: position)
            GestureList(presence: presence(position), active: page == 2)
                .frame(maxWidth: 400)
                .padding(.horizontal, Space.l)
                .offset(y: drift(position, 0.18))
            Spacer()
        }
    }

    private func pacePage(_ position: CGFloat) -> some View {
        VStack(spacing: Space.xl) {
            Spacer()
            headline("How many new kanji a day?",
                     body: "Reviews always come first. You can change this any time in Settings.",
                     position: position)
            PaceCarousel(selection: $pace, options: [3, 5, 10, 15, 20, 30])
                .offset(y: drift(position, 0.2))
                .opacity(presence(position))
            Button {
                showPicker = true
            } label: {
                Label("I already know some kanji", systemImage: "checkmark.circle")
            }
            .buttonStyle(PillStyle())
            .opacity(presence(position))
            Spacer()
            Button("Begin") { begin() }
                .buttonStyle(PillStyle(prominent: true))
                .frame(maxWidth: Metrics.actionWidth)
                .padding(.horizontal, Space.l)
                .padding(.bottom, Space.xxl)
                .opacity(presence(position))
        }
    }

    // MARK: Leaving

    private func begin(velocity: CGFloat = 0) {
        guard !leaving else { return }
        leaving = true
        store.data.settings.newPerDay = pace ?? 10
        Haptics.snap()
        if reduceMotion {
            withAnimation(.easeOut(duration: 0.25)) { gone = true } completion: { finish() }
            return
        }
        if page != lastPage {
            page = lastPage
            drag = 0
        }
        let target = -(height * 1.2)
        let remaining = target - min(drag, 0)
        let relative = remaining == 0 ? 0 : Double(velocity / remaining)
        withAnimation(Motion.page(velocity: max(relative, 0))) {
            drag = min(target, -1)
        } completion: {
            finish()
        }
    }

    /// The sheet has already gone, so the cover leaves without a slide.
    private func finish() {
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) { store.data.onboarded = true }
    }
}

/// The spacing effect, drawn: memory fades after each review, and each
/// review — timed just before it fades too far — makes it fade more
/// slowly. The line writes itself as its page arrives.
struct MemoryCurve: View {
    var progress: Double

    private static let reviews: [CGFloat] = [0.2, 0.43, 0.7]
    private static let decay: [Double] = [5.2, 3.0, 1.7, 0.9]

    var body: some View {
        Canvas { context, size in
            let curve = MemoryCurve.curve(in: size)
            let baseline = Path { p in
                p.move(to: CGPoint(x: 0, y: size.height - 1))
                p.addLine(to: CGPoint(x: size.width, y: size.height - 1))
            }
            context.stroke(baseline, with: .color(Palette.hairline), lineWidth: 1)
            let shown = CGFloat(min(max(progress, 0), 1))
            let drawn = curve.trimmedPath(from: 0, to: shown)
            context.stroke(drawn, with: .color(Palette.accent.opacity(0.15)),
                           style: StrokeStyle(lineWidth: 10, lineCap: .round, lineJoin: .round))
            context.stroke(drawn, with: .color(Palette.accent),
                           style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
            for (index, x) in MemoryCurve.reviews.enumerated() where x < shown {
                let center = CGPoint(x: x * size.width, y: MemoryCurve.y(1, height: size.height))
                let r: CGFloat = 6
                context.fill(Path(ellipseIn: CGRect(x: center.x - r, y: center.y - r, width: r * 2, height: r * 2)),
                             with: .color(Palette.card))
                context.stroke(Path(ellipseIn: CGRect(x: center.x - r, y: center.y - r, width: r * 2, height: r * 2)),
                               with: .color(Palette.accent), lineWidth: 2.5)
                let label = context.resolve(Text("review \(index + 1)")
                    .font(.caption2.weight(.semibold))
                    .foregroundColor(Palette.ink2))
                context.draw(label, at: CGPoint(x: center.x, y: center.y - 16), anchor: .bottom)
            }
            if let tip = drawn.currentPoint, shown > 0, shown < 1 {
                let r: CGFloat = 9
                context.fill(Path(ellipseIn: CGRect(x: tip.x - r, y: tip.y - r, width: r * 2, height: r * 2)),
                             with: .radialGradient(Gradient(colors: [Palette.accent.opacity(0.5), Palette.accent.opacity(0)]),
                                                   center: tip, startRadius: 0, endRadius: r))
            }
        }
        .accessibilityElement()
        .accessibilityLabel("A memory curve: recall fades between reviews, and fades more slowly after each one.")
    }

    private static func y(_ recall: Double, height: CGFloat) -> CGFloat {
        let top = height * 0.18
        let usable = height * 0.78
        return top + CGFloat(1 - recall) * usable
    }

    private static func curve(in size: CGSize) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: 0, y: y(1, height: size.height)))
        let ends: [CGFloat] = reviews + [1]
        var start: CGFloat = 0
        for (index, end) in ends.enumerated() {
            let steps = 28
            for step in 1...steps {
                let x = start + (end - start) * CGFloat(step) / CGFloat(steps)
                let recall = exp(-Double(x - start) * decay[index])
                path.addLine(to: CGPoint(x: x * size.width, y: y(recall, height: size.height)))
            }
            if index < ends.count - 1 {
                path.addLine(to: CGPoint(x: end * size.width, y: y(1, height: size.height)))
            }
            start = end
        }
        return path
    }
}

/// The gesture vocabulary, each row arriving in turn as its page settles.
struct GestureList: View {
    let presence: Double
    let active: Bool

    private struct Row: Identifiable {
        let id: Int
        let symbol: String
        let gesture: String
        let action: String
    }

    private let rows: [Row] = [
        Row(id: 0, symbol: "hand.tap.fill", gesture: "Tap", action: "Reveal the answer"),
        Row(id: 1, symbol: "arrow.up", gesture: "Swipe up", action: "Next"),
        Row(id: 2, symbol: "arrow.right", gesture: "Swipe right", action: "Forgot"),
        Row(id: 3, symbol: "arrow.left", gesture: "Swipe left", action: "Save for later"),
        Row(id: 4, symbol: "heart.fill", gesture: "Double-tap", action: "Easy"),
        Row(id: 5, symbol: "hand.point.up.left.fill", gesture: "Hold", action: "Strokes and sound")
    ]

    var body: some View {
        VStack(spacing: Space.xs) {
            ForEach(rows) { row in
                rowView(row)
            }
        }
    }

    private func rowView(_ row: Row) -> some View {
        let appear = min(max(presence * 2.2 - Double(row.id) * 0.18, 0), 1)
        return HStack(spacing: Space.m) {
            Image(systemName: row.symbol)
                .font(.body.weight(.semibold))
                .foregroundStyle(Palette.accent)
                .symbolEffect(.bounce, value: active)
                .frame(width: 40, height: 40)
                .background(Palette.card, in: Circle())
                .litEdge(Circle())
                .elevation(0.3)
            Text(row.gesture)
                .font(.body.weight(.semibold))
                .foregroundStyle(Palette.ink)
            Spacer(minLength: Space.s)
            Text(row.action)
                .font(.subheadline)
                .foregroundStyle(Palette.ink2)
                .multilineTextAlignment(.trailing)
        }
        .padding(.vertical, 2)
        .opacity(appear)
        .offset(x: CGFloat(1 - appear) * 24)
        .accessibilityElement(children: .combine)
    }
}

/// A horizontal wheel of numbers. The centred one is chosen; the others
/// turn away in 3D, shrink and soften. Swipe, tap a number, or use
/// VoiceOver's adjust gesture.
struct PaceCarousel: View {
    @Binding var selection: Int?
    let options: [Int]
    private let itemWidth: CGFloat = 78

    var body: some View {
        GeometryReader { geo in
            ScrollViewReader { proxy in
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(spacing: 0) {
                        ForEach(options, id: \.self) { value in
                            item(value)
                                .id(value)
                        }
                    }
                    .scrollTargetLayout()
                }
                .contentMargins(.horizontal, max((geo.size.width - itemWidth) / 2, 0), for: .scrollContent)
                .scrollTargetBehavior(.viewAligned)
                .scrollPosition(id: $selection)
                .onAppear {
                    if let value = selection { proxy.scrollTo(value, anchor: .center) }
                }
            }
        }
        .frame(height: 100)
        .overlay(alignment: .bottom) {
            Capsule()
                .fill(Palette.accent)
                .frame(width: 22, height: 4)
                .allowsHitTesting(false)
        }
        .onChange(of: selection) { _, _ in Haptics.tick() }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("New kanji a day")
        .accessibilityValue("\(selection ?? 10)")
        .accessibilityAdjustableAction { direction in
            let current = options.firstIndex(of: selection ?? 10) ?? 0
            switch direction {
            case .increment: selection = options[min(current + 1, options.count - 1)]
            case .decrement: selection = options[max(current - 1, 0)]
            @unknown default: break
            }
        }
    }

    private func item(_ value: Int) -> some View {
        Text("\(value)")
            .font(.figure(.largeTitle, weight: .bold))
            .monospacedDigit()
            .foregroundStyle(Palette.accent)
            .frame(width: itemWidth, height: 92)
            .contentShape(Rectangle())
            .onTapGesture {
                withAnimation(Motion.settle) { selection = value }
            }
            .scrollTransition(.interactive, axis: .horizontal) { content, phase in
                content
                    .rotation3DEffect(.degrees(phase.value * -55), axis: (x: 0, y: 1, z: 0), perspective: 0.5)
                    .scaleEffect(CGFloat(1 - abs(phase.value) * 0.35))
                    .opacity(1 - abs(phase.value) * 0.6)
                    .blur(radius: CGFloat(abs(phase.value) * 1.5))
            }
    }
}

// MARK: Reminders

/// Local reminders that say exactly how many reviews are waiting. Nothing
/// leaves the device; the next two weeks are rescheduled each time the app
/// goes to the background, so counts stay accurate.
enum Reminders {
    private static let prefix = "sumi.reminder."
    private static let days = 14

    private static var identifiers: [String] { (0..<days).map { prefix + String($0) } }

    static func enable(_ store: Store, completion: @escaping (Bool) -> Void) {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { granted, _ in
            DispatchQueue.main.async {
                store.data.settings.askedReminder = true
                store.data.settings.reminder = granted
                if granted { schedule(store) }
                completion(granted)
            }
        }
    }

    static func disable(_ store: Store) {
        store.data.settings.reminder = false
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: identifiers)
        center.setBadgeCount(0, withCompletionHandler: nil)
    }

    /// Turns reminders off here if they were turned off in the Settings app.
    static func sync(_ store: Store) {
        guard store.data.settings.reminder else { return }
        UNUserNotificationCenter.current().getNotificationSettings { settings in
            let allowed = settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional
            DispatchQueue.main.async {
                if allowed {
                    schedule(store)
                } else {
                    disable(store)
                }
            }
        }
    }

    static func schedule(_ store: Store) {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: identifiers)
        let settings = store.data.settings
        guard settings.reminder else { return }

        let calendar = Calendar.current
        let now = Date()
        let cards = Array(store.data.cards.values).filter { $0.facet != .writing }
        let hasLessons = !store.lessonQueue.isEmpty && settings.newPerDay > 0
        let lessonsLeftToday = store.lessonsLeftToday > 0

        for day in 0..<days {
            guard let base = calendar.date(byAdding: .day, value: day, to: calendar.startOfDay(for: now)),
                  let fire = calendar.date(bySettingHour: settings.reminderHour, minute: settings.reminderMinute,
                                           second: 0, of: base),
                  fire > now else { continue }
            let due = cards.filter { $0.due <= fire }.count
            let content = UNMutableNotificationContent()
            if due > 0 {
                content.body = due == 1 ? "1 kanji is ready to review." : "\(due) kanji reviews are ready."
            } else if hasLessons && (day > 0 || lessonsLeftToday) {
                content.body = "New kanji are ready when you are."
            } else {
                continue
            }
            content.title = "Sumi"
            content.sound = .default
            content.badge = NSNumber(value: due)
            let components = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: fire)
            let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
            center.add(UNNotificationRequest(identifier: prefix + String(day), content: content, trigger: trigger),
                       withCompletionHandler: nil)
        }
        center.setBadgeCount(store.dueCount, withCompletionHandler: nil)
    }
}


// MARK: Stroke order

/// Parses SVG path data (the KanjiVG subset: M, L, H, V, C, S, Q, T, Z in
/// absolute and relative forms) into a SwiftUI path in a 109 × 109 box.
enum SVGPath {
    private enum Token {
        case command(Character)
        case number(Double)
    }

    private static func tokenize(_ d: String) -> [Token] {
        var tokens: [Token] = []
        var buffer = ""
        var seenDot = false

        func flush() {
            if !buffer.isEmpty, let value = Double(buffer) { tokens.append(.number(value)) }
            buffer = ""
            seenDot = false
        }

        for ch in d {
            if ch.isLetter && ch != "e" && ch != "E" {
                flush()
                tokens.append(.command(ch))
            } else if ch == "-" || ch == "+" {
                if let last = buffer.last, last == "e" || last == "E" {
                    buffer.append(ch)
                } else {
                    flush()
                    buffer.append(ch)
                }
            } else if ch == "." {
                if seenDot { flush() }
                buffer.append(ch)
                seenDot = true
            } else if ch.isASCII && ch.isNumber {
                buffer.append(ch)
            } else if ch == "e" || ch == "E" {
                buffer.append(ch)
            } else {
                flush()
            }
        }
        flush()
        return tokens
    }

    static func parse(_ d: String) -> Path {
        let tokens = tokenize(d)
        var path = Path()
        var i = 0
        var command: Character = "M"
        var current = CGPoint.zero
        var start = CGPoint.zero
        var lastCubic: CGPoint? = nil
        var lastQuad: CGPoint? = nil

        func read(_ count: Int) -> [CGFloat]? {
            guard i + count <= tokens.count else { return nil }
            var values: [CGFloat] = []
            for offset in 0..<count {
                guard case .number(let value) = tokens[i + offset] else { return nil }
                values.append(CGFloat(value))
            }
            i += count
            return values
        }

        func skipJunk() {
            if i < tokens.count, case .number = tokens[i] { i += 1 }
        }

        while i < tokens.count {
            if case .command(let c) = tokens[i] {
                command = c
                i += 1
            }
            let relative = command.isLowercase
            let base = relative ? current : .zero
            switch command {
            case "M", "m":
                guard let v = read(2) else { skipJunk(); continue }
                let p = CGPoint(x: base.x + v[0], y: base.y + v[1])
                path.move(to: p)
                current = p
                start = p
                lastCubic = nil
                lastQuad = nil
                command = relative ? "l" : "L"
            case "L", "l":
                guard let v = read(2) else { skipJunk(); continue }
                let p = CGPoint(x: base.x + v[0], y: base.y + v[1])
                path.addLine(to: p)
                current = p
                lastCubic = nil
                lastQuad = nil
            case "H", "h":
                guard let v = read(1) else { skipJunk(); continue }
                let p = CGPoint(x: (relative ? current.x : 0) + v[0], y: current.y)
                path.addLine(to: p)
                current = p
                lastCubic = nil
                lastQuad = nil
            case "V", "v":
                guard let v = read(1) else { skipJunk(); continue }
                let p = CGPoint(x: current.x, y: (relative ? current.y : 0) + v[0])
                path.addLine(to: p)
                current = p
                lastCubic = nil
                lastQuad = nil
            case "C", "c":
                guard let v = read(6) else { skipJunk(); continue }
                let c1 = CGPoint(x: base.x + v[0], y: base.y + v[1])
                let c2 = CGPoint(x: base.x + v[2], y: base.y + v[3])
                let p = CGPoint(x: base.x + v[4], y: base.y + v[5])
                path.addCurve(to: p, control1: c1, control2: c2)
                current = p
                lastCubic = c2
                lastQuad = nil
            case "S", "s":
                guard let v = read(4) else { skipJunk(); continue }
                let reflected = lastCubic.map { CGPoint(x: 2 * current.x - $0.x, y: 2 * current.y - $0.y) } ?? current
                let c2 = CGPoint(x: base.x + v[0], y: base.y + v[1])
                let p = CGPoint(x: base.x + v[2], y: base.y + v[3])
                path.addCurve(to: p, control1: reflected, control2: c2)
                current = p
                lastCubic = c2
                lastQuad = nil
            case "Q", "q":
                guard let v = read(4) else { skipJunk(); continue }
                let c = CGPoint(x: base.x + v[0], y: base.y + v[1])
                let p = CGPoint(x: base.x + v[2], y: base.y + v[3])
                path.addQuadCurve(to: p, control: c)
                current = p
                lastQuad = c
                lastCubic = nil
            case "T", "t":
                guard let v = read(2) else { skipJunk(); continue }
                let c = lastQuad.map { CGPoint(x: 2 * current.x - $0.x, y: 2 * current.y - $0.y) } ?? current
                let p = CGPoint(x: base.x + v[0], y: base.y + v[1])
                path.addQuadCurve(to: p, control: c)
                current = p
                lastQuad = c
                lastCubic = nil
            case "Z", "z":
                path.closeSubpath()
                current = start
                lastCubic = nil
                lastQuad = nil
                if i < tokens.count, case .number = tokens[i] { command = "L" }
            default:
                skipJunk()
            }
        }
        return path
    }
}

/// Draws a kanji stroke by stroke: finished strokes in ink, the stroke
/// being written in the accent with a soft bloom and a wet tip, the rest as
/// a faint guide.
struct StrokeOrderView: View {
    private let strokes: [Path]
    let playing: Bool
    var loops: Bool
    /// Seconds per stroke.
    var pace: Double
    @State private var start = Date()

    static let perStroke: Double = 0.42

    init(paths: [String], playing: Bool, loops: Bool = true, pace: Double = StrokeOrderView.perStroke) {
        self.strokes = paths.map { SVGPath.parse($0) }
        self.playing = playing
        self.loops = loops
        self.pace = pace
    }

    static func duration(for strokeCount: Int) -> Double {
        Double(strokeCount) * perStroke + 0.6
    }

    var body: some View {
        TimelineView(.animation(minimumInterval: nil, paused: !playing)) { timeline in
            Canvas { context, size in
                StrokePainter.draw(&context, size: size, strokes: strokes,
                                   progress: progress(at: timeline.date))
            }
        }
        .onAppear { start = Date() }
        .onChange(of: playing) { _, isPlaying in
            if isPlaying { start = Date() }
        }
        .accessibilityElement()
        .accessibilityLabel("Stroke order, \(strokes.count) strokes")
    }

    private func progress(at date: Date) -> Double {
        let count = Double(strokes.count)
        guard playing else { return count }
        let elapsed = date.timeIntervalSince(start) / max(pace, 0.01)
        return loops ? elapsed.truncatingRemainder(dividingBy: count + 1.5) : min(elapsed, count)
    }
}

/// A kanji glyph that turns into its stroke-order animation while playing,
/// crossfading with a slight blur so the swap reads as ink, not a cut.
struct StrokeGlyph: View {
    @EnvironmentObject var store: Store
    let kanji: Kanji
    let size: CGFloat
    var playing = false
    var loops = true
    /// Seconds per stroke.
    var pace: Double = StrokeOrderView.perStroke

    var body: some View {
        ZStack {
            if playing && !kanji.strokePaths.isEmpty {
                StrokeOrderView(paths: kanji.strokePaths, playing: true, loops: loops, pace: pace)
                    .frame(width: size, height: size)
                    .transition(.blurFade)
            } else {
                Text(kanji.glyph)
                    .font(.jpFixed(size, face: store.data.settings.face))
                    .foregroundStyle(Palette.ink)
                    .transition(.blurFade)
            }
        }
        .frame(width: size * 1.1, height: size * 1.1)
        .animation(.easeInOut(duration: 0.2), value: playing)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Kanji \(kanji.glyph)")
    }
}

/// The bookmark that pops on a kanji's page when it is saved: tall as it
/// leaves, wide as it lands, then itself again (squash and stretch), with a
/// ring of light spreading behind it (secondary action).
struct SaveBurst: View {
    let saved: Bool
    @State private var go = false

    private struct Pose {
        var scale = 0.4
        var stretchX = 1.0
        var stretchY = 1.0
        var opacity = 0.0
        var ring = 0.0
    }

    var body: some View {
        KeyframeAnimator(initialValue: Pose(), trigger: go) { pose in
            ZStack {
                Circle()
                    .stroke(Palette.accent.opacity(0.4 * (1 - pose.ring)), lineWidth: 1 + 5 * CGFloat(1 - pose.ring))
                    .frame(width: 96, height: 96)
                    .scaleEffect(0.5 + 1.4 * CGFloat(pose.ring))
                Image(systemName: saved ? "bookmark.fill" : "bookmark.slash")
                    .font(.system(size: 60, weight: .semibold))
                    .foregroundStyle(saved ? Palette.accent : Palette.ink2)
                    .shadow(color: Palette.accent.opacity(saved ? 0.3 : 0), radius: 14, x: 0, y: 6)
                    .scaleEffect(x: CGFloat(pose.stretchX), y: CGFloat(pose.stretchY), anchor: .bottom)
                    .scaleEffect(CGFloat(pose.scale))
                    .opacity(pose.opacity)
            }
        } keyframes: { _ in
            KeyframeTrack(\.scale) {
                SpringKeyframe(1.0, duration: 0.3, spring: .bouncy)
            }
            KeyframeTrack(\.stretchX) {
                CubicKeyframe(0.86, duration: 0.09)
                CubicKeyframe(1.13, duration: 0.09)
                SpringKeyframe(1.0, duration: 0.26, spring: .bouncy)
            }
            KeyframeTrack(\.stretchY) {
                CubicKeyframe(1.14, duration: 0.09)
                CubicKeyframe(0.87, duration: 0.09)
                SpringKeyframe(1.0, duration: 0.26, spring: .bouncy)
            }
            KeyframeTrack(\.opacity) {
                LinearKeyframe(1.0, duration: 0.08)
            }
            KeyframeTrack(\.ring) {
                CubicKeyframe(1.0, duration: 0.6)
            }
        }
        .onAppear { go = true }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// A bookmark leaving the Save panel and travelling along a curve into the
/// ribbon's place on the card's top edge, shrinking as it goes, so the eye
/// follows the save to where it now lives (origin awareness, arcs). Taken
/// off, the bookmark drops away from the ribbon under its own weight.
struct RibbonFlight: View {
    let saving: Bool
    let from: CGPoint
    let to: CGPoint
    @State private var go = false

    private struct Pose {
        var t = 0.0
        var scale = 0.6
        var spin = Angle.zero
        var opacity = 0.0
    }

    var body: some View {
        let flight: Double = saving ? 0.42 : 0.55
        let launch: Double = saving ? 1.3 : 1.0
        let land: Double = saving ? 0.5 : 0.8
        let tilt: Angle = Angle.degrees(saving ? -14 : 24)
        let settle: Angle = Angle.degrees(saving ? 0 : 40)
        let curve: UnitCurve = saving ? UnitCurve.easeInOut : UnitCurve.easeIn
        KeyframeAnimator(initialValue: Pose(), trigger: go) { pose in
            Image(systemName: saving ? "bookmark.fill" : "bookmark.slash.fill")
                .font(.system(size: 30, weight: .semibold))
                .foregroundStyle(saving ? Palette.accent : Palette.ink2)
                .scaleEffect(CGFloat(pose.scale))
                .rotationEffect(pose.spin)
                .opacity(pose.opacity)
                .position(point(pose.t))
        } keyframes: { _ in
            KeyframeTrack(\.t) {
                LinearKeyframe(1.0, duration: flight, timingCurve: curve)
            }
            KeyframeTrack(\.scale) {
                SpringKeyframe(launch, duration: 0.14, spring: .bouncy)
                CubicKeyframe(land, duration: flight - 0.14)
            }
            KeyframeTrack(\.spin) {
                CubicKeyframe(tilt, duration: flight * 0.5)
                CubicKeyframe(settle, duration: flight * 0.5)
            }
            KeyframeTrack(\.opacity) {
                LinearKeyframe(1.0, duration: 0.06)
                LinearKeyframe(1.0, duration: flight - 0.18)
                LinearKeyframe(0.0, duration: 0.12)
            }
        }
        .onAppear { go = true }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// A point on a curve that bows away from the straight line: out to the
    /// side on the way up to the ribbon, tossed up a little before it falls.
    private func point(_ t: Double) -> CGPoint {
        let s = CGFloat(t)
        let bow = CGPoint(x: min(from.x, to.x) - (saving ? 110 : 30),
                          y: saving ? (from.y + to.y) / 2 - 40 : from.y - 26)
        let a: CGFloat = (1 - s) * (1 - s)
        let b: CGFloat = 2 * (1 - s) * s
        let c: CGFloat = s * s
        return CGPoint(x: a * from.x + b * bow.x + c * to.x,
                       y: a * from.y + b * bow.y + c * to.y)
    }
}

// MARK: Study cover

/// Study is one full-screen feed, like a video app: no bars, no buttons,
/// and the Home indicator fades away. Every answer is saved the moment it's
/// given, so leaving — pinch, pull the first card down, Esc, or the
/// VoiceOver escape gesture — never loses anything. The cover itself is
/// clear, so Home shows through whenever a card is pulled away.
struct StudyCover: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var router: Router
    @StateObject private var model: SessionModel
    @State private var previousBest = 0
    let launch: SessionLaunch

    init(launch: SessionLaunch) {
        self.launch = launch
        _model = StateObject(wrappedValue: SessionModel(mode: launch.mode, items: launch.items,
                                                        contextGlyphs: launch.contextGlyphs))
    }

    var body: some View {
        ZStack {
            if model.isFinished {
                RecapView(model: model, previousBest: previousBest, glyphs: launch.lessonGlyphs,
                          onDone: close(animated:))
            }
            if !model.isFinished {
                ReelsFeed(model: model, onClose: close(animated:))
                    .transition(.opacity)
            }
        }
        .presentationBackground(Color.clear)
        .persistentSystemOverlays(.hidden)
        .preferredColorScheme(store.data.settings.appearance.scheme)
        .onAppear { previousBest = store.data.bestCombo }
    }

    /// Gestures that close the session have already moved the card out of
    /// the way, so the cover then goes without a slide of its own.
    private func close(animated: Bool) {
        Speaker.shared.stop()
        Haptics.stop()
        store.saveNow()
        if animated {
            router.session = nil
        } else {
            var transaction = Transaction()
            transaction.disablesAnimations = true
            withTransaction(transaction) { router.session = nil }
        }
    }
}

/// Fades a view in from a blur, the way system content materializes.
struct BlurFade: ViewModifier {
    let amount: CGFloat

    func body(content: Content) -> some View {
        content
            .blur(radius: amount)
            .opacity(amount == 0 ? 1 : 0)
    }
}

extension AnyTransition {
    static var blurFade: AnyTransition {
        .modifier(active: BlurFade(amount: 10), identity: BlurFade(amount: 0))
    }
}

// MARK: Feed

/// How a feed is shown: at home on Today, under the bar and endless; or
/// as a finite run in a full-screen cover, with a close button and a
/// progress line (a kanji's Watch).
enum FeedStyle: Hashable {
    case home, cover
}

/// Where a reel's content may sit on a full-bleed page: below the status
/// bar and the top row, above the caption and — at home — the floating bar.
struct ReelFrame {
    let size: CGSize
    let insets: EdgeInsets
    let style: FeedStyle

    /// The caption block's height: what the reel is, why it's here, and
    /// the way into its kanji.
    static let caption: CGFloat = 84

    /// Where the top row sits.
    var topRow: CGFloat { insets.top + 6 }
    /// Where content may begin.
    var top: CGFloat { insets.top + 62 }
    /// Room kept free at the bottom of the page.
    var bottom: CGFloat {
        switch style {
        case .home: return max(insets.bottom - 14, 10) + NavMetrics.height + 14
        case .cover: return max(insets.bottom, 12) + 14
        }
    }
    /// The reading column: never wider than a comfortable line.
    var column: CGFloat { min(max(size.width - 2 * Space.xl, 200), 440) }
    /// Where the column begins, so the caption lines up with the content.
    var leading: CGFloat { max((size.width - column) / 2, Space.xl) }
    /// The height left for a reel's content.
    var room: CGFloat { max(size.height - top - bottom - ReelFrame.caption, 220) }
}

/// A feed of reels, edge to edge. The reel in view lifts away under a
/// swipe up and the next one, already waiting beneath it, grows to fill
/// the screen; a swipe down drops the previous reel back over it. Momentum
/// decides the outcome, and every turn finishes at the speed of the flick.
struct ReelsFeed: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var router: Router
    @ObservedObject var model: SessionModel
    var style: FeedStyle = .cover
    let onClose: (Bool) -> Void
    @State private var dragY: CGFloat = 0
    @State private var pinch: CGFloat = 1
    @State private var vanishing = false
    @State private var touch = FeedTouch()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Pulling the first reel of a Watch down closes it.
    private var pullingToClose: Bool { style == .cover && dragY > 0 && model.previousItem == nil }
    private var pinching: Bool { pinch < 1 || vanishing }
    private var closing: Bool { pullingToClose || pinching }

    /// The safe area is read by a reader that respects it; the feed is laid
    /// out edge to edge inside. (A reader that itself ignores the safe area
    /// reports none on iOS 26.)
    var body: some View {
        GeometryReader { safe in
            let insets: EdgeInsets = safe.safeAreaInsets
            GeometryReader { geo in
                feed(ReelFrame(size: geo.size, insets: insets, style: style))
            }
            .ignoresSafeArea(.container)
        }
        .background(escapeKey)
        .accessibilityAction(.escape) {
            if style == .cover { onClose(true) }
        }
        .onChange(of: model.current?.id) { _, _ in
            // Reading on, the bar steps back, as it does on a scrolling page.
            if style == .home && model.canUndo { router.scrolled(down: true) }
        }
    }

    private func feed(_ f: ReelFrame) -> some View {
        let height: CGFloat = max(f.size.height, 1)
        let travel: CGFloat = min(abs(dragY) / height, 1)
        let lifting: Bool = dragY < 0
        let returning: Bool = dragY > 0 && model.previousItem != nil
        return ZStack(alignment: .top) {
            backdrop(travel: travel)
            if let next = model.upcoming {
                beneath(next, f: f, uncovered: lifting ? travel : 0)
            }
            if let item = model.current {
                live(item, f: f, travel: travel, returning: returning)
            }
            if returning, let previous = model.previousItem {
                incoming(previous, f: f, travel: travel)
            }
            if model.current != nil {
                GestureSurface(handlers: forwarding, pinches: style == .cover)
                    .frame(width: f.size.width, height: f.size.height)
                    .accessibilityHidden(true)
            }
            topRow(f)
        }
        .frame(width: f.size.width, height: f.size.height)
    }

    /// How far a closing gesture has gone, from 0 to 1.
    private func closeAmount(_ travel: CGFloat) -> CGFloat {
        if vanishing { return 1 }
        if pinch < 1 { return min(max((1 - pinch) / 0.35, 0), 1) }
        return pullingToClose ? travel : 0
    }

    /// The paper under the feed fades as a Watch is pulled away, uncovering
    /// what's beneath — as a photo's background fades when it's pulled down.
    private func backdrop(travel: CGFloat) -> some View {
        let shut: CGFloat = closeAmount(travel)
        let paper: Double = Double(1 - min(shut * 2.5, 1))
        return ZStack {
            Color.black.opacity(Double(0.22 * (1 - shut)) * (1 - paper))
            Palette.paper.opacity(paper)
        }
        .ignoresSafeArea()
    }

    /// The next reel waits under this one, a little smaller and in shadow,
    /// and grows to full size as it is uncovered.
    private func beneath(_ item: StudyItem, f: ReelFrame, uncovered: CGFloat) -> some View {
        let scale: CGFloat = 0.94 + 0.06 * uncovered
        let dim: Double = Double(0.28 * (1 - uncovered))
        let radius: CGFloat = 40 * (1 - uncovered)
        let shut: Double = Double(1 - closeAmount(0))
        return ReelPage(model: model, item: item, live: false, dragY: .constant(0), area: f, frozen: true,
                        onClose: { _ in }, onPinch: { _, _ in })
            .overlay {
                Color.black.opacity(dim)
                    .allowsHitTesting(false)
            }
            .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
            .scaleEffect(scale)
            .opacity(shut)
    }

    /// The reel in hand. Lifted, it takes the rounded corners of a sheet;
    /// at rest it is the whole screen.
    private func live(_ item: StudyItem, f: ReelFrame, travel: CGFloat, returning: Bool) -> some View {
        let lifting: Bool = dragY < 0
        let recede: CGFloat = returning ? travel : 0
        let pulled: CGFloat = pullingToClose ? 1 - 0.12 * travel : 1
        let scale: CGFloat = pinching ? pinch : (1 - 0.06 * recede) * pulled
        let follows: Bool = !reduceMotion && (lifting || pullingToClose)
        let fade: Double = vanishing ? 0 : (reduceMotion && lifting ? Double(1 - travel) : 1)
        let moving: CGFloat = pinching ? 1 : min(travel * 5, 1)
        let radius: CGFloat = 40 * moving
        return ReelPage(model: model, item: item, live: true, dragY: $dragY, area: f, frozen: pinching,
                        onClose: onClose, onPinch: pinchChanged, touch: touch)
            .id(item.id)
            .overlay {
                Color.black.opacity(Double(recede) * 0.25)
                    .allowsHitTesting(false)
            }
            .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
            .scaleEffect(scale, anchor: returning ? .bottom : .center)
            .offset(y: follows ? dragY : 0)
            .opacity(fade)
    }

    /// The previous reel, dropping back in from above on a swipe down.
    private func incoming(_ item: StudyItem, f: ReelFrame, travel: CGFloat) -> some View {
        let drop: CGFloat = reduceMotion ? 0 : dragY - f.size.height
        let fade: Double = reduceMotion ? Double(travel) : 1
        let radius: CGFloat = 40 * (1 - travel)
        return ReelPage(model: model, item: item, live: false, dragY: .constant(0), area: f, frozen: true,
                        onClose: { _ in }, onPinch: { _, _ in })
            .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
            .offset(y: drop)
            .opacity(fade)
    }

    @ViewBuilder
    private func topRow(_ f: ReelFrame) -> some View {
        if style == .cover {
            coverRow(f)
        } else {
            FeedTopRow(model: model)
                .frame(width: f.size.width)
                .offset(y: f.topRow)
        }
    }

    /// Close on the left, progress across the middle, where you are on the
    /// right — or the run, when there is one.
    private func coverRow(_ f: ReelFrame) -> some View {
        HStack(spacing: Space.m) {
            closeButton
            progressLine
            trailingStatus
                .frame(minWidth: 52, alignment: .trailing)
        }
        .frame(width: f.column + 2 * Space.s)
        .frame(width: f.size.width)
        .offset(y: f.topRow)
        .opacity(closing ? 0 : 1)
        .animation(.easeOut(duration: 0.15), value: closing)
    }

    private var closeButton: some View {
        Button {
            onClose(true)
        } label: {
            Image(systemName: "xmark")
                .font(.subheadline.weight(.bold))
                .foregroundStyle(Palette.ink)
                .frame(width: 34, height: 34)
                .glassBackground(Circle(), interactive: true)
                .frame(width: Metrics.minTap, height: Metrics.minTap)
                .contentShape(Circle())
        }
        .buttonStyle(PressableStyle(scale: 0.9))
        .accessibilityLabel("Close")
        .keyboardShortcut(.cancelAction)
    }

    /// The run as a line of ink being written: what's done is dry and dark,
    /// and the tip — where the brush is now — is wet, in the accent.
    private var progressLine: some View {
        GeometryReader { geo in
            let share = CGFloat(min(max(model.progress, 0), 1))
            let written: CGFloat = max(geo.size.width * share, 3)
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(Palette.ink.opacity(0.1))
                Capsule()
                    .fill(Palette.ink.opacity(0.8))
                    .frame(width: written)
                Circle()
                    .fill(Palette.accent)
                    .frame(width: 7, height: 7)
                    .bloom(Palette.accent, strength: 0.55, radius: 5)
                    .offset(x: written - 3.5)
                    .opacity(share > 0 && share < 1 ? 1 : 0)
            }
        }
        .frame(height: 3)
        .animation(Motion.settle, value: model.progress)
        .accessibilityElement()
        .accessibilityLabel("\(model.completed) of \(model.total) done")
    }

    @ViewBuilder
    private var trailingStatus: some View {
        ZStack(alignment: .trailing) {
            if model.combo >= 3 {
                ComboChip(combo: model.combo)
                    .transition(.scale(scale: 0.7).combined(with: .opacity))
            } else {
                Text("\(model.completed)/\(model.total)")
                    .font(.footnote.weight(.medium))
                    .monospacedDigit()
                    .foregroundStyle(Palette.ink2)
                    .contentTransition(.numericText())
                    .transition(.opacity)
                    .accessibilityHidden(true)
            }
        }
        .animation(Motion.flick, value: model.combo >= 3)
    }

    /// The feed's one touch surface, passing every gesture to the reel in
    /// view. A finger landing while a reel is still flying away first ends
    /// that turn (see `FeedTouch`).
    private var forwarding: GestureSurface.Handlers {
        let touch = self.touch
        var h = GestureSurface.Handlers()
        h.pressChanged = { down, point in
            if down { touch.hurry() }
            touch.handlers.pressChanged(down, point)
        }
        h.tap = { point in touch.handlers.tap(point) }
        h.doubleTap = { point in touch.handlers.doubleTap(point) }
        h.holdBegan = { touch.handlers.holdBegan() }
        h.holdEnded = { touch.handlers.holdEnded() }
        h.panChanged = { translation, point in touch.handlers.panChanged(translation, point) }
        h.panEnded = { translation, velocity in touch.handlers.panEnded(translation, velocity) }
        h.pinchChanged = { scale in touch.handlers.pinchChanged(scale) }
        h.pinchEnded = { scale in touch.handlers.pinchEnded(scale) }
        h.hover = { point in touch.handlers.hover(point) }
        h.epoch = model.current.map { $0.id.hashValue } ?? 0
        return h
    }

    /// Pinching shrinks the reel under the fingers, as when closing a
    /// photo; let go small enough and the Watch is gone.
    private func pinchChanged(_ scale: CGFloat, ended: Bool) {
        guard style == .cover, !vanishing, model.current != nil else { return }
        if ended {
            if scale < 0.8 {
                vanish()
            } else {
                withAnimation(Motion.flick) { pinch = 1 }
            }
        } else {
            pinch = scale < 1 ? max(scale, 0.4) : 1
        }
    }

    private func vanish() {
        Haptics.snap()
        withAnimation(Motion.settle) {
            vanishing = true
            pinch = 0.6
        } completion: {
            onClose(false)
        }
    }

    @ViewBuilder
    private var escapeKey: some View {
        if style == .cover {
            Button("") { onClose(true) }
                .keyboardShortcut(.cancelAction)
                .opacity(0)
                .accessibilityHidden(true)
        }
    }
}

/// The top of the home feed: the run of first-try answers on the left, the
/// switch between For you and Saved in the middle, the day's ring on the
/// right — and, the first time each day, a greeting beneath them that says
/// what the day holds and then steps aside.
struct FeedTopRow: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var router: Router
    @ObservedObject var model: SessionModel
    @State private var greeting: String? = nil

    var body: some View {
        ZStack {
            // The middle holds the greeting for its few seconds, then the
            // switch — never both, so neither covers the reel below.
            Group {
                if let greeting = greeting {
                    greetingLabel(greeting)
                        .transition(.opacity.combined(with: .scale(scale: 0.96)))
                } else if !store.data.saved.isEmpty {
                    scopeSwitch
                        .transition(.opacity)
                }
            }
            .padding(.horizontal, 52)
            HStack(alignment: .center, spacing: Space.s) {
                run
                Spacer(minLength: Space.s)
                DaySeal(progress: store.todayProgress, date: Showcase.now ?? Date(), size: 40)
            }
        }
        .frame(height: 44)
        .padding(.horizontal, Space.l)
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .animation(Motion.settle, value: greeting == nil)
        .onAppear(perform: greet)
        .onChange(of: model.current?.id) { _, _ in
            if model.canUndo && greeting != nil { greeting = nil }
        }
    }

    private func greetingLabel(_ text: String) -> some View {
        Text(text)
            .font(.footnote.weight(.semibold))
            .foregroundStyle(Palette.ink)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .padding(.horizontal, Space.m)
            .frame(height: 34)
            .glassBackground(Capsule())
            .accessibilityAddTraits(.isStaticText)
    }

    private var scopeSwitch: some View {
        let options: [SlidePill<FeedScope>.Option] = [
            SlidePill<FeedScope>.Option(value: .forYou, title: "For you"),
            SlidePill<FeedScope>.Option(value: .saved, title: "Saved")
        ]
        return SlidePill<FeedScope>(label: "Feed", options: options, selection: $router.feedScope, compact: true)
            .fixedSize()
    }

    private var run: some View {
        ZStack(alignment: .leading) {
            if model.combo >= 3 {
                ComboChip(combo: model.combo)
                    .transition(.scale(scale: 0.7).combined(with: .opacity))
            }
        }
        .frame(minWidth: 40, alignment: .leading)
        .animation(Motion.flick, value: model.combo >= 3)
    }

    /// Once per study day: hello, and what today holds.
    private func greet() {
        let day = store.todayKey
        guard store.data.greetedDay != day, model.scope == .forYou else { return }
        // The simulator's pictures greet only on the scenes about the day.
        if Showcase.isOn && Showcase.scene != "feed" && Showcase.scene != "feed-done" { return }
        store.data.greetedDay = day
        greeting = line()
        // In the simulator's pictures it stays until the first swipe.
        guard !Showcase.isOn else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 5) {
            greeting = nil
        }
    }

    private func line() -> String {
        let hour = Calendar.current.component(.hour, from: Showcase.now ?? Date())
        let hello: String
        switch hour {
        case 5..<11: hello = "おはよう"
        case 11..<17: hello = "こんにちは"
        default: hello = "こんばんは"
        }
        let due = store.dueCount
        let new = store.lessonsAvailableToday
        var parts: [String] = [hello]
        if due > 0 { parts.append(due == 1 ? "1 to review" : "\(due) to review") }
        if new > 0 { parts.append("\(new) new") }
        if due == 0 && new == 0 { parts.append("all done for today") }
        return parts.joined(separator: " · ")
    }
}

/// Today: the feed. It opens on a reel, never on a menu — the day's
/// reviews and new kanji woven between lighter reels, then an endless rest
/// that is never graded. For you shows everything; Saved only the kanji
/// you've kept, like Following.
struct FeedView: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var router: Router
    @StateObject private var forYou = SessionModel(feed: .forYou)
    @StateObject private var saved = SessionModel(feed: .saved)

    private var scope: FeedScope { store.data.saved.isEmpty ? .forYou : router.feedScope }

    var body: some View {
        ZStack {
            Palette.paper
                .ignoresSafeArea()
            if scope == .saved {
                ReelsFeed(model: saved, style: .home, onClose: { _ in })
                    .transition(.opacity)
            } else {
                ReelsFeed(model: forYou, style: .home, onClose: { _ in })
                    .transition(.opacity)
            }
        }
        .animation(Motion.settle, value: scope)
        .toolbar(.hidden, for: .navigationBar)
        .onAppear { fill() }
        .onChange(of: scope) { _, _ in fill() }
    }

    private func fill() {
        let model: SessionModel = scope == .saved ? saved : forYou
        model.refill(store: store)
    }
}

/// Where the tappable parts of a reel lie — a pick's answers, the
/// caption's way in — in the reel's own space, so the one touch surface
/// over the feed can tell which was tapped.
struct ReelHitKey: PreferenceKey {
    static let defaultValue: [Int: CGRect] = [:]

    static func reduce(value: inout [Int: CGRect], nextValue: () -> [Int: CGRect]) {
        value.merge(nextValue()) { _, new in new }
    }
}

extension View {
    /// Marks a tappable part of a reel (see `ReelHitKey`).
    func reelHit(_ id: Int) -> some View {
        background {
            GeometryReader { geo in
                Color.clear
                    .preference(key: ReelHitKey.self, value: [id: geo.frame(in: .named("reel"))])
            }
        }
    }
}

/// The deck's touch surface and the card that answers it.
///
/// The surface stays where the top card rests instead of riding on the
/// card, so a finger that lands while a card is still flying away takes
/// hold of the next one at once: the turn in flight finishes on the spot
/// and the same touch carries on — a tap reveals, a swipe turns again.
/// Nothing waits for an animation to end (interruptible motion, Doherty
/// threshold).
final class FeedTouch {
    /// The live card's gestures; the card puts them here each time it draws.
    var handlers = GestureSurface.Handlers()
    private var pending: (() -> Void)? = nil
    private var ticket = 0

    /// Holds the end of a page turn until its animation finishes or a new
    /// touch hurries it; returns the ticket that finishes it.
    func hold(_ end: @escaping () -> Void) -> Int {
        ticket += 1
        pending = end
        return ticket
    }

    /// The animation of the turn with this ticket has finished.
    func complete(_ ticket: Int) {
        guard ticket == self.ticket, let end = pending else { return }
        pending = nil
        end()
    }

    /// A finger landed: whatever turn is in flight ends now.
    func hurry() {
        guard let end = pending else { return }
        pending = nil
        end()
    }
}

/// Consecutive first-try answers. It appears at three, rolls up with the
/// run and simply disappears on a miss — no penalty, no lost streak. Each
/// step up is a small bump; the milestones — 5, 10, 20, 30, 50, 100 — are
/// the session's peaks and are allowed to be more than life-size: the chip
/// leaps, wobbles and flashes amber (exaggeration, peak–end).
struct ComboChip: View {
    let combo: Int

    private static let milestones: Set<Int> = [5, 10, 20, 30, 50, 100]

    private struct Pop {
        var scale = 1.0
        var tilt = Angle.zero
        var glow = 0.0
    }

    var body: some View {
        let big: Bool = ComboChip.milestones.contains(combo)
        let peak: Double = big ? 1.45 : 1.08
        let rise: Double = big ? 0.18 : 0.12
        let swing: Double = big ? 1 : 0
        KeyframeAnimator(initialValue: Pop(), trigger: combo) { pop in
            chip
                .background(Palette.kohaku.opacity(0.3 * pop.glow), in: Capsule())
                .scaleEffect(CGFloat(pop.scale))
                .rotationEffect(pop.tilt)
                .shadow(color: Palette.kohaku.opacity(0.45 * pop.glow), radius: 10, x: 0, y: 3)
        } keyframes: { _ in
            KeyframeTrack(\.scale) {
                SpringKeyframe(peak, duration: rise, spring: .bouncy)
                SpringKeyframe(1.0, duration: 0.3, spring: .bouncy)
            }
            KeyframeTrack(\.tilt) {
                CubicKeyframe(Angle.degrees(-9 * swing), duration: 0.08)
                CubicKeyframe(Angle.degrees(7 * swing), duration: 0.1)
                CubicKeyframe(Angle.degrees(-3 * swing), duration: 0.1)
                SpringKeyframe(Angle.zero, duration: 0.2, spring: .smooth)
            }
            KeyframeTrack(\.glow) {
                CubicKeyframe(swing, duration: 0.1)
                CubicKeyframe(0.0, duration: 0.7)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(combo) in a row")
    }

    private var chip: some View {
        HStack(spacing: 3) {
            Image(systemName: "flame.fill")
                .font(.caption2.weight(.bold))
                .symbolEffect(.bounce, value: combo)
            Text("\(combo)")
                .font(.figure(.footnote, weight: .bold))
                .monospacedDigit()
                .contentTransition(.numericText(value: Double(combo)))
        }
        .foregroundStyle(Palette.matcha)
        .padding(.horizontal, Space.s)
        .frame(height: 26)
        .background(Palette.matcha.opacity(0.14), in: Capsule())
        .animation(Motion.flick, value: combo)
    }
}

/// The ribbon that hangs from a saved card's top edge, as a bookmark hangs
/// from a page. Saved just now, it lands and swings on its top edge before
/// it comes to rest, like cloth (follow-through, arcs).
struct BookmarkRibbon: View {
    var swings = false
    @State private var go = false

    private struct Swing {
        var angle = Angle.zero
    }

    var body: some View {
        KeyframeAnimator(initialValue: Swing(), trigger: go) { swing in
            RibbonShape()
                .fill(Palette.accent.gradient)
                .frame(width: 18, height: 34)
                .shadow(color: Color.black.opacity(0.12), radius: 2, x: 0, y: 1)
                .rotationEffect(swing.angle, anchor: .top)
        } keyframes: { _ in
            KeyframeTrack(\.angle) {
                LinearKeyframe(Angle.zero, duration: 0.55)
                CubicKeyframe(Angle.degrees(7), duration: 0.16)
                CubicKeyframe(Angle.degrees(-4), duration: 0.2)
                CubicKeyframe(Angle.degrees(1.5), duration: 0.2)
                CubicKeyframe(Angle.zero, duration: 0.22)
            }
        }
        .onAppear { if swings { go = true } }
        .accessibilityHidden(true)
    }
}

struct RibbonShape: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: rect.minX, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        p.addLine(to: CGPoint(x: rect.midX, y: rect.maxY - rect.width * 0.45))
        p.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        p.closeSubpath()
        return p
    }
}

/// What arrives a beat after a reel does — the English under a line, a
/// word's meaning, a guess's answer: held back so there is a moment to try
/// first, then rising into place out of a soft blur. It keeps its room
/// while hidden, so nothing jumps.
struct SecondBeat: ViewModifier {
    let shown: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .opacity(shown ? 1 : 0)
            .blur(radius: shown || reduceMotion ? 0 : 4)
            .offset(y: shown || reduceMotion ? 0 : 8)
            .animation(Motion.reveal, value: shown)
    }
}

/// One reel. There are no buttons: the reel is the control.
///
///   tap          reveal · hear it again · pick an answer
///   swipe ↑      next — a review counts as known unless marked
///   swipe ↓      back to the previous reel, its answer undone
///   swipe →      Forgot, on a review         swipe ←   Save
///   double-tap   Easy on a review, "I already know this" on a new kanji,
///                and a heart on anything else
///   hold         stroke order and sound
///   pinch        close (a Watch)
///
/// Every reel fills the screen with its own light; what it asks sits in the
/// middle, and a caption at the bottom says what kind of reel it is, why
/// it's here and — once nothing would be given away — the way into its
/// kanji. Hardware keys and VoiceOver actions cover every gesture.
struct ReelPage: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var router: Router
    @ObservedObject var model: SessionModel
    let item: StudyItem
    let live: Bool
    @Binding var dragY: CGFloat
    /// Where the reel's content may sit (see `ReelFrame`).
    let area: ReelFrame
    /// True while a pinch is in progress; swipes wait.
    let frozen: Bool
    let onClose: (Bool) -> Void
    /// The pinch's scale, and whether it has ended.
    let onPinch: (CGFloat, Bool) -> Void
    /// The feed's touch surface; given to the reel in view only.
    var touch: FeedTouch? = nil
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var revealed = false
    @State private var marked = false
    @State private var easy = false
    @State private var dragX: CGFloat = 0
    @State private var axis: Axis? = nil
    @State private var armed = false
    @State private var leaving = false
    @State private var holding = false
    @State private var pressing = false
    @State private var autoStrokes = false
    @State private var showHeart = false
    @State private var heartToken = 0
    @State private var showSaveBurst = false
    @State private var saveToken = 0
    /// Where the last double-tap landed, for the heart.
    @State private var heartAt: CGPoint? = nil
    /// Saved while this reel was in view, so its ribbon lands and swings.
    @State private var justSaved = false
    @State private var shownAt = Date()
    @State private var answerMs = 0
    @State private var typed = ""
    @State private var verdict: Bool? = nil
    @State private var hint: String? = nil
    @State private var usedHint = false
    @State private var inferredMiss: MissReason? = nil
    @State private var shakes: CGFloat = 0
    /// The answer tapped on a pick.
    @State private var chosen: Int? = nil
    /// The second beat has come (see `SecondBeat`).
    @State private var late = false
    /// Where the tappable parts of the reel lie (see `ReelHitKey`).
    @State private var hits: [Int: CGRect] = [:]
    /// Replayed, held, saved or loved here: the feed takes it as interest.
    @State private var engaged = false
    @State private var replays = 0
    @FocusState var fieldFocused: Bool

    /// Sideways: how far a swipe must go to commit, and where the reel stops
    /// following 1:1.
    private static let sideThreshold: CGFloat = 76
    private static let sideLimit: CGFloat = 104
    /// Movement before a swipe is locked to an axis.
    private static let lockDistance: CGFloat = 14
    /// The caption's way in, and a moment's own action, among the hits.
    private static let chipHit = 100
    private static let actionHit = 101

    private enum Answer {
        case open, right, wrong, other
    }

    private var settings: AppSettings { store.data.settings }
    private var kanji: Kanji? { store.library.byGlyph[item.glyph] }
    private var isCard: Bool { item.kind == .card }
    private var typing: Bool { isCard && item.facet == .reading && settings.typeReadings }
    private var hero: CGFloat { min(area.column * 0.5, area.room * 0.34, 210) }
    private var card: Card? { store.card(item.glyph, item.facet) }
    private var strokesShowing: Bool { holding || autoStrokes }
    /// Reels about a kanji can be saved; a story or a moment can't.
    private var canSave: Bool { kanji != nil && item.kind != .story && item.kind != .moment }
    private var saved: Bool { canSave && store.isSaved(item.glyph) }

    private var canAdvance: Bool {
        if typing && verdict == nil { return false }
        if item.kind == .pick && item.graded && chosen == nil { return false }
        return true
    }

    private var word: Word? {
        guard let k = kanji, !k.words.isEmpty else { return nil }
        return k.words[item.wordIndex % k.words.count]
    }

    private var passage: Passage? {
        guard let id = item.passageID else { return nil }
        return store.library.passages.first { $0.id == id }
    }

    private var storyLine: PassageLine? {
        guard let p = passage, p.lines.indices.contains(item.line) else { return nil }
        return p.lines[item.line]
    }

    /// The memory hook appears only when it helps: new, relearning or
    /// repeatedly forgotten cards, or once marked forgotten.
    private var needsSupport: Bool {
        if marked { return true }
        guard let c = card else { return true }
        return c.phase != .review || c.leech
    }

    /// Whether everything the reel needs is there; a reel that can't be
    /// shown is passed over, never shown blank.
    private var isPlayable: Bool {
        switch item.kind {
        case .story:
            return storyLine != nil
        case .moment:
            return item.moment != nil
        case .pick:
            guard let p = item.pick, p.options.count >= 2, p.options.indices.contains(p.answer) else { return false }
            return p.style == .story ? passage != nil : kanji != nil
        case .card:
            guard kanji != nil else { return false }
            return item.facet != .reading || word != nil
        case .word:
            return word != nil
        case .context:
            return !(kanji?.sentence.isEmpty ?? true)
        case .guess:
            return kanji.map { FeedPlanner.hasParts($0) } ?? false
        case .teach:
            return kanji != nil
        }
    }

    var body: some View {
        if isPlayable {
            if live {
                livePage
            } else {
                reel
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        } else {
            Color.clear.onAppear {
                if live { model.skipCurrent(store: store) }
            }
        }
    }

    // MARK: Layout

    private var livePage: some View {
        // The feed's one touch surface serves whichever reel is in view.
        touch?.handlers = surfaceHandlers
        return withAccessibility(reel)
            .background(hiddenKeys)
            .onAppear(perform: appear)
    }

    /// The reel, with the action a sideways swipe will take waiting
    /// beneath it, as with Mail's swipe actions.
    private var reel: some View {
        let turn: Double = reduceMotion ? 0 : Double(dragX) / 90
        return ZStack {
            swipePanels
            page
                .offset(x: dragX)
                .rotationEffect(.degrees(turn), anchor: .bottom)
        }
        .frame(width: area.size.width, height: area.size.height)
    }

    private var page: some View {
        ZStack(alignment: .topLeading) {
            backdrop
            column
            caption
            bursts
        }
        .frame(width: area.size.width, height: area.size.height)
        .coordinateSpace(.named("reel"))
        .onPreferenceChange(ReelHitKey.self) { value in
            hits = value
        }
    }

    /// The reel's own light, tinted when a review is marked.
    private var backdrop: some View {
        ZStack {
            AmbientBackground(wash: wash, animated: live)
            if marked {
                LinearGradient(colors: [Palette.shu.opacity(0), Palette.shu.opacity(0.09)],
                               startPoint: .top, endPoint: .bottom)
                    .transition(.opacity)
            }
            if easy {
                LinearGradient(colors: [Palette.sakura.opacity(0), Palette.sakura.opacity(0.07)],
                               startPoint: .top, endPoint: .bottom)
                    .transition(.opacity)
            }
        }
        .animation(Motion.settle, value: marked)
        .animation(Motion.settle, value: easy)
        .allowsHitTesting(false)
    }

    private var wash: Wash {
        switch item.kind {
        case .card: return .focus
        case .teach: return .reel(.meet)
        case .pick: return .reel(.pick)
        case .guess: return .reel(.guess)
        case .word, .context: return .reel(.say)
        case .story: return .reel(.story)
        case .moment: return .done
        }
    }

    /// The content, centred in the room between the top row and the
    /// caption, never wider than a comfortable line.
    private var column: some View {
        VStack(spacing: 0) {
            Color.clear
                .frame(height: area.top)
            Spacer(minLength: 0)
            content
                .frame(width: area.column)
                .scaleEffect(pressing && !reduceMotion ? 0.985 : 1)
                .animation(Motion.press, value: pressing)
            Spacer(minLength: Space.s)
            bottomArea
                .frame(width: area.column)
            Color.clear
                .frame(height: area.bottom + ReelFrame.caption + Space.s)
        }
        .frame(width: area.size.width, height: area.size.height)
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
    }

    @ViewBuilder
    private var content: some View {
        switch item.kind {
        case .teach:
            if let k = kanji { teachContent(k) }
        case .card:
            if let k = kanji { cardContent(k) }
        case .context:
            if let k = kanji { contextContent(k) }
        case .word:
            if let k = kanji, let w = word { wordContent(k, w) }
        case .guess:
            if let k = kanji { guessContent(k) }
        case .pick:
            if let p = item.pick { pickContent(p) }
        case .story:
            if let p = passage, let line = storyLine { storyContent(p, line) }
        case .moment:
            if let m = item.moment { momentContent(m) }
        }
    }

    // MARK: Caption

    /// Bottom left, where a caption sits under a video: what kind of reel
    /// this is (and any mark on it), why it's here, and the way in.
    private var caption: some View {
        VStack(alignment: .leading, spacing: Space.xxs + 2) {
            HStack(spacing: Space.xs) {
                Caption(text: kindLabel, color: kindTint)
                stateBadge
                if saved {
                    BookmarkRibbon(swings: justSaved && !reduceMotion)
                        .scaleEffect(0.62, anchor: .top)
                        .frame(width: 12, height: 22, alignment: .top)
                        .transition(.move(edge: .top).combined(with: .opacity))
                }
            }
            .animation(Motion.flick, value: marked)
            .animation(Motion.flick, value: easy)
            .animation(ribbonMotion, value: saved)
            if !item.reason.isEmpty {
                Text(item.reason)
                    .font(.footnote)
                    .foregroundStyle(Palette.ink2)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
            }
            chipSlot
        }
        .frame(width: area.column, height: ReelFrame.caption, alignment: .bottomLeading)
        .padding(.leading, area.leading)
        .frame(width: area.size.width, height: max(area.size.height - area.bottom, 0), alignment: .bottomLeading)
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .allowsHitTesting(false)
    }

    private var kindLabel: String {
        switch item.kind {
        case .card:
            let ask: String
            switch item.facet {
            case .meaning: ask = "Meaning"
            case .reading: ask = typing ? "Type the reading" : "Say the reading"
            case .writing: ask = "Writing"
            }
            if !item.graded { return "Practice · " + ask }
            return (item.check ? "Check · " : "Remember · ") + ask
        case .teach:
            if item.graded { return "New kanji" }
            return model.mode == .practice ? "The kanji" : "Coming up"
        case .pick: return item.check ? "Check" : "Quick pick"
        case .guess: return "Guess"
        case .word: return "Say it"
        case .context: return "In a sentence"
        case .story: return "Story"
        case .moment: return "Moment"
        }
    }

    private var kindTint: Color {
        (item.kind == .teach && item.graded) || item.check ? Palette.accent : Palette.ink2
    }

    @ViewBuilder
    private var stateBadge: some View {
        if marked {
            badge("arrow.counterclockwise", title: "Forgot", tint: Palette.shu)
        } else if easy {
            badge("heart.fill", title: "Easy", tint: Palette.sakura)
        }
    }

    private func badge(_ symbol: String, title: String, tint: Color) -> some View {
        HStack(spacing: 5) {
            Image(systemName: symbol)
                .font(.caption2.weight(.bold))
            Text(title)
                .font(.caption.weight(.semibold))
        }
        .foregroundStyle(tint)
        .lineLimit(1)
        .padding(.horizontal, 9)
        .frame(height: 22)
        .background(tint.opacity(0.12), in: Capsule())
        .transition(.scale(scale: 0.7).combined(with: .opacity))
    }

    /// The way into the reel's kanji — or its whole text — once nothing on
    /// the reel would be given away by it.
    @ViewBuilder
    private var chipSlot: some View {
        if chipShown, let title = chipTitle {
            HStack(spacing: 6) {
                Text(title.glyph)
                    .font(.jp(16, bold: true, relativeTo: .subheadline))
                    .lineLimit(1)
                Text(title.detail)
                    .font(.footnote.weight(.semibold))
                    .lineLimit(1)
                Image(systemName: "chevron.right")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(Palette.ink3)
            }
            .foregroundStyle(Palette.ink)
            .padding(.horizontal, Space.s)
            .frame(height: 32)
            .glassBackground(Capsule())
            .reelHit(ReelPage.chipHit)
            .transition(.opacity.combined(with: .scale(scale: 0.9, anchor: .leading)))
        }
    }

    private var chipTitle: (glyph: String, detail: String)? {
        if let p = passage { return (Ruby.plain(p.title), "Read it all") }
        guard let k = kanji else { return nil }
        return (k.glyph, k.primaryMeaning)
    }

    private var chipShown: Bool {
        guard area.style == .home, chipTitle != nil else { return false }
        switch item.kind {
        case .card: return revealed
        case .pick: return chosen != nil
        case .guess: return late
        case .teach, .word, .context, .story: return true
        case .moment: return false
        }
    }

    /// A ribbon being saved drops in just as the bookmark flying to it
    /// arrives; one taken off goes at once.
    private var ribbonMotion: Animation {
        if reduceMotion { return .easeOut(duration: 0.2) }
        return saved ? Animation.spring(duration: 0.4, bounce: 0.3).delay(0.3) : Motion.settle
    }

    // MARK: Swipe actions and bursts

    /// Pushing the reel right uncovers Forgot in vermilion; pushing it left
    /// uncovers Save in indigo. The icon grows and the colour deepens at the
    /// point where letting go will commit.
    private var swipePanels: some View {
        ZStack {
            if dragX > 0 && isCard {
                actionPanel(symbol: marked ? "arrow.uturn.backward" : "arrow.counterclockwise",
                            title: marked ? "Undo" : "Forgot", tint: Palette.shu,
                            leading: true, amount: dragX)
            }
            if dragX < 0 && canSave {
                actionPanel(symbol: saved ? "bookmark.slash.fill" : "bookmark.fill",
                            title: saved ? "Unsave" : "Save", tint: Palette.accent,
                            leading: false, amount: -dragX)
            }
        }
        .accessibilityHidden(true)
    }

    private func actionPanel(symbol: String, title: String, tint: Color, leading: Bool, amount: CGFloat) -> some View {
        let shown: Double = Double(min(amount / 56, 1))
        return ZStack(alignment: leading ? .leading : .trailing) {
            tint.opacity(armed ? 1 : 0.8)
            VStack(spacing: 5) {
                Image(systemName: symbol)
                    .font(.title2.weight(.semibold))
                    .symbolEffect(.bounce, value: armed)
                Text(title)
                    .font(.caption.weight(.semibold))
            }
            .foregroundStyle(Color.white)
            .frame(width: ReelPage.sideLimit)
            // Past the point of no return the icon jumps to a little more
            // than life-size (exaggeration), so the threshold can't be missed.
            .scaleEffect(armed ? 1.22 : 0.88 + 0.12 * CGFloat(shown))
            .opacity(shown)
        }
        .animation(armed ? Animation.spring(duration: 0.3, bounce: 0.45) : Motion.press, value: armed)
    }

    @ViewBuilder
    private var bursts: some View {
        if showHeart {
            HeartBurst(at: heartAt)
                .id(heartToken)
                .transition(.identity)
        }
        if showSaveBurst {
            RibbonFlight(saving: saved,
                         from: saved ? savePanelPoint : ribbonPoint,
                         to: saved ? ribbonPoint : dropPoint)
                .id(saveToken)
                .transition(.identity)
        }
    }

    /// Where the Save panel's icon sits behind the reel; where the ribbon
    /// hangs in the caption; where a ribbon taken off falls to.
    private var savePanelPoint: CGPoint {
        CGPoint(x: area.size.width - ReelPage.sideLimit / 2, y: area.size.height / 2)
    }

    private var ribbonPoint: CGPoint {
        CGPoint(x: area.leading + 150, y: area.size.height - area.bottom - ReelFrame.caption + 14)
    }

    private var dropPoint: CGPoint {
        CGPoint(x: area.leading + 110, y: area.size.height - area.bottom + 30)
    }

    // MARK: Remember

    private func cardContent(_ k: Kanji) -> some View {
        VStack(spacing: Space.xl) {
            prompt(k)
            if revealed {
                // The lines unveil themselves, one after another.
                answer(k)
                    .transition(.identity)
            }
        }
        .animation(Motion.reveal, value: revealed)
    }

    @ViewBuilder
    private func prompt(_ k: Kanji) -> some View {
        switch item.facet {
        case .meaning, .writing:
            StrokeGlyph(kanji: k, size: revealed ? hero * 0.66 : hero, playing: strokesShowing, loops: holding)
        case .reading:
            if let w = word {
                VStack(spacing: Space.s) {
                    if strokesShowing && !k.strokePaths.isEmpty {
                        StrokeGlyph(kanji: k, size: hero * 0.6, playing: true, loops: holding)
                            .transition(.scale(scale: 0.9).combined(with: .opacity))
                    }
                    jpText(w.word, highlight: k.glyph, size: min(hero * 0.55, 76), face: settings.face)
                        .lineLimit(1)
                        .minimumScaleFactor(0.4)
                    Text(w.meaning)
                        .font(.body)
                        .foregroundStyle(Palette.ink2)
                        .multilineTextAlignment(.center)
                        .lineLimit(3)
                }
                .animation(Motion.settle, value: strokesShowing)
            }
        }
    }

    /// Meaning, then readings, then — when it helps — the memory hook: each
    /// line a step quieter than the one above, and each arriving a beat
    /// after it, so the eye is led down the reel in reading order.
    private func answer(_ k: Kanji) -> some View {
        VStack(spacing: Space.l) {
            RevealRule()
            VStack(spacing: Space.xs) {
                switch item.facet {
                case .meaning, .writing:
                    Text(k.meaningList.capitalizedFirst)
                        .font(.display(.title, weight: .semibold))
                        .tracking(Tracking.title)
                        .foregroundStyle(Palette.ink)
                        .multilineTextAlignment(.center)
                        .lineLimit(2)
                        .minimumScaleFactor(0.7)
                    Text(readingLine(k))
                        .font(.jp(17, relativeTo: .body))
                        .foregroundStyle(Palette.ink2)
                        .multilineTextAlignment(.center)
                        .lineLimit(2)
                case .reading:
                    if let w = word {
                        readingAnswer(w)
                    }
                }
            }
            .modifier(Unveil(order: 0))
            if needsSupport {
                MixedText(hookText(k), style: .callout)
                    .foregroundStyle(Palette.ink2)
                    .multilineTextAlignment(.center)
                    .lineSpacing(4)
                    .fixedSize(horizontal: false, vertical: true)
                    .modifier(Unveil(order: 1))
            }
            if card?.leech ?? false {
                lookAlikes(k)
                    .modifier(Unveil(order: 2))
            }
        }
    }

    private func readingAnswer(_ w: Word) -> some View {
        VStack(spacing: Space.xs) {
            Text(w.readings.joined(separator: " / "))
                .font(.jp(30, relativeTo: .title))
                .foregroundStyle(readingColor)
                .lineLimit(2)
                .minimumScaleFactor(0.6)
                .multilineTextAlignment(.center)
            if verdict == false && !typed.isEmpty {
                Text(typed)
                    .font(.jp(17, relativeTo: .body))
                    .strikethrough()
                    .foregroundStyle(Palette.shu)
                    .accessibilityLabel("You typed \(typed)")
            }
        }
    }

    private var readingColor: Color {
        if marked { return Palette.shu }
        if verdict == true { return Palette.matcha }
        return Palette.ink
    }

    private func lookAlikes(_ k: Kanji) -> some View {
        VStack(spacing: Space.xs) {
            ForEach(store.library.confusions(for: k.glyph)) { confusion in
                MixedText(confusion.tip, style: .footnote)
                    .foregroundStyle(Palette.ink2)
                    .multilineTextAlignment(.center)
                    .lineSpacing(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    // MARK: Meet

    /// A new kanji on one reel. The layout steps down — fewer words, no
    /// sentence — until it fits, so nothing ever needs scrolling.
    private func teachContent(_ k: Kanji) -> some View {
        ViewThatFits(in: .vertical) {
            teachLayout(k, words: 3, sentence: true)
            teachLayout(k, words: 2, sentence: false)
            teachLayout(k, words: 0, sentence: false)
        }
        .frame(maxHeight: area.room)
    }

    private func teachLayout(_ k: Kanji, words: Int, sentence: Bool) -> some View {
        VStack(spacing: Space.l) {
            StrokeGlyph(kanji: k, size: hero * 0.78, playing: strokesShowing, loops: holding)
            VStack(spacing: Space.xs) {
                Text(k.meaningList.capitalizedFirst)
                    .font(.display(.title, weight: .semibold))
                    .tracking(Tracking.title)
                    .foregroundStyle(Palette.ink)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .minimumScaleFactor(0.7)
                Text(readingLine(k))
                    .font(.jp(17, relativeTo: .body))
                    .foregroundStyle(Palette.ink2)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
            }
            VStack(spacing: Space.s) {
                if !k.parts.isEmpty {
                    MixedText(k.parts.map { "\($0.glyph) \($0.meaning)" }.joined(separator: "  +  "), style: .footnote)
                        .foregroundStyle(Palette.ink2)
                        .multilineTextAlignment(.center)
                }
                MixedText(hookText(k), style: .callout)
                    .foregroundStyle(Palette.ink2)
                    .multilineTextAlignment(.center)
                    .lineSpacing(4)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if words > 0 {
                teachWords(k, limit: words)
            }
            if sentence && !k.sentence.isEmpty {
                teachSentence(k)
            }
        }
    }

    private func teachWords(_ k: Kanji, limit: Int) -> some View {
        VStack(spacing: 0) {
            ForEach(Array(k.words.prefix(limit))) { w in
                teachWordRow(w, k: k)
            }
        }
        .frame(maxWidth: 400)
        .well(radius: Radius.control)
    }

    private func teachWordRow(_ w: Word, k: Kanji) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: Space.s) {
            jpText(w.word, highlight: k.glyph, size: 18, face: settings.face, fixed: false)
                .fixedSize()
            Text(w.primaryReading)
                .font(.jp(13, relativeTo: .footnote))
                .foregroundStyle(Palette.ink2)
                .fixedSize()
            Spacer(minLength: Space.s)
            Text(w.meaning)
                .font(.footnote)
                .foregroundStyle(Palette.ink2)
                .multilineTextAlignment(.trailing)
                .lineLimit(2)
        }
        .padding(.horizontal, Space.m)
        .padding(.vertical, Space.xs + 2)
    }

    private func teachSentence(_ k: Kanji) -> some View {
        VStack(spacing: Space.xs) {
            RubyText(markup: k.sentence, size: 17, highlight: k.glyph, centered: true)
            Text(k.translation)
                .font(.footnote)
                .foregroundStyle(Palette.ink2)
                .multilineTextAlignment(.center)
                .lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: Say it

    private func contextContent(_ k: Kanji) -> some View {
        VStack(spacing: Space.l) {
            RubyText(markup: k.sentence, size: 26, highlight: k.glyph, centered: true)
            Text(k.translation)
                .font(.callout)
                .foregroundStyle(Palette.ink2)
                .multilineTextAlignment(.center)
                .lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)
                .modifier(SecondBeat(shown: late))
        }
    }

    /// A word, heard as it's seen: the reading above it, its kanji in the
    /// accent; the meaning — and any note on how the kanji sounds in
    /// words — a beat later.
    private func wordContent(_ k: Kanji, _ w: Word) -> some View {
        VStack(spacing: Space.m) {
            Text(w.readings.joined(separator: " / "))
                .font(.jp(20, relativeTo: .title3))
                .foregroundStyle(Palette.ink2)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            jpText(w.word, highlight: k.glyph, size: min(hero * 0.62, 88), face: settings.face)
                .lineLimit(1)
                .minimumScaleFactor(0.4)
            VStack(spacing: Space.xs) {
                Text(w.meaning.capitalizedFirst)
                    .font(.display(.title2, weight: .semibold))
                    .foregroundStyle(Palette.ink)
                    .multilineTextAlignment(.center)
                    .lineLimit(3)
                if let usage = k.usage, !usage.isEmpty {
                    MixedText(usage, style: .footnote)
                        .foregroundStyle(Palette.ink2)
                        .multilineTextAlignment(.center)
                        .lineSpacing(2)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, Space.xs)
                }
            }
            .modifier(SecondBeat(shown: late))
        }
    }

    // MARK: Guess

    /// Its parts, then a question mark; after a beat (or a tap) the kanji
    /// they make writes itself in its place, and what it means arrives.
    private func guessContent(_ k: Kanji) -> some View {
        let parts: [Part] = Array(k.parts.filter { $0.glyph != k.glyph }.prefix(3))
        let side: CGFloat = hero * 0.72
        return VStack(spacing: Space.l) {
            HStack(alignment: .top, spacing: Space.s) {
                ForEach(Array(parts.enumerated()), id: \.offset) { pair in
                    if pair.offset > 0 {
                        Text("+")
                            .font(.title2.weight(.light))
                            .foregroundStyle(Palette.ink3)
                            .frame(height: 76)
                    }
                    partTile(pair.element)
                }
            }
            Image(systemName: "arrow.down")
                .font(.body.weight(.semibold))
                .foregroundStyle(Palette.ink3)
            ZStack {
                if late {
                    StrokeGlyph(kanji: k, size: side, playing: strokesShowing, loops: holding)
                        .transition(.blurFade)
                } else {
                    Text("?")
                        .font(.display(.largeTitle, weight: .bold))
                        .foregroundStyle(Palette.ink3)
                        .frame(width: side, height: side)
                        .well(radius: Radius.card)
                        .transition(.blurFade)
                }
            }
            .frame(height: side * 1.1)
            .animation(Motion.reveal, value: late)
            VStack(spacing: Space.xs) {
                Text(k.meaningList.capitalizedFirst)
                    .font(.display(.title2, weight: .semibold))
                    .foregroundStyle(Palette.ink)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                MixedText(hookText(k), style: .callout)
                    .foregroundStyle(Palette.ink2)
                    .multilineTextAlignment(.center)
                    .lineSpacing(3)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .modifier(SecondBeat(shown: late))
        }
    }

    private func partTile(_ part: Part) -> some View {
        VStack(spacing: Space.xxs + 2) {
            Text(part.glyph)
                .font(.jpFixed(40, face: settings.face))
                .foregroundStyle(Palette.ink)
                .frame(width: 76, height: 76)
                .paperSheet(radius: Radius.tile, level: 0.45)
            Text(part.meaning)
                .font(.caption.weight(.medium))
                .foregroundStyle(Palette.ink2)
                .lineLimit(2)
                .multilineTextAlignment(.center)
                .frame(width: 88)
        }
    }

    // MARK: Quick pick

    private func pickContent(_ p: Pick) -> some View {
        VStack(spacing: Space.l) {
            pickSubject(p)
            Text(p.prompt)
                .font(.headline)
                .foregroundStyle(Palette.ink2)
                .multilineTextAlignment(.center)
            pickOptions(p)
            if chosen != nil && !p.note.isEmpty {
                MixedText(p.note, style: .callout)
                    .foregroundStyle(Palette.ink2)
                    .multilineTextAlignment(.center)
                    .lineSpacing(3)
                    .fixedSize(horizontal: false, vertical: true)
                    .modifier(Unveil(order: 1))
            }
        }
        .animation(Motion.reveal, value: chosen)
    }

    @ViewBuilder
    private func pickSubject(_ p: Pick) -> some View {
        switch p.style {
        case .meaning:
            if let k = kanji {
                StrokeGlyph(kanji: k, size: hero * 0.78, playing: strokesShowing, loops: holding)
            }
        case .kanji:
            Text(p.subject)
                .font(.display(.largeTitle, weight: .bold))
                .tracking(Tracking.display)
                .foregroundStyle(Palette.ink)
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .minimumScaleFactor(0.6)
        case .sound:
            Image(systemName: "speaker.wave.2.fill")
                .font(.system(size: 34, weight: .semibold))
                .foregroundStyle(Palette.accent)
                .symbolEffect(.bounce, value: replays)
                .frame(width: 92, height: 92)
                .glassBackground(Circle())
        case .lookalike:
            EmptyView()
        case .story:
            Text(p.subject)
                .font(.jp(17, bold: true, relativeTo: .headline))
                .foregroundStyle(Palette.ink2)
        }
    }

    @ViewBuilder
    private func pickOptions(_ p: Pick) -> some View {
        if p.style == .kanji || p.style == .lookalike {
            HStack(spacing: Space.s) {
                ForEach(Array(p.options.enumerated()), id: \.offset) { pair in
                    glyphOption(pair.element, index: pair.offset, pick: p)
                }
            }
        } else {
            VStack(spacing: Space.s) {
                ForEach(Array(p.options.enumerated()), id: \.offset) { pair in
                    textOption(pair.element, index: pair.offset, pick: p)
                }
            }
            .frame(maxWidth: 360)
        }
    }

    private func answerState(_ index: Int, _ p: Pick) -> Answer {
        guard let chosen = chosen else { return .open }
        if index == p.answer { return .right }
        if index == chosen { return .wrong }
        return .other
    }

    private func optionTint(_ state: Answer) -> Color {
        switch state {
        case .open, .other: return Palette.ink
        case .right: return Palette.matcha
        case .wrong: return Palette.shu
        }
    }

    private func optionWash(_ state: Answer) -> Color {
        switch state {
        case .right: return Palette.matcha.opacity(0.12)
        case .wrong: return Palette.shu.opacity(0.1)
        case .open, .other: return Color.clear
        }
    }

    private func optionEdge(_ state: Answer) -> Color {
        switch state {
        case .right: return Palette.matcha.opacity(0.7)
        case .wrong: return Palette.shu.opacity(0.7)
        case .open, .other: return Color.clear
        }
    }

    @ViewBuilder
    private func optionMark(_ state: Answer, size: CGFloat) -> some View {
        switch state {
        case .right:
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: size, weight: .semibold))
                .transition(.scale.combined(with: .opacity))
        case .wrong:
            Image(systemName: "xmark.circle.fill")
                .font(.system(size: size, weight: .semibold))
                .transition(.scale.combined(with: .opacity))
        case .open, .other:
            EmptyView()
        }
    }

    /// An answer in words: a small sheet that turns matcha when it's right
    /// and vermilion — with a shake — when it was the wrong one tapped.
    private func textOption(_ text: String, index: Int, pick p: Pick) -> some View {
        let state: Answer = answerState(index, p)
        let shape = RoundedRectangle(cornerRadius: Radius.control, style: .continuous)
        let japanese: Bool = p.style == .sound || text.contains { $0.isJapanese }
        let lift: CGFloat = state == .open ? 0.5 : 0.25
        let dim: Double = state == .other ? 0.45 : 1
        let shake: CGFloat = state == .wrong ? shakes : 0
        return HStack(spacing: Space.s) {
            optionLabel(text, japanese: japanese)
            Spacer(minLength: Space.xs)
            optionMark(state, size: 20)
        }
        .foregroundStyle(optionTint(state))
        .padding(.horizontal, Space.l)
        .frame(minHeight: 54)
        .paperSheet(radius: Radius.control, level: lift)
        .overlay {
            shape.fill(optionWash(state))
                .allowsHitTesting(false)
        }
        .overlay {
            shape.strokeBorder(optionEdge(state), lineWidth: 1.5)
                .allowsHitTesting(false)
        }
        .opacity(dim)
        .modifier(Shake(animatableData: shake))
        .reelHit(index)
    }

    @ViewBuilder
    private func optionLabel(_ text: String, japanese: Bool) -> some View {
        if japanese {
            Text(text)
                .font(.jp(22, relativeTo: .title3))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
        } else {
            Text(text)
                .font(.body.weight(.semibold))
                .lineLimit(2)
                .minimumScaleFactor(0.8)
        }
    }

    /// An answer that is a kanji: a square of paper with the glyph on it.
    private func glyphOption(_ glyph: String, index: Int, pick p: Pick) -> some View {
        let state: Answer = answerState(index, p)
        let count: CGFloat = CGFloat(max(p.options.count, 1))
        let side: CGFloat = min(96, (area.column - Space.s * (count - 1)) / count)
        let shape = RoundedRectangle(cornerRadius: Radius.tile, style: .continuous)
        let lift: CGFloat = state == .open ? 0.5 : 0.25
        let dim: Double = state == .other ? 0.45 : 1
        let shake: CGFloat = state == .wrong ? shakes : 0
        return Text(glyph)
            .font(.jpFixed(side * 0.56, face: settings.face))
            .foregroundStyle(optionTint(state))
            .frame(width: side, height: side)
            .paperSheet(radius: Radius.tile, level: lift)
            .overlay {
                shape.fill(optionWash(state))
                    .allowsHitTesting(false)
            }
            .overlay {
                shape.strokeBorder(optionEdge(state), lineWidth: 1.5)
                    .allowsHitTesting(false)
            }
            .overlay(alignment: .topTrailing) {
                optionMark(state, size: 16)
                    .foregroundStyle(optionTint(state))
                    .padding(5)
            }
            .opacity(dim)
            .modifier(Shake(animatableData: shake))
            .reelHit(index)
    }

    // MARK: Story

    /// One line of a text: who says it, the line with furigana over the
    /// kanji not learned yet, spoken as it arrives; the English a beat later.
    private func storyContent(_ p: Passage, _ line: PassageLine) -> some View {
        VStack(alignment: .leading, spacing: Space.m) {
            HStack(spacing: Space.xs) {
                Text(Ruby.plain(p.title))
                    .font(.jp(15, bold: true, relativeTo: .subheadline))
                    .foregroundStyle(Palette.ink)
                    .lineLimit(1)
                Text(p.titleEN)
                    .font(.subheadline)
                    .foregroundStyle(Palette.ink2)
                    .lineLimit(1)
            }
            if let speaker = line.speaker, !speaker.isEmpty {
                Text(speakerName(speaker))
                    .font(.jp(14, bold: true, relativeTo: .footnote))
                    .foregroundStyle(Palette.accent)
                    .lineLimit(1)
                    .padding(.horizontal, Space.s)
                    .frame(height: 26)
                    .background(Palette.accent.opacity(0.1), in: Capsule())
            }
            RubyText(markup: line.jp, size: 26)
            Text(line.en)
                .font(.callout)
                .foregroundStyle(Palette.ink2)
                .lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)
                .modifier(SecondBeat(shown: late))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// A speaker's name with its reading beside it: 店員 てんいん.
    private func speakerName(_ markup: String) -> String {
        let plain = Ruby.plain(markup)
        let spoken = Ruby.spoken(markup)
        return plain == spoken ? plain : plain + "  " + spoken
    }

    // MARK: Moments

    @ViewBuilder
    private func momentContent(_ m: Moment) -> some View {
        switch m {
        case .dayDone:
            dayDoneMoment
        case .best(let n):
            bestMoment(n)
        case .known:
            knownMoment
        case .canRead(let id, let percent):
            readMoment(id, percent: percent)
        }
    }

    /// The day signed off: the seal pressed, what the day held, and the
    /// promise that everything from here on is extra.
    private var dayDoneMoment: some View {
        VStack(spacing: Space.l) {
            Hanko(glyph: "済", size: 104)
            Text("Today's done")
                .font(.display(.largeTitle, weight: .bold))
                .tracking(Tracking.display)
                .foregroundStyle(Palette.ink)
            if let line = todayLine {
                Text(line)
                    .font(.subheadline.weight(.medium))
                    .monospacedDigit()
                    .foregroundStyle(Palette.ink2)
            }
            Text("From here on, everything is extra — nothing you do changes your schedule.")
                .font(.callout)
                .foregroundStyle(Palette.ink2)
                .fixedSize(horizontal: false, vertical: true)
                .modifier(SecondBeat(shown: late))
        }
        .multilineTextAlignment(.center)
    }

    private var todayLine: String? {
        let today = store.today
        guard today.reviews > 0 else { return nil }
        var parts = ["\(today.reviews) answered"]
        if today.learned > 0 { parts.append(today.learned == 1 ? "1 new kanji" : "\(today.learned) new kanji") }
        return parts.joined(separator: " · ") + " today"
    }

    private func bestMoment(_ n: Int) -> some View {
        VStack(spacing: Space.l) {
            Image(systemName: "flame.fill")
                .font(.system(size: 72, weight: .semibold))
                .foregroundStyle(Palette.matcha)
                .symbolEffect(.bounce, value: late)
            Text("\(n) in a row")
                .font(.display(.largeTitle, weight: .bold))
                .tracking(Tracking.display)
                .foregroundStyle(Palette.ink)
            Text("Your best run yet — and it's still counting.")
                .font(.callout)
                .foregroundStyle(Palette.ink2)
        }
        .multilineTextAlignment(.center)
    }

    private var knownMoment: some View {
        let glyphs: [String] = store.library.kanji.filter { store.isKnown($0.glyph) }.prefix(30).map(\.glyph)
        let columns: [GridItem] = Array(repeating: GridItem(.fixed(44), spacing: 6), count: 6)
        return VStack(spacing: Space.l) {
            LazyVGrid(columns: columns, spacing: 6) {
                ForEach(Array(glyphs.enumerated()), id: \.offset) { pair in
                    Text(pair.element)
                        .font(.jpFixed(24, face: settings.face))
                        .foregroundStyle(Palette.ink)
                        .frame(width: 44, height: 44)
                        .paperSheet(radius: 10, level: 0.35)
                        .modifier(Cascade(shown: late, index: pair.offset))
                }
            }
            Text("\(store.knownCount) kanji you can read")
                .font(.display(.title, weight: .bold))
                .foregroundStyle(Palette.ink)
            Text("Each one now holds for days without help.")
                .font(.callout)
                .foregroundStyle(Palette.ink2)
        }
        .multilineTextAlignment(.center)
    }

    private func readMoment(_ id: String, percent: Int) -> some View {
        let title: String = store.library.passages.first { $0.id == id }.map { Ruby.plain($0.title) } ?? ""
        return VStack(spacing: Space.l) {
            Image(systemName: "text.book.closed")
                .font(.system(size: 52, weight: .regular))
                .foregroundStyle(Palette.accent)
            Text(title)
                .font(.jp(34, bold: true, relativeTo: .largeTitle))
                .foregroundStyle(Palette.ink)
                .lineLimit(2)
                .minimumScaleFactor(0.6)
            Text("You can read \(percent)% of its kanji now.")
                .font(.body)
                .foregroundStyle(Palette.ink2)
            if area.style == .home {
                Text("Read it")
                    .font(.headline)
                    .foregroundStyle(Palette.ink)
                    .padding(.horizontal, Space.xl)
                    .frame(height: 46)
                    .glassBackground(Capsule(), interactive: true)
                    .reelHit(ReelPage.actionHit)
            }
        }
        .multilineTextAlignment(.center)
    }

    // MARK: Bottom: typing and first-run hints

    private var typingKanji: Kanji? { typing && verdict == nil ? kanji : nil }

    private var bottomArea: some View {
        VStack(spacing: Space.m) {
            if let k = typingKanji {
                typedField(k)
            }
            if let tip = coachTip {
                coachLine(tip)
                    .transition(.opacity)
            }
        }
    }

    /// One gesture is taught per review for the first five, then the hints
    /// are gone for good.
    private var coachTip: String? {
        let step = settings.coachStep
        switch item.kind {
        case .teach:
            return step == 0 && item.graded ? "Swipe up for next · double-tap if you already know it" : nil
        case .card:
            if !revealed { return step == 0 && !typing ? "Tap to reveal" : nil }
            switch step {
            case 0: return "Swipe up for next"
            case 1: return "Forgot it? Swipe right"
            case 2: return "Knew it instantly? Double-tap"
            case 3: return "Swipe left to save"
            case 4: return "Hold for strokes and sound"
            default: return nil
            }
        default:
            return nil
        }
    }

    @ViewBuilder
    private func coachLine(_ tip: String) -> some View {
        if tip.hasPrefix("Swipe up") {
            ShimmerText(text: tip)
                .accessibilityHidden(true)
        } else {
            Text(tip)
                .font(.footnote.weight(.medium))
                .foregroundStyle(Palette.ink2)
                .multilineTextAlignment(.center)
                .accessibilityHidden(true)
        }
    }

    /// The answer field: a quiet well with an accent ring while it has
    /// focus, and a shake when a near miss earns a second try.
    private func typedField(_ k: Kanji) -> some View {
        VStack(spacing: Space.xs) {
            if let hint = hint {
                MixedText(hint, style: .subheadline)
                    .foregroundStyle(Palette.kohaku)
                    .multilineTextAlignment(.center)
                    .transition(.blurFade)
            }
            HStack(spacing: Space.xs) {
                Image(systemName: "character.cursor.ibeam")
                    .font(.body.weight(.medium))
                    .foregroundStyle(fieldFocused ? Palette.accent : Palette.ink3)
                TextField("かな or romaji", text: $typed)
                    .font(.jp(22, relativeTo: .title3))
                    .multilineTextAlignment(.center)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .submitLabel(.go)
                    .focused($fieldFocused)
                    .onSubmit { check(k) }
                    .onChange(of: typed) { _, newValue in
                        let converted = Romaji.toHiragana(newValue)
                        if converted != newValue { typed = converted }
                    }
                Image(systemName: "return")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Palette.ink3)
                    .opacity(typed.isEmpty ? 0 : 1)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, Space.l)
            .frame(height: Metrics.buttonHeight)
            .well(Capsule())
            .overlay {
                Capsule()
                    .stroke(Palette.accent.opacity(fieldFocused ? 0.7 : 0), lineWidth: 1.5)
                    .allowsHitTesting(false)
            }
            .animation(Motion.settle, value: fieldFocused)
            .modifier(Shake(animatableData: shakes))
        }
        .actionColumn()
    }

    // MARK: Gestures

    /// What each gesture means on this reel (see GestureSurface for how
    /// they're told apart).
    private var surfaceHandlers: GestureSurface.Handlers {
        var h = GestureSurface.Handlers()
        h.pressChanged = { down, _ in
            pressing = down
        }
        h.tap = { point in
            tap(point)
        }
        h.doubleTap = { point in
            doubleTap(point)
        }
        h.holdBegan = {
            startHold()
        }
        h.holdEnded = {
            endHold()
        }
        h.panChanged = { t, _ in
            dragChanged(t)
        }
        h.panEnded = { t, v in
            dragEnded(t, velocity: v)
        }
        h.pinchChanged = { scale in
            onPinch(scale, false)
        }
        h.pinchEnded = { scale in
            onPinch(scale, true)
        }
        return h
    }

    /// The swipe locks to an axis once it has travelled a little, judged by
    /// its direction at that moment — so a thumb's natural arc at the start
    /// of a sideways swipe doesn't turn it into a vertical one.
    private func dragChanged(_ t: CGSize) {
        guard !leaving, !holding, !frozen else { return }
        if axis == nil {
            guard hypot(t.width, t.height) >= ReelPage.lockDistance else { return }
            axis = abs(t.width) > abs(t.height) ? .horizontal : .vertical
        }
        if axis == .vertical {
            let up: Bool = t.height < 0
            let allowed: Bool = up ? canAdvance : (model.canUndo || area.style == .cover)
            dragY = allowed ? t.height : Motion.rubberband(t.height, dimension: area.size.height)
            if up && allowed && isCard && !revealed && t.height < -24, let k = kanji {
                reveal(k)
            }
        } else {
            let allowed: Bool = t.width < 0 ? canSave : isCard
            dragX = sideOffset(t.width, allowed: allowed)
            updateArmed(allowed && abs(t.width) > ReelPage.sideThreshold)
        }
    }

    /// 1:1 until just past the commit point, then rubber-banded; a direction
    /// with no action resists from the start.
    private func sideOffset(_ x: CGFloat, allowed: Bool) -> CGFloat {
        guard allowed else { return Motion.rubberband(x, dimension: area.size.width * 0.3) }
        let limit = ReelPage.sideLimit
        guard abs(x) > limit else { return x }
        let extra = Motion.rubberband(abs(x) - limit, dimension: area.size.width * 0.5)
        return x < 0 ? -(limit + extra) : limit + extra
    }

    /// A selection tick the moment a sideways swipe would commit if released.
    private func updateArmed(_ value: Bool) {
        guard value != armed else { return }
        if value { Haptics.tick() }
        armed = value
    }

    private func dragEnded(_ t: CGSize, velocity: CGSize) {
        guard !leaving else { return }
        let locked = axis
        axis = nil
        let wasArmed = armed
        armed = false
        if frozen || locked == nil {
            withAnimation(Motion.flick) {
                dragY = 0
                dragX = 0
            }
            return
        }
        if locked == .vertical {
            let travel: CGFloat = area.size.height
            let projected: CGFloat = t.height + Motion.project(velocity.height)
            let goesUp: Bool = projected < -travel * 0.3 && velocity.height < 250
            let goesDown: Bool = projected > travel * 0.3 && velocity.height > -250
            if goesUp && canAdvance {
                advance(velocity: velocity.height)
            } else if goesDown && model.canUndo {
                goBack(velocity: velocity.height)
            } else if goesDown && area.style == .cover {
                pullAway(velocity: velocity.height)
            } else {
                if goesUp { Haptics.rigid() }
                withAnimation(Motion.flick) { dragY = 0 }
            }
        } else {
            if wasArmed {
                if t.width < 0 {
                    toggleSave()
                } else if let k = kanji {
                    setMarked(!marked, k)
                }
            }
            withAnimation(Motion.flick) { dragX = 0 }
        }
    }

    // MARK: Actions

    private func appear() {
        shownAt = Date()
        switch item.kind {
        case .teach:
            if let k = kanji {
                // The first reel waits for the screen to settle.
                let delay: Double = model.canUndo ? 0.2 : 0.55
                DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
                    if !leaving { playStrokes(k, deliberate: false) }
                }
            }
        case .card:
            if Showcase.scene == "feed-answer", let k = kanji { reveal(k, autoplay: false) }
            if typing {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { fieldFocused = true }
            }
        case .word:
            autoSay(word?.primaryReading)
            secondBeat(after: 1.2)
        case .context:
            autoSay(kanji.map { Ruby.spoken($0.sentence) })
            secondBeat(after: 1.6)
        case .story:
            autoSay(storyLine.map { Ruby.spoken($0.jp) })
            secondBeat(after: 1.8)
        case .guess:
            if Showcase.scene == "feed-guessed" {
                revealGuess()
            } else if Showcase.scene != "feed-guess" {
                secondBeat(after: 2.4) { revealGuess() }
            }
        case .pick:
            if let p = item.pick, p.style == .sound { autoSay(p.spoken) }
            if Showcase.scene == "feed-picked", let p = item.pick {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { choose(p.answer) }
            }
        case .moment:
            if let m = item.moment {
                store.markMoment(m.key(day: store.todayKey))
                if m != .dayDone { Haptics.success() }
            }
            secondBeat(after: 0.2)
        }
    }

    /// Speech that comes by itself: ambient, so the Ring/Silent switch and
    /// other audio are respected, and only with automatic sound on.
    private func autoSay(_ text: String?) {
        guard let text = text, !text.isEmpty, settings.autoSpeak else { return }
        Speaker.shared.say(text, deliberate: false)
    }

    /// The second beat, after a moment to try first.
    private func secondBeat(after seconds: Double, then action: (() -> Void)? = nil) {
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds) {
            guard !leaving, !late else { return }
            if let action = action {
                action()
            } else {
                withAnimation(Motion.reveal) { late = true }
            }
        }
    }

    private func revealGuess() {
        guard !late, let k = kanji else { return }
        withAnimation(Motion.reveal) { late = true }
        Haptics.soft()
        playStrokes(k, deliberate: false)
    }

    /// Space, Return and ↑: reveal first, then move on.
    private func primary() {
        if isCard && !revealed, let k = kanji {
            if typing { fieldFocused = true } else { reveal(k) }
        } else if item.kind == .guess && !late {
            revealGuess()
        } else if (item.kind == .context || item.kind == .story || item.kind == .word) && !late {
            withAnimation(Motion.reveal) { late = true }
        } else {
            advance()
        }
    }

    private func tap(_ point: CGPoint) {
        guard !leaving else { return }
        if chipShown, let rect = hits[ReelPage.chipHit], rect.insetBy(dx: -10, dy: -10).contains(point) {
            openChip()
            return
        }
        switch item.kind {
        case .pick:
            if chosen == nil, let index = option(at: point) {
                choose(index)
            } else {
                replay()
            }
        case .moment:
            if let rect = hits[ReelPage.actionHit], rect.insetBy(dx: -10, dy: -10).contains(point) {
                openMoment()
            }
        default:
            activate()
        }
    }

    /// A tap anywhere on the reel — or VoiceOver's activate.
    private func activate() {
        guard !leaving else { return }
        switch item.kind {
        case .card:
            guard let k = kanji else { return }
            if !revealed {
                if typing { fieldFocused = true } else { reveal(k) }
            } else {
                listen(k)
            }
        case .teach:
            if let k = kanji { playStrokes(k, deliberate: true) }
        case .guess:
            if !late {
                revealGuess()
            } else if let k = kanji {
                playStrokes(k, deliberate: true)
            }
        case .context, .story:
            if late {
                replay()
            } else {
                withAnimation(Motion.reveal) { late = true }
            }
        case .word:
            if !late { withAnimation(Motion.reveal) { late = true } }
            replay()
        case .pick:
            replay()
        case .moment:
            openMoment()
        }
    }

    private func option(at point: CGPoint) -> Int? {
        guard let p = item.pick else { return nil }
        for index in p.options.indices {
            if let rect = hits[index], rect.insetBy(dx: -4, dy: -4).contains(point) { return index }
        }
        return nil
    }

    /// An answer tapped: right turns matcha, wrong turns vermilion and
    /// shakes while the right one shows itself. The word is heard either way.
    private func choose(_ index: Int) {
        guard chosen == nil, !leaving, let p = item.pick, p.options.indices.contains(index) else { return }
        answerMs = Int(Date().timeIntervalSince(shownAt) * 1000)
        withAnimation(Motion.flick) { chosen = index }
        if index == p.answer {
            Haptics.success()
        } else {
            Haptics.forgot()
            withAnimation(.default) { shakes += 1 }
        }
        engaged = true
        let wordy: Bool = p.style == .meaning || p.style == .kanji || p.style == .lookalike
        if wordy, let k = kanji { speak(k, deliberate: false) }
    }

    /// Hear it again.
    private func replay() {
        engaged = true
        replays += 1
        switch item.kind {
        case .pick:
            if let p = item.pick, p.style == .sound {
                Speaker.shared.say(p.spoken, deliberate: true)
            } else if chosen != nil, let k = kanji {
                speak(k, deliberate: true)
            }
        case .word:
            if let w = word { Speaker.shared.say(w.primaryReading, deliberate: true) }
        case .context:
            if let k = kanji { Speaker.shared.say(Ruby.spoken(k.sentence), deliberate: true) }
        case .story:
            if let line = storyLine { Speaker.shared.say(Ruby.spoken(line.jp), deliberate: true) }
        default:
            if let k = kanji { speak(k, deliberate: true) }
        }
    }

    /// Into the reel's kanji, or its whole text — pushed on Today, so going
    /// back returns to this very reel.
    private func openChip() {
        Haptics.tap()
        engaged = true
        Speaker.shared.stop()
        if let id = passage?.id {
            router.open(.passage(id))
        } else if let k = kanji {
            router.open(.kanji(k.glyph))
        }
    }

    private func openMoment() {
        guard area.style == .home, case .canRead(let id, _)? = item.moment else { return }
        Haptics.tap()
        router.open(.passage(id))
    }

    private func doubleTap(_ point: CGPoint?) {
        guard !leaving else { return }
        switch item.kind {
        case .teach:
            if model.mode == .practice {
                engaged = true
                celebrate(at: point)
            } else {
                knowAlready(at: point)
            }
        case .card:
            guard let k = kanji else { return }
            if !revealed { reveal(k) }
            let nowEasy = !easy
            withAnimation(Motion.flick) {
                easy = nowEasy
                if nowEasy { marked = false }
            }
            if nowEasy { celebrate(at: point) } else { Haptics.tap() }
        default:
            // A heart: this one is liked, and the feed takes note.
            engaged = true
            celebrate(at: point)
        }
    }

    /// "I already know this" on a new kanji: a heart, then the kanji and
    /// its checks dissolve away; a spaced review verifies it later.
    private func knowAlready(at point: CGPoint? = nil) {
        leaving = true
        celebrate(at: point)
        let glyph = item.glyph
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
            withAnimation(Motion.settle) {
                model.skipKnown(glyph, store: store)
            }
        }
    }

    private func celebrate(at point: CGPoint? = nil) {
        heartToken += 1
        heartAt = point
        let token = heartToken
        showHeart = true
        Haptics.heart()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.95) {
            if heartToken == token { showHeart = false }
        }
    }

    private func reveal(_ k: Kanji, autoplay: Bool = true) {
        guard !revealed, isCard else { return }
        answerMs = Int(Date().timeIntervalSince(shownAt) * 1000)
        withAnimation(reduceMotion ? Animation.easeOut(duration: 0.15) : Motion.reveal) { revealed = true }
        Haptics.soft()
        guard autoplay, settings.autoSpeak else { return }
        speak(k, deliberate: false)
    }

    private func listen(_ k: Kanji) {
        engaged = true
        speak(k, deliberate: true)
    }

    private func speak(_ k: Kanji, deliberate: Bool) {
        if let reading = word?.primaryReading ?? k.words.first?.primaryReading {
            Speaker.shared.say(reading, deliberate: deliberate)
        }
    }

    /// Hold: the strokes draw, a soft touch marks each one, and the word is
    /// spoken — sight, touch and sound starting on the same area.
    private func startHold() {
        guard !leaving else { return }
        engaged = true
        switch item.kind {
        case .context, .story, .moment, .word:
            replay()
            return
        case .pick:
            // No hint before a pick that asks for the kanji is answered.
            if chosen == nil && item.pick?.style != .meaning { return }
        default:
            break
        }
        guard let k = kanji else { return }
        if isCard && item.facet != .meaning && !revealed { reveal(k, autoplay: false) }
        speak(k, deliberate: true)
        if !settings.coachTips { store.data.settings.coachTips = true }
        guard !k.strokePaths.isEmpty else { return }
        holding = true
        Haptics.strokes(count: k.strokePaths.count, interval: StrokeOrderView.perStroke)
    }

    private func endHold() {
        guard holding else { return }
        holding = false
        Haptics.stop()
    }

    private func playStrokes(_ k: Kanji, deliberate: Bool) {
        if deliberate { engaged = true }
        if deliberate || settings.autoSpeak { speak(k, deliberate: deliberate) }
        guard !k.strokePaths.isEmpty else { return }
        autoStrokes = true
        Haptics.strokes(count: k.strokePaths.count, interval: StrokeOrderView.perStroke)
        DispatchQueue.main.asyncAfter(deadline: .now() + StrokeOrderView.duration(for: k.strokePaths.count)) {
            autoStrokes = false
        }
    }

    /// Swipe right (or →): marking Forgot also reveals the answer; marking
    /// it again clears it — which is how a typed slip still counts.
    private func setMarked(_ forgot: Bool, _ k: Kanji) {
        guard isCard, !leaving else { return }
        if forgot && !revealed { reveal(k) }
        guard forgot != marked else { return }
        withAnimation(Motion.flick) {
            marked = forgot
            if forgot { easy = false }
        }
        if forgot { Haptics.forgot() } else { Haptics.tap() }
    }

    private func toggleSave() {
        guard !leaving, canSave, let k = kanji else { return }
        withAnimation(Motion.flick) { store.toggleSaved(k.glyph) }
        justSaved = store.isSaved(k.glyph)
        engaged = true
        Haptics.saved()
        saveToken += 1
        let token = saveToken
        showSaveBurst = !reduceMotion
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
            if saveToken == token {
                withAnimation(.easeOut(duration: 0.2)) { showSaveBurst = false }
            }
        }
    }

    // MARK: Page turns

    private func advance(velocity: CGFloat = 0) {
        guard !leaving, canAdvance else { return }
        leaving = true
        fieldFocused = false
        Speaker.shared.stop()
        Haptics.stop()
        slide(to: -area.size.height, velocity: velocity) {
            finishAdvance()
        }
    }

    private func goBack(velocity: CGFloat = 0) {
        guard !leaving, model.canUndo else { return }
        leaving = true
        fieldFocused = false
        Speaker.shared.stop()
        Haptics.stop()
        slide(to: area.size.height, velocity: velocity) {
            model.undo(store: store)
        }
    }

    /// Finishes a page turn as a spring that starts at the finger's speed
    /// (relative to the distance left, and capped so a reel released near
    /// the edge doesn't shoot), then swaps reels in one unanimated
    /// transaction so the reel that arrived simply becomes the live one.
    private func slide(to target: CGFloat, velocity: CGFloat, then action: @escaping () -> Void) {
        let remaining = target - dragY
        let relative = remaining == 0 ? 0 : min(max(Double(velocity / remaining), 0), 6)
        let land: () -> Void = {
            Haptics.snap()
            var transaction = Transaction()
            transaction.disablesAnimations = true
            withTransaction(transaction) {
                dragY = 0
                action()
            }
        }
        // A finger landing on the feed before the reel has gone ends the
        // turn there and then (see FeedTouch).
        let ticket: Int? = touch?.hold(land)
        withAnimation(Motion.page(velocity: relative)) {
            dragY = target
        } completion: {
            if let ticket = ticket, let touch = touch {
                touch.complete(ticket)
            } else {
                land()
            }
        }
    }

    /// Pulling a Watch's first reel down carries it off the bottom of the
    /// screen, and the Watch closes behind it.
    private func pullAway(velocity: CGFloat) {
        leaving = true
        fieldFocused = false
        let target = area.size.height
        let remaining = target - dragY
        let relative = remaining <= 0 ? 0 : min(max(Double(velocity / remaining), 0), 6)
        withAnimation(Motion.page(velocity: relative)) {
            dragY = target
        } completion: {
            onClose(false)
        }
    }

    private func finishAdvance() {
        noteTaste()
        switch item.kind {
        case .card:
            if settings.coachStep < 5 { store.data.settings.coachStep += 1 }
            grade(marked ? .again : (easy ? .easy : .good))
        case .pick:
            if let index = chosen, let p = item.pick {
                grade(index == p.answer ? .good : .again)
            } else {
                model.advancePage(store: store)
            }
        case .story:
            if let p = passage, item.line == p.lines.count - 1 { store.markRead(p.id) }
            model.advancePage(store: store)
        default:
            model.advancePage(store: store)
        }
    }

    /// What the feed learns from a light reel: flicked past in under a
    /// second means less of this kind; lingered on, replayed, held, saved
    /// or loved means more.
    private func noteTaste() {
        guard area.style == .home, !item.graded, item.kind != .moment else { return }
        let dwell: Double = Date().timeIntervalSince(shownAt)
        let key = item.tasteKey
        if engaged {
            store.nudgeTaste(key, by: 1.08)
        } else if dwell >= 4 {
            store.nudgeTaste(key, by: 1.04)
        } else if dwell < 0.8 {
            store.nudgeTaste(key, by: 0.94)
        }
    }

    private func grade(_ rating: Rating) {
        let ms = answerMs > 0 ? answerMs : Int(Date().timeIntervalSince(shownAt) * 1000)
        var miss: MissReason? = nil
        if rating == .again {
            switch item.facet {
            case .meaning: miss = .meaning
            case .reading: miss = inferredMiss ?? .reading
            case .writing: miss = nil
            }
        }
        model.commit(rating, ms: ms, miss: miss, store: store)
        if rating != .again && [5, 10, 20, 50, 100].contains(model.combo) {
            Haptics.success()
        }
    }

    // MARK: Keyboard and VoiceOver

    /// Space or Return reveals, then moves on; ↑ next, ↓ back, → forgot,
    /// ← save, E easy, P strokes and sound, 1–4 answer a pick.
    private var hiddenKeys: some View {
        ZStack {
            Group {
                Button("") { primary() }
                    .keyboardShortcut(.space, modifiers: [])
                Button("") { primary() }
                    .keyboardShortcut(.return, modifiers: [])
                Button("") { primary() }
                    .keyboardShortcut(.upArrow, modifiers: [])
                Button("") { goBack() }
                    .keyboardShortcut(.downArrow, modifiers: [])
                Button("") { if let k = kanji { setMarked(!marked, k) } }
                    .keyboardShortcut(.rightArrow, modifiers: [])
                Button("") { toggleSave() }
                    .keyboardShortcut(.leftArrow, modifiers: [])
            }
            Group {
                Button("") { doubleTap(nil) }
                    .keyboardShortcut("e", modifiers: [])
                Button("") { if let k = kanji { playStrokes(k, deliberate: true) } }
                    .keyboardShortcut("p", modifiers: [])
                Button("") { choose(0) }
                    .keyboardShortcut("1", modifiers: [])
                Button("") { choose(1) }
                    .keyboardShortcut("2", modifiers: [])
                Button("") { choose(2) }
                    .keyboardShortcut("3", modifiers: [])
                Button("") { choose(3) }
                    .keyboardShortcut("4", modifiers: [])
            }
        }
        .opacity(0)
        .accessibilityHidden(true)
        .disabled(typing && verdict == nil)
    }

    private var accessibilityHintText: String {
        if isCard && !revealed { return "Reveals the answer" }
        if item.kind == .pick && chosen == nil { return "Use the actions to answer" }
        return "Swipe up or down with one finger for actions"
    }

    private func withAccessibility<Content: View>(_ content: Content) -> some View {
        content
            .accessibilityElement(children: typing ? .contain : .combine)
            .accessibilityAddTraits(.isButton)
            .accessibilityHint(Text(accessibilityHintText))
            .accessibilityAction { activate() }
            .accessibilityActions {
                accessibilityButtons
            }
    }

    @ViewBuilder
    private var accessibilityButtons: some View {
        if let p = item.pick, chosen == nil {
            ForEach(Array(p.options.enumerated()), id: \.offset) { pair in
                Button("Answer: " + pair.element) { choose(pair.offset) }
            }
        }
        Button("Next") { advance() }
        if isCard, let k = kanji {
            Button(marked ? "Clear forgot" : "Forgot") { setMarked(!marked, k) }
            Button(easy ? "Clear easy" : "Easy") { doubleTap(nil) }
        }
        if item.kind == .teach && item.graded {
            Button("I already know this") { doubleTap(nil) }
        }
        if canSave {
            Button(saved ? "Remove from saved" : "Save") { toggleSave() }
        }
        if let k = kanji, !k.strokePaths.isEmpty {
            Button("Play stroke order and sound") { playStrokes(k, deliberate: true) }
        }
        if chipShown {
            Button(passage != nil ? "Read the whole text" : "Open this kanji") { openChip() }
        }
        Button("Previous") { goBack() }
        if area.style == .cover {
            Button("Close") { onClose(true) }
        }
    }

    // MARK: Typed readings

    private func check(_ k: Kanji) {
        guard verdict == nil, let w = word else { return }
        let answer = Kana.normalize(Romaji.toHiragana(typed, final: true))
        guard !answer.isEmpty else { return }
        typed = answer
        let targets = w.readings.map { Kana.normalize($0) }
        if targets.contains(answer) {
            settle(correct: true, k)
            return
        }
        if !usedHint, let message = nearMissHint(answer, targets: targets, kanji: k) {
            usedHint = true
            withAnimation(Motion.settle) { hint = message }
            typed = ""
            withAnimation(.default) { shakes += 1 }
            Haptics.warning()
            return
        }
        if inferredMiss == nil { inferredMiss = .reading }
        settle(correct: false, k)
    }

    private func settle(correct: Bool, _ k: Kanji) {
        fieldFocused = false
        hint = nil
        verdict = correct
        reveal(k)
        withAnimation(Motion.flick) { marked = !correct }
        if correct { Haptics.success() } else { Haptics.forgot() }
    }

    /// One free retry for answers that are almost right, pointing at exactly
    /// what to notice. The kind of slip is recorded silently.
    private func nearMissHint(_ answer: String, targets: [String], kanji k: Kanji) -> String? {
        for target in targets {
            if answer.replacingOccurrences(of: "っ", with: "") == target.replacingOccurrences(of: "っ", with: "") {
                inferredMiss = .slip
                return "Almost — check for a small っ."
            }
            if Kana.collapseLongVowels(answer) == Kana.collapseLongVowels(target) {
                inferredMiss = .slip
                return "Almost — listen for a long vowel."
            }
            if Kana.stripVoicing(answer) == Kana.stripVoicing(target) {
                inferredMiss = .slip
                return "Almost — check the ゛ marks."
            }
        }
        let readings = k.on + k.kun
        let candidates = readings.map { Kana.normalize($0) } + readings.map { Kana.normalize(splitKun($0).stem) }
        if candidates.contains(answer) {
            inferredMiss = .reading
            return "That's a reading of \(k.glyph), but not in this word."
        }
        return nil
    }

    private func hookText(_ k: Kanji) -> String {
        let own = store.note(for: k.glyph)
        return own.isEmpty ? k.mnemonic : own
    }
}

// MARK: Recap

/// The end of a session: a seal, a headline, the numbers rolling up, and
/// the same gesture that began it. Swiping up lifts the page away to
/// uncover Home.
struct RecapView: View {
    @EnvironmentObject var store: Store
    @ObservedObject var model: SessionModel
    let previousBest: Int
    let glyphs: [String]
    let onDone: (Bool) -> Void
    @State private var offerReminder = false
    @State private var lift: CGFloat = 0
    @State private var height: CGFloat = 900
    @State private var appeared = false
    @State private var counted = false
    @State private var leaving = false
    @State private var gone = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var title: String {
        switch model.mode {
        case .lesson: return "Learned"
        case .review, .feed: return "Reviewed"
        case .practice: return "Practiced"
        }
    }

    private var detail: String {
        if model.mode != .practice && store.dueCount == 0 && store.lessonsLeftToday == 0 {
            return "That's everything for today."
        }
        switch model.mode {
        case .lesson: return "They'll come back in a few hours, while still fresh."
        case .review, .feed: return "Each one returns just before you'd forget it."
        case .practice: return "Nothing here changes your schedule."
        }
    }

    private var accuracy: Int {
        let graded = max(model.result.answered, 1)
        return Int((min(Double(model.result.firstTry) / Double(graded), 1) * 100).rounded())
    }

    private var comboLine: String? {
        let best = model.result.bestCombo
        guard best >= 5, best > previousBest else { return nil }
        return "New best — \(best) in a row"
    }

    var body: some View {
        VStack(spacing: 0) {
            Spacer(minLength: Space.xl)
            summary
            Spacer(minLength: Space.xl)
            footer
        }
        .padding(.horizontal, Space.l)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background {
            AmbientBackground(wash: .done)
        }
        .background {
            GeometryReader { geo in
                Color.clear.onAppear { height = geo.size.height }
            }
        }
        .contentShape(Rectangle())
        .offset(y: lift)
        .opacity(gone ? 0 : 1)
        .gesture(finishGesture)
        .background(finishKey)
        .onAppear {
            withAnimation(Motion.reveal.delay(0.15)) { appeared = true }
            withAnimation(.spring(duration: 1.0, bounce: 0.1).delay(0.45)) { counted = true }
            // Ask about reminders once, in context, after a real session.
            offerReminder = model.mode != .practice && !store.data.settings.askedReminder && !store.data.settings.reminder
        }
    }

    private var summary: some View {
        VStack(spacing: Space.xl) {
            Hanko(glyph: model.mode == .lesson ? "学" : "済", size: 104, thud: model.mode != .practice)
            VStack(spacing: Space.xs) {
                Text(title)
                    .font(.display(.largeTitle, weight: .bold))
                    .tracking(Tracking.display)
                    .foregroundStyle(Palette.ink)
                Text(detail)
                    .font(.body)
                    .foregroundStyle(Palette.ink2)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .modifier(BlurFade(amount: appeared || reduceMotion ? 0 : 8))
            if model.mode != .lesson && model.result.answered > 0 {
                stats
            }
            if model.mode == .lesson && !glyphs.isEmpty {
                learnedRow
            }
            if !model.result.recovered.isEmpty {
                recoveredLine
            }
            if let comboLine = comboLine {
                Label(comboLine, systemImage: "flame.fill")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Palette.matcha)
                    .padding(.horizontal, Space.m)
                    .frame(height: 34)
                    .background(Palette.matcha.opacity(0.12), in: Capsule())
                    .opacity(appeared ? 1 : 0)
            }
        }
        .frame(maxWidth: Metrics.actionWidth)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityHint(Text("Finishes the session"))
        .accessibilityAction { finish() }
    }

    /// The best moment of the session, kept for its end (peak–end): kanji
    /// once forgotten, remembered first time today.
    private var recoveredLine: some View {
        let glyphs: [String] = Array(model.result.recovered.prefix(6))
        let note: String = glyphs.count == 1
            ? "Once forgotten — remembered today"
            : "Once forgotten — all remembered today"
        return VStack(spacing: Space.xxs) {
            Text(glyphs.joined(separator: " "))
                .font(.jp(24, bold: true, relativeTo: .title3))
                .foregroundStyle(Palette.ink)
            Text(note)
                .font(.footnote.weight(.medium))
                .foregroundStyle(Palette.ink2)
        }
        .opacity(appeared ? 1 : 0)
        .offset(y: appeared || reduceMotion ? 0 : 10)
        .animation(Motion.reveal.delay(0.35), value: appeared)
    }

    /// Three numbers on a sheet, rolling up from zero.
    private var stats: some View {
        HStack(spacing: 0) {
            stat(counted ? model.result.answered : 0, suffix: "", label: "answered")
            Divider().frame(height: 36)
            stat(counted ? accuracy : 0, suffix: "%", label: "first try")
            Divider().frame(height: 36)
            stat(counted ? model.result.bestCombo : 0, suffix: "", label: "best run")
        }
        .padding(.vertical, Space.m)
        .paperSheet(level: 0.6)
        .opacity(appeared ? 1 : 0)
        .offset(y: appeared || reduceMotion ? 0 : 16)
    }

    private func stat(_ value: Int, suffix: String, label: String) -> some View {
        VStack(spacing: 2) {
            Text("\(value)\(suffix)")
                .font(.figure(.title, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(Palette.ink)
                .contentTransition(.numericText(value: Double(value)))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Text(label)
                .font(.footnote)
                .foregroundStyle(Palette.ink2)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity)
    }

    /// The kanji just learned, fanned out like a hand of cards.
    private var learnedRow: some View {
        let shown = Array(glyphs.prefix(6))
        return HStack(spacing: -8) {
            ForEach(Array(shown.enumerated()), id: \.offset) { pair in
                miniCard(pair.element, index: pair.offset, count: shown.count)
            }
        }
        .padding(.top, Space.xs)
    }

    private func miniCard(_ glyph: String, index: Int, count: Int) -> some View {
        let middle = Double(count - 1) / 2
        let angle = (Double(index) - middle) * 5
        let drop = abs(Double(index) - middle) * 4
        return Text(glyph)
            .font(.jpFixed(30, face: store.data.settings.face))
            .foregroundStyle(Palette.ink)
            .frame(width: 56, height: 70)
            .paperSheet(radius: 12, level: 0.6, grain: true)
            .rotationEffect(.degrees(appeared ? angle : 0), anchor: .bottom)
            .offset(y: appeared ? CGFloat(drop) : 40)
            .opacity(appeared ? 1 : 0)
            .animation(Motion.flick.delay(0.25 + Double(index) * 0.06), value: appeared)
    }

    private var footer: some View {
        VStack(spacing: Space.l) {
            if offerReminder {
                Button {
                    Reminders.enable(store) { _ in }
                    offerReminder = false
                } label: {
                    Label("Remind me daily", systemImage: "bell")
                }
                .buttonStyle(PillStyle())
            }
            Button("Done") { finish() }
                .buttonStyle(PillStyle(prominent: true))
                .frame(maxWidth: Metrics.actionWidth)
        }
        .padding(.bottom, Space.xl)
        .opacity(appeared ? 1 : 0)
    }

    private var finishGesture: some Gesture {
        DragGesture(minimumDistance: 10)
            .onChanged { value in
                guard !leaving else { return }
                let t = value.translation.height
                lift = t < 0 ? t : Motion.rubberband(t, dimension: height)
            }
            .onEnded { value in
                guard !leaving else { return }
                let projected = value.translation.height + Motion.project(value.velocity.height)
                if projected < -height * 0.25 && value.velocity.height < 300 {
                    finish(velocity: value.velocity.height)
                } else {
                    withAnimation(Motion.flick) { lift = 0 }
                }
            }
    }

    private var finishKey: some View {
        Button("") { finish() }
            .keyboardShortcut(.return, modifiers: [])
            .opacity(0)
            .accessibilityHidden(true)
    }

    private func finish(velocity: CGFloat = 0) {
        guard !leaving else { return }
        leaving = true
        if offerReminder { store.data.settings.askedReminder = true }
        Haptics.snap()
        if reduceMotion {
            withAnimation(.easeOut(duration: 0.25)) { gone = true } completion: { onDone(false) }
            return
        }
        let target = -(height * 1.2)
        let remaining = target - lift
        let relative = remaining == 0 ? 0 : Double(velocity / remaining)
        withAnimation(Motion.page(velocity: max(relative, 0))) {
            lift = target
        } completion: {
            onDone(false)
        }
    }
}

// MARK: - 8. Built-in content
//
// The starter pack: 59 N5 kanji, 5 N4 kanji, 5 reading passages and the
// look-alike sets. Same schema as importable packs — see
// docs/CONTENT_SCHEMA.md. The editable source is content/core-n5.json.

let builtInContentJSON = #"""
{
  "name": "Core N5 starter",
  "kanji": [
    {"glyph": "一", "level": 5, "strokes": 1, "meanings": ["one"], "on": ["イチ", "イツ"], "kun": ["ひと", "ひと.つ"], "kind": "indicative", "parts": [], "mnemonic": "A single flat stroke — one finger laid on the table.", "words": [{"word": "一つ", "reading": "ひとつ", "meaning": "one (thing)"}, {"word": "一人", "reading": "ひとり", "meaning": "one person; alone"}, {"word": "一月", "reading": "いちがつ", "meaning": "January"}], "sentence": "{一人|ひとり}で{東京|とうきょう}へ{行|い}きました。", "translation": "I went to Tokyo on my own.", "usage": "Japanese has two counting systems: いち、に、さん… from Chinese, and native ひとつ、ふたつ… for counting things up to ten.", "strokePaths": ["M11,54.25c3.19,0.62,6.25,0.75,9.73,0.5c20.64-1.5,50.39-5.12,68.58-5.24c3.6-0.02,5.77,0.24,7.57,0.49"]},
    {"glyph": "二", "level": 5, "strokes": 2, "meanings": ["two"], "on": ["ニ"], "kun": ["ふた", "ふた.つ"], "kind": "indicative", "parts": [], "mnemonic": "Two lines stacked — the longer bottom one is a shelf holding up the top.", "words": [{"word": "二つ", "reading": "ふたつ", "meaning": "two (things)"}, {"word": "二人", "reading": "ふたり", "meaning": "two people"}, {"word": "二月", "reading": "にがつ", "meaning": "February"}], "sentence": "{猫|ねこ}が{二匹|にひき}います。", "translation": "There are two cats.", "usage": "One and two people are irregular: 一人 ひとり, 二人 ふたり. From three on it's number + にん.", "strokePaths": ["M25.25,32.4c1.77,0.37,4.78,0.56,6.55,0.37c10.82-1.15,28.82-3.4,41.24-3.76c2.95-0.09,4.73,0.18,6.21,0.36", "M12,80.75c2.37,0.5,6.73,0.67,9.09,0.5c23.79-1.75,45.04-4.12,67.49-4.74c3.95-0.11,6.32,0.24,8.3,0.49"]},
    {"glyph": "三", "level": 5, "strokes": 3, "meanings": ["three"], "on": ["サン"], "kun": ["み", "み.つ", "みっ.つ"], "kind": "indicative", "parts": [], "mnemonic": "Three lines — count them. The middle one is the shortest.", "words": [{"word": "三つ", "reading": "みっつ", "meaning": "three (things)"}, {"word": "三月", "reading": "さんがつ", "meaning": "March"}, {"word": "三人", "reading": "さんにん", "meaning": "three people"}], "sentence": "りんごを{三|みっ}つください。", "translation": "Three apples, please.", "usage": "Months are simply number + 月: 三月 is March, the end of the Japanese school and business year.", "strokePaths": ["M27.5,23.65c3.09,0.73,6.29,0.36,9.4,0.06c10.2-1,27-2.94,38.97-3.57c3.06-0.16,6.09-0.2,9.14,0.23", "M28.75,55.14c3.13,0.76,6.46,0.43,9.64,0.2c10.03-0.72,23.97-2.63,34.73-3.12c2.7-0.12,5.45-0.16,8.13,0.3", "M13,87.83c3.94,1.01,7.72,0.96,11.75,0.72c18.41-1.07,41.27-3.39,61.12-4.07c3.63-0.13,7.2-0.1,10.75,0.78"]},
    {"glyph": "四", "level": 5, "strokes": 5, "meanings": ["four"], "on": ["シ"], "kun": ["よ", "よ.つ", "よっ.つ", "よん"], "kind": "borrowed", "parts": [{"glyph": "囗", "meaning": "enclosure"}, {"glyph": "儿", "meaning": "legs"}], "mnemonic": "A room (囗) with legs (儿) inside: four walls, four corners.", "words": [{"word": "四つ", "reading": "よっつ", "meaning": "four (things)"}, {"word": "四月", "reading": "しがつ", "meaning": "April"}, {"word": "四人", "reading": "よにん", "meaning": "four people"}], "sentence": "{四月|しがつ}に{日本|にほん}へ{行|い}きます。", "translation": "I'm going to Japan in April.", "usage": "し sounds like 死 (death), so よん is usually preferred — some buildings even skip room 4.", "strokePaths": ["M14.5,31.48c1.51,1.51,2.25,3.27,2.53,5.2c1.14,7.9,2.61,25.18,4.39,40.83c0.29,2.55,0.34,3.81,0.64,6.24", "M17.85,34.04c21.65-1.92,51.52-3.92,67.82-4.3c4.85-0.11,6.31,2.62,6.04,5.38c-0.9,9.02-4.17,28.29-6.41,39.62c-0.49,2.49-0.94,4.6-1.3,6.13", "M40.5,36c0.08,0.64,0.12,1.65-0.16,2.57c-2.22,7.3-5.1,14.55-13.35,22.68", "M59.75,34.25c0.8,1.05,1.44,2.29,1.49,3.92c0.11,3.62,0.05,7.05,0.05,9.89c0,6.94,0.71,7.54,9.47,7.54c4.99,0,8.86-0.72,10.25-1.72", "M22.73,79.32c13.77-0.57,43.64-1.8,61.18-2.08"]},
    {"glyph": "五", "level": 5, "strokes": 4, "meanings": ["five"], "on": ["ゴ"], "kun": ["いつ", "いつ.つ"], "kind": "borrowed", "parts": [], "mnemonic": "Between a sky line and a ground line, a figure twists like a 5 written in a hurry.", "words": [{"word": "五つ", "reading": "いつつ", "meaning": "five (things)"}, {"word": "五月", "reading": "ごがつ", "meaning": "May"}, {"word": "五日", "reading": "いつか", "meaning": "the 5th (of the month); five days"}], "sentence": "{毎朝|まいあさ}{五時|ごじ}に{起|お}きます。", "translation": "I get up at five every morning.", "usage": "Early May has Golden Week, a cluster of national holidays when much of Japan travels.", "strokePaths": ["M31.75,23.15c2.8,0.67,5.54,0.42,8.36,0.12c9.3-0.99,22.18-2.4,34.14-3.21c2.49-0.17,5.04-0.33,7.5,0.2", "M55.75,25.25c0.62,1.25,1.02,3.01,0.5,5c-3.12,11.88-14,44.12-19.75,59", "M25.5,55.25c2.07,1.24,4.73,1.03,7,0.81c15.49-1.45,29.89-3.03,42.25-4.06c3-0.25,4.25,1.75,3.5,3.75c-2.24,5.96-6,20.75-7.75,31.5", "M11.25,90.5c3.04,0.81,6.52,0.63,9.63,0.41c15.71-1.1,43.9-2.8,67.75-3.8c3.41-0.14,6.9-0.4,10.25,0.39"]},
    {"glyph": "六", "level": 5, "strokes": 4, "meanings": ["six"], "on": ["ロク"], "kun": ["む", "む.つ", "むっ.つ"], "kind": "borrowed", "parts": [{"glyph": "亠", "meaning": "lid"}, {"glyph": "八", "meaning": "spread legs"}], "mnemonic": "A lid (亠) over spread legs (八): a little hut where six people huddle.", "words": [{"word": "六つ", "reading": "むっつ", "meaning": "six (things)"}, {"word": "六月", "reading": "ろくがつ", "meaning": "June"}, {"word": "六百", "reading": "ろっぴゃく", "meaning": "six hundred"}], "sentence": "{会議|かいぎ}は{六時|ろくじ}からです。", "translation": "The meeting starts at six.", "usage": "Sounds merge in numbers: ろく + ひゃく becomes ろっぴゃく.", "strokePaths": ["M51.87,17.5c1.78,1.78,2.71,3.48,2.71,6.5c0,6.46,0.12,9.16,0.12,14.35", "M13.5,42.13c3.27,0.74,7.11,0.89,9.93,0.64c21.56-1.9,41.78-5.02,61.41-5.47c4.8-0.11,7.49,0.31,11.06,1.07", "M38.11,58.6c0.51,1.37,0.42,3.67-0.49,5.29C33.38,71.38,24,82.38,15.41,88.75", "M70.16,59.92c9.96,8.61,18.18,18.54,23.16,28.99"]},
    {"glyph": "七", "level": 5, "strokes": 2, "meanings": ["seven"], "on": ["シチ"], "kun": ["なな", "なな.つ", "なの"], "kind": "borrowed", "parts": [], "mnemonic": "An upside-down 7 with a line through it, like a European-style seven.", "words": [{"word": "七つ", "reading": "ななつ", "meaning": "seven (things)"}, {"word": "七月", "reading": "しちがつ", "meaning": "July"}, {"word": "七時", "reading": "しちじ", "meaning": "seven o'clock"}], "sentence": "{毎朝|まいあさ}{七時|しちじ}に{家|いえ}を{出|で}ます。", "translation": "I leave home at seven every morning.", "usage": "なな is often used instead of しち, because しち is easy to mishear as いち.", "strokePaths": ["M15.5,51.75c1.82,0.5,4.38,0.88,6.96,0.5c16.91-2.45,50.92-8.12,64.44-8.74c3.02-0.14,4.84,0.24,6.35,0.49", "M43,20c1.38,1.38,2.15,3.25,2.15,5.26C45.15,29.5,45,71.84,45,76c0,10.5,2.25,12.25,20.25,12.25c18.75,0,20-3.75,20-2.75"]},
    {"glyph": "八", "level": 5, "strokes": 2, "meanings": ["eight"], "on": ["ハチ"], "kun": ["や", "や.つ", "やっ.つ", "よう"], "kind": "borrowed", "parts": [], "mnemonic": "Two strokes spreading apart like the foot of a mountain.", "words": [{"word": "八つ", "reading": "やっつ", "meaning": "eight (things)"}, {"word": "八月", "reading": "はちがつ", "meaning": "August"}, {"word": "八百", "reading": "はっぴゃく", "meaning": "eight hundred"}], "sentence": "{八時|はちじ}に{学校|がっこう}へ{行|い}きます。", "translation": "I go to school at eight.", "usage": "八 widens toward the bottom (末広がり, 'spreading toward the end'), so it's considered a lucky number.", "strokePaths": ["M37.22,45c0.28,1.5,0.2,3.21-0.86,5.48c-4.23,9.02-11.48,20.4-24.1,32.02", "M48,27.25c9.38,0.25,21.12,30,37.27,45.72c3.79,3.69,6.73,5.66,9.98,7.03"]},
    {"glyph": "九", "level": 5, "strokes": 2, "meanings": ["nine"], "on": ["キュウ", "ク"], "kun": ["ここの", "ここの.つ"], "kind": "borrowed", "parts": [{"glyph": "丿", "meaning": "slanted stroke"}, {"glyph": "乙", "meaning": "hook"}], "mnemonic": "A slanted arm (丿) and a hooked elbow (乙) reaching for the ninth cookie.", "words": [{"word": "九つ", "reading": "ここのつ", "meaning": "nine (things)"}, {"word": "九月", "reading": "くがつ", "meaning": "September"}, {"word": "九時", "reading": "くじ", "meaning": "nine o'clock"}], "sentence": "{九月|くがつ}はまだ{暑|あつ}いです。", "translation": "September is still hot.", "usage": "く sounds like 苦 (suffering), so like 4 it's sometimes avoided. Times always use く: 九時 くじ.", "strokePaths": ["M41.88,14.38c1,1.38,1.5,3.25,1.5,5.12c0,40.13-9.12,57.5-28.5,68.75", "M13.5,45.75c2.88,0.85,5.78,0.05,8.58-0.66c8.47-2.14,39.88-9.79,40.92-9.84c2.5-0.12,4.75,0.5,4.25,4.75c-0.5,4.25-5.5,20.75-7,32.5c-2.23,17.46,2,19.37,18.21,19.37c13.79,0,19.01-1.07,19.27-10.12"]},
    {"glyph": "十", "level": 5, "strokes": 2, "meanings": ["ten"], "on": ["ジュウ", "ジッ"], "kun": ["とお", "と"], "parts": [], "mnemonic": "A plus sign: two hands of five fingers crossed together make ten.", "words": [{"word": "十", "reading": "とお", "meaning": "ten (things)"}, {"word": "十月", "reading": "じゅうがつ", "meaning": "October"}, {"word": "十日", "reading": "とおか", "meaning": "the 10th (of the month); ten days"}], "sentence": "{十分|じゅっぷん}{待|ま}ってください。", "translation": "Please wait ten minutes.", "usage": "十分 can be じゅっぷん (ten minutes) or じゅうぶん (enough) — context decides.", "strokePaths": ["M11.88,50.98c3.18,0.89,6.62,0.61,9.87,0.35c19.92-1.58,45.23-4.76,63.38-5.82c3.85-0.23,7.23-0.07,11,0.56", "M52.22,11.63c1.4,1.4,2.2,3.96,2.2,6.26c0,1.13-0.03,51.22-0.19,73.41c-0.03,3.96-0.06,6.83-0.08,8.08"]},
    {"glyph": "百", "level": 5, "strokes": 6, "meanings": ["hundred"], "on": ["ヒャク"], "kun": ["もも"], "kind": "phonetic", "phonetic": "白 (ハク) hints at the sound ヒャク", "parts": [{"glyph": "一", "meaning": "one"}, {"glyph": "白", "meaning": "white"}], "mnemonic": "One (一) over white (白): live to a hundred and everything turns white.", "words": [{"word": "百", "reading": "ひゃく", "meaning": "hundred"}, {"word": "三百", "reading": "さんびゃく", "meaning": "three hundred"}, {"word": "百円", "reading": "ひゃくえん", "meaning": "100 yen"}], "sentence": "このペンは{百円|ひゃくえん}です。", "translation": "This pen is 100 yen.", "usage": "Sounds shift after some numbers: 三百 さんびゃく, 六百 ろっぴゃく, 八百 はっぴゃく.", "strokePaths": ["M16.13,20.23c2.22,0.54,6.29,0.75,8.51,0.54c21.49-2.02,41.86-4.39,59.22-4.98c3.7-0.12,5.92,0.26,7.77,0.53", "M52.31,21.75c0.19,1.38,0.19,2.5-0.38,3.93c-1.65,4.19-4.81,9.19-8.66,14.68", "M30.75,42.82c0.96,0.96,1.64,2.45,1.72,4.19c0.41,8.74,0.96,32.92,1.18,43.74c0.05,2.48,0.08,4.12,0.1,4.5", "M33.55,44.8c10.35-1.37,35.73-4.38,38.78-4.59c3.15-0.22,4.92,1.17,4.92,4.24c0,4.48-0.68,32-0.92,44.06c-0.06,3.02-0.1,5.05-0.11,5.48", "M34.14,66.95c10.24-1.08,32.11-3.2,41.44-3.57", "M34.97,92.87c8.78-0.87,30.53-2.12,40.06-2.39"]},
    {"glyph": "千", "level": 5, "strokes": 3, "meanings": ["thousand"], "on": ["セン"], "kun": ["ち"], "parts": [{"glyph": "丿", "meaning": "slanted stroke"}, {"glyph": "十", "meaning": "ten"}], "mnemonic": "Ten (十) wearing a slanted cap (丿): ten, multiplied up to a thousand.", "words": [{"word": "千", "reading": "せん", "meaning": "thousand"}, {"word": "三千", "reading": "さんぜん", "meaning": "three thousand"}, {"word": "千円", "reading": "せんえん", "meaning": "1,000 yen"}], "sentence": "{千円|せんえん}{札|さつ}しかありません。", "translation": "I only have a 1,000-yen note.", "usage": "Large numbers are grouped by 万 (10,000), not by thousands: 10,000 is 一万 いちまん.", "strokePaths": ["M70.38,10.17c-0.13,1.58-0.83,2.64-2.17,3.67c-5.71,4.41-21.46,11.91-41.57,16.82", "M12.13,50.83c3.36,0.94,7.21,0.75,10.63,0.49c17.76-1.34,37.63-4.16,66.24-4.94c3.08-0.08,6.08-0.14,9.13,0.38", "M54.56,25.25c1.03,1.03,2.01,3,2.01,5.18c0,0.9-0.07,46.38-0.19,63.58c-0.02,2.93-0.04,5.04-0.06,5.99"]},
    {"glyph": "円", "level": 5, "strokes": 4, "meanings": ["yen", "circle"], "on": ["エン"], "kun": ["まる.い"], "parts": [], "mnemonic": "A shop window frame with a bar across it — the price tag says yen.", "words": [{"word": "円", "reading": "えん", "meaning": "yen; circle"}, {"word": "千円", "reading": "せんえん", "meaning": "1,000 yen"}, {"word": "一万円", "reading": "いちまんえん", "meaning": "10,000 yen"}], "sentence": "このケーキは{五百円|ごひゃくえん}です。", "translation": "This cake is 500 yen.", "usage": "Both ¥ and 円 are read えん. 百円ショップ (100-yen shops) sell almost everything.", "strokePaths": ["M21.75,19.8c0.91,0.91,1.47,3.23,1.5,5.45c0.2,13.9,0.03,47.69,0.03,62.5c0,2-0.03,4.99-0.03,6", "M24.06,21.56c15.07-1.68,49.46-5.58,57.92-6.31c2.9-0.25,4.78,1.88,4.78,4.27c0,13.48,0,53.21,0,67.48c0,9.75-4.25,6.5-8.5,1.5", "M52.25,20.75c0.88,0.88,1.5,2,1.5,3.71c0,6.76,0,27.54,0,31.04", "M24.75,59.75c14.62-1.75,43-4.25,60.5-5.25"]},
    {"glyph": "日", "level": 5, "strokes": 4, "meanings": ["sun", "day"], "on": ["ニチ", "ジツ"], "kun": ["ひ", "-び", "-か"], "kind": "pictograph", "parts": [], "mnemonic": "The sun, once drawn as a circle with a dot, squared off over time.", "words": [{"word": "日曜日", "reading": "にちようび", "meaning": "Sunday"}, {"word": "毎日", "reading": "まいにち", "meaning": "every day"}, {"word": "今日", "reading": "きょう", "meaning": "today"}], "sentence": "{今日|きょう}は{日曜日|にちようび}です。", "translation": "Today is Sunday.", "usage": "Shop hours often list 日・祝, meaning 'Sundays and holidays'. 今日 is read きょう as a whole word — a special reading.", "strokePaths": ["M31.5,24.5c1.12,1.12,1.74,2.75,1.74,4.75c0,1.6-0.16,38.11-0.09,53.5c0.02,3.82,0.05,6.35,0.09,6.75", "M33.48,26c0.8-0.05,37.67-3.01,40.77-3.25c3.19-0.25,5,1.75,5,4.25c0,4-0.22,40.84-0.23,56c0,3.48,0,5.72,0,6", "M34.22,55.25c7.78-0.5,35.9-2.5,44.06-2.75", "M34.23,86.5c10.52-0.75,34.15-2.12,43.81-2.25"]},
    {"glyph": "月", "level": 5, "strokes": 4, "meanings": ["moon", "month"], "on": ["ゲツ", "ガツ"], "kun": ["つき"], "kind": "pictograph", "parts": [], "mnemonic": "A crescent moon with two wisps of cloud drifting across it.", "words": [{"word": "月", "reading": "つき", "meaning": "moon; month"}, {"word": "月曜日", "reading": "げつようび", "meaning": "Monday"}, {"word": "一月", "reading": "いちがつ", "meaning": "January"}], "sentence": "{今夜|こんや}は{月|つき}がきれいですね。", "translation": "The moon is beautiful tonight, isn't it?", "usage": "月がきれいですね is famously — if probably apocryphally — credited to Natsume Sōseki as a subtle way to say 'I love you'.", "strokePaths": ["M34.25,16.25c1,1,1.48,2.38,1.5,4c0.38,33.62,2.38,59.38-11,73.25", "M36.25,19c4.12-0.62,31.49-4.78,33.25-5c4-0.5,5.5,1.12,5.5,4.75c0,2.76-0.5,49.25-0.5,69.5c0,13-6.25,4-8.75,1.75", "M37.25,38c10.25-1.5,27.25-3.75,36.25-4.5", "M37,58.25c8.75-1.12,27-3.5,36.25-4"]},
    {"glyph": "火", "level": 5, "strokes": 4, "meanings": ["fire"], "on": ["カ"], "kun": ["ひ", "-び", "ほ-"], "kind": "pictograph", "parts": [], "mnemonic": "A campfire: flames leaping up with sparks flying out on both sides.", "words": [{"word": "火", "reading": "ひ", "meaning": "fire"}, {"word": "火曜日", "reading": "かようび", "meaning": "Tuesday"}, {"word": "花火", "reading": "はなび", "meaning": "fireworks"}], "sentence": "{火|ひ}に{気|き}をつけてください。", "translation": "Please be careful with fire.", "usage": "花火 (fireworks, literally 'flower fire') are the highlight of summer festivals.", "strokePaths": ["M24.25,34c3.27,3.33,8.5,13,9.5,17.75", "M83,27.25c0.5,1.38,0.22,2.74-0.5,4.25c-2.38,5-7.5,12.12-12.75,17.25", "M52.5,14.25c1,1.25,1.5,3.12,1.5,5C54,69,39.62,80,21,91.5", "M52.75,50c12.49,14.06,25.01,28.42,33.62,36.13c2.7,2.42,4.9,4.02,8.38,4.87"]},
    {"glyph": "水", "level": 5, "strokes": 4, "meanings": ["water"], "on": ["スイ"], "kun": ["みず"], "kind": "pictograph", "parts": [], "mnemonic": "A main stream running down the middle with splashes to the left and right.", "words": [{"word": "水", "reading": "みず", "meaning": "water"}, {"word": "水曜日", "reading": "すいようび", "meaning": "Wednesday"}, {"word": "水着", "reading": "みずぎ", "meaning": "swimsuit"}], "sentence": "{水|みず}を{一杯|いっぱい}ください。", "translation": "A glass of water, please.", "usage": "Restaurants bring お水 (water, with the polite お) free of charge.", "strokePaths": ["M52.77,15.08c1.08,1.08,1.67,2.49,1.76,5.52c0.4,14.55-0.26,62.16-0.26,67.12c0,9.78-7.52,0.03-9.02-1.22", "M17.5,45.75c1.75,0.62,3.73,0.43,5.25,0C25.88,44.88,36.09,41,38.59,40s4.47,1.24,3.75,3.5C39,54,28.25,69,19,74.75", "M81.22,27.5c-0.22,1.25-0.72,2.25-1.52,2.97c-5.64,5.1-12.45,9.78-22.45,13.78", "M57,46c8.82,10.73,19.23,21.46,28.42,27.42c2.16,1.4,4.52,3,7.08,3.58"]},
    {"glyph": "木", "level": 5, "strokes": 4, "meanings": ["tree", "wood"], "on": ["ボク", "モク"], "kun": ["き", "こ-"], "kind": "pictograph", "parts": [], "mnemonic": "A trunk with branches reaching up and roots spreading below.", "words": [{"word": "木", "reading": "き", "meaning": "tree; wood"}, {"word": "木曜日", "reading": "もくようび", "meaning": "Thursday"}, {"word": "木村", "reading": "きむら", "meaning": "Kimura (surname)"}], "sentence": "{公園|こうえん}に{大|おお}きい{木|き}があります。", "translation": "There's a big tree in the park.", "usage": "木 appears in many surnames: 木村, 鈴木, 佐々木.", "strokePaths": ["M19.5,39.86c2.45,0.57,5.23,0.8,8.04,0.57C40.75,39.38,63,36.5,79.78,36.15c2.8-0.06,4.54,0.1,7.34,0.5", "M51.75,10.5c1.19,1.19,2,3,2,5c0,8.65,0,55.15-0.14,74.75c-0.03,4.19-0.07,7.15-0.11,8.25", "M50.75,39.5c0,1.12-0.61,2.44-1.42,3.95C41.75,57.5,26.7,73.93,15.75,80.25", "M54.5,39c4.62,6,23,25.75,31.76,34.61c2.27,2.29,4.61,4.39,7.49,5.64"]},
    {"glyph": "金", "level": 5, "strokes": 8, "meanings": ["gold", "money"], "on": ["キン", "コン"], "kun": ["かね", "かな-"], "parts": [{"glyph": "人", "meaning": "roof"}, {"glyph": "王", "meaning": "king"}], "mnemonic": "Under a roof (人), a king (王) guards two glittering nuggets of gold.", "words": [{"word": "お金", "reading": "おかね", "meaning": "money"}, {"word": "金曜日", "reading": "きんようび", "meaning": "Friday"}, {"word": "金", "reading": "きん", "meaning": "gold"}], "sentence": "{金曜日|きんようび}に{友|とも}だちと{会|あ}います。", "translation": "I'm meeting a friend on Friday.", "usage": "In everyday speech money is お金, with the polite prefix お.", "strokePaths": ["M51.75,11.88c0.25,1.52-0.22,3.57-0.8,4.84C47.73,23.79,33.13,47.1,14.5,58", "M52.25,18.25c9.5,7.5,34.14,30.88,37.21,32.67c3.12,1.82,4.14,2.66,5.54,2.83", "M34.02,47.08c1.69,0.65,3.85,0.36,5.6,0.21c6.91-0.6,14.33-1.69,23.99-2.64c2.07-0.2,4.1-0.4,6.15,0.12", "M30.18,64.96c1.95,0.67,4.47,0.31,6.47,0.12c9.24-0.87,17.42-1.58,31.35-2.53c2.3-0.16,4.68-0.36,6.96,0.08", "M51.47,48.82c0.89,0.85,0.89,3.76,0.89,4.43c0,3.64,0.27,38.71,0.22,39.82", "M31,74.75c3.25,3,7.48,9.27,8.5,12", "M73.01,72.11c0.24,1.14,0.11,2.46-0.54,3.51C70.38,79,66.44,83.22,63,86", "M18.5,94.86c2.88,1.01,6.41,0.4,9.37,0.15c16.55-1.42,32.95-2.12,51.51-3c3.13-0.15,6.32-0.27,9.38,0.59"]},
    {"glyph": "土", "level": 5, "strokes": 3, "meanings": ["earth", "soil"], "on": ["ド", "ト"], "kun": ["つち"], "kind": "pictograph", "parts": [], "mnemonic": "A cross planted in a mound — the bottom line is the ground, wider than the top.", "words": [{"word": "土", "reading": "つち", "meaning": "soil; earth"}, {"word": "土曜日", "reading": "どようび", "meaning": "Saturday"}, {"word": "土地", "reading": "とち", "meaning": "land; plot"}], "sentence": "{土曜日|どようび}は{休|やす}みです。", "translation": "Saturday is a day off.", "usage": "Calendars mark the week with one kanji per day: 月 火 水 木 金 土 日 — the moon, five elements and the sun.", "strokePaths": ["M26.63,50.89c1.63,0.4,4.64,0.6,6.26,0.4C43.5,50,62.12,48,75.66,46.92c2.71-0.22,4.36,0.19,5.72,0.39", "M52.17,17.37c1.17,1.17,2.02,3.13,2.02,4.64c0,10.25,0.14,61.06,0.14,63.36", "M15.38,87.73c2.12,0.54,6.01,0.73,8.12,0.54C46,86.25,69,84.62,90.34,83.79c3.53-0.14,5.65,0.26,7.41,0.53"]},
    {"glyph": "年", "level": 5, "strokes": 6, "meanings": ["year"], "on": ["ネン"], "kun": ["とし"], "parts": [], "mnemonic": "A person bent under a sheaf of harvested grain — one harvest, one year.", "words": [{"word": "今年", "reading": "ことし", "meaning": "this year"}, {"word": "来年", "reading": "らいねん", "meaning": "next year"}, {"word": "毎年", "reading": "まいとし/まいねん", "meaning": "every year"}], "sentence": "{来年|らいねん}、{日本|にほん}に{住|す}みたいです。", "translation": "Next year, I want to live in Japan.", "usage": "Japan also counts years by imperial era: 2019 was 令和元年, the first year of Reiwa.", "strokePaths": ["M40.01,11.89c0.24,1.61-0.01,2.86-0.84,4.46c-2.53,4.84-6.91,11.4-15.86,19.62", "M39.13,23.62c2.25,0.38,4.4,0.18,5.79,0.03c11.7-1.27,21.33-2.9,33.22-4.07c2.3-0.23,4.2,0,5.35,0.26", "M30.13,43.59c1.36,0.33,3.87,0.46,5.21,0.33c10.91-1.05,28.53-3.42,40.78-4.26c2.26-0.15,3.63,0.16,4.76,0.32", "M33.75,44.5c1,1.25,1,1.97,1.01,3.5C34.8,52.33,35,65.29,35,66.25", "M13.88,67.74c1.97,0.47,5.61,0.66,7.57,0.47c20.21-2.03,36.35-4.62,66.65-5.31c3.29-0.08,5.26,0.22,6.91,0.46", "M56.56,25.46c1.12,1.12,1.79,3.54,1.79,4.94c0,0.89-0.05,44.26-0.13,61.6c-0.01,3.12-0.03,5.39-0.05,6.38"]},
    {"glyph": "時", "level": 5, "strokes": 10, "meanings": ["time", "hour"], "on": ["ジ"], "kun": ["とき"], "kind": "phonetic", "phonetic": "寺 (ジ) gives the sound ジ", "parts": [{"glyph": "日", "meaning": "sun"}, {"glyph": "寺", "meaning": "temple"}], "mnemonic": "Sun (日) + temple (寺): the temple bell rings by the sun to tell the time.", "words": [{"word": "時間", "reading": "じかん", "meaning": "time; hours"}, {"word": "何時", "reading": "なんじ", "meaning": "what time"}, {"word": "時々", "reading": "ときどき", "meaning": "sometimes"}], "sentence": "{今|いま}、{何時|なんじ}ですか。", "translation": "What time is it now?", "usage": "Watch the irregular hours: 四時 よじ, 七時 しちじ, 九時 くじ.", "strokePaths": ["M16,29.84c0.75,0.66,1.21,1.62,1.21,3.07c0,1.18-0.16,30.08-0.21,40.85c-0.01,2.42-0.02,3.95-0.02,4.08", "M17.78,30.74c4.65-0.63,16.12-2.07,17.6-2.25c1.52-0.18,3,1.5,2.88,2.57c-0.24,2.17-0.36,24.9-0.35,40.79c0,1.63-0.12,3.35-0.12,4.43", "M18.75,52c4.5-0.75,13.5-2.12,18.22-2.35", "M17.8,74.52c6.2-0.92,11.45-1.89,18.94-2.7", "M51.44,29.03c1.37,0.44,3.63,0.34,5,0.19c9.79-1.09,16.34-2.34,25.62-3.08c2.27-0.18,3.9-0.04,5.04,0.18", "M67.59,11.37c0.89,0.9,1.59,2.24,1.59,3.75c0,8.39,0.03,27.02,0.03,27.6", "M45.38,45.35c1.49,0.44,4.21,0.59,5.71,0.44c11.29-1.16,25.66-3.29,39.2-3.99c2.48-0.13,3.97,0.21,5.21,0.43", "M46,60.99c1.43,0.46,4.04,0.58,5.49,0.46c12.01-1.07,26.89-3.07,39.07-3.89c2.38-0.16,4.41,0.22,5.6,0.44", "M78.07,46.08c1.11,1.11,1.66,2.56,1.71,5.06c0.23,12.03-0.09,34.43-0.09,38.52c0,9.83-5.42,2.19-7.66-0.04", "M56.75,70.38c2.87,1.76,6.55,6.38,7.27,9.12"]},
    {"glyph": "今", "level": 5, "strokes": 4, "meanings": ["now"], "on": ["コン", "キン"], "kun": ["いま"], "parts": [{"glyph": "人", "meaning": "roof"}], "mnemonic": "Someone ducks under a roof (人) right now — the rain has just started.", "words": [{"word": "今", "reading": "いま", "meaning": "now"}, {"word": "今日", "reading": "きょう", "meaning": "today"}, {"word": "今年", "reading": "ことし", "meaning": "this year"}, {"word": "今晩", "reading": "こんばん", "meaning": "this evening"}], "sentence": "{今日|きょう}は{忙|いそが}しいです。", "translation": "I'm busy today.", "usage": "今日 (きょう) and 今年 (ことし) are whole-word readings — learn them as words, not kanji by kanji.", "strokePaths": ["M49.42,14.25c0.1,1.11-0.11,2.93-0.71,4.47C44.5,29.5,32,47.25,11.5,61.75", "M50.66,18.99c6.1,7.28,32.37,31.03,39.1,36.36c2.28,1.81,5.21,2.58,7.49,3.09", "M39.23,50.26c1.27,0.24,2.64,0.37,4.13,0.18c5.39-0.68,11.02-1.69,15.86-2.31c1.8-0.23,3.66-0.38,4.8-0.08", "M33.25,67.75c2.12,0.38,3.57,0.61,6,0.25c6.31-0.93,18.5-3.25,25.24-4.44C68.48,62.85,70,65,68,68.75C63.33,77.5,58.75,85,53,94.5"]},
    {"glyph": "何", "level": 5, "strokes": 7, "meanings": ["what"], "on": ["カ"], "kun": ["なに", "なん"], "kind": "phonetic", "phonetic": "可 (カ) gives the sound カ", "parts": [{"glyph": "亻", "meaning": "person"}, {"glyph": "可", "meaning": "possible"}], "mnemonic": "A person (亻) sees something that might be possible (可) and asks: what?", "words": [{"word": "何", "reading": "なに", "meaning": "what"}, {"word": "何時", "reading": "なんじ", "meaning": "what time"}, {"word": "何人", "reading": "なんにん", "meaning": "how many people"}], "sentence": "これは{何|なん}ですか。", "translation": "What is this?", "usage": "なに becomes なん before d-, n- and t- sounds and before counters: 何ですか, 何時, 何人.", "strokePaths": ["M32.5,13.75c0.23,2.1-0.19,3.81-0.8,5.66c-3.95,11.84-9.67,23.37-20.45,37.34", "M26.76,36.5c1.24,1.5,1.54,3.04,1.54,5.5c0,9.46-0.13,30.79-0.17,44.62c-0.01,2.6-0.01,4.94-0.01,6.88", "M38.88,26.64c1.74,0.5,4.68,0.67,6.41,0.5c13.21-1.27,33.84-4.77,46.26-5.86c2.88-0.25,4.63,0.24,6.08,0.49", "M40.87,44c0.75,0.75,1.26,1.62,1.36,2.21c0.67,4.06,1.44,10.16,2.25,16.3c0.27,2.04,0.26,2.01,0.47,3.75", "M43.27,45.6c6.28-1.17,15.14-2.97,19.73-3.72c3.13-0.51,4.4,0.31,3.68,3.51c-0.86,3.86-2.49,10.33-3.28,14.14", "M45.59,63.17c3.71-0.39,9.45-1.24,14.45-1.85c1.89-0.23,3.82-0.47,5.75-0.69", "M83.25,24.75c1,1,1.74,2.18,1.81,4.99c0.33,13.52-0.21,56.44-0.21,61.04c0,10.71-6.35,2.71-9.18-0.77"]},
    {"glyph": "前", "level": 5, "strokes": 9, "meanings": ["front", "before"], "on": ["ゼン"], "kun": ["まえ"], "parts": [{"glyph": "月", "meaning": "flesh"}, {"glyph": "刂", "meaning": "knife"}], "mnemonic": "Antlers on top, then flesh (月) and a knife (刂): the hunter always walks in front.", "words": [{"word": "前", "reading": "まえ", "meaning": "front; before"}, {"word": "午前", "reading": "ごぜん", "meaning": "a.m.; morning"}, {"word": "名前", "reading": "なまえ", "meaning": "name"}], "sentence": "{駅|えき}の{前|まえ}で{待|ま}っています。", "translation": "I'm waiting in front of the station.", "usage": "駅前 ('in front of the station') is the classic meeting spot in every Japanese town.", "strokePaths": ["M33.5,14.5c3.34,2.07,8.64,8.5,9.48,11.72", "M72.67,12c0.26,1.14,0.07,2.23-0.52,3.19c-2.12,3.41-6.02,8.65-8.6,11.31", "M13.38,33.24c2.63,0.72,7.46,0.94,10.08,0.72c21.67-1.83,39.8-3.58,62.68-4.61c4.37-0.2,7.01,0.34,9.2,0.7", "M24.65,45.46c1.1,1.29,1.63,2.92,1.63,4.17c0,3.05,0.1,28.65,0.08,40.62c0,3.23-0.03,5.46-0.1,6", "M27.01,46.8c2.3-0.41,13.37-2.3,17.2-2.9c2.2-0.34,3.51,1.1,3.51,3.24c0,1.02-0.16,30.82-0.16,44.63c0,5.48-3.79,2.98-5.93,0.53", "M27.65,60.01c5.72-0.76,13.63-1.81,18.59-2.32", "M27.57,73.47c4.41-0.51,13.3-1.54,18.4-1.89", "M62.27,47.58c1.2,1.2,1.76,2.67,1.76,4.58c0,8.93-0.01,15.1-0.09,18.59c-0.04,1.49-0.09,2.76-0.16,4.05", "M78.85,39.25c1.26,1.26,2.01,2.88,2.01,5.02c0,14.56-0.01,42.91-0.01,47.87c0,8.62-5.96,1-7.46-0.25"]},
    {"glyph": "後", "level": 5, "strokes": 9, "meanings": ["after", "behind", "later"], "on": ["ゴ", "コウ"], "kun": ["のち", "うし.ろ", "あと", "おく.れる"], "parts": [{"glyph": "彳", "meaning": "step"}, {"glyph": "幺", "meaning": "thread"}, {"glyph": "夂", "meaning": "slow feet"}], "mnemonic": "Stepping (彳) with a thread (幺) tangled round slow feet (夂) — you fall behind.", "words": [{"word": "後ろ", "reading": "うしろ", "meaning": "behind; back"}, {"word": "午後", "reading": "ごご", "meaning": "p.m.; afternoon"}, {"word": "後で", "reading": "あとで", "meaning": "later"}], "sentence": "{仕事|しごと}の{後|あと}で{会|あ}いましょう。", "translation": "Let's meet after work.", "usage": "In speech, times use 午前 (a.m.) and 午後 (p.m.); printed timetables usually use the 24-hour clock.", "strokePaths": ["M34.25,18.38c0,1.3-0.24,2.26-0.93,3.05c-3.57,4.07-8.94,8.7-15.91,13.39", "M38.75,36.62c0.14,1.32-0.42,2.67-1.13,3.79c-3.45,5.4-11.43,14.17-22.37,22.71", "M28.4,54.36c0.81,0.81,1.38,2.02,1.38,3.28c0,0.68,0.03,25.57-0.07,35.86c-0.02,1.74-0.04,3.05-0.05,3.75", "M61.16,12.62c0.29,1.07,0.21,2.43-0.39,3.54c-2.52,4.6-6.1,9.01-9.88,12.93c-1.01,1.05-1.26,2.17,0,2.68c2.96,1.19,6.3,3.11,8.88,5.07", "M76.35,20.12c0.27,1.25-0.3,2.56-1,3.31c-7.6,8.19-16.6,16.57-26.61,25.32c-1.25,1.1-0.74,1.76,0.74,1.41C55.72,48.69,74.5,44.4,82.5,43", "M77.88,36.25c3.66,2.21,9.46,9.07,10.38,12.5", "M57.75,53c0.09,1.13,0.02,2.27-0.4,3.33c-2.2,5.51-7.08,13.22-15.6,20.92", "M59.31,59.82c1.17,0.13,2.31,0.02,3.29-0.09c2.65-0.29,9.84-1.39,13.62-2.29c2.59-0.62,3.24,0.68,2.67,2.4C75.25,70.75,59.25,88.88,43.02,96.5", "M54.75,67.5c2.52,0,19.5,15.75,31.17,24.23c2.31,1.68,4.74,3.38,7.58,4.01"]},
    {"glyph": "人", "level": 5, "strokes": 2, "meanings": ["person"], "on": ["ジン", "ニン"], "kun": ["ひと"], "kind": "pictograph", "parts": [], "mnemonic": "Two legs mid-stride: a person seen from the side.", "words": [{"word": "人", "reading": "ひと", "meaning": "person"}, {"word": "日本人", "reading": "にほんじん", "meaning": "Japanese person"}, {"word": "三人", "reading": "さんにん", "meaning": "three people"}], "sentence": "あの{人|ひと}は{先生|せんせい}です。", "translation": "That person is a teacher.", "usage": "Nationality is country + 人 (じん): アメリカ人, 日本人. Counting people is number + 人 (にん).", "strokePaths": ["M54.5,20c0.37,2.12,0.23,4.03-0.22,6.27C51.68,39.48,38.25,72.25,16.5,87.25", "M46,54.25c6.12,6,25.51,22.24,35.52,29.72c3.66,2.73,6.94,4.64,11.48,5.53"]},
    {"glyph": "子", "level": 5, "strokes": 3, "meanings": ["child"], "on": ["シ", "ス"], "kun": ["こ"], "kind": "pictograph", "parts": [], "mnemonic": "A baby swaddled in a blanket, arms stretched out wide (一).", "words": [{"word": "子ども", "reading": "こども", "meaning": "child"}, {"word": "女の子", "reading": "おんなのこ", "meaning": "girl"}, {"word": "男の子", "reading": "おとこのこ", "meaning": "boy"}], "sentence": "{子|こ}どもが{公園|こうえん}で{遊|あそ}んでいます。", "translation": "Children are playing in the park.", "usage": "子 was a classic ending for women's given names of earlier generations: 花子, 洋子.", "strokePaths": ["M33.28,19.04c1.84,0.71,3.7,0.86,5.4,0.63c4.95-0.67,27.95-4.58,29.86-4.92c3.46-0.62,4.06,1.36,2.11,3.58c-1.95,2.22-11.41,13.17-16.35,17.19", "M52.48,37.74c6.42,2.97,11.75,30.73,5.24,52.57c-2.8,9.38-8.09,2.96-10.47,0.99", "M12.25,51.48c3.75,1.14,8.79,1.03,12.48,0.49c16.77-2.47,42.86-5.84,58.53-6.75c4.26-0.25,9.11-0.34,13.11,0.57"]},
    {"glyph": "女", "level": 5, "strokes": 3, "meanings": ["woman", "female"], "on": ["ジョ", "ニョ"], "kun": ["おんな", "め"], "kind": "pictograph", "parts": [], "mnemonic": "A figure kneeling gracefully with arms crossed.", "words": [{"word": "女の人", "reading": "おんなのひと", "meaning": "woman"}, {"word": "女性", "reading": "じょせい", "meaning": "woman (formal)"}, {"word": "女の子", "reading": "おんなのこ", "meaning": "girl"}], "sentence": "{女|おんな}の{人|ひと}が{歌|うた}っています。", "translation": "A woman is singing.", "usage": "Look for 女 on toilet and bath signs. At hot springs, the curtain marked 女湯 is the women's bath.", "strokePaths": ["M53.21,18.37c0.54,2.13,0.26,3.41-0.25,5.25C50.38,33,42.62,52.75,35.75,64c-1.39,2.27-1,3.5,1,3.5c11.63,0,28.46,7.48,38.83,16.41c2.56,2.21,4.68,4.51,6.17,6.84", "M69.62,42.18c0.5,1.7,0.63,3.57-0.01,5.93C65.93,61.8,54.61,81.6,27,91.75", "M13.88,50.43c3.48,1.39,7.26,0.85,10.88,0.53c19.52-1.7,42.04-4.08,60.61-4.63c3.66-0.11,7.21-0.1,10.62,1.42"]},
    {"glyph": "男", "level": 5, "strokes": 7, "meanings": ["man", "male"], "on": ["ダン", "ナン"], "kun": ["おとこ"], "kind": "compound", "parts": [{"glyph": "田", "meaning": "rice field"}, {"glyph": "力", "meaning": "power"}], "mnemonic": "Power (力) in the rice field (田): the field worker.", "words": [{"word": "男の人", "reading": "おとこのひと", "meaning": "man"}, {"word": "男性", "reading": "だんせい", "meaning": "man (formal)"}, {"word": "男の子", "reading": "おとこのこ", "meaning": "boy"}], "sentence": "{男|おとこ}の{子|こ}が{走|はし}っています。", "translation": "A boy is running.", "usage": "At hot springs, 男湯 is the men's bath. 男性 and 女性 are the polite forms you'll see on forms and signs.", "strokePaths": ["M26.5,14.25c0.88,0.88,1.56,1.99,1.73,2.98c0.84,4.77,2.47,16.75,3.34,26.04c0.18,1.95,0.37,2.37,0.55,4.23", "M29,15.95c11.38-1.45,41.21-4.57,49.56-4.71c3.9-0.07,5.44,1.51,4.91,5.29c-0.45,3.21-3.15,15.19-4.94,22.23c-0.41,1.62-0.79,2.99-1.4,4.19", "M54,15.97c0.77,0.77,1,1.91,1,2.79c0.02,6.32,0.2,22,0.2,22.75", "M30.98,30.82C45,29.12,57.12,28,80.53,26.34", "M32.87,44.74c11.38-1.24,28.38-2.99,44.14-3.7", "M19.98,60.98c2.15,0.67,4.58,0.78,6.77,0.53c13.46-1.53,42.24-5.66,51.88-6.86c5.26-0.66,6.86,1.04,5.72,6.27c-1.92,8.83-9,27.39-15.66,33.19c-5.11,4.45-7.44,2.14-9.69-0.86", "M53.22,46.43c0.28,1.32,0.29,3.04-0.2,4.57C49.12,63.12,38,81.25,17.14,92.06"]},
    {"glyph": "先", "level": 5, "strokes": 6, "meanings": ["ahead", "previous", "tip"], "on": ["セン"], "kun": ["さき"], "kind": "compound", "parts": [{"glyph": "儿", "meaning": "legs"}], "mnemonic": "A foot stepping out ahead of a pair of legs (儿) — the one who went first.", "words": [{"word": "先生", "reading": "せんせい", "meaning": "teacher"}, {"word": "先週", "reading": "せんしゅう", "meaning": "last week"}, {"word": "先", "reading": "さき", "meaning": "ahead; tip"}], "sentence": "{先週|せんしゅう}、{京都|きょうと}へ{行|い}きました。", "translation": "Last week I went to Kyoto.", "usage": "先生 is also the title for doctors, lawyers and politicians. お先に失礼します ('excuse me for leaving first') is said when leaving work before colleagues.", "strokePaths": ["M37.51,21c0.07,0.62,0.15,1.61-0.14,2.49C35.25,29.88,31.62,37.38,24.5,45", "M38.13,32.04c1.5,0.09,3.95-0.16,4.64-0.22c6.48-0.57,20.36-1.82,27.82-2.94c1.65-0.25,3.66-0.13,5.16,0.27", "M52.81,12.38c1.28,1.28,2.01,3.12,2.01,4.75c0,0.75-0.05,31.92-0.07,32.87", "M15.88,53.26c3.42,0.98,7.15,0.5,10.62,0.22c15.99-1.3,38.99-3.55,59-4.4c2.94-0.13,5.84-0.03,8.75,0.47", "M45.18,55.68c0.32,1.45,0.15,2.48-0.15,3.85C43.24,67.65,35,86.62,20,96.38", "M60.49,53.62c1.07,1.07,1.38,2.71,1.38,4.98c0,7.78-0.22,14.88-0.22,21.89c0,15.14,1.1,16.04,15.85,16.04c14.62,0,15.64-1.78,15.64-11.29"]},
    {"glyph": "生", "level": 5, "strokes": 5, "meanings": ["life", "birth", "raw"], "on": ["セイ", "ショウ"], "kun": ["い.きる", "う.まれる", "は.える", "なま"], "kind": "pictograph", "parts": [{"glyph": "土", "meaning": "ground"}], "mnemonic": "A sprout pushing up through the ground (土) — life being born.", "words": [{"word": "学生", "reading": "がくせい", "meaning": "student"}, {"word": "先生", "reading": "せんせい", "meaning": "teacher"}, {"word": "生まれる", "reading": "うまれる", "meaning": "to be born"}, {"word": "生", "reading": "なま", "meaning": "raw; draft"}], "sentence": "{私|わたし}は{大学生|だいがくせい}です。", "translation": "I'm a university student.", "usage": "生 has more readings than almost any other kanji, so learn it word by word: 生ビール (なま, draft beer), 一生 (いっしょう, a lifetime).", "strokePaths": ["M31.26,25.89c0.36,1.36,0.35,2.65-0.05,3.79c-2.34,6.69-7.24,17.22-14.96,24.19", "M31.13,40.67c2.37,0.33,4.03,0.07,5.64-0.12c9.5-1.1,25.15-4.12,35.35-5.83c2.51-0.42,4.86-0.73,7.38-0.33", "M52.31,12.63c1.28,1.28,2.01,3.12,2.01,5.23c0,4.01,0,65.14,0,69.77", "M29.38,64.03c2.64,0.67,5.38,0.31,8.04-0.02C49.45,62.51,62.16,61,72.5,59.86c2.38-0.26,4.99-0.76,7.38-0.23", "M15.75,90.25c3.04,0.75,6.21,0.94,8.4,0.8C40.62,90,68.12,86.5,83.3,85.75c3.63-0.18,7.68,0,10.07,0.73"]},
    {"glyph": "学", "level": 5, "strokes": 8, "meanings": ["study", "learning"], "on": ["ガク"], "kun": ["まな.ぶ"], "parts": [{"glyph": "子", "meaning": "child"}], "mnemonic": "A child (子) under a roof with three sparks of knowledge above — the schoolhouse.", "words": [{"word": "学生", "reading": "がくせい", "meaning": "student"}, {"word": "大学", "reading": "だいがく", "meaning": "university"}, {"word": "学校", "reading": "がっこう", "meaning": "school"}], "sentence": "{日本語|にほんご}を{学|まな}んでいます。", "translation": "I'm studying Japanese.", "usage": "In 学校, がく + こう becomes がっこう: the く shrinks to a small っ. You'll see this sound change everywhere.", "strokePaths": ["M29.5,17.25c3.5,3,6.5,7.25,7.75,9.75", "M49,12c1.25,2,4.75,8.25,5.25,11.5", "M75,11c0.25,1.75-0.12,2.75-0.75,4.25c-1.29,3.1-4.25,7.38-6.5,9.75", "M21.25,33.75c-0.12,4.75-2,12.5-3.75,16.25", "M23.5,36.5c17-1.62,42.38-5.5,60-5.75c9.5-0.13,4.12,5.12,0,9", "M37.25,46.5c1,0.25,3.75,0.25,5.5-0.25s18.25-4,20-4s2.75,0.75,1,2.25S54.5,53.5,53,54.75", "M50.75,55.75c4,8.75,7.18,24.67,1.75,38c-2.75,6.75-7.75,1.25-9.75-2", "M15.75,67.75c1.75,1,4.64,1.36,7.5,1c15.88-2,44.43-6.25,61.37-5.5c2.5,0.11,4.72,0.25,6.39,1"]},
    {"glyph": "名", "level": 5, "strokes": 6, "meanings": ["name", "fame"], "on": ["メイ", "ミョウ"], "kun": ["な"], "kind": "compound", "parts": [{"glyph": "夕", "meaning": "evening"}, {"glyph": "口", "meaning": "mouth"}], "mnemonic": "Evening (夕) + mouth (口): in the dark you call out your name so people know who you are.", "words": [{"word": "名前", "reading": "なまえ", "meaning": "name"}, {"word": "有名", "reading": "ゆうめい", "meaning": "famous"}, {"word": "名刺", "reading": "めいし", "meaning": "business card"}], "sentence": "お{名前|なまえ}は{何|なん}ですか。", "translation": "What's your name?", "usage": "Family names come first in Japanese: in 山田太郎, Yamada is the family name. Business cards (名刺) are offered and received with both hands.", "strokePaths": ["M54.2,12.64c0.3,1.61-0.07,2.99-0.69,4.24c-3.49,7.13-13.28,19.29-25.96,27.54", "M53.25,24.16c0.88,0.47,1.95,0.5,3.28,0.37c4.37-0.43,11.99-2.47,17.81-4.1c4.18-1.17,5.46,1.02,4.41,3.51C72.25,39.38,43.88,69.62,16,77.5", "M43.62,40.88c3.62,2,8,6,9.68,9.58", "M42,67.81c0.91,0.91,1.62,2.19,1.83,3.33c0.5,2.82,2.15,14.38,3.05,20.86c0.3,2.12,0.52,3.7,0.59,4.25", "M44.53,69.52c10.82-1.38,32.39-4.4,38.01-4.53c2.76-0.06,4.08,1.63,3.25,4.64c-1.13,4.06-3.52,14.04-4.64,20.36", "M47.99,93.99c7.26-0.61,19.65-1.61,29.54-2.37c2.19-0.17,4.24-0.28,6.04-0.31"]},
    {"glyph": "友", "level": 5, "strokes": 4, "meanings": ["friend"], "on": ["ユウ"], "kun": ["とも"], "kind": "compound", "parts": [{"glyph": "ナ", "meaning": "hand"}, {"glyph": "又", "meaning": "hand"}], "mnemonic": "Two hands (ナ and 又) reaching for each other — friends.", "words": [{"word": "友だち", "reading": "ともだち", "meaning": "friend"}, {"word": "友人", "reading": "ゆうじん", "meaning": "friend (formal)"}, {"word": "親友", "reading": "しんゆう", "meaning": "best friend"}], "sentence": "{友|とも}だちと{映画|えいが}を{見|み}ました。", "translation": "I watched a film with a friend.", "usage": "友だち is everyday; 友人 sounds formal and appears in writing and speeches. Same meaning, different register.", "strokePaths": ["M17.88,37.23c2.13,0.54,5.78,0.58,7.89,0.29c17.48-2.39,35.98-4.39,54.65-5.48c3.54-0.21,5.68,0.01,7.46,0.28", "M48.22,14.14c0.53,2.11,0.53,4.3,0.31,6.73C47,38,33,72.5,15.5,85.25", "M42.66,54.86c1.09,0.27,2.51,0.28,3.59,0.14c6.88-0.88,16.62-3.25,22.43-4.88c3.45-0.97,4.6,1.45,3.11,4.55C66.5,65.62,48.12,87.75,24,96.5", "M41.25,63.5c5.15,0.45,27.5,18.62,40.93,26.36c3.2,1.84,6.65,3.76,10.32,4.39"]},
    {"glyph": "上", "level": 5, "strokes": 3, "meanings": ["up", "above"], "on": ["ジョウ"], "kun": ["うえ", "あ.げる", "あ.がる", "のぼ.る"], "kind": "indicative", "parts": [], "mnemonic": "A line rising up from the ground line.", "words": [{"word": "上", "reading": "うえ", "meaning": "above; top"}, {"word": "上手", "reading": "じょうず", "meaning": "skilful"}, {"word": "上がる", "reading": "あがる", "meaning": "to go up"}], "sentence": "{机|つくえ}の{上|うえ}に{本|ほん}があります。", "translation": "There's a book on the desk.", "usage": "Learners hear 日本語が上手ですね a lot. The modest reply is いいえ、まだまだです ('no, I still have a long way to go').", "strokePaths": ["M52.31,15.88c1.15,1.15,2.01,3.12,2.01,5.12c0,0.82-0.22,63.62-0.25,64.63", "M58,44.75c7-0.62,14.25-2.5,17.75-3c1.38-0.2,3.5-0.38,4.75,0", "M13.38,88.28c3.6,1.15,7.45,0.62,11.13,0.34c16.23-1.23,41.16-2.66,60.24-2.92c3.65-0.05,7.47-0.32,11,0.82"]},
    {"glyph": "下", "level": 5, "strokes": 3, "meanings": ["down", "below"], "on": ["カ", "ゲ"], "kun": ["した", "さ.げる", "くだ.さる", "お.りる"], "kind": "indicative", "parts": [], "mnemonic": "A line hanging down from the ceiling line.", "words": [{"word": "下", "reading": "した", "meaning": "below; under"}, {"word": "地下鉄", "reading": "ちかてつ", "meaning": "subway"}, {"word": "下手", "reading": "へた", "meaning": "unskilful"}], "sentence": "{椅子|いす}の{下|した}に{猫|ねこ}がいます。", "translation": "There's a cat under the chair.", "usage": "On railways, 上り trains run toward Tokyo or the main city, and 下り trains run away from it.", "strokePaths": ["M13.25,22.5c0.94,0.23,5.18,0.96,7.74,0.75c17.87-1.5,46.54-4.75,66.38-4.75c2.92,0,6.42,0.75,7.88,1.25", "M52.97,23.25c0.93,1.07,1.56,2.75,1.56,5.3c0,8.65-0.2,39.42-0.27,57.2c-0.02,3.86-0.02,5.89-0.02,8.25", "M67.83,37.17C72.75,39.5,79.88,47.62,82,52.12"]},
    {"glyph": "中", "level": 5, "strokes": 4, "meanings": ["middle", "inside"], "on": ["チュウ"], "kun": ["なか"], "kind": "indicative", "parts": [{"glyph": "口", "meaning": "box"}], "mnemonic": "A box (口) pierced straight through the middle.", "words": [{"word": "中", "reading": "なか", "meaning": "inside; middle"}, {"word": "中国", "reading": "ちゅうごく", "meaning": "China"}, {"word": "一日中", "reading": "いちにちじゅう", "meaning": "all day long"}], "sentence": "かばんの{中|なか}に{何|なに}がありますか。", "translation": "What's in the bag?", "usage": "Shop signs: 営業中 means 'open', 準備中 means 'getting ready' (closed). Here 中 means 'in the middle of'.", "strokePaths": ["M19.89,36.87c1,1,1.74,2.25,2.01,3.65c1.13,5.71,2.58,13.06,4.17,22.97c0.27,1.68,0.55,4.43,0.83,6.26", "M23.33,39.51C37.12,37.62,70.88,34,84,33.24c4.38-0.25,6,1.14,5.12,4.42c-1.53,5.7-5.61,20.18-6.12,22.09", "M27.74,64.84C40.12,63.62,61.86,62.2,79,60.77c2.36-0.2,5.75-0.27,7.25-0.27", "M52.5,11.5c1.44,1.44,2.25,3.5,2.25,5.06c0,0.9,0.06,56.6-0.15,76.69c-0.03,3.3-0.07,5.6-0.1,6.5"]},
    {"glyph": "大", "level": 5, "strokes": 3, "meanings": ["big", "large"], "on": ["ダイ", "タイ"], "kun": ["おお.きい"], "kind": "pictograph", "parts": [], "mnemonic": "A person stretching their arms wide: 'it was THIS big!'", "words": [{"word": "大きい", "reading": "おおきい", "meaning": "big"}, {"word": "大学", "reading": "だいがく", "meaning": "university"}, {"word": "大人", "reading": "おとな", "meaning": "adult"}], "sentence": "{大|おお}きい{家|いえ}ですね。", "translation": "What a big house.", "usage": "Menus often offer 大盛り (おおもり), a large serving, next to the regular size.", "strokePaths": ["M19.38,48.25c1.49,0.51,5.03,0.89,7.6,0.49C41.12,46.5,63,43,77.19,42.44c2.7-0.11,4.87-0.06,7.31,0.33", "M49.5,18c0.88,2.12,1.03,4.16,0.99,6.32C50,57,37.75,81.12,18,91.75", "M49.5,46c9,10.5,28.5,36.25,37.49,43.28c3.06,2.39,5.62,3.75,7.01,3.97"]},
    {"glyph": "小", "level": 5, "strokes": 3, "meanings": ["small", "little"], "on": ["ショウ"], "kun": ["ちい.さい", "こ-", "お-"], "parts": [], "mnemonic": "One tiny stroke in the middle with two little drops beside it.", "words": [{"word": "小さい", "reading": "ちいさい", "meaning": "small"}, {"word": "小学校", "reading": "しょうがっこう", "meaning": "elementary school"}, {"word": "小川", "reading": "おがわ", "meaning": "stream; brook"}], "sentence": "{小|ちい}さい{犬|いぬ}が{好|す}きです。", "translation": "I like small dogs.", "usage": "As a prefix, 小 can mean small or slight: 小雨 (こさめ) is a light drizzle.", "strokePaths": ["M54.71,18.37c1.4,1.4,2.26,3.13,2.26,5.77c0,14.56-0.26,54.91-0.26,59.87c0,11.25-7.21,1.5-8.71,0.25", "M31.95,47.68c0.17,0.82,0.1,1.72-0.34,2.9C29.5,56.38,24.38,66.25,16.75,73", "M80.96,47.12C86.62,52,95.25,64.62,97,72"]},
    {"glyph": "右", "level": 5, "strokes": 5, "meanings": ["right"], "on": ["ウ", "ユウ"], "kun": ["みぎ"], "parts": [{"glyph": "ナ", "meaning": "hand"}, {"glyph": "口", "meaning": "mouth"}], "mnemonic": "A hand (ナ) bringing food to the mouth (口) — most people eat with their right hand.", "words": [{"word": "右", "reading": "みぎ", "meaning": "right"}, {"word": "右手", "reading": "みぎて", "meaning": "right hand"}, {"word": "右側", "reading": "みぎがわ", "meaning": "right side"}], "sentence": "{次|つぎ}の{角|かど}を{右|みぎ}に{曲|ま}がってください。", "translation": "Please turn right at the next corner.", "usage": "In Tokyo, people stand on the left of escalators; in Osaka, on the right.", "strokePaths": ["M53.5,21.5c0.62,1.12,0.69,2.23,0.25,4C49.62,42,39.5,61,25.25,74.25", "M13,42.15c1.9,0.56,5.9,0.52,7.79,0.34c23.41-2.24,49.76-5.74,67.67-6.3c3.24-0.1,6.45,0.31,9.17,0.81", "M41.75,66.5c0.75,0.75,1.35,1.93,1.54,2.95c0.94,5,2.38,16.66,3.07,22.76c0.24,2.15,0.39,2.8,0.39,3.54", "M43.25,68c5.25-0.5,29.75-3.25,37-3.75c1.75-0.12,3.24,1.52,3,2.75c-1,5.12-3.38,18-4.5,23.25", "M47,93.25c5.79-0.2,19.51-1.58,28.25-2.23c2.21-0.17,4.18-0.27,5.75-0.27"]},
    {"glyph": "左", "level": 5, "strokes": 5, "meanings": ["left"], "on": ["サ"], "kun": ["ひだり"], "parts": [{"glyph": "ナ", "meaning": "hand"}, {"glyph": "工", "meaning": "tool"}], "mnemonic": "A hand (ナ) steadying a tool (工) — the left hand holds while the right one works.", "words": [{"word": "左", "reading": "ひだり", "meaning": "left"}, {"word": "左手", "reading": "ひだりて", "meaning": "left hand"}, {"word": "左側", "reading": "ひだりがわ", "meaning": "left side"}], "sentence": "{左|ひだり}に{銀行|ぎんこう}があります。", "translation": "There's a bank on the left.", "usage": "Cars drive on the left in Japan, so look right first when you cross the road.", "strokePaths": ["M20.75,40.17c2.95,0.49,5.68,0.29,8.64-0.05c14.5-1.68,29.75-4.47,47.22-5.96c2.83-0.24,5.87-0.58,8.64,0.26", "M55.48,12.5c0.27,1.57,0.21,4.18-0.29,5.93C46.59,48.64,32.07,74.14,11.25,91", "M43.25,64.59c1.25,0.29,2.38,0.29,3.86,0.17c4.86-0.37,17.91-2.17,26.92-3.77c1.88-0.33,3.97-0.5,5.97-0.11", "M58.54,66.75c1.04,1.04,1.91,2.62,1.91,4.03c0,6.84,0.04,13.22,0.04,18.72", "M28.5,92.25c2.76,0.84,5.92,0.51,8.75,0.34c14.54-0.9,32.08-2.65,48.13-3.26c3.25-0.12,6.38-0.17,9.49,0.93"]},
    {"glyph": "山", "level": 5, "strokes": 3, "meanings": ["mountain"], "on": ["サン"], "kun": ["やま"], "kind": "pictograph", "parts": [], "mnemonic": "Three peaks, the middle one the tallest.", "words": [{"word": "山", "reading": "やま", "meaning": "mountain"}, {"word": "富士山", "reading": "ふじさん", "meaning": "Mt. Fuji"}, {"word": "山田", "reading": "やまだ", "meaning": "Yamada (surname)"}], "sentence": "{富士山|ふじさん}に{登|のぼ}りたいです。", "translation": "I want to climb Mt. Fuji.", "usage": "Mountain names use the on'yomi: 富士山 is ふじさん, never 'Fuji-yama'.", "strokePaths": ["M52.49,15.5c1.38,1.38,2.26,3.5,2.26,5.75c0,0.75-0.22,58.3-0.25,59.25", "M21.49,54.5c0.88,0.88,1.39,2.25,1.26,3.75c-0.58,6.99-1,16-2.5,23c-0.7,3.26,0.11,4,2,3.75c17-2.25,47.12-5.12,65.5-6", "M89.24,49c0.94,0.94,1.64,2.38,1.51,4.25c-0.25,3.68-1.83,20.3-2.55,28.77c-0.22,2.64-0.39,4.51-0.45,4.98"]},
    {"glyph": "川", "level": 5, "strokes": 3, "meanings": ["river"], "on": ["セン"], "kun": ["かわ"], "kind": "pictograph", "parts": [], "mnemonic": "Three streams of water flowing down side by side.", "words": [{"word": "川", "reading": "かわ", "meaning": "river"}, {"word": "小川", "reading": "おがわ", "meaning": "stream; brook"}, {"word": "川口", "reading": "かわぐち", "meaning": "river mouth; Kawaguchi"}], "sentence": "{川|かわ}で{泳|およ}ぎました。", "translation": "I swam in the river.", "usage": "After another word, かわ often softens to がわ: 小川 おがわ, 品川 しながわ.", "strokePaths": ["M27.22,25.68c0.91,1.57,1.18,3.45,1.19,5.37C28.5,43.5,28.5,69,17.39,84.15", "M53.75,23.63c0.94,0.94,1.41,2.37,1.41,3.9c0,0.58-0.01,28.48-0.08,41.71c-0.02,3.31-0.04,5.74-0.06,6.63", "M85.56,15.63c1.09,1.09,1.76,2.62,1.76,4.25c0,0.74,0.23,46.86,0.09,66.12c-0.03,4.31-0.06,7.61-0.09,8.63"]},
    {"glyph": "天", "level": 5, "strokes": 4, "meanings": ["heaven", "sky"], "on": ["テン"], "kun": ["あめ", "あま"], "parts": [{"glyph": "一", "meaning": "line above"}, {"glyph": "大", "meaning": "big person"}], "mnemonic": "A line (一) above a big person (大): what's above your head is the sky.", "words": [{"word": "天気", "reading": "てんき", "meaning": "weather"}, {"word": "天国", "reading": "てんごく", "meaning": "heaven; paradise"}, {"word": "天ぷら", "reading": "てんぷら", "meaning": "tempura"}], "sentence": "{明日|あした}の{天気|てんき}はどうですか。", "translation": "What's the weather like tomorrow?", "usage": "天気予報 (てんきよほう), the weather forecast, is a fixture of morning TV.", "strokePaths": ["M21.63,24.83c1.81,0.46,5.14,0.4,6.94,0.21c14.55-1.53,35.18-4.16,50.1-5.25c3.01-0.22,4.83,0.22,6.34,0.45", "M25.31,51.64c2.09,0.31,3.47,0.4,5.94,0.11c10.62-1.25,35.88-4.38,45.96-4.93c1.74-0.1,3.62,0.03,5.99,0.45", "M50.32,26c0.68,1,1.3,3.43,1.29,5.37c-0.24,30.51-14.86,50.88-33.86,60.25", "M50.1,51.39C58.71,60,75.07,78.48,86.59,87.05c2.33,1.73,4.41,3.08,7.91,4.2"]},
    {"glyph": "気", "level": 5, "strokes": 6, "meanings": ["spirit", "air", "mood"], "on": ["キ", "ケ"], "kun": [], "parts": [{"glyph": "气", "meaning": "steam"}, {"glyph": "メ", "meaning": "cross"}], "mnemonic": "Steam (气) rising with a swirl (メ) inside: energy, spirit, the air around you.", "words": [{"word": "天気", "reading": "てんき", "meaning": "weather"}, {"word": "元気", "reading": "げんき", "meaning": "healthy; energetic"}, {"word": "気持ち", "reading": "きもち", "meaning": "feeling"}], "sentence": "お{元気|げんき}ですか。", "translation": "How have you been?", "usage": "お元気ですか is for someone you haven't seen in a while — it isn't a daily 'how are you'.", "strokePaths": ["M37.75,9.25c0.25,1.62-0.25,2.75-1,4.25C35.63,15.74,28,25.25,24,29", "M36.5,21.25c1.33-0.03,3.29-0.05,4.8-0.32c9.2-1.68,18.17-3.46,26.98-5.27c1.63-0.33,3.71-0.64,5.21-0.91", "M31.25,32.75c1.5,0.38,3.3,0.26,4.96,0.08c7.67-0.83,19.54-2.58,29.14-4.39c1.94-0.37,3.64-0.41,4.91-0.45", "M18.5,47c1.88,0.75,4,0.88,6.25,0.5c15.08-2.51,35-5.62,48.25-8c4.73-0.85,5.6,0.47,4.5,6.25c-4,21,0.71,40.32,11.5,50c7.25,6.5,6.5,0.75,6-5.25", "M57,51.75c0.12,1.62-0.17,3.03-1,4.75C49.5,70,40.25,82.75,25.75,93.25", "M30,63.75C41.5,68,54.5,78,62.25,90.5"]},
    {"glyph": "雨", "level": 5, "strokes": 8, "meanings": ["rain"], "on": ["ウ"], "kun": ["あめ", "あま-"], "kind": "pictograph", "parts": [], "mnemonic": "Four raindrops falling from a cloud that hangs under the sky line.", "words": [{"word": "雨", "reading": "あめ", "meaning": "rain"}, {"word": "大雨", "reading": "おおあめ", "meaning": "heavy rain"}, {"word": "雨水", "reading": "あまみず", "meaning": "rainwater"}], "sentence": "{雨|あめ}が{降|ふ}っています。", "translation": "It's raining.", "usage": "梅雨 (つゆ), the rainy season, soaks most of Japan in June and July.", "strokePaths": ["M25.75,22.37c1.87,0.4,4.47,0.62,6.32,0.4c11.68-1.39,28.28-3.77,41.25-4.64c2.49-0.17,4.37-0.12,7.18,0.28", "M15.5,41.25c1.25,1.5,1.66,3.26,1.89,5.19c1.24,10.69,2.19,26.61,2.66,36.31c0.13,2.7,0.2,5,0.2,6", "M18.25,44.25c1.42-0.09,62.76-5.33,69.5-6c2.5-0.25,4.61,1,4.5,3.75c-0.5,12.75-1.77,28.11-6,44.75c-1.88,7.38-5.38,1.88-8.5-1.25", "M52.25,23.5C53.31,24.56,54,26.25,54,28c0,0.82-0.25,37.8-0.43,53c-0.04,3.43-0.07,5.74-0.07,6.25", "M31,53.5c4.21,1.24,8.95,3.94,11.25,6", "M30.5,68.75c3.8,1.26,9.68,5.89,11.75,8", "M66.88,48.88c4.98,1.99,10.63,5.97,12.62,7.62", "M67.25,66.5c2.75,1,9,5.5,11,7.75"]},
    {"glyph": "本", "level": 5, "strokes": 5, "meanings": ["book", "origin", "main"], "on": ["ホン"], "kun": ["もと"], "kind": "indicative", "parts": [{"glyph": "木", "meaning": "tree"}, {"glyph": "一", "meaning": "line at the root"}], "mnemonic": "A tree (木) with a line marking its root: the origin — and books are the root of knowledge.", "words": [{"word": "本", "reading": "ほん", "meaning": "book"}, {"word": "日本", "reading": "にほん/にっぽん", "meaning": "Japan"}, {"word": "三本", "reading": "さんぼん", "meaning": "three (long, thin things)"}], "sentence": "{毎晩|まいばん}、{本|ほん}を{読|よ}みます。", "translation": "I read every night.", "usage": "本 also counts long, thin things — pens, bottles, trains: 一本 いっぽん, 二本 にほん, 三本 さんぼん.", "strokePaths": ["M20.5,33.5c1.93,0.62,4.91,1.07,8.1,0.75C42.43,32.88,66,30.75,79.64,30c3.2-0.18,7.22,0.25,9.23,0.5", "M52.1,11.12c1.25,1.25,2.05,3.23,2.05,4.99c0,0.84,0,57.16-0.02,76.76c-0.01,3.96-0.01,6.42-0.02,6.62", "M51.75,33.5c0,1-0.41,2.22-1.29,3.88C43.62,50.25,30.12,65.5,13.25,75.5", "M54.75,35.5c4.92,5.74,23.48,23.33,32.85,31.27c2.58,2.18,5.16,4.41,8.52,5.23", "M33.88,73.92c1.5,0.46,2.74,0.75,5.3,0.59c9.95-0.63,21.2-2.13,27.96-2.95c1.93-0.23,3.62-0.31,6-0.02"]},
    {"glyph": "休", "level": 5, "strokes": 6, "meanings": ["rest", "day off"], "on": ["キュウ"], "kun": ["やす.む"], "kind": "compound", "parts": [{"glyph": "亻", "meaning": "person"}, {"glyph": "木", "meaning": "tree"}], "mnemonic": "A person (亻) leaning against a tree (木): taking a rest.", "words": [{"word": "休む", "reading": "やすむ", "meaning": "to rest; to take time off"}, {"word": "休み", "reading": "やすみ", "meaning": "holiday; break"}, {"word": "夏休み", "reading": "なつやすみ", "meaning": "summer vacation"}], "sentence": "{少|すこ}し{休|やす}みましょう。", "translation": "Let's take a short break.", "usage": "Shop signs: 定休日 is the regular closing day; 本日休業 means 'closed today'.", "strokePaths": ["M35,16.5c0.25,1.75,0.25,4.25-0.88,6.8C28.91,35.01,22.37,46.02,10.5,60.29", "M26.28,42.5c0.72,1.25,1.26,3.48,1.26,4.75c0,12.75-0.07,29.88-0.26,42.25c-0.02,1.54-0.04,2.97-0.04,4.25", "M37.65,38.83c2.45,0.97,5.18,0.75,7.73,0.54c11.76-0.97,24.94-3.35,37.49-4.01c2.65-0.14,5.39-0.22,7.99,0.39", "M61.43,14c0.82,0.75,1.87,2.12,1.87,3.7c0,8.8,0.05,53.72-0.12,72.05c-0.03,2.88-0.06,4.91-0.08,5.75", "M62.43,38.32c0,2.18-1.1,4.31-1.9,6.04C54.57,57.4,44.96,71.84,35,78.75", "M64.12,38.08c4.45,8.37,16.21,25.33,24.99,33.19c1.96,1.76,4.35,4.18,6.9,5"]},
    {"glyph": "見", "level": 5, "strokes": 7, "meanings": ["see", "look"], "on": ["ケン"], "kun": ["み.る", "み.える", "み.せる"], "kind": "compound", "parts": [{"glyph": "目", "meaning": "eye"}, {"glyph": "儿", "meaning": "legs"}], "mnemonic": "An eye (目) on legs (儿), walking around to see everything.", "words": [{"word": "見る", "reading": "みる", "meaning": "to see; to watch"}, {"word": "見せる", "reading": "みせる", "meaning": "to show"}, {"word": "花見", "reading": "はなみ", "meaning": "cherry-blossom viewing"}], "sentence": "{窓|まど}から{海|うみ}が{見|み}えます。", "translation": "You can see the sea from the window.", "usage": "In shops, 見せてください ('please show me') is how you ask to look at an item.", "strokePaths": ["M32.5,15.46c0.96,0.96,1.18,2.1,1.18,3.52c0,1.12,0.07,27.43-0.02,39.27c-0.02,3.12-0.02,5.21,0.02,5.5", "M34.65,17.15c9.23-1.27,22.23-2.65,31.1-3.65c2.99-0.34,4.26,1.01,4.26,3.55c0,2.5-0.1,28.08-0.14,38.96c-0.01,2.91-0.02,4.75-0.02,4.79", "M34.84,31.1c7.28-0.6,25.03-2.98,33.9-3.38", "M34.86,44.63C43.38,44,59,42.12,68.6,41.51", "M34.71,59.66C44.5,59,58.38,57.5,68.45,57.03", "M41.99,66.75c0.26,1.5,0.01,2.99-0.41,4.04c-2.7,6.83-13.83,20.83-28.41,27.87", "M54.49,61.37c1.07,1.07,1.33,2.59,1.38,4.43c0.2,8.19,0.04,6.2,0.04,18.2c0,10.12,1.23,11.53,18.54,11.53c18.81,0,19.81-1.53,19.81-10.12"]},
    {"glyph": "行", "level": 5, "strokes": 6, "meanings": ["go", "conduct"], "on": ["コウ", "ギョウ"], "kun": ["い.く", "ゆ.く", "おこな.う"], "kind": "pictograph", "parts": [{"glyph": "彳", "meaning": "step"}], "mnemonic": "A crossroads seen from above: which way will you go?", "words": [{"word": "行く", "reading": "いく", "meaning": "to go"}, {"word": "銀行", "reading": "ぎんこう", "meaning": "bank"}, {"word": "旅行", "reading": "りょこう", "meaning": "trip; travel"}], "sentence": "{明日|あした}、{銀行|ぎんこう}に{行|い}きます。", "translation": "I'm going to the bank tomorrow.", "usage": "On train displays, 東京行 means 'bound for Tokyo'.", "strokePaths": ["M32.49,12c-0.12,1-0.45,1.9-1.1,2.62C28.29,18.06,22.2,22.6,12.5,28", "M36.5,31.75c0.07,0.73,0.08,2.28-0.39,3.18C32.12,42.5,23.83,52.5,11,62.75", "M25.57,51.75c0.9,0.9,1.23,2.25,1.23,3.26c0,0.72,0.04,24.47-0.07,35.49c-0.02,2.19-0.04,3.87-0.07,4.75", "M50.5,18.45c1.44,0.35,3.81,0.52,5.23,0.35c7.14-0.8,16.01-2.43,24.49-3.06c2.38-0.18,3.83-0.06,5.02,0.11", "M43.13,41.42c1.5,0.38,4.27,0.58,5.76,0.38c12.86-1.67,28.86-4.05,41.85-5.38c2.49-0.26,4.01,0.18,5.26,0.37", "M71.52,41.33c1.26,1.26,1.76,2.79,1.76,5.27c0,14.56-0.26,38.66-0.26,43.62c0,8.03-7.21-0.5-8.71-1.75"]},
    {"glyph": "来", "level": 5, "strokes": 7, "meanings": ["come", "next"], "on": ["ライ"], "kun": ["く.る", "きた.る"], "kind": "borrowed", "parts": [{"glyph": "木", "meaning": "tree"}], "mnemonic": "A tree (木) with a crossbar: once a drawing of wheat, a crop that came from far away.", "words": [{"word": "来る", "reading": "くる", "meaning": "to come"}, {"word": "来年", "reading": "らいねん", "meaning": "next year"}, {"word": "来週", "reading": "らいしゅう", "meaning": "next week"}], "sentence": "{友|とも}だちが{家|いえ}に{来|き}ました。", "translation": "A friend came over to my place.", "usage": "来る is irregular: 来ます (きます), 来ない (こない), 来て (きて).", "strokePaths": ["M25.54,28.33c1.61,0.39,4.58,0.53,6.19,0.39c16.32-1.46,27.01-3.46,43.69-3.67c2.69-0.03,4.31,0.18,5.65,0.38", "M30.12,37.62c2.85,2.07,7.16,7.91,7.88,11.12", "M74.52,33c0.08,0.98-0.11,1.9-0.58,2.77c-1.33,3.04-4.7,7.77-9.06,10.86", "M16.62,57c2.28,0.5,4.9,0.74,8.42,0.5c14.81-1,39.08-3.5,58.03-4.25c3.54-0.14,6.33,0.25,8.55,0.5", "M51.67,10.75c1.33,1,2.18,2.75,2.18,4.5c0,0.9,0.06,58.96-0.17,78c-0.03,2.77-0.07,4.71-0.1,5.5", "M49.75,56.5c0,1.5-0.44,2.48-0.82,3.11C42.37,70.49,29,83.75,15.75,90.5", "M55,56.25c4.38,3.88,19.75,19,29.73,26.28c2.82,2.06,6.52,4.5,10.02,5.22"]},
    {"glyph": "食", "level": 5, "strokes": 9, "meanings": ["eat", "food"], "on": ["ショク"], "kun": ["た.べる", "く.う"], "parts": [{"glyph": "人", "meaning": "lid"}, {"glyph": "良", "meaning": "good"}], "mnemonic": "A lid (人) over something good (良): a covered dish of good food.", "words": [{"word": "食べる", "reading": "たべる", "meaning": "to eat"}, {"word": "食べ物", "reading": "たべもの", "meaning": "food"}, {"word": "食堂", "reading": "しょくどう", "meaning": "cafeteria; dining hall"}], "sentence": "{朝|あさ}ご{飯|はん}を{食|た}べましたか。", "translation": "Did you have breakfast?", "usage": "Say いただきます before eating and ごちそうさまでした afterwards — both are expected at the table.", "strokePaths": ["M52.75,10.5c0.11,0.98-0.19,2.67-0.97,3.93C45,25.34,31.75,41.19,14,51.5", "M52.75,16.25c5.09,4.8,25.71,19.61,33.7,24.9c2.68,1.78,5.37,2.79,8.55,3.35", "M52.25,29.25c1,1,1.5,2.25,1.5,3.5c0,2,0,3,0,5.5", "M38,40c0.83,0.47,2.19,1,3.86,0.83c9.39-0.96,21.95-2.76,23.25-2.84c1.67-0.1,3.14,0.88,3.11,2.53C68.2,41.8,67,53.25,66.34,62.4c-0.07,0.94-0.13,1.36-0.13,1.99", "M40.83,51.73C47.25,51.25,59.5,50,66,49.75", "M40.69,63.9c7.04-0.52,16.55-1.62,24.6-2.04", "M38.25,40.25c1.12,1.12,1.5,2.62,1.5,4c0,9.12,0,43.62,0,47.25c0,4,1,4.88,4.12,2.88c2.93-1.87,6.75-5.25,10.88-8.38", "M74,64c0.25,1.25,0.09,2.57-0.75,3.5c-3.5,3.88-4.5,4.88-7.25,7.5", "M51.5,71C55.75,71,77,90,81,92.75c2.49,1.71,4.62,2.62,7.5,3.5"]},
    {"glyph": "話", "level": 5, "strokes": 13, "meanings": ["talk", "story"], "on": ["ワ"], "kun": ["はな.す", "はなし"], "parts": [{"glyph": "言", "meaning": "words"}, {"glyph": "舌", "meaning": "tongue"}], "mnemonic": "Words (言) + tongue (舌): talking.", "words": [{"word": "話す", "reading": "はなす", "meaning": "to speak; to talk"}, {"word": "電話", "reading": "でんわ", "meaning": "telephone"}, {"word": "話", "reading": "はなし", "meaning": "talk; story"}], "sentence": "{母|はは}と{電話|でんわ}で{話|はな}しました。", "translation": "I talked with my mother on the phone.", "usage": "Casual calls open with もしもし. In business calls you give your company and name first.", "strokePaths": ["M24.99,14c2.36,1.5,6.1,6.17,6.7,8.5", "M11.37,32.83c1.41,0.42,3.07,0.29,4.51,0.17c8.29-0.7,16.95-1.9,23.59-2.81c1.28-0.17,3.22,0.11,3.87,0.23", "M17.78,47.06c1.05,0.32,2.15,0.35,3.23,0.29c4.11-0.23,10.69-1.59,14.43-1.97c1.31-0.13,2.68-0.13,4.04-0.13", "M18.58,59.33c1.2,0.36,2.8,0.13,4.04,0.08c3.71-0.16,8.38-0.79,12.92-1.36c1.43-0.18,2.85-0.34,4.3-0.08", "M17.4,71.9c0.81,0.68,1.33,1.82,1.49,2.87c0.73,4.61,1.4,8.31,2.2,13.18c0.22,1.33,0.43,2.62,0.63,3.8", "M19.64,73.54c6.67-1.14,13.31-2.75,19.46-3.66c1.85-0.27,2.96,1.26,2.7,2.51c-0.89,4.19-2.46,8.16-4.05,14.07", "M22.49,89.55c4.76-0.55,8.86-1.17,14.02-1.72c0.93-0.1,1.91,0.04,2.97-0.09", "M81.75,13.75c-0.12,1.25-0.79,2.39-1.66,3.06c-4.84,3.69-15.34,9.94-29.34,14.94", "M45.39,45.8c1.55,0.34,4.36,0.62,6.73,0.34C62.8,44.9,76.37,43.07,91,42.23c2.28-0.13,4.49-0.01,6.75,0.29", "M68.87,27.19c1.4,1.4,1.85,3.06,1.85,4.88c0,1.44-0.21,28.18-0.21,35.16", "M52.07,67.83c0.93,1.17,1.22,1.76,1.35,2.34c1.38,6.2,2.13,12.33,3.08,20.33c0.13,1.14,0.27,2.31,0.42,3.53", "M54.62,69.29c12.9-1.37,25.41-2.73,32.68-3.31c2.94-0.24,3.79,2.4,3.37,3.8c-1.47,4.87-3.03,11.64-5.04,18.35", "M56.64,91.74c7.5-0.57,16.99-1.13,27.14-1.93c1.37-0.11,2.75-0.22,4.13-0.34"]},
    {"glyph": "語", "level": 5, "strokes": 14, "meanings": ["language", "word"], "on": ["ゴ"], "kun": ["かた.る"], "kind": "phonetic", "phonetic": "吾 (ゴ) gives the sound ゴ", "parts": [{"glyph": "言", "meaning": "words"}, {"glyph": "吾", "meaning": "I, me"}], "mnemonic": "Words (言) + I (吾): the words I speak — my language.", "words": [{"word": "日本語", "reading": "にほんご", "meaning": "Japanese (language)"}, {"word": "英語", "reading": "えいご", "meaning": "English"}, {"word": "物語", "reading": "ものがたり", "meaning": "tale; story"}], "sentence": "{英語|えいご}と{日本語|にほんご}が{話|はな}せます。", "translation": "I can speak English and Japanese.", "usage": "Country + 語 gives its language: 中国語, 韓国語. English is 英語, from 英 for England.", "strokePaths": ["M26,15.25c2.82,1.41,7.29,5.8,8,8", "M12.37,32.97c1.25,0.28,2.88,0.66,4.36,0.53c7.02-0.59,17.78-1.75,25.95-3c1.52-0.23,3.57-0.38,5.16,0.03", "M18.73,45.76c0.38,0.18,2.71,0.2,3.1,0.18c3.97-0.21,9.79-1.19,14.46-2.31c1.67-0.4,2.71-0.38,3.86-0.08", "M18.73,58.89c0.89,0.23,1.89,0.36,3.35,0.15c3.89-0.54,10.71-1.51,14.85-2.29c0.7-0.13,1.82-0.26,2.61-0.1", "M17.14,71.9c0.63,0.62,1.12,1.65,1.23,2.57c0.63,5.03,1.51,10.28,2.23,15.59c0.14,1.03,0.27,2.02,0.41,2.93", "M19.37,73.6c5.67-0.94,15.47-2.73,20.36-3.48c1.49-0.22,2.39,1.05,2.18,2.08c-0.71,3.44-2.27,9.75-3.23,13.89", "M21.47,89.02c3.95-0.45,10.71-1.19,16.28-1.61c1.21-0.09,2.36-0.17,3.41-0.22", "M51.79,17.49c1.38,0.26,3.91,0.28,5.27,0.15C63.88,17,72.62,15.62,80,15.32c2.3-0.1,3.67,0.04,4.81,0.15", "M67.75,20.25c0.37,1.25,0.5,2.38,0.23,3.75c-0.75,3.78-6.03,23.83-7.96,31.58", "M52.18,36.96c1.82,0.66,4.17,0.95,5.84,0.66c8.48-1.5,16.13-3.06,22.74-4.1c2.49-0.39,4.05,1.27,3.71,2.93c-0.6,2.93-2.48,11.43-3.74,17.86", "M46.33,58.46c1.13,0.24,3.94,0.2,5.07,0.08c12.34-1.29,19.11-2.39,40.88-4.02c1.88-0.14,3.75-0.02,4.69,0.09", "M52.5,69.88c0.93,0.93,1.42,2.28,1.54,3.31c0.71,6.06,1.42,12.65,2.06,19.3c0.15,1.5,0.28,2.44,0.4,3.75", "M54.99,71.67c9.47-1.45,23.75-3.41,28.85-3.9c2.14-0.21,3.28,0.98,2.86,2.93c-0.84,3.88-3.08,12.57-4.39,17.58", "M57.2,91.49c5.94-0.55,14.67-1.24,23.54-1.76c1.3-0.08,2.63-0.13,3.97-0.2"]},
    {"glyph": "読", "level": 5, "strokes": 14, "meanings": ["read"], "on": ["ドク", "トク"], "kun": ["よ.む"], "kind": "phonetic", "parts": [{"glyph": "言", "meaning": "words"}, {"glyph": "売", "meaning": "sell"}], "mnemonic": "Words (言) + sell (売): a news-seller reading the headlines aloud.", "words": [{"word": "読む", "reading": "よむ", "meaning": "to read"}, {"word": "読書", "reading": "どくしょ", "meaning": "reading (books)"}, {"word": "読み方", "reading": "よみかた", "meaning": "way of reading"}], "sentence": "{新聞|しんぶん}を{読|よ}みますか。", "translation": "Do you read the newspaper?", "usage": "読み方 is the word to use when you ask how a kanji is read: この漢字の読み方は？", "strokePaths": ["M22.38,14.75c2.25,1.63,5.81,6.71,6.37,9.25", "M10.37,33.08c1.61,0.48,3.62,0.35,5.27,0.14c5.96-0.76,13.52-1.42,20.1-2.38c1.5-0.22,3.09-0.43,4.6-0.16", "M16.23,46.31c1.17,0.37,2.73,0.18,3.93-0.01c3.99-0.62,8.33-1.2,11.58-1.97c1.35-0.32,3.26-0.58,4.65-0.58", "M16.73,58.58c1.02,0.35,2.46,0.15,3.53,0.04c3.8-0.4,9.57-1.17,12.55-1.77c1.45-0.29,2.94-0.48,4.22-0.14", "M15.64,70.4c0.71,0.61,1.08,1.37,1.12,2.29c0.79,3.76,1.71,9.85,2.52,15.05c0.16,1.05,0.32,2.06,0.48,3", "M17.75,72.05c6.09-0.91,11.59-1.7,17.42-2.67c1.7-0.28,2.73,1.3,2.49,2.58c-0.85,4.46-1.61,6.91-2.88,12.78", "M20.47,88.3c4.06-0.46,7.76-1.19,12.79-1.92c0.92-0.13,1.88-0.26,2.9-0.39", "M46.37,26.71c2.31,0.59,4.67,0.42,7,0.15c9.97-1.14,21.82-2.23,29.77-3.06c2.36-0.25,4.38-0.21,6.71,0.14", "M65.76,13.25c1.06,1.06,1.59,2.08,1.59,3.25c0,8.5-0.07,17.03-0.19,20.46", "M52.53,38.58c2.22,0.42,4.15,0.3,5.98,0.08C64,38,71.21,37.1,78,36.47c1.61-0.15,3.63-0.29,5.23,0.04", "M46.14,48.1c-0.11,3.93-1.7,12-2.6,14.35", "M47,49.96c11.42-1.27,28-3.71,41.35-4.28c9.15-0.39,0.43,7.14-0.74,8.35", "M59.49,59.25c0.5,1.52,0.71,3.09,0.29,4.83c-2.76,11.61-6.54,22.94-15.26,30.61", "M71.64,56.26c1.11,1.24,1.65,2.67,1.69,4.37c0.11,4.62-0.13,16.99-0.13,24.62c0,9.5,0.8,10.52,11.3,10.52c11,0,11.38-1.02,11.38-7.31"]},
    {"glyph": "校", "level": 5, "strokes": 10, "meanings": ["school"], "on": ["コウ"], "kun": [], "kind": "phonetic", "phonetic": "交 (コウ) gives the sound コウ", "parts": [{"glyph": "木", "meaning": "tree"}, {"glyph": "交", "meaning": "mix"}], "mnemonic": "Tree (木) + mix (交): children mixing together under the trees of the schoolyard.", "words": [{"word": "学校", "reading": "がっこう", "meaning": "school"}, {"word": "高校", "reading": "こうこう", "meaning": "high school"}, {"word": "校長", "reading": "こうちょう", "meaning": "principal"}], "sentence": "{学校|がっこう}は{八時半|はちじはん}に{始|はじ}まります。", "translation": "School starts at half past eight.", "usage": "The Japanese school year begins in April, under the cherry blossoms.", "strokePaths": ["M11.53,40.68c1.1,0.32,2.6,0.45,4.53,0.32c5.4-0.35,16.57-3,23.14-4.04c1.25-0.2,2.3-0.18,3.07,0", "M28.99,17.25c1.07,1.07,1.76,3.25,1.76,5.25c0,0.77-0.03,48.09-0.18,65.25c-0.03,3.03-0.05,5.16-0.07,6", "M30.25,40.75c0,1.25-0.49,2.66-0.96,3.77C25.28,53.91,20.88,62.25,15,70", "M33.75,51.25c2.75,1.5,6,5.25,7.25,7.75", "M66.39,15.5c0.99,0.99,1.38,1.88,1.38,3.62c0,4.25-0.02,7.62-0.08,10.41", "M48.12,31.71c2.3,0.29,3.9,0.44,6.09,0.2c10.28-1.16,20.32-2.66,32.45-3.53c2.35-0.17,4.03-0.01,5.33,0.32", "M59.24,38.93c0.2,0.53,0.06,2.27-0.4,3.14C57,45.5,53.75,49.5,50,52.5", "M79.27,38.5c4.34,3.07,8.73,8.68,10.9,12.41", "M79.15,49.18c0.35,1.32,0.17,2.62-0.54,4.18C72.25,67.25,58.75,83.25,44,91.25", "M55.95,55.88c6.3,3.37,21.64,22.12,31.45,30.33c2.64,2.21,5.07,4.15,8.6,4.44"]},
    {"glyph": "車", "level": 5, "strokes": 7, "meanings": ["car", "vehicle"], "on": ["シャ"], "kun": ["くるま"], "kind": "pictograph", "parts": [], "mnemonic": "A cart seen from above: an axle through the middle with a wheel at each end.", "words": [{"word": "車", "reading": "くるま", "meaning": "car"}, {"word": "電車", "reading": "でんしゃ", "meaning": "train"}, {"word": "自転車", "reading": "じてんしゃ", "meaning": "bicycle"}], "sentence": "{車|くるま}で{会社|かいしゃ}に{行|い}きます。", "translation": "I drive to work.", "usage": "車 on its own means a car; trains are 電車, 'electric vehicles'.", "strokePaths": ["M26,26c2.85,0.69,6.1,0.14,8.98-0.1c11.09-0.93,25.8-2.64,38.89-3.51c2.68-0.18,5.22-0.16,7.88,0.23", "M27.5,37.92c0.81,0.5,1.83,2.39,1.98,3.05c0.85,3.73,1.83,11.31,2.95,18.54c0.32,2.09,0.41,3.2,0.75,5.24", "M30.36,39.49c14.52-1.61,36.14-4.11,47.63-4.5c3.46-0.12,4.17,1.57,4.03,3.08c-0.42,4.32-2.01,13.81-3.5,20.19c-0.21,0.89-0.51,1.87-0.76,3", "M32.5,51.25c13.75-1.5,34.25-3.75,47-4.25", "M34.25,63.25C46,61.62,65,59.75,77,59.25", "M16,77.86c3.62,0.89,7.38,0.77,10.63,0.39c18.51-2.14,39.85-4.55,57.12-5.45c3.05-0.16,6.5-0.05,9.5,0.63", "M52.5,11.51c1.36,1.36,2.06,2.78,2.14,6.02c0.03,1.07-0.07,48.79-0.19,70.7c-0.02,4.27-0.05,7.36-0.07,8.65"]},
    {"glyph": "電", "level": 5, "strokes": 13, "meanings": ["electricity"], "on": ["デン"], "kun": [], "parts": [{"glyph": "雨", "meaning": "rain"}], "mnemonic": "Under the rain clouds (雨), a lightning bolt with a hooked tail strikes: electricity.", "words": [{"word": "電車", "reading": "でんしゃ", "meaning": "train"}, {"word": "電話", "reading": "でんわ", "meaning": "telephone"}, {"word": "電気", "reading": "でんき", "meaning": "electricity; light"}], "sentence": "{電車|でんしゃ}が{来|き}ました。", "translation": "The train is here.", "usage": "電 means electricity in nearly every word — 'turn off the light' is 電気を消して.", "strokePaths": ["M34.66,16.19c2.31,0.7,4.78,0.25,7.11-0.04c6.03-0.75,16.15-1.97,23.49-2.76c2.19-0.23,4.03-0.14,6.05,0.1", "M19.51,29.11c-0.2,5.55-1.93,11.7-3.21,17.3", "M20.85,32.18C37.62,30.38,70,25.62,86.4,25.2c9.1-0.24,2.35,6.05-0.78,9.53", "M50.92,17.26c1.1,1.1,1.83,2.49,1.83,3.76c0,3.98-0.16,17.08-0.23,23.73c-0.02,2.1-0.04,3.56-0.04,3.89", "M32.75,36.46c3.42,0.53,8.09,2.12,9.96,3", "M31.25,45c3.16,0.57,8.05,2.68,9.77,3.64", "M65.5,33.47c3.66,0.79,7.81,2.37,9.28,3.03", "M65.54,41.89c2.82,0.77,6.67,3.06,8.21,4.34", "M25.86,55.87c0.89,1.04,1.07,1.52,1.21,2.88c0.47,4.62,2.55,21.84,2.55,22.22c0,0.43,0.19,1.93,0.37,2.79", "M28.04,57.11c10.79-1,41.49-4.23,43.85-4.37c4.11-0.24,5.36,1.76,4.73,4.82c-0.27,1.31-2.37,9.94-4.05,17.74c-0.2,0.95-0.69,2.39-0.69,3.04", "M29.46,68.34c7.42-0.97,36.17-3.47,44.14-3.8", "M31.02,80.34C42.25,79,59.5,77.75,71.25,76.75", "M48.42,57.62c1.08,1.13,1.45,2.8,1.45,4.78c0,4.85-0.1,12.75-0.1,18.85c0,12.75,1.48,14.5,20.5,14.5c19.23,0,20.18-2.75,20.18-10.82"]},
    {"glyph": "田", "level": 4, "strokes": 5, "meanings": ["rice field"], "on": ["デン"], "kun": ["た"], "kind": "pictograph", "parts": [], "mnemonic": "A rice field divided into four neat plots.", "words": [{"word": "田んぼ", "reading": "たんぼ", "meaning": "rice paddy"}, {"word": "田中", "reading": "たなか", "meaning": "Tanaka (surname)"}, {"word": "山田", "reading": "やまだ", "meaning": "Yamada (surname)"}], "sentence": "{田中|たなか}さんは{田|た}んぼで{働|はたら}いています。", "translation": "Tanaka-san works in the rice paddies.", "usage": "Rice paddies shaped many surnames: 田中 ('in the fields'), 山田 ('mountain field').", "strokePaths": ["M18.25,27.48c1.2,1.2,2.11,2.68,2.28,3.95C22,42.25,23.52,62.11,24.81,80c0.17,2.4,0.34,3.75,0.49,6", "M20.85,29.29c8.52-0.54,50.04-3.17,61.58-4.05c4.84-0.37,7.32,2.01,7.04,5.63c-0.69,8.8-2.83,30.69-3.99,46.64c-0.18,2.44-0.34,4.75-0.47,6.86", "M53.25,29c0.88,0.88,1.19,2.12,1.19,3.5c0,9.52,0.31,46.37,0.31,47.25", "M24,55.5c5.75-0.5,55.12-3.25,62.5-3.5", "M25.98,83.07c14.77-0.82,39.39-2.07,58.18-2.83"]},
    {"glyph": "春", "level": 4, "strokes": 9, "meanings": ["spring"], "on": ["シュン"], "kun": ["はる"], "parts": [{"glyph": "日", "meaning": "sun"}], "mnemonic": "Three tiers of new growth and a person stretching under the sun (日): spring.", "words": [{"word": "春", "reading": "はる", "meaning": "spring"}, {"word": "春休み", "reading": "はるやすみ", "meaning": "spring break"}, {"word": "青春", "reading": "せいしゅん", "meaning": "youth"}], "sentence": "{春|はる}になると、{桜|さくら}が{咲|さ}きます。", "translation": "When spring comes, the cherry blossoms bloom.", "usage": "The school and business year starts in April, so spring means fresh starts.", "strokePaths": ["M28.31,25.18c1.46,0.37,4.15,0.5,5.61,0.37c12.83-1.18,22.33-2.3,36.29-3.51c2.43-0.21,4.29-0.04,6.12,0.36", "M28.5,38.67c1.54,0.38,4.11,0.3,5.65,0.13c11.6-1.3,22.23-2.92,35.13-4.38c2.7-0.31,4.72-0.16,5.88,0.12", "M15.38,53.48c3.09,1.06,6.46,0.72,9.62,0.27c20.13-2.87,36.38-5.75,54.15-7.79c3.03-0.35,5.97-0.37,8.98,0.11", "M52.75,11.25c1,1.5,1.02,3.53,0.54,5.9C50.12,32.62,39.5,68,12.5,80.75", "M53.25,41.25c2.29,0.15,29.6,28.08,35.99,32.9c2.21,1.67,5.05,2.38,7.26,2.85", "M37.77,64.94c0.83,0.83,1.28,1.93,1.28,2.97c0,0.87-0.18,22.16-0.24,29.84c-0.01,1.59-0.02,2.59-0.02,2.68", "M39.76,67.17c6.94-0.86,24.26-3.55,25.85-3.68c1.67-0.13,3.11,1.38,3.11,2.72c0,1.26-0.16,20.65-0.24,29.04c-0.02,2.16-0.03,3.57-0.03,3.73", "M40.08,80.98c4.54-0.35,23.04-1.98,27.22-2.31", "M40.08,96.98c4.29-0.23,22.79-1.73,27.47-1.81"]},
    {"glyph": "夏", "level": 4, "strokes": 10, "meanings": ["summer"], "on": ["カ", "ゲ"], "kun": ["なつ"], "parts": [{"glyph": "夂", "meaning": "slow feet"}], "mnemonic": "A heavy head on top, slow dragging feet (夂) below: too hot to hurry in summer.", "words": [{"word": "夏", "reading": "なつ", "meaning": "summer"}, {"word": "夏休み", "reading": "なつやすみ", "meaning": "summer vacation"}, {"word": "真夏", "reading": "まなつ", "meaning": "midsummer"}], "sentence": "{夏休|なつやす}みに{海|うみ}へ{行|い}きました。", "translation": "I went to the beach during the summer holidays.", "usage": "Summer is festival (祭り) season: yukata, fireworks and street food.", "strokePaths": ["M19.75,17.56c2.06,0.37,5.85,0.54,7.9,0.37c16.1-1.31,35.23-3.18,51.51-3.76c3.43-0.12,5.5,0.18,7.21,0.36", "M51.24,18.88c0.26,1,0.13,2-0.12,2.58C50,24.04,49,25.66,46.25,28", "M35.25,29.57c0.96,0.96,1.46,1.8,1.46,2.98c0,0.6-0.1,13.36-0.09,21.19c0,3.31,0.03,5.75,0.09,6", "M37.77,31.62c7.99-1.02,29.58-3.88,31.4-3.95c2.55-0.11,4.33,0.83,4.34,3.39c0,0.9,0.01,12.2,0.01,21.69c0,1.49,0,2.95,0,4.32", "M37.89,39.64c7.86-0.76,28.11-2.76,34.79-3.17", "M37.91,47.78c10.21-1.03,25.21-2.41,34.37-3.1", "M38.23,57.09c9.27-0.84,25.52-2.59,33.82-3.02", "M47.01,59.25c0.24,1.5-0.01,2.75-1,4.14c-3.62,5.1-12.51,15.11-24.34,20.55", "M48.22,66.14c1.28,0.24,2.26,0.12,3.37-0.08c4.42-0.81,6.75-1.76,12.31-2.58c3.81-0.57,3.9,1.65,2.92,3.18C61.47,75.07,40.75,92.5,17.25,98.5", "M40.75,73.72c5.25-0.22,31,16.91,41.72,20.99c2.58,0.98,4.57,1.66,7.03,1.99"]},
    {"glyph": "秋", "level": 4, "strokes": 9, "meanings": ["autumn"], "on": ["シュウ"], "kun": ["あき"], "parts": [{"glyph": "禾", "meaning": "grain"}, {"glyph": "火", "meaning": "fire"}], "mnemonic": "Grain (禾) + fire (火): fields are harvested and the stubble is burned — autumn.", "words": [{"word": "秋", "reading": "あき", "meaning": "autumn"}, {"word": "秋分", "reading": "しゅうぶん", "meaning": "autumn equinox"}, {"word": "秋田", "reading": "あきた", "meaning": "Akita (prefecture)"}], "sentence": "{秋|あき}は{食|た}べ{物|もの}がおいしいです。", "translation": "Food tastes great in autumn.", "usage": "Autumn is called 食欲の秋, 'the season of appetite', for its harvest foods.", "strokePaths": ["M39.62,15.38c-0.12,1.25-0.96,2.35-1.7,2.99c-5.2,4.45-12.22,8.98-23.42,13.39", "M8.74,43.6c0.75,0.21,2.75,0.47,4.74,0.37c7.21-0.34,16.66-1.97,27.75-3.64c1.97-0.3,3-0.46,4.24-0.25", "M29.08,28.16c1.01,1.01,1.42,2.59,1.42,4.09c0,6.99-0.05,40.67-0.05,55.5c0,2.25-0.03,4.04-0.04,5", "M29.43,42.97c0,1.53-0.82,3.59-1.12,4.4c-3.6,9.6-8.94,20.27-16.31,27.88", "M34,52c3.3,1.92,6.1,5.77,7.88,8.25", "M51,41c1.92,2.82,4.72,10.81,5.25,13.62", "M87,35.75c0.25,1.38-0.09,2.6-0.94,4.18c-1.52,2.81-5.43,9.2-9.56,13.07", "M66.46,16.75c1.17,1.12,1.83,2.7,1.86,3.92C69.38,59.88,62,78.5,41.75,91.5", "M67.32,55.54c6.72,12.87,16.04,24.3,22.59,30.72c1.95,1.91,3.71,3.68,6.34,4.48"]},
    {"glyph": "冬", "level": 4, "strokes": 5, "meanings": ["winter"], "on": ["トウ"], "kun": ["ふゆ"], "parts": [{"glyph": "夂", "meaning": "slow feet"}], "mnemonic": "Slow feet (夂) shuffling over two flakes of ice: winter.", "words": [{"word": "冬", "reading": "ふゆ", "meaning": "winter"}, {"word": "冬休み", "reading": "ふゆやすみ", "meaning": "winter break"}, {"word": "真冬", "reading": "まふゆ", "meaning": "midwinter"}], "sentence": "{冬|ふゆ}は{雪|ゆき}が{降|ふ}ります。", "translation": "It snows in winter.", "usage": "In winter, families gather around a こたつ — a low heated table covered with a quilt.", "strokePaths": ["M44.62,15.25c0.14,1.46-0.19,2.53-0.9,3.84c-4.05,7.46-11.32,16.3-21.98,23.66", "M45.86,21.96c0.81,0.29,2.21,0.43,3.89,0.18c5.75-0.88,9.61-1.32,13.36-2.17c4.04-0.92,4.68,1.79,2.97,4.69C58.5,37.5,42.25,59.38,13.75,70.75", "M38.38,32.25c6.13,4.66,30.42,20.84,42.71,27.89c3.8,2.18,8.54,4.17,12.91,4.86", "M47.25,65c5.56,1.41,14.36,5.8,15.75,8", "M40.5,81.75c8.91,2.65,22.25,9.62,25.5,14"]}
  ],
  "passages": [
    {"id": "station", "title": "{駅|えき}で", "titleEN": "At the station", "genre": "Signs & announcements", "topic": "Getting around", "level": 5, "lines": [{"jp": "{東京|とうきょう}{行|ゆ}き　{九時|くじ}{十分|じゅっぷん}{発|はつ}", "en": "Bound for Tokyo — departs 9:10"}, {"jp": "まもなく、{一番線|いちばんせん}に{電車|でんしゃ}が{参|まい}ります。", "en": "A train will shortly arrive at platform 1."}, {"jp": "{黄色|きいろ}い{線|せん}の{内側|うちがわ}までお{下|さ}がりください。", "en": "Please stand behind the yellow line."}, {"jp": "{電車|でんしゃ}の{中|なか}では、{電話|でんわ}はご{遠慮|えんりょ}ください。", "en": "Please refrain from phone calls on the train."}, {"jp": "{出口|でぐち}は{左|ひだり}です。", "en": "The exit is on the left."}], "notes": [{"lens": "Discourse", "text": "Signs drop verbs and particles: 東京行き 九時十分発 is just two noun phrases. Public signage favors this compact style."}, {"lens": "Register", "text": "Announcements use keigo: 参ります (humble 'comes'), お下がりください, ご遠慮ください ('kindly refrain'). You'll rarely say these yourself, but you'll hear them every day."}, {"lens": "Culture", "text": "Talking on the phone in trains is considered rude in Japan. People switch to マナーモード (silent mode) and text instead."}], "question": {"prompt": "What are passengers asked not to do on the train?", "options": ["Eat snacks", "Talk on the phone", "Stand near the doors"], "answer": 1, "explanation": "電話はご遠慮ください means 'please refrain from phone calls'."}},
    {"id": "seasons", "title": "{日本|にほん}の{四季|しき}", "titleEN": "Japan's four seasons", "genre": "Explanation", "topic": "Nature & culture", "level": 4, "lines": [{"jp": "{日本|にほん}には{春|はる}、{夏|なつ}、{秋|あき}、{冬|ふゆ}の{四|よっ}つの{季節|きせつ}があります。", "en": "Japan has four seasons: spring, summer, autumn and winter."}, {"jp": "{春|はる}は{桜|さくら}の{下|した}で{花見|はなみ}をします。", "en": "In spring, people hold flower-viewing parties under the cherry trees."}, {"jp": "{夏|なつ}は{暑|あつ}くて、{雨|あめ}もたくさん{降|ふ}ります。", "en": "Summer is hot, and it rains a lot too."}, {"jp": "{秋|あき}になると、{山|やま}の{木|き}が{赤|あか}くなります。", "en": "When autumn comes, the trees on the mountains turn red."}, {"jp": "{冬|ふゆ}は{寒|さむ}いですが、{雪|ゆき}の{山|やま}はとてもきれいです。", "en": "Winter is cold, but the snowy mountains are beautiful."}], "notes": [{"lens": "Culture", "text": "Seasonal awareness (季節感) runs through Japanese life: food, greetings and even business letters open with a nod to the season."}, {"lens": "Discourse", "text": "Each sentence opens with a season + は. Repeating the same topic frame is a simple way a Japanese paragraph signals a list."}, {"lens": "Word building", "text": "New words are built from kanji you know: 花 (flower) + 見 (see) = 花見, 'flower viewing'."}], "question": {"prompt": "What happens to the mountain trees in autumn?", "options": ["They blossom", "They turn red", "They are covered in snow"], "answer": 1, "explanation": "山の木が赤くなります: 'the mountain trees turn red'."}},
    {"id": "restaurant", "title": "レストランで", "titleEN": "At a restaurant", "genre": "Dialogue", "topic": "Food & service", "level": 5, "lines": [{"speaker": "{店員|てんいん}", "jp": "いらっしゃいませ。{何名様|なんめいさま}ですか。", "en": "Welcome! How many in your party?"}, {"speaker": "{客|きゃく}", "jp": "{二人|ふたり}です。", "en": "Two."}, {"speaker": "{店員|てんいん}", "jp": "こちらへどうぞ。", "en": "This way, please."}, {"speaker": "{客|きゃく}", "jp": "すみません、お{水|みず}をください。", "en": "Excuse me, could we have some water?"}, {"speaker": "{店員|てんいん}", "jp": "はい、{少々|しょうしょう}お{待|ま}ちください。", "en": "Certainly — one moment, please."}, {"speaker": "{客|きゃく}", "jp": "ごちそうさまでした。", "en": "Thank you for the meal."}], "notes": [{"lens": "Conversation", "text": "いらっしゃいませ is a greeting that expects no reply — a small nod is enough. A question like 何名様ですか opens an adjacency pair: the answer comes right away, usually short (二人です)."}, {"lens": "Register", "text": "Staff speak in keigo (何名様, 少々お待ちください) while customers use plain polite です/ください. The asymmetry is normal in Japanese service encounters."}, {"lens": "Culture", "text": "There's no tipping in Japan. Saying ごちそうさまでした as you leave is the thanks."}], "question": {"prompt": "How many people are in the customer's group?", "options": ["One", "Two", "Three"], "answer": 1, "explanation": "二人です: 'two people'. 二人 is read ふたり."}},
    {"id": "diary", "title": "{日記|にっき}", "titleEN": "A diary entry", "genre": "Diary", "topic": "Daily life", "level": 5, "lines": [{"jp": "{十月|じゅうがつ}{五日|いつか}　{雨|あめ}", "en": "October 5th — rain"}, {"jp": "{今日|きょう}は{学校|がっこう}が{休|やす}みだった。", "en": "There was no school today."}, {"jp": "{朝|あさ}、{友|とも}だちと{電話|でんわ}で{話|はな}した。", "en": "In the morning, I talked to a friend on the phone."}, {"jp": "{午後|ごご}は{本|ほん}を{読|よ}んで、{日本|にほん}の{映画|えいが}を{見|み}た。", "en": "In the afternoon, I read a book and watched a Japanese film."}, {"jp": "{明日|あした}は{山田|やまだ}{先生|せんせい}の{授業|じゅぎょう}だ。{早|はや}く{寝|ね}よう。", "en": "Tomorrow is Professor Yamada's class. I'll get to bed early."}], "notes": [{"lens": "Register", "text": "Diaries use the plain form (だった, 話した, 見た). With no listener to be polite to, です/ます would sound oddly formal."}, {"lens": "Discourse", "text": "Dates are month + day. Days 1–10 use native readings: 五日 is いつか, not ごにち."}, {"lens": "Culture", "text": "Teachers are addressed as surname + 先生 — never by their first name, even outside class."}], "question": {"prompt": "What did the writer do in the afternoon?", "options": ["Went to school", "Read a book and watched a film", "Met a friend"], "answer": 1, "explanation": "午後は本を読んで、日本の映画を見た。"}},
    {"id": "email", "title": "{先生|せんせい}へのメール", "titleEN": "An email to a teacher", "genre": "Email", "topic": "School life", "level": 5, "lines": [{"jp": "{山田|やまだ}{先生|せんせい}", "en": "Professor Yamada,"}, {"jp": "いつもお{世話|せわ}になっております。{一年|いちねん}のキムです。", "en": "Thank you, as always, for your guidance. This is Kim, first year."}, {"jp": "{熱|ねつ}があるので、{明日|あした}は{学校|がっこう}を{休|やす}みます。", "en": "I have a fever, so I'll be absent from school tomorrow."}, {"jp": "{申|もう}し{訳|わけ}ありません。", "en": "I'm very sorry."}, {"jp": "よろしくお{願|ねが}いします。", "en": "Thank you for your understanding."}], "notes": [{"lens": "Register", "text": "Formal emails open with a set phrase (いつもお世話になっております) and close with よろしくお願いします. Leaving them out sounds abrupt rather than efficient."}, {"lens": "Intercultural", "text": "Apologizing for an absence — even with a good reason — maintains the relationship. It isn't an admission of fault."}, {"lens": "Discourse", "text": "The structure is fixed: name → greeting → who you are → reason → apology → closing. Learn the frame once and you can write many emails."}], "question": {"prompt": "Why will Kim miss school tomorrow?", "options": ["A fever", "A part-time job", "The rain"], "answer": 0, "explanation": "熱があるので: 'because I have a fever'."}}
  ],
  "confusions": [
    {"glyphs": ["人", "入"], "tip": "人 (person): the left stroke sits on top. 入 (enter): the right stroke sits on top, like an arrow pointing in."},
    {"glyphs": ["大", "犬", "太", "天"], "tip": "大 is big. A dot at the top right makes 犬 (dog); a dot at the bottom makes 太 (thick); a line on top makes 天 (sky)."},
    {"glyphs": ["日", "目", "白", "田"], "tip": "日 has one inner line, 目 (eye) has two, 白 (white) adds a tick on top, and 田 (field) is split into four."},
    {"glyphs": ["土", "士"], "tip": "土 (earth): the bottom line is longer — the ground is wide. 士 (samurai): the top line is longer."},
    {"glyphs": ["右", "左"], "tip": "Both start with a hand (ナ). 右 has a mouth 口; 左 has a tool 工. Their stroke order differs too: 右 starts with the slanted stroke, 左 with the horizontal one."},
    {"glyphs": ["木", "本", "休", "体"], "tip": "木 is a tree. 本 adds a line at the root. 休 is a person resting against a 木; 体 (body) has 本 instead."},
    {"glyphs": ["十", "千", "干"], "tip": "十 is ten. 千 (thousand) adds a slanted stroke on top; 干 (dry) has a flat line on top instead."},
    {"glyphs": ["見", "貝"], "tip": "見 (see) ends in walking legs 儿; 貝 (shellfish) ends in two short strokes like little feet."},
    {"glyphs": ["話", "語", "読"], "tip": "All three start with 言 (words). The right side tells them apart: 舌 tongue → 話 talk, 吾 → 語 language, 売 → 読 read."},
    {"glyphs": ["学", "字"], "tip": "学 (study) has three short marks on top; 字 (character) has a plain roof 宀."},
    {"glyphs": ["小", "少"], "tip": "小 (small) is three strokes; 少 (few) adds a long sweeping stroke at the bottom."}
  ]
}
"""#
