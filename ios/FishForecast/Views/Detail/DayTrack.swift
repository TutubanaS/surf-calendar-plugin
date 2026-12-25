import QuartzCore
import SwiftUI

/// Where the days of a place's screen are scrolled to, as one number: 2 is the third day, 2.5 half-way to the
/// fourth. The strip of days and the charts are rows over the same days, so each is placed from this number
/// by a multiplication (the strip by the width of a day, the charts by the width of a page). They cannot
/// drift apart, and neither moves the other through the screen's state, which is what made them jump.
///
/// The row under the finger leads: it reports where it is, and the other row is put there in the same frame.
/// A tap has no finger to follow, so the track moves the number itself along a spring and both rows follow.
@MainActor
final class DayTrack: NSObject {
    enum Row: Hashable {
        case strip, charts
        /// The strip of days where it stands under the photograph of a place, in the page. The one in the bar
        /// takes over from it as it gets there; both are always on the same day.
        case banner
        /// The words of the day card: they slide sideways with the days, a page a day, and never lead.
        case words
        /// Not a row: a finger dragged across the screen itself. It leads the way a row does.
        case hand
    }

    /// Which row a finger is on and where that row is. It is a thing of its own so that the rule for where a
    /// let-go row comes to rest (`DayStops`), which SwiftUI calls outside the main actor's checks, can read it.
    final class Lead: @unchecked Sendable {
        fileprivate(set) var row: Row?
        fileprivate(set) var progress: CGFloat = 0
        /// Where each row itself last said it was, whoever moved it.
        fileprivate(set) var seen: [Row: CGFloat] = [:]
        /// The day the rows were resting on when the move under way began: a page goes one day from there at most.
        fileprivate(set) var origin = 0
        /// The row the rule last saw let go, the day it sent it to, and the speed it had, in days a second.
        fileprivate(set) var released: Row?
        fileprivate(set) var stop: Int?
        fileprivate(set) var speed: CGFloat = 0
    }

    private(set) var progress: CGFloat {
        didSet {
            lead.progress = progress
            // a row pulled past its end moves nothing else, so that is not yet leaving the day
            if !away, abs(bounded(progress) - home) > 0.004 {
                away = true
                Trace.log("track left")
                left?()
            }
        }
    }
    private(set) var count: Int
    /// The day in the middle, as the rest of the screen has been told.
    private(set) var middle: Int
    let lead = Lead()
    private var leader: Row? {
        get { lead.row }
        set { lead.row = newValue }
    }
    private var movers: [Row: (CGFloat) -> Void] = [:]
    /// When a finger was last on each row.
    private var touches: [Row: CFTimeInterval] = [:]
    /// Where the track was when a drag across the screen began.
    private var anchor: CGFloat = 0
    private var glide: Glide?
    private var speed: CGFloat = 0
    /// The rows have come to rest on a day. This is the moment for work that would make a moving row
    /// stumble: redrawing the rest of the screen for the new day waits for it.
    var rested: ((Int) -> Void)?
    /// The rows have set off from the day they were resting on, whoever moves them: a finger on a row or on
    /// the screen, a tap gliding to another day. With `rested` it brackets every move; the charts are on the
    /// one scale of the whole forecast between the two.
    var left: (() -> Void)?
    /// The day the rows last rested on, and whether they are away from it.
    private var home: CGFloat
    private var away = false
    /// Something that is not a row is still being moved by hand (the table): rest is not yet the end of it.
    var held = false
    /// The day was chosen by reading along the table: the table stays where the hand left it.
    var quiet = false
    /// The speed of the row under the finger, in days a second, and when it last reported.
    private var hand: CGFloat = 0
    private var sampled: CFTimeInterval?
    /// Seconds the glide has been moving, and the frame it was last moved for.
    private var elapsed: CFTimeInterval = 0
    private var lastTick: CFTimeInterval?
    private var link: CADisplayLink?

    init(count: Int, index: Int) {
        self.count = max(1, count)
        middle = min(max(index, 0), max(0, count - 1))
        progress = CGFloat(middle)
        home = CGFloat(middle)
        lead.progress = progress
        lead.origin = middle
    }

    // MARK: rows

    /// A row is on screen, or its steps have another width. `move` puts it at a place on the track; it is put
    /// where the track is at once, unless a finger is moving it: then it is where it should be already.
    func attach(_ row: Row, move: @escaping (CGFloat) -> Void) {
        movers[row] = move
        if leader != row { move(bounded(progress)) }
    }

    func detach(_ row: Row) {
        movers[row] = nil
        lead.seen[row] = nil
        touches[row] = nil
        if leader == row { leader = nil }
    }

    /// A finger is on a row. The row's own touch says so at once; its scroll view only once the move is under way.
    func touched(_ row: Row) {
        touches[row] = CACurrentMediaTime()
    }

    /// A row's scroll view says what it is doing. Returns the day a hand's move comes to rest on.
    func phase(_ row: Row, _ phase: ScrollPhase) -> Int? {
        Trace.log("track \(row) phase=\(phase) speed=\(Trace.p(hand))")
        switch phase {
        case .tracking, .interacting:
            stop()
            if let old = leader, old != row { movers[old]?(bounded(progress)) }      // a second finger: the first row lets go
            if leader != row {
                hand = 0
                sampled = nil
                lead.origin = nearest(progress)
            }
            leader = row
            lead.stop = nil
            lead.released = nil
            return nil
        case .decelerating:
            // Let go. The rule has said which day the row is going to; the track takes it there itself, from
            // the speed it has, in a third of a second. Left to coast there, a row takes more than a second
            // over the last few points.
            // A quick flick is over before the scroll view has said a finger was on it: the row then never
            // led, but the rule saw it let go, and that is enough to take it from here.
            guard leader == row || (leader == nil && glide == nil && lead.released == row), let rest = lead.stop else { return nil }
            var speed = lead.speed
            if leader == row, let last = sampled { speed = CACurrentMediaTime() - last > 0.08 ? 0 : hand }      // held still before letting go
            if let at = lead.seen[row] { progress = at }
            lead.released = nil
            go(to: rest, speed: speed)
            return rest
        case .idle:
            guard leader == row else {
                // at rest and led by nobody: a row that is not where the track is, is put there
                if leader == nil, glide == nil, let at = lead.seen[row], abs(at - bounded(progress)) > 0.01 { movers[row]?(bounded(progress)) }
                return nil
            }
            leader = nil
            let rest = nearest(progress)
            middle = rest
            lead.origin = rest
            if abs(progress - CGFloat(rest)) > 0.002 {
                go(to: rest)             // held between two days and let go: on to the nearer one
            } else {
                place(CGFloat(rest), except: row)
                arrive(rest)
            }
            return rest
        default:
            return nil
        }
    }

    /// The leading row reports where it is. Returns the day that has just come to the middle, if another did.
    func moved(_ row: Row, to value: CGFloat) -> Int? {
        guard value.isFinite else { return nil }
        lead.seen[row] = value
        if leader == nil, glide == nil, abs(value - bounded(progress)) > 0.04,
           let touch = touches[row], CACurrentMediaTime() - touch < 1.5 {
            // It moved, not because the track moved it, and a finger was just on it. The scroll view says so
            // itself, but late, and a quick flick is over before it does. The row leads from here. (Without
            // the finger it is the scroll view settling its own layout, which is not a move to follow.)
            leader = row
            lead.stop = nil
            hand = 0
            sampled = nil
        }
        guard leader == row else { return nil }
        return led(row, to: value)
    }

    /// The leader, a row or the hand, is at `value`: everything else is put there.
    private func led(_ row: Row, to value: CGFloat) -> Int? {
        // how fast the hand is moving the row, evened out over a few frames: the speed it is let go at
        let time = CACurrentMediaTime()
        if let last = sampled, time - last > 0.001 { hand = hand * 0.4 + (value - progress) / CGFloat(time - last) * 0.6 }
        sampled = time
        place(value, except: row)
        // a little past half-way before the day changes, so a finger resting on the line does not flip it back and forth
        guard abs(value - CGFloat(middle)) > 0.55 else { return nil }
        let now = nearest(value)
        guard now != middle else { return nil }
        middle = now
        return now
    }

    // MARK: a finger on the screen itself

    /// A sideways drag began somewhere on the screen that is not a row of days.
    func dragBegan() {
        stop()
        if let old = leader, old != .hand { movers[old]?(bounded(progress)) }
        leader = .hand
        lead.stop = nil
        lead.released = nil
        hand = 0
        sampled = nil
        anchor = bounded(progress)
    }

    /// The drag has moved `days` from where it began: a screen's width is one day. Past the first and the
    /// last day it gives, a third as far. Returns the day that has just come to the middle, if another did.
    func drag(to days: CGFloat) -> Int? {
        guard leader == .hand, days.isFinite else { return nil }
        var value = anchor + days
        let last = CGFloat(count - 1)
        if value < 0 { value /= 3 } else if value > last { value = last + (value - last) / 3 }
        return led(.hand, to: value)
    }

    /// The finger is off the screen. `days` is where the drag would have ended, carried on by its speed. The
    /// rows go to the nearest day to that, never more than one from where the drag began. Returns that day.
    func dragEnded(at days: CGFloat) -> Int? {
        guard leader == .hand else { return nil }
        let landing = (anchor + (days.isFinite ? days : 0)).rounded()
        let rest = Int(min(max(landing, max(0, anchor - 1)), min(CGFloat(count - 1), anchor + 1)))
        if let last = sampled, CACurrentMediaTime() - last > 0.08 { hand = 0 }
        go(to: rest, speed: hand)
        return rest
    }

    // MARK: moves without a finger

    /// A tap, or a day chosen somewhere else: every row slides to it together.
    func go(to index: Int, animated: Bool = true, speed released: CGFloat? = nil) {
        let target = CGFloat(min(max(index, 0), count - 1))
        leader = nil
        lead.stop = nil
        lead.released = nil
        middle = Int(target)
        lead.origin = middle
        guard animated, abs(progress - target) > 0.0005 else {
            stop()
            place(target)
            arrive(Int(target))
            return
        }
        Trace.log("track go \(Int(target)) from=\(String(format: "%.3f", progress))")
        glide = Glide(target: target, from: progress - target, speed: released ?? speed)
        elapsed = 0
        lastTick = nil
        if link == nil {
            let link = CADisplayLink(target: self, selector: #selector(step))
            link.preferredFrameRateRange = CAFrameRateRange(minimum: 60, maximum: 120, preferred: 120)
            link.add(to: .main, forMode: .common)
            self.link = link
        }
    }

    /// The days themselves changed (a newer forecast): every row is put on the chosen day without a move.
    func reset(count: Int, index: Int) {
        stop()
        leader = nil
        self.count = max(1, count)
        middle = min(max(index, 0), self.count - 1)
        lead.origin = middle
        home = CGFloat(middle)          // put there, not moved there: nothing is told that the rows left
        away = false
        place(CGFloat(middle))
    }

    func stop() {
        link?.invalidate()
        link = nil
        glide = nil
        speed = 0
    }

    @objc private func step(_ link: CADisplayLink) {
        guard let glide else { return stop() }
        // The glide has a clock of its own that starts with its first frame and moves on by one frame for
        // every frame drawn, whatever the wall clock says. A tap redraws the screen for the new day, which can
        // cost a frame or two just as the spring is at its fastest: the rows then pause for that moment, where
        // following the wall clock made them leap a third of a day to catch up.
        let frame = link.targetTimestamp - link.timestamp
        elapsed += lastTick.map { min(link.targetTimestamp - $0, frame * 1.25) } ?? frame
        lastTick = link.targetTimestamp
        let now = glide.place(at: elapsed)
        if abs(now.value - glide.target) < 0.0005, abs(now.speed) < 0.02 {
            stop()
            place(glide.target)
            arrive(Int(glide.target))
        } else {
            speed = now.speed
            place(now.value)
        }
    }

    // MARK: the number

    /// The rows are at rest on a day.
    private func arrive(_ index: Int) {
        home = CGFloat(index)
        away = false
        rested?(index)
    }

    private func nearest(_ value: CGFloat) -> Int {
        Int(bounded(value).rounded())
    }

    /// A row pulled past its end shows that by itself; the other row stays on the last day.
    private func bounded(_ value: CGFloat) -> CGFloat {
        min(max(value, 0), CGFloat(count - 1))
    }

    private func place(_ value: CGFloat, except row: Row? = nil) {
        progress = value
        let at = bounded(value)
        for (other, move) in movers where other != row { move(at) }
    }

    /// A critically damped spring towards a day. It starts from the speed the number already has, so a tap
    /// during a glide bends the path instead of starting it again.
    private struct Glide {
        let target: CGFloat
        /// How far from the target it starts, in days.
        let from: CGFloat
        /// Days a second at the start.
        let speed: CGFloat
        /// How hard the spring pulls, per second. 18 is within a hundredth of a day after a third of a second.
        let pull: CGFloat

        /// A row let go at speed keeps that speed and only slows down, if the spring pulls between once and
        /// twice the speed over the distance. From rest, or let go the other way, it pulls at full strength.
        init(target: CGFloat, from: CGFloat, speed: CGFloat) {
            self.target = target
            self.from = from
            let distance = abs(from), towards = from < 0 ? speed : -speed
            if distance > 0.001, towards > 0 {
                pull = min(18, max(10, 1.5 * towards / distance))
                let most = pull * distance              // faster than this and it would run past the day
                self.speed = (from < 0 ? 1 : -1) * min(towards, most)
            } else {
                pull = 18
                self.speed = 0
            }
        }

        /// Where it is and how fast, `time` seconds after it set off.
        func place(at time: CFTimeInterval) -> (value: CGFloat, speed: CGFloat) {
            let t = CGFloat(max(0, time))
            let lead = speed + pull * from
            let fade = exp(-pull * t)
            return (target + (from + lead * t) * fade, (lead - pull * (from + lead * t)) * fade)
        }
    }
}

/// The day in the middle of the strip right now, while the rows may still be moving. Only what must follow
/// at once reads it (the strip's own marks and tick, the day card): a view that reads it is redrawn when it
/// changes, and the screen as a whole is not. The screen's chosen day follows when the rows rest.
@MainActor
@Observable
final class DayMarker {
    var index: Int

    init(_ index: Int) { self.index = index }
}

/// The hour under a finger that is held on a chart, while it moves along it. Only what must follow the
/// finger at once reads it (the map and the small map pinned over the forecast, the charts' own line and the
/// readings beside their titles): a view that reads it is drawn again for every hour the finger passes, and
/// the screen as a whole is not. The screen's picked hour follows when the finger lifts.
@MainActor
@Observable
final class HourMarker {
    var live: Int?
}

/// Where a row comes to rest when a finger lets it go: on a whole day.
///
/// SwiftUI also asks this rule about every place the row is put at from code, and a rule that always answers
/// "the nearest day" turns a glide into jumps from day to day. So it only speaks for a row a finger has let
/// go: one that leads the track, or one that is let go with a speed (a place set from code has none; a flick
/// can be over before the track knows a finger was on the row at all).
struct DayStops: ScrollTargetBehavior {
    let row: DayTrack.Row
    let lead: DayTrack.Lead
    /// The width of a day in this row.
    let step: CGFloat
    /// A day at a time, like the pages of the charts. The wheel of days goes as far as a flick carries it.
    var single = false

    func updateTarget(_ target: inout ScrollTarget, context: TargetContext) {
        let speed = context.velocity.dx             // points a millisecond
        guard step > 0, lead.row == row || abs(speed) > 0.01 else { return }
        let last = max(0, context.contentSize.width - context.containerSize.width)
        let at = lead.seen[row] ?? lead.progress
        var stop = (target.rect.origin.x / step).rounded()
        if single {
            // on to the next page with a flick, however short; without one, the nearer page; and never more
            // than a page from where the rows were resting
            if speed > 0.2 { stop = (at + 0.02).rounded(.down) + 1 } else if speed < -0.2 { stop = (at - 0.02).rounded(.up) - 1 } else { stop = at.rounded() }
            stop = min(max(stop, CGFloat(lead.origin - 1)), CGFloat(lead.origin + 1))
        }
        target.rect.origin.x = min(max(0, stop * step), last)
        lead.stop = Int((target.rect.origin.x / step).rounded())
        lead.released = row
        lead.speed = speed * 1_000 / step
    }
}
