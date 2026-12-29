import SwiftUI

/// The day as a small view of the place: for surf a sea whose wave size, spacing and chop follow
/// the forecast, for ski a range whose snow line follows the snow on the ground. The sky follows
/// the weather, and the sentence says the same in words. Drawn like the page's day card.
extension EnvironmentValues {
    /// Whether a sheet with a moving picture of its own lies over the page.
    @Entry var underSheet = false
}

struct SceneCard: View {
    let say: DaySay
    /// Every day of the place in words. The card is as tall as the longest of them needs, so it keeps its
    /// height from day to day and what is below it never moves.
    var room: [DaySay] = []
    /// Where the days are scrolled to. With it the words slide with the days, a card's width for a day:
    /// the day that is leaving goes out on one side as the next comes in on the other.
    var track: DayTrack?
    /// The day in the middle right now: the sky and the sea turn to it as it passes, with the words, while
    /// the rest of the screen waits for the days to come to rest.
    var marker: DayMarker?
    /// The best score of every day, in the order of `room`, and the score the calendar starts from.
    var scores: [Double] = []
    var minScore = 5.0
    /// A scene of its own behind the waves, at the few places that have one (`AboutScene`): the card is taller
    /// by its room on every day, from the first frame on, whether the drawing has come yet or not.
    var scene: AboutScene?
    /// The drawing itself, once it has been read and the place stands still.
    var drawing: String?
    /// A tap on the score: how it came about.
    var explain: (() -> Void)?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var phase
    /// A sheet lies over the page: nothing in it moves meanwhile, the sheet has a moving picture of its own.
    @Environment(\.underSheet) private var underSheet
    @State private var onScreen = true
    /// Whether the scene of its own has been drawn by its web view: it fades in then.
    @State private var sceneShown = false
    /// Whether any of the card is in view: the scene of its own plays then, and costs nothing otherwise.
    @State private var inSight = true
    @State private var tween = SceneTween()
    /// Whether the scene is still easing into the day just picked.
    @State private var easing = true
    @State private var settle: Task<Void, Never>?

    /// Where the words begin: close under the score, and clear of the lowest cloud.
    static let wordsTop: CGFloat = 64
    static let scoreTop: CGFloat = 14

    /// The room a day needs under its words: its own sea and a little air, or the range. The card is as tall
    /// as the day that needs most, so the longest text ends right above the water it has that day, and no
    /// day's words lie on their sea.
    private func under(_ day: DaySay) -> CGFloat {
        let look = SceneLook(day.scene)
        return look.isSki ? SceneDrawing.mountainRoom : SceneDrawing.crest(look) + 12
    }

    /// Whether the words and the score slide sideways with the days.
    private var slides: Bool { track != nil && !room.isEmpty && !reduceMotion }

    var body: some View {
        let say = marker.flatMap { room.indices.contains($0.index) ? room[$0.index] : nil } ?? self.say
        let look = SceneLook(say.scene)
        VStack(spacing: 0) {
            ZStack(alignment: .topLeading) {
                ForEach(room.indices, id: \.self) { index in
                    DayWords(say: room[index])
                        .padding(.bottom, under(room[index]))       // each day asks for its words and its own sea under them
                        .hidden()
                        .accessibilityHidden(true)
                }
                if let track, slides {
                    SlidingWords(says: room, scores: scores, look: look, track: track)
                } else {
                    DayWords(say: say)
                        .padding(.bottom, room.isEmpty ? under(say) : 0)
                        .contentTransition(.opacity)
                        .animation(.easeInOut(duration: 0.28), value: say.head)
                }
            }
            .foregroundStyle(look.ink)
            .padding(.horizontal, 20)
            .padding(.top, SceneCard.wordsTop)      // the words start under the score, the sun and the clouds
            // the room of a scene of its own, between the words and the sea: a property of the place, not of the day
            if let scene { SceneRoom(scene: scene) {} }
        }
        .overlay(alignment: .topLeading) {
            // The day's best score, where the eye starts. Its colour is chosen for the card's own sky, which is
            // pale in both appearances: the card's dark ink, and the colour of the best when it is among the
            // best. (The palette's score colours are made for the screen's ground, and on a dark phone they
            // are light: on this sky they all but vanished.)
            // With the days sliding, `SlidingWords` shows the score and counts it along with the hand: changed
            // here when the day passed the middle, it stood still while the words moved and then jumped.
            if !slides, let index = marker?.index, scores.indices.contains(index) {
                ScoreBadge(score: scores[index], look: look)
                    .padding(.horizontal, 20)
                    .padding(.top, SceneCard.scoreTop)
                    .animation(.snappy(duration: 0.3), value: scores[index])
            }
        }
        .background {
            ZStack(alignment: .topTrailing) {
                SkyBackdrop(look: look)
                Heavens(look: look)
                if let scene {
                    // The card's own drawing in two sheets with the place's scene between them: behind it the rain
                    // over the sea or the far ranges, in front of it the waves or the near range and what falls.
                    sheet(look, part: .back)
                    if let drawing {
                        SceneFrame(scene: scene, isSki: look.isSki) {
                            PlaceScene(drawing: drawing, still: reduceMotion, playing: inSight && phase == .active && !underSheet) { sceneShown = true }
                        }
                        .opacity(sceneShown ? 1 : 0)
                        .animation(reduceMotion ? nil : .easeInOut(duration: 0.5), value: sceneShown)
                        .allowsHitTesting(false)
                    }
                    sheet(look, part: .front)
                } else {
                    sheet(look, part: .all)
                }
            }
        }
        .clipShape(.rect(cornerRadius: 26, style: .continuous))
        .contentShape(.rect(cornerRadius: 26, style: .continuous))
        .onTapGesture { explain?() }        // anywhere on the card: how the day's score came about
        .accessibilityAddTraits(explain == nil ? [] : .isButton)
        .accessibilityHint(explain == nil ? "" : tr("Shows how the score comes about"))
        .accessibilityElement(children: .contain)       // the card as one thing with its parts inside: tests measure it
        .accessibilityIdentifier("day-card")
        .onScrollVisibilityChange(threshold: 0.05) { onScreen = $0 }
        // the scene of its own stays until the card's last sliver has gone: it does not freeze like the waves, it leaves
        .onScrollVisibilityChange(threshold: 0.002) { inSight = $0 }
        .onChange(of: look, initial: true) { _, new in
            tween.aim(at: SceneValues(new), now: Date.timeIntervalSinceReferenceDate, instantly: reduceMotion)
            easing = true
            settle?.cancel()
            settle = Task {       // a little after the ease has run out, so its last picture is the day itself
                try? await Task.sleep(for: .seconds(SceneTween.duration + 0.15))
                if !Task.isCancelled { easing = false }
            }
        }
    }
}

extension SceneCard {
    /// The card's drawing, or one sheet of it where a scene of its own lies between two.
    private func sheet(_ look: SceneLook, part: SceneDrawing.Part) -> some View {
        // a mountain without snow, rain or mist does not move once it has eased into the day: no need
        // to draw the same picture thirty times a second. Nor does the sky over a sea without rain.
        let rests = look.isSki ? look.isStill || (part == .back && look.fog == 0) : part == .back && !look.rain
        return TimelineView(.animation(minimumInterval: 1.0 / 60, paused: reduceMotion || underSheet || !onScreen || (rests && !easing))) { timeline in
            let time = timeline.date.timeIntervalSinceReferenceDate
            Canvas { context, size in
                let now = tween.value(at: time)
                if look.isSki {
                    SceneDrawing.mountains(&context, size, now, time: time, part: part)
                } else {
                    SceneDrawing.sea(&context, size, now, time: time, part: part)
                }
            }
        }
    }
}

/// The room a card keeps for a scene of its own: as high as the scene asks for at the card's width.
private struct SceneRoom: Layout {
    let scene: AboutScene

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? CGFloat(scene.width)
        return CGSize(width: width.isFinite ? width : CGFloat(scene.width), height: width.isFinite ? CGFloat(scene.room(on: Double(width))) : 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {}
}

/// Where a scene of its own lies in the card: the page's `layEgg`. Its line is on the water line of the back
/// wave, or on the top of the near range, at the edge of the card it keeps to.
private struct SceneFrame<Content: View>: View {
    let scene: AboutScene
    let isSki: Bool
    @ViewBuilder let content: Content

    var body: some View {
        GeometryReader { card in
            let box = scene.box(on: Double(card.size.width), line: Double(SceneDrawing.line(isSki: isSki, width: card.size.width)))
            content
                .frame(width: CGFloat(box.width), height: CGFloat(box.height))
                .frame(maxWidth: .infinity, maxHeight: .infinity,
                       alignment: scene.edge == .left ? .bottomLeading : scene.edge == .center ? .bottom : .bottomTrailing)
                .offset(y: -CGFloat(box.lift))
        }
    }
}

/// The day's best score, where the eye starts. Its colour is chosen for the card's own sky, which is pale in
/// both appearances: the card's dark ink, and the colour of the best when it is among the best. (The palette's
/// score colours are made for the screen's ground, and on a dark phone they are light: on this sky they all
/// but vanished.)
private struct ScoreBadge: View {
    let score: Double
    let look: SceneLook

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 3) {
            Text(verbatim: Num.one(score))
                .font(.figure(.largeTitle, weight: .score(score)))
                .foregroundStyle(score >= 8 ? look.best : look.ink)
                .contentTransition(.numericText(value: score))
            Text(verbatim: "/10")
                .font(.figure(.title3, weight: .semibold))
                .foregroundStyle(look.ink.opacity(0.7))
        }
        .fixedSize()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(tr("Best score of the day: \(Num.short(score)) out of 10"))
    }
}

/// The day in words: the verdict, then the findings behind it, a short line each.
private struct DayWords: View, Equatable {
    let say: DaySay

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(say.head)
                .font(.display(.title3))
                .lineSpacing(1)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            // All the lines come with the day, as one block: no line arrives after another.
            VStack(alignment: .leading, spacing: 2) {       // close together: six lines are no taller than the paragraph they replace
                ForEach(say.lines.indices, id: \.self) { index in
                    DayLineRow(line: say.lines[index], isSki: say.isSki)
                }
            }
            .accessibilityElement(children: .contain)       // the lines one by one for VoiceOver, the block for the tests that measure where the words end
            .accessibilityIdentifier("day-more")
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }
}

/// One finding of the day: a round mark in the colour of its verdict, a few words, the number.
private struct DayLineRow: View {
    let line: DayLine
    let isSki: Bool
    /// The mark grows with the words.
    @ScaledMetric(relativeTo: .subheadline) private var dot: CGFloat = 7

    /// The card's sky is pale in both appearances, so the marks keep the colours `Signal` has on a light ground;
    /// a fact that is not judged gets a quiet dot in the card's own ink.
    private var mark: Color {
        switch line.verdict {
        case .good: Color(hex: 0x1E8A5A)
        case .fair: Color(hex: 0x6B8496)
        case .bad: Color(hex: 0xCF3B2B)
        case .best: Color(hex: isSki ? 0xC12E5A : 0xD4560A)
        case .plain: Color(hex: isSki ? 0x1D2943 : 0x18343F, opacity: 0.32)
        }
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: dot) {
            Circle()
                .fill(mark)
                .frame(width: dot, height: dot)
                .alignmentGuide(.firstTextBaseline) { $0[.bottom] + dot * 0.12 }      // in the middle of the small letters
            // The number is set apart from the direction of the words (in Arabic "16 kn" would otherwise read
            // "kn 16") and stays in one piece when a line has to wrap.
            (Text(line.text) + Text(verbatim: line.number.isEmpty ? "" : "\u{2002}")
                + Text(verbatim: line.number.isEmpty ? "" : "\u{2068}\(line.number.replacingOccurrences(of: " ", with: "\u{00A0}"))\u{2069}")
                    .font(.figure(.subheadline)))
                .font(.subheadline)
                .lineSpacing(1)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(line.spoken)
        .accessibilityIdentifier("day-line")
    }
}

/// The words of the days as pages side by side, placed from the track like the strip and the charts: under
/// a finger they move with it, and a day that is tapped slides in. Only the one or two days in view are there.
private struct SlidingWords: View {
    let says: [DaySay]
    /// Every day's best score, in the order of `says`.
    let scores: [Double]
    let look: SceneLook
    let track: DayTrack
    /// The track's number as these words were last put.
    @State private var at: CGFloat

    init(says: [DaySay], scores: [Double], look: SceneLook, track: DayTrack) {
        self.says = says
        self.scores = scores
        self.look = look
        self.track = track
        _at = State(initialValue: track.progress)
    }

    /// The score between two days, in the half points scores come in.
    private func score(at place: CGFloat) -> Double? {
        guard !scores.isEmpty else { return nil }
        let spot = min(max(Double(place), 0), Double(scores.count - 1))
        let low = Int(spot.rounded(.down)), high = min(low + 1, scores.count - 1), share = spot - Double(low)
        if share < 0.02 { return scores[low] }
        if share > 0.98 { return scores[high] }
        return ((scores[low] + (scores[high] - scores[low]) * share) * 2).rounded() / 2
    }

    var body: some View {
        let low = Int(at.rounded(.down))
        // a page is the width of the words and the card's margins on both sides: the neighbour waits just outside the card
        Color.clear
            .overlay(alignment: .topLeading) {
                GeometryReader { box in
                    ForEach([low, low + 1], id: \.self) { index in
                        let away = CGFloat(index) - at
                        if says.indices.contains(index), abs(away) < 1 {
                            DayWords(say: says[index])
                                .equatable()        // the words are laid out once; sliding only moves them
                                .frame(width: box.size.width, alignment: .topLeading)
                                .offset(x: away * (box.size.width + 40))
                                .opacity(Double(1 - away * away * 0.6))
                        }
                    }
                }
            }
            // The score stays where it is and counts with the hand: half-way between a day of 2 and a day of 4
            // it reads 3, so it arrives with the day instead of after it.
            .overlay(alignment: .topLeading) {
                if let score = score(at: at) {
                    ScoreBadge(score: score, look: look)
                        .offset(y: SceneCard.scoreTop - SceneCard.wordsTop)
                        .animation(.snappy(duration: 0.16), value: score)
                }
            }
            .onAppear { track.attach(.words) { at = $0 } }
            .onDisappear { track.detach(.words) }
    }
}

/// What the card shows, read off the day's summary the way the page's `sceneParts` does.
struct SceneLook: Equatable {
    enum Sky: Equatable { case sun, cloud, rain, fog }

    var isSki = false
    var sky: Sky = .cloud
    var showsSun = false
    var showsClouds = false
    var rain = false
    var snow = false
    var windy = false
    /// 0 clear, 0.5 mist, 1 fog.
    var fog = 0.0
    // the sea: wave height in drawing units, waves across the card, chop, seconds for a wave to cross
    var amp = 6.0
    var waves = 6.0
    var chop = 0.0
    var cross = 11.0
    // the mountain: how far down the white reaches on the far and the middle range
    var capFar = 58.0
    var capMid = 90.0

    init(_ scene: DaySay.Scene) {
        switch scene {
        case .surf(let c):
            let wet = ["rain", "shower", "storm", "snow"].contains { c.sky.contains($0) }
            let heavy = ["rainy", "stormy", "snowy"].contains { c.sky.contains($0) }
            sky = heavy ? .rain : c.sky.contains("sunny") ? .sun : .cloud
            showsSun = (c.sky.contains("sunny") || c.sky.contains("partly")) && !heavy
            showsClouds = !c.sky.isEmpty && c.sky != "sunny"
            rain = wet
            amp = c.reaching < c.flat ? 2 : max(6, min(40, c.reaching / 3 * 38))
            waves = max(3, min(12, (60 / max(c.period, 1)).rounded()))      // long period, few waves
            chop = Double(c.chop)
            cross = c.chop > 0 ? 7 : 11
        case .ski(let c):
            isSki = true
            let foggy = c.sky.contains("foggy")
            let heavy = ["rainy", "snowy", "stormy"].contains { c.sky.contains($0) }
            sky = foggy ? .fog : heavy ? .rain : c.sky.contains("sunny") ? .sun : .cloud
            showsSun = (c.sky.contains("sunny") || c.sky.contains("partly")) && !heavy
            showsClouds = c.sky != "sunny" && !foggy
            snow = c.snowing || c.sky.contains("snow")
            rain = c.rain || c.sky.contains("rain")
            fog = foggy ? 1 : (c.sky.contains("cloudy") || c.sky.contains("snowy")) ? 0.5 : 0
            windy = c.windy
            // a thin cover keeps only the summits white, a deep one the whole range
            let cover = c.depth.map { max(0.12, min(0.9, 0.12 + $0 / 180 * 0.78)) } ?? 0.4
            capFar = 30 + cover * 70
            capMid = 70 + cover * 50
        }
    }

    /// Nothing in the drawing moves by itself: a mountain with no snow or rain falling and no mist drifting.
    var isStill: Bool { isSki && !snow && !rain && fog == 0 }

    /// The colour of the best scores, dark enough for the pale sky: orange on the surf side, pink on the ski side.
    var best: Color { Color(hex: isSki ? 0xC12E5A : 0xD4560A) }

    /// Text sits on a pale sky in both appearances, so it keeps the dark of its side.
    var ink: Color { Color(hex: isSki ? 0x1D2943 : 0x18343F) }

    var skyColors: [Color] {
        switch (isSki, sky) {
        case (false, .sun): [Color(hex: 0xBFDCE4), Color(hex: 0xE8EDE5)]
        case (false, .rain): [Color(hex: 0x98A8AC), Color(hex: 0xC2CCCC)]
        case (false, _): [Color(hex: 0xC3CDCD), Color(hex: 0xDDE4E3)]
        case (true, .sun): [Color(hex: 0xA9C4EC), Color(hex: 0xEEF3FA)]
        case (true, .rain): [Color(hex: 0x8E99AE), Color(hex: 0xC7CEDB)]
        case (true, .fog): [Color(hex: 0xD3D9E2), Color(hex: 0xECEEF2)]
        case (true, .cloud): [Color(hex: 0xC2CADA), Color(hex: 0xE6EAF1)]
        }
    }

    var cloudColor: Color {
        if rain { return Color(hex: isSki ? 0x8C97AB : 0x7F9195) }
        return Color(hex: isSki ? 0xF6F8FC : 0xF4F7F6)
    }
}

/// The sky: each kind fades into the next when the day changes.
private struct SkyBackdrop: View {
    let look: SceneLook

    var body: some View {
        LinearGradient(colors: look.skyColors, startPoint: .top, endPoint: .bottom)
            .animation(.easeInOut(duration: 0.7), value: look.sky)
    }
}

/// Sun and clouds in the top corner. The sun drops in from above, the clouds come in from the side.
private struct Heavens: View {
    let look: SceneLook

    /// The strip of sky the sun and the clouds stay inside; the words start below it.
    static let height: CGFloat = 70

    var body: some View {
        ZStack(alignment: .topTrailing) {
            Image(systemName: "sun.max.fill")
                .font(.system(size: 40))
                .foregroundStyle(Signal.sun)
                .padding(.top, 12)
                .padding(.trailing, 18)
                .offset(y: look.showsSun ? 0 : -130)
                .animation(.spring(duration: 0.8, bounce: 0.15), value: look.showsSun)

            ZStack(alignment: .topTrailing) {
                CloudShape().fill(look.cloudColor).frame(width: 70, height: 28).padding(.top, 30).padding(.trailing, 40)
                CloudShape().fill(look.cloudColor).frame(width: 44, height: 18).padding(.top, 14).padding(.trailing, 104).opacity(0.85)
                CloudShape().fill(look.cloudColor).frame(width: 36, height: 15).padding(.top, 46).padding(.trailing, 8).opacity(0.8)
            }
            .offset(x: look.showsClouds ? 0 : 220)
            .opacity(look.showsClouds ? 1 : 0)
            .animation(.spring(duration: 0.9, bounce: 0.1), value: look.showsClouds)
            .animation(.easeInOut(duration: 0.7), value: look.rain)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
        .accessibilityHidden(true)
    }
}

/// A cloud: a flat-bottomed pill with two humps.
private struct CloudShape: Shape {
    func path(in rect: CGRect) -> Path {
        let base = rect.height * 0.6
        var path = Path(roundedRect: CGRect(x: rect.minX, y: rect.maxY - base, width: rect.width, height: base), cornerRadius: base / 2)
        path.addEllipse(in: CGRect(x: rect.minX + rect.width * 0.16, y: rect.minY, width: rect.width * 0.42, height: rect.height * 0.8))
        path.addEllipse(in: CGRect(x: rect.maxX - rect.width * 0.48, y: rect.minY + rect.height * 0.18, width: rect.width * 0.34, height: rect.height * 0.62))
        return path
    }
}

// MARK: - motion

/// The numbers of the scene that glide when the day changes.
struct SceneValues: Equatable {
    var amp = 6.0
    var waves = 6.0
    var chop = 0.0
    var cross = 11.0
    var capFar = 58.0
    var capMid = 90.0
    var fog = 0.0
    var rain = 0.0
    var snow = 0.0
    var wind = 0.0

    init() {}

    init(_ look: SceneLook) {
        amp = look.amp
        waves = look.waves
        chop = look.chop
        cross = look.cross
        capFar = look.capFar
        capMid = look.capMid
        fog = look.fog
        rain = look.rain ? 1 : 0
        snow = look.snow ? 1 : 0
        wind = look.windy ? 1 : 0
    }

    func mixed(with other: SceneValues, _ t: Double) -> SceneValues {
        func mix(_ a: Double, _ b: Double) -> Double { a + (b - a) * t }
        var out = SceneValues()
        out.amp = mix(amp, other.amp)
        out.waves = mix(waves, other.waves)
        out.chop = mix(chop, other.chop)
        out.cross = mix(cross, other.cross)
        out.capFar = mix(capFar, other.capFar)
        out.capMid = mix(capMid, other.capMid)
        out.fog = mix(fog, other.fog)
        out.rain = mix(rain, other.rain)
        out.snow = mix(snow, other.snow)
        out.wind = mix(wind, other.wind)
        return out
    }
}

/// Eases the scene from the day it shows to the day just picked.
struct SceneTween {
    private var from = SceneValues()
    private var to = SceneValues()
    private var started = 0.0
    private var settled = false
    static let duration = 0.7

    func value(at time: Double) -> SceneValues {
        let t = max(0, min(1, (time - started) / Self.duration))
        return from.mixed(with: to, 1 - pow(1 - t, 3))
    }

    mutating func aim(at target: SceneValues, now: Double, instantly: Bool) {
        from = settled && !instantly ? value(at: now) : target
        to = target
        started = now
        settled = true
    }
}

// MARK: - drawing

enum SceneDrawing {
    /// How high the sea is drawn.
    static let seaBand: CGFloat = 84
    /// How far up from the foot of the card the highest crest of a sea comes: `sea()`'s two waves, with the
    /// chop riding on them.
    static func crest(_ look: SceneLook) -> CGFloat {
        let amp = look.amp * (1 + 0.16 * look.chop)
        return seaBand - seaBand / 120 * CGFloat(min(62 - 0.7 * amp, 78 - amp))
    }
    /// The same for the range: its highest peak comes to about 107 points on a phone.
    static let mountainBand: CGFloat = 112
    static let mountainRoom: CGFloat = 128

    /// The whole drawing, or one of the two sheets it comes in where a scene of its own lies between them: on
    /// the sea the rain behind it and the two waves in front; on the mountain the far ranges with their mist
    /// behind it, the near range, its trees and what falls in front.
    enum Part { case all, back, front }

    /// How far over the card's foot the line lies on which such a scene stands: the level of the back wave, or
    /// the top of the near range.
    static func line(isSki: Bool, width: CGFloat) -> CGFloat {
        isSki ? 24 * max(width / 1_200, mountainBand / 170) : seaBand * (1 - 62.0 / 120)
    }

    /// A fixed pseudo-random run, the same one the page uses, so the drops and trees sit where they do there.
    private struct Lehmer {
        var seed: Double
        mutating func next() -> Double {
            seed = (seed * 16_807).truncatingRemainder(dividingBy: 2_147_483_647)
            return seed / 2_147_483_647
        }
    }

    private struct Drop {
        let x: Double, depth: Double, period: Double, delay: Double
    }

    private static let raindrops: [Drop] = {
        var random = Lehmer(seed: 7)
        return (0..<54).map { _ in
            let depth = random.next()                    // 0 far … 1 near
            let x = random.next() * 1.12
            return Drop(x: x, depth: depth, period: 1.25 - depth * 0.6, delay: random.next() * 1.3)
        }
    }()

    private static let snowflakes: [Drop] = {
        var random = Lehmer(seed: 11)
        return (0..<70).map { _ in
            let near = random.next()
            let x = random.next() * 1.15 - 0.05
            return Drop(x: x, depth: near, period: 7 - near * 3.4, delay: random.next() * 7)
        }
    }()

    /// Near drops are long, dark and fast; far ones short, faint and slow.
    private static func rain(_ context: inout GraphicsContext, _ size: CGSize, strength: Double, time: Double, ink: Color) {
        guard strength > 0.01 else { return }
        let fall = size.height + 40
        for drop in raindrops {
            let progress = ((time + drop.delay) / drop.period).truncatingRemainder(dividingBy: 1)
            let length = 9 + drop.depth * 20
            let x = drop.x * size.width - 74 * progress
            let y = -32 + fall * progress
            var line = Path()
            line.move(to: CGPoint(x: x, y: y))
            line.addLine(to: CGPoint(x: x - length * 0.19, y: y + length))
            context.stroke(line, with: .color(ink.opacity((0.1 + drop.depth * 0.3) * strength)),
                           style: StrokeStyle(lineWidth: 1.5, lineCap: .round))
        }
    }

    private static func snow(_ context: inout GraphicsContext, _ size: CGSize, strength: Double, wind: Double, time: Double) {
        guard strength > 0.01 else { return }
        let fall = size.height + 24, drift = 40 + 120 * wind
        for flake in snowflakes {
            let progress = ((time + flake.delay) / flake.period).truncatingRemainder(dividingBy: 1)
            let diameter = 2 + flake.depth * 4
            let x = flake.x * size.width - drift * progress
            let y = -16 + fall * progress
            context.fill(Path(ellipseIn: CGRect(x: x, y: y, width: diameter, height: diameter)),
                         with: .color(.white.opacity((0.45 + flake.depth * 0.5) * strength)))
        }
    }

    // MARK: the sea

    static func sea(_ context: inout GraphicsContext, _ size: CGSize, _ v: SceneValues, time: Double, part: Part = .all) {
        if part != .front {
            rain(&context, size, strength: v.rain, time: time, ink: Color(hex: 0x18343F))     // the drops vanish behind the waves
        }
        guard part != .back else { return }

        let band = seaBand, unit = band / 120, top = size.height - band
        let count = max(2, v.waves * min(1, Double(size.width) / 760))     // counted for a wide panel; a phone card fits half
        // The drift is a steady roll of its own, the same on every day. Tied to the number of waves or to
        // their speed, it raced whenever those changed with the day: a small change times a long-running clock.
        let clock = time.truncatingRemainder(dividingBy: 3_600)
        func wave(base: Double, amp: Double, phase: Double, seconds: Double) -> Path {
            let roll = clock / seconds * 2 * .pi
            var path = Path()
            var x: CGFloat = 0
            while x <= size.width + 3 {
                let t = Double(x / size.width) * 2 * .pi
                var y = base - amp * sin(t * count + roll + phase)
                if v.chop > 0.01 {      // small uneven bumps riding on the swell
                    y -= amp * v.chop * (0.1 * sin(t * count * 4.3 + roll * 2 + phase * 3) + 0.06 * sin(t * count * 7.1 + roll * 3 + 1.7))
                }
                let point = CGPoint(x: x, y: top + CGFloat(y) * unit)
                if x == 0 { path.move(to: point) } else { path.addLine(to: point) }
                x += 2
            }
            path.addLine(to: CGPoint(x: size.width, y: size.height))
            path.addLine(to: CGPoint(x: 0, y: size.height))
            path.closeSubpath()
            return path
        }
        context.fill(wave(base: 62, amp: v.amp * 0.7, phase: 1.3, seconds: 7.5), with: .color(Color(hex: 0x3B727B)))
        context.fill(wave(base: 78, amp: v.amp, phase: 0, seconds: 4.5), with: .color(Color(hex: 0x18343F)))
    }

    // MARK: the mountains

    private static let farPoints: [(Double, Double)] = [
        (0, 112), (60, 84), (120, 98), (190, 46), (235, 70), (300, 30), (350, 58), (405, 44), (470, 8), (540, 60), (600, 48),
        (655, 80), (720, 36), (780, 62), (850, 22), (910, 66), (980, 50), (1040, 82), (1110, 40), (1160, 64), (1200, 56)]
    private static let midPoints: [(Double, Double)] = [
        (0, 138), (80, 104), (150, 120), (240, 66), (320, 112), (400, 92), (470, 124), (560, 58), (650, 110), (730, 90),
        (810, 126), (900, 72), (990, 116), (1070, 96), (1140, 124), (1200, 100)]

    private static func range(_ points: [(Double, Double)]) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: points[0].0, y: points[0].1))
        for p in points.dropFirst() { path.addLine(to: CGPoint(x: p.0, y: p.1)) }
        path.addLine(to: CGPoint(x: 1_200, y: 170))
        path.addLine(to: CGPoint(x: 0, y: 170))
        path.closeSubpath()
        return path
    }

    /// A shadow down the right-hand face of every peak.
    private static func shade(_ points: [(Double, Double)]) -> Path {
        var path = Path()
        for i in 1..<(points.count - 1) {
            let a = points[i - 1], p = points[i], b = points[i + 1]
            guard p.1 < a.1, p.1 < b.1 else { continue }
            path.move(to: CGPoint(x: p.0, y: p.1))
            path.addLine(to: CGPoint(x: b.0, y: b.1))
            path.addLine(to: CGPoint(x: p.0 + (b.0 - p.0) * 0.3, y: 170))
            path.closeSubpath()
        }
        return path
    }

    private static let far = range(farPoints), mid = range(midPoints)
    private static let farShade = shade(farPoints), midShade = shade(midPoints)

    private static let near: Path = {
        var path = Path()
        path.move(to: CGPoint(x: 0, y: 152))
        path.addCurve(to: CGPoint(x: 330, y: 150), control1: CGPoint(x: 120, y: 138), control2: CGPoint(x: 220, y: 146))
        path.addCurve(to: CGPoint(x: 700, y: 146), control1: CGPoint(x: 440, y: 154), control2: CGPoint(x: 560, y: 136))
        path.addCurve(to: CGPoint(x: 1_200, y: 140), control1: CGPoint(x: 840, y: 156), control2: CGPoint(x: 960, y: 156))
        path.addLine(to: CGPoint(x: 1_200, y: 170))
        path.addLine(to: CGPoint(x: 0, y: 170))
        path.closeSubpath()
        return path
    }()

    private static let trees: Path = {
        var random = Lehmer(seed: 5)
        var path = Path()
        for _ in 0..<46 {
            let x = random.next() * 1_200, h = 9 + random.next() * 12, y = 150 + random.next() * 14
            path.move(to: CGPoint(x: x, y: y - h))
            path.addLine(to: CGPoint(x: x + h * 0.38, y: y))
            path.addLine(to: CGPoint(x: x - h * 0.38, y: y))
            path.closeSubpath()
        }
        return path
    }()

    static func mountains(_ context: inout GraphicsContext, _ size: CGSize, _ v: SceneValues, time: Double, part: Part = .all) {
        // the drawing is 1200 by 170; it fills the bottom of the card, centred, cropped at the sides
        let band = mountainBand
        let scale = max(size.width / 1_200, band / 170)
        let fit = CGAffineTransform(translationX: (size.width - 1_200 * scale) / 2, y: size.height - 170 * scale)
            .scaledBy(x: scale, y: scale)

        func layer(_ shape: Path, rock: UInt32, snowLine: Double, snowColor: UInt32, shadow: Path) {
            let outline = shape.applying(fit)
            context.fill(outline, with: .color(Color(hex: rock)))
            var white = context
            white.clip(to: Path(CGRect(x: 0, y: 0, width: 1_200, height: snowLine)).applying(fit))
            white.fill(outline, with: .color(Color(hex: snowColor)))
            var dark = context
            dark.clip(to: outline)
            dark.fill(shadow.applying(fit), with: .color(Color(hex: 0x1D2943, opacity: 0.2)))
        }

        if part != .front { layer(far, rock: 0x8C9DBE, snowLine: v.capFar, snowColor: 0xF6F8FC, shadow: farShade) }

        if part != .front, v.fog > 0.01 {       // two bands of mist that drift across the range, thick in the middle and gone at their edges
            let white = Color(hex: 0xF3F5F9)
            func band(y: Double, height: Double, sway: Double) {
                let rect = CGRect(x: -300 + sway, y: y - height * 0.45, width: 1_800, height: height * 1.9).applying(fit)
                let thick = Gradient(stops: [.init(color: white.opacity(0), location: 0), .init(color: white.opacity(v.fog), location: 0.5),
                                             .init(color: white.opacity(0), location: 1)])
                // the far ends thin out too, with the sway
                var mist = context
                mist.clipToLayer { layer in
                    layer.fill(Path(rect), with: .linearGradient(
                        Gradient(colors: [.clear, .white, .white, .clear]),
                        startPoint: CGPoint(x: rect.minX, y: 0), endPoint: CGPoint(x: rect.maxX, y: 0)))
                }
                mist.fill(Path(rect), with: .linearGradient(thick, startPoint: CGPoint(x: 0, y: rect.minY), endPoint: CGPoint(x: 0, y: rect.maxY)))
            }
            band(y: 70, height: 46, sway: 90 * sin(time * .pi / 10))
            band(y: 104, height: 40, sway: -90 * sin(time * .pi / 13))
        }

        if part != .front { layer(mid, rock: 0x51628B, snowLine: v.capMid, snowColor: 0xE2E9F5, shadow: midShade) }
        guard part != .back else { return }
        context.fill(near.applying(fit), with: .color(Color(hex: 0x263250)))
        context.fill(trees.applying(fit), with: .color(Color(hex: 0x1A243B)))

        snow(&context, size, strength: v.snow, wind: v.wind, time: time)
        rain(&context, size, strength: v.rain, time: time, ink: Color(hex: 0x1D2943))
    }
}
