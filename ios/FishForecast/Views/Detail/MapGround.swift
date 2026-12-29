import MapKit
import SwiftUI

/// What the map is made of.
enum MapLook: String, CaseIterable, Sendable {
    case map
    case satellite

    /// The reader's choice is kept per side: a satellite picture of a beach says other things than one of a mountain.
    static func key(_ world: World) -> String { "mapLook.\(world.rawValue)" }
}

/// How the map stands: how near it is, and where its middle lies from the place, in web-map pixels of zoom
/// 14 (east and south count up), the unit the page and the wave map's ground use.
struct MapPose: Equatable {
    var zoom: Double
    var x = 0.0
    var y = 0.0
}

/// The room the map can be moved in. Like the page's `MAP_FIELD`: 1800 by 960 web-map pixels of zoom 14 to
/// either side of the place, which is the field the wave map is worked out for (about 21 by 11 km). Nearer
/// in, the same field is more points, so there is more room to move in.
enum MapField {
    static let half = CGSize(width: 1800, height: 960)

    /// Nearest out, at first, nearest in: the page's `MAP_Z`.
    static func zooms(_ world: World) -> (out: Double, first: Double, near: Double) {
        world == .ski ? (12, 13, 17) : (12, 14, 18)
    }

    static func kept(_ pose: MapPose, size: CGSize, world: World) -> MapPose {
        let range = zooms(world)
        var pose = pose
        pose.zoom = max(range.out, min(range.near, pose.zoom))
        let k = pow(2, pose.zoom - 14)
        let roomX = max(0, half.width - size.width / (2 * k)), roomY = max(0, half.height - size.height / (2 * k))
        pose.x = max(-roomX, min(roomX, pose.x))
        pose.y = max(-roomY, min(roomY, pose.y))
        return pose
    }
}

/// What the map tells the things drawn over it, and what they can ask of it. The place's position changes on
/// every frame of a drag, so it is an observable of its own, read by the arrows alone.
@MainActor
@Observable
final class MapStage {
    /// Where the place is in the map's card right now; nil while the map stands as it was made.
    var anchor: CGPoint?
    /// The same once the map has come to rest: the labels are laid out afresh for it then, and not on the way.
    var rest: CGPoint?
    /// Whether the map was moved or zoomed away from how it started.
    var moved = false
    /// The swell whose streaks are on the map; nil without a wave map.
    var waves: SeaSwell?
    /// Whether the map is saying how to move it up and down (see `MapHint`).
    var hinting = false
    /// The map in a line, for the tests: zoom, where its middle lies, what it is made of, the swell drawn.
    var state = ""
    @ObservationIgnored fileprivate weak var ground: MapGroundView?

    /// Where the labels and the arrows are, from the place: the wave map is thinned under them.
    func hush(_ quiet: SeaQuiet) { ground?.hush(quiet) }

    /// Back to how the map started.
    func recentre() { ground?.recentre() }

    /// A step nearer or further, about the middle.
    func zoom(by steps: Double) { ground?.nudge(steps) }
}

/// The ground of a place's map: Apple's map, which a finger can move and pinch inside the field around the
/// place, and on a surf spot the wave map over it.
///
/// Whose a stroke on the map is, is decided here and not by MapKit, whose own gestures take every stroke:
/// the map is a third of a screen that scrolls up and down, and a thumb on its way past must not be caught.
/// - One finger that sets off up or down scrolls the page, as anywhere else; the map keeps still.
/// - One finger that sets off sideways moves the map, and goes on moving it whichever way it turns.
/// - Two fingers move the map any way and pinch it nearer or further, about the point between them.
/// - Two taps bring it a step nearer; one tap is the card's (the notes of the hour).
/// - A finger that sets off up or down on a map it was moving within the last 20 seconds still scrolls the
///   page, and the map says "Use two fingers to move the map" for a moment.
/// It is the page's rule for touch, so the two answer a hand the same way. A sideways stroke here does not
/// turn the day: on the map it means the map.
struct MapGround: UIViewRepresentable {
    let place: Place
    let look: MapLook
    let dark: Bool
    /// The swell of the hour the map is about, and its height at sea; nil on the mountain and without waves.
    let swell: SeaSwell?
    let high: Double
    /// Reduce Motion.
    let still: Bool
    /// Whether something lies over the whole of it: the notes of the hour, or a sheet over the page.
    var covered = false
    /// Whether the phone asks for less (`Power`).
    var sparing = false
    let stage: MapStage
    let engine: SeaEngine
    let tap: () -> Void

    func makeUIView(context: Context) -> MapGroundView {
        MapGroundView(place: place, stage: stage, engine: engine)
    }

    func updateUIView(_ view: MapGroundView, context: Context) {
        view.tapped = tap
        view.covered = covered
        view.set(look: look, dark: dark, swell: swell, high: high, still: still, sparing: sparing)
    }

    static func dismantleUIView(_ view: MapGroundView, coordinator: ()) {
        view.close()
    }
}

final class MapGroundView: UIView, MKMapViewDelegate, UIGestureRecognizerDelegate {
    private let map = MKMapView()
    private let water = UIView()
    private var drawing: SeaDrawing?
    private let world: World
    private let coordinate: CLLocationCoordinate2D
    private let spot: MKMapPoint
    private let stage: MapStage
    private var pose: MapPose
    private var applied = CGSize.zero
    private var look: MapLook?
    private var swell: SeaSwell?
    var tapped: () -> Void = {}

    private let pan = UIPanGestureRecognizer()
    private let pinch = UIPinchGestureRecognizer()
    private let touch = UITapGestureRecognizer()
    private var panned = CGPoint.zero
    private var pinched = 1.0
    private var firstTap: (at: CFTimeInterval, point: CGPoint)?
    private var single: DispatchWorkItem?
    /// What moves the map when no finger does: a glide to a pose, or the run-out of a stroke.
    private var link: CADisplayLink?
    private var motion: ((CFTimeInterval) -> MapPose?)?

    /// Map points in a web-map pixel of zoom 14: MapKit's world is 2^28 points across, the web's 2^22 pixels there.
    private static let pixel = 64.0

    init(place: Place, stage: MapStage, engine: SeaEngine) {
        world = place.world
        coordinate = CLLocationCoordinate2D(latitude: place.latitude ?? 0, longitude: place.longitude ?? 0)
        spot = MKMapPoint(coordinate)
        self.stage = stage
        var pose = MapPose(zoom: MapField.zooms(place.world).first)
        #if DEBUG || TRACE
        // `-mapZoom 16` starts a launch nearer or further, for screenshots (the page's `#mapz=`)
        let asked = UserDefaults.standard.double(forKey: "mapZoom")
        if asked > 0 { pose.zoom = asked }
        #endif
        self.pose = pose
        super.init(frame: .zero)
        clipsToBounds = true
        stage.ground = self

        // MapKit only draws: every stroke is read here (see `MapGround`)
        map.isUserInteractionEnabled = false
        map.showsCompass = false
        map.showsScale = false
        map.delegate = self
        addSubview(map)
        water.isUserInteractionEnabled = false
        water.clipsToBounds = true
        addSubview(water)
        if place.world == .surf {
            let drawing = SeaDrawing(host: water.layer, engine: engine, id: place.id, latitude: coordinate.latitude)
            drawing.shown = { [weak self] swell in
                self?.stage.waves = swell
                self?.tell()
            }
            self.drawing = drawing
        }

        pan.maximumNumberOfTouches = 2
        pan.delegate = self
        pan.addTarget(self, action: #selector(drag))
        addGestureRecognizer(pan)
        pinch.delegate = self
        pinch.addTarget(self, action: #selector(squeeze))
        addGestureRecognizer(pinch)
        touch.delegate = self
        touch.addTarget(self, action: #selector(tap))
        addGestureRecognizer(touch)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("not from a file") }

    func close() {
        halt()
        page?.panGestureRecognizer.removeTarget(self, action: #selector(pageScrolls(_:)))
        hintOff?.cancel()
        unwatch()
        single?.cancel()
        drawing?.stop()
    }

    func hush(_ quiet: SeaQuiet) {
        if let drawing, drawing.quiet != quiet { drawing.quiet = quiet }
    }

    func set(look: MapLook, dark: Bool, swell: SeaSwell?, high: Double, still: Bool, sparing: Bool) {
        if look != self.look {
            self.look = look
            // the mountain keeps its relief in both; names stay, the shops and the traffic do not
            let relief: MKMapConfiguration.ElevationStyle = world == .ski ? .realistic : .flat
            switch look {
            case .map:
                let style = MKStandardMapConfiguration(elevationStyle: relief)
                style.pointOfInterestFilter = .excludingAll
                map.preferredConfiguration = style
            case .satellite:
                let style = MKHybridMapConfiguration(elevationStyle: relief)
                style.pointOfInterestFilter = .excludingAll
                style.showsTraffic = false
                map.preferredConfiguration = style
            }
        }
        self.swell = swell
        if let drawing {
            drawing.tone = look == .satellite ? .satellite : dark ? .darkMap : .paleMap
            drawing.still = still
            drawing.sparing = sparing
            drawing.running = inSight
            drawing.show(swell, high: high)
        }
        tell()
    }

    /// How much of the map's foot at the head of the page counts for nothing.
    private static let sliver: CGFloat = 44
    /// Whether something lies over the whole map. It is no longer in sight then, wherever it stands.
    var covered = false

    /// Whether any of the map is on the screen, with the app in front: the streaks only run then.
    private var inSight: Bool {
        guard let window, !isHidden, !covered, front else { return false }
        // what the page shows of itself: under its bars (the strip of days is one of them) a map is not in sight,
        // nor is its last strip at the head of the page, which the small map lies on by then (`MapPin.zone`)
        var view = superview
        while let now = view {
            if let page = now as? UIScrollView {
                var seen = page.bounds.inset(by: page.adjustedContentInset)
                seen.origin.y += Self.sliver
                seen.size.height -= Self.sliver
                return convert(bounds, to: page).intersects(seen)
            }
            view = now.superview
        }
        return convert(bounds, to: window).intersects(window.bounds.inset(by: window.safeAreaInsets))
    }

    /// Whether the map is in sight is asked when something could have changed it: the page scrolled or was put
    /// somewhere by a link, what is in it grew or shrank, the app left or came back. (It was asked four times a
    /// second before, which woke the phone as often for as long as a place stood open, whatever was being read.)
    private var watches: [NSKeyValueObservation] = []
    /// Whether the app is in front.
    private var front = UIApplication.shared.applicationState == .active
    private var asked = false

    private func watch(_ page: UIScrollView?) {
        unwatch()
        front = UIApplication.shared.applicationState == .active
        let center = NotificationCenter.default
        center.addObserver(self, selector: #selector(leaves), name: UIApplication.willResignActiveNotification, object: nil)
        center.addObserver(self, selector: #selector(comes), name: UIApplication.didBecomeActiveNotification, object: nil)
        guard let page else { return }
        watches = [page.observe(\.contentOffset) { [weak self] _, _ in MainActor.assumeIsolated { self?.checkSight() } },
                   page.observe(\.contentSize) { [weak self] _, _ in MainActor.assumeIsolated { self?.checkSight() } }]
    }

    private func unwatch() {
        watches = []
        NotificationCenter.default.removeObserver(self)
        NSObject.cancelPreviousPerformRequests(withTarget: self)
    }

    @objc private func leaves() { front = false; checkSight() }
    @objc private func comes() { front = true; checkSight() }

    /// Asks once the page has laid out what it is doing now, and once more when a move that ends without another
    /// step (a card above that grew into its height) has ended.
    private func checkSight() {
        guard drawing != nil, !asked else { return }
        asked = true
        DispatchQueue.main.async { [weak self] in
            MainActor.assumeIsolated { self?.ask() }
        }
        NSObject.cancelPreviousPerformRequests(withTarget: self, selector: #selector(ask), object: nil)
        perform(#selector(ask), with: nil, afterDelay: 0.5, inModes: [.common])
    }

    @objc private func ask() {
        asked = false
        guard let drawing else { return }
        let now = inSight
        if drawing.running != now { drawing.running = now }
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        unwatch()
        page?.panGestureRecognizer.removeTarget(self, action: #selector(pageScrolls(_:)))
        page = nil
        var view = superview
        while let now = view, window != nil {
            if let scroll = now as? UIScrollView {
                scroll.panGestureRecognizer.addTarget(self, action: #selector(pageScrolls(_:)))
                page = scroll
                break
            }
            view = now.superview
        }
        guard let drawing else { return }
        if window != nil {
            watch(page)
            checkSight()          // (where it lies in the page is known once that is laid out)
        }
        drawing.running = inSight
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        checkSight()
        map.frame = bounds
        water.frame = bounds
        if bounds.size != applied, bounds.width > 1, bounds.height > 1 {
            applied = bounds.size
            apply(pose)
            rest()
        }
    }

    // MARK: the pose

    private var start: MapPose { MapPose(zoom: MapField.zooms(world).first) }

    private func apply(_ wanted: MapPose) {
        guard bounds.width > 1, bounds.height > 1 else { return }
        pose = MapField.kept(wanted, size: bounds.size, world: world)
        let across = pow(2, 20 - pose.zoom)        // map points in a point of the screen
        let rect = MKMapRect(x: spot.x + pose.x * Self.pixel - bounds.width * across / 2, y: spot.y + pose.y * Self.pixel - bounds.height * across / 2,
                             width: bounds.width * across, height: bounds.height * across)
        map.setVisibleMapRect(rect, animated: false)
        follow()
    }

    /// Reads off the map where it stands, and puts what lies on it there.
    private func follow() {
        guard bounds.width > 1, map.visibleMapRect.width > 0 else { return }
        let origin = map.convert(coordinate, toPointTo: self)
        guard origin.x.isFinite, origin.y.isFinite else { return }
        let projection = MapProjection(origin: origin, k: bounds.width / map.visibleMapRect.width * Self.pixel)
        drawing?.moved(projection, size: bounds.size, scale: window?.screen.scale ?? traitCollection.displayScale)
        if stage.anchor != origin { stage.anchor = origin }
    }

    func mapViewDidChangeVisibleRegion(_ mapView: MKMapView) {
        follow()
    }

    private var busy: Bool {
        motion != nil || pan.state == .began || pan.state == .changed || pinch.state == .began || pinch.state == .changed
    }

    /// The map has come to rest: the labels may be laid out for where the place is now.
    private func rest() {
        guard !busy else { return }
        drawing?.held = false
        follow()
        stage.rest = stage.anchor
        let moved = abs(pose.zoom - start.zoom) > 0.02 || abs(pose.x) > 1 || abs(pose.y) > 1
        if stage.moved != moved { stage.moved = moved }
        tell()
        Trace.log("map rest \(stage.state)")
    }

    private func tell() {
        var state = String(format: "z=%.2f x=%.0f y=%.0f", pose.zoom, pose.x, pose.y) + " look=\(look?.rawValue ?? "")"
        if let waves = stage.waves { state += " sea=\(waves.direction)/\(waves.period)" }
        if stage.state != state { stage.state = state }
    }

    /// Zooms by so many steps about a point of the map, which stays under the finger.
    private func zoomed(_ pose: MapPose, by steps: Double, about point: CGPoint) -> MapPose {
        let range = MapField.zooms(world)
        var next = pose
        next.zoom = max(range.out, min(range.near, pose.zoom + steps))
        let k = pow(2, pose.zoom - 14), k2 = pow(2, next.zoom - 14)
        let dx = point.x - bounds.width / 2, dy = point.y - bounds.height / 2
        next.x = pose.x + dx / k - dx / k2
        next.y = pose.y + dy / k - dy / k2
        return next
    }

    // MARK: moving by itself

    private func halt() {
        link?.invalidate()
        link = nil
        motion = nil
    }

    private func move(_ motion: @escaping (CFTimeInterval) -> MapPose?) {
        halt()
        self.motion = motion
        drawing?.held = true
        let link = CADisplayLink(target: self, selector: #selector(tick(_:)))
        link.add(to: .main, forMode: .common)
        self.link = link
    }

    @objc private func tick(_ link: CADisplayLink) {
        if let next = motion?(link.targetTimestamp) {
            apply(next)
        } else {
            halt()
            rest()
        }
    }

    private func glide(to target: @escaping (Double) -> MapPose, seconds: Double) {
        if UIAccessibility.isReduceMotionEnabled {
            apply(target(1))
            rest()
            return
        }
        let began = CACurrentMediaTime()
        var done = false
        move { now in
            if done { return nil }
            let t = min(1, max(0, (now - began) / seconds))
            done = t >= 1
            return target(1 - pow(1 - t, 3))
        }
    }

    func recentre() {
        let from = pose, to = start
        glide(to: { t in MapPose(zoom: from.zoom + (to.zoom - from.zoom) * t, x: from.x + (to.x - from.x) * t, y: from.y + (to.y - from.y) * t) }, seconds: 0.45)
    }

    func nudge(_ steps: Double) {
        let from = pose, middle = CGPoint(x: bounds.midX, y: bounds.midY)
        glide(to: { [weak self] t in self?.zoomed(from, by: steps * t, about: middle) ?? from }, seconds: 0.3)
    }

    // MARK: fingers

    @objc private func drag() {
        switch pan.state {
        case .began:
            halt()
            single?.cancel()
            panned = .zero
            used = CACurrentMediaTime()
            if stage.hinting { stage.hinting = false }
            drawing?.held = true
            Trace.log("map drag began touches=\(pan.numberOfTouches)")
        case .changed:
            let now = pan.translation(in: self), k = pow(2, pose.zoom - 14)
            var next = pose
            next.x -= (now.x - panned.x) / k
            next.y -= (now.y - panned.y) / k
            panned = now
            apply(next)
        case .ended:
            // let go with a speed, the map runs out like any scrolled thing
            var speed = pan.velocity(in: self)
            if hypot(speed.x, speed.y) > 220, pinch.state != .began, pinch.state != .changed, !UIAccessibility.isReduceMotionEnabled {
                var last = CACurrentMediaTime()
                move { [weak self] now in
                    guard let self else { return nil }
                    let dt = min(0.05, max(0, now - last))
                    last = now
                    let k = pow(2, pose.zoom - 14)
                    var next = pose
                    next.x -= speed.x * dt / k
                    next.y -= speed.y * dt / k
                    let slow = pow(0.996, dt * 1000)
                    speed.x *= slow
                    speed.y *= slow
                    let kept = MapField.kept(next, size: bounds.size, world: world)
                    if hypot(speed.x, speed.y) < 24 || (kept.x == pose.x && kept.y == pose.y) { return nil }
                    return kept
                }
            } else {
                rest()
            }
        case .cancelled, .failed:
            rest()
        default:
            break
        }
    }

    @objc private func squeeze() {
        switch pinch.state {
        case .began:
            halt()
            single?.cancel()
            pinched = 1
            used = CACurrentMediaTime()
            if stage.hinting { stage.hinting = false }
            drawing?.held = true
            holdPage()
            Trace.log("map pinch began")
        case .changed:
            guard pinch.scale > 0 else { return }
            let steps = log2(pinch.scale / pinched)
            pinched = pinch.scale
            apply(zoomed(pose, by: steps, about: pinch.location(in: self)))
        case .ended, .cancelled, .failed:
            Trace.log("map pinch ended")
            rest()
        default:
            break
        }
    }

    /// A page that had begun to scroll under two fingers stops: they are the map's.
    private func holdPage() {
        var view = superview
        while let now = view {
            if let scroll = now as? UIScrollView, scroll.panGestureRecognizer.isEnabled {
                scroll.panGestureRecognizer.isEnabled = false
                scroll.panGestureRecognizer.isEnabled = true
            }
            view = now.superview
        }
    }

    /// One tap is the card's, two are the map's. The first waits a moment for the second, which is why the
    /// notes come a quarter of a second after the finger: sooner, every double tap would open them on its way.
    @objc private func tap() {
        guard touch.state == .ended else { return }
        let now = CACurrentMediaTime(), point = touch.location(in: self)
        if let first = firstTap, now - first.at < 0.3, hypot(point.x - first.point.x, point.y - first.point.y) < 36 {
            firstTap = nil
            single?.cancel()
            let from = pose
            used = CACurrentMediaTime()
            Trace.log("map double tap")
            glide(to: { [weak self] t in self?.zoomed(from, by: t, about: point) ?? from }, seconds: 0.3)
            return
        }
        firstTap = (now, point)
        let work = DispatchWorkItem { [weak self] in
            MainActor.assumeIsolated {
                self?.firstTap = nil
                self?.tapped()
            }
        }
        single = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.26, execute: work)
    }

    override func gestureRecognizerShouldBegin(_ recognizer: UIGestureRecognizer) -> Bool {
        guard recognizer === pan else { return true }
        if pan.numberOfTouches >= 2 { return true }
        // one finger: only a stroke that sets off sideways, and not from the left edge, which goes back a screen
        let speed = pan.velocity(in: self)
        if abs(speed.x) > abs(speed.y) { return pan.location(in: nil).x > 28 }
        return false        // up or down: the page's
    }

    /// The page has begun to scroll. Under a finger that set off on a map it was moving a moment ago, the
    /// finger most likely meant the map, and is told how; a thumb that only scrolls past is told nothing.
    /// (The page's own recogniser is listened to, because it takes such a stroke before this view is asked.)
    @objc private func pageScrolls(_ page: UIPanGestureRecognizer) {
        if page.state == .began, page.numberOfTouches == 1, bounds.contains(page.location(in: self)), CACurrentMediaTime() - used < 20 {
            Trace.log("map hint")
            hint()
        } else if stage.hinting, page.state == .ended || page.state == .cancelled {
            hint()      // it stays for as long as the stroke lasts, and a moment more to be read
        }
    }

    private weak var page: UIScrollView?

    /// When a finger last moved or pinched the map.
    private var used = -1e9
    private var hintOff: DispatchWorkItem?

    private func hint() {
        stage.hinting = true
        hintOff?.cancel()
        let off = DispatchWorkItem { [weak self] in MainActor.assumeIsolated { self?.stage.hinting = false } }
        hintOff = off
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.8, execute: off)
    }

    func gestureRecognizer(_ recognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool {
        // Moving and pinching are one gesture of two fingers. And a pinch is let begin whatever else has begun:
        // two fingers that set off together are often read as a scroll first, and the pinch then stops that
        // scroll (`holdPage`) instead of being kept out by it.
        recognizer === pinch || (recognizer === pan && other === pinch)
    }
}
