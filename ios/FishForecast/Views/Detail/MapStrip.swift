import MapKit
import SwiftUI

/// A small map that stays with the forecast. The big one is far up the page once a finger is on a chart or
/// in the table; this one is pinned under the strip of days from the moment the big one has all but left,
/// and shows the same thing: where the wind and the swell come from in the hour under the finger, with their
/// numbers. A tap on it goes back up to the big map.
///
/// It lies over the page and takes no room in it: nothing in the forecast moves when it comes or goes.
struct MapStrip: View {
    let place: Place
    /// The hour the screen is on.
    let hour: Int
    /// The hour under a finger held on a chart, while it moves.
    let marker: HourMarker
    let still: MapStill
    let action: () -> Void

    static let height: CGFloat = 96
    /// The room it takes under the strip of days, with the air around it: a link to the forecast leaves
    /// this much above the Table / Charts switch.
    static let room: CGFloat = 104
    /// The size of its picture of the map.
    static let picture = CGSize(width: 124, height: 84)

    @Environment(\.palette) private var palette
    @AppStorage private var look: MapLook

    init(place: Place, hour: Int, marker: HourMarker, still: MapStill, action: @escaping () -> Void) {
        self.place = place
        self.hour = hour
        self.marker = marker
        self.still = still
        self.action = action
        _look = AppStorage(wrappedValue: .map, MapLook.key(place.world))
    }

    /// Whether the picture under the arrows is the satellite one (and has arrived): the arrows are cased in white on it.
    private var onSatellite: Bool { look == .satellite && still.image != nil }

    var body: some View {
        // read here: an hour that passes under a finger on a chart draws the strip again, and not the screen
        let hour = marker.live ?? self.hour
        let arrows = MapArrow.list(place, hour: hour, ink: palette.ink)
        let time = place.hours[hour].time
        Button(action: action) {
            HStack(spacing: 12) {
                picture(arrows)
                VStack(alignment: .leading, spacing: 4) {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(verbatim: place.clock.hhmm(time))
                            .font(.figure(.title3))
                            .foregroundStyle(palette.ink)
                        Text(verbatim: place.clock.dayLabel(time))
                            .font(.caption.weight(.medium))
                            .foregroundStyle(palette.muted)
                    }
                    ForEach(arrows) { arrow in
                        reading(arrow)
                    }
                }
                Spacer(minLength: 4)
                Image(systemName: "chevron.up")
                    .font(.footnote.weight(.bold))
                    .foregroundStyle(palette.muted)
            }
            .lineLimit(1)
            .padding(.leading, 6)
            .padding(.trailing, 16)
            .frame(maxWidth: .infinity)
            .frame(height: Self.height)
            .contentShape(.rect(cornerRadius: 26, style: .continuous))
            .glassEffect(.regular.interactive(), in: .rect(cornerRadius: 26, style: .continuous))
        }
        .buttonStyle(.plain)
        // like the strip of days above it, it is a fixed thing and does not grow with the phone's text beyond the usual size
        .dynamicTypeSize(...DynamicTypeSize.large)
        .accessibilityElement(children: .ignore)
        .accessibilityIdentifier("map-strip")
        .accessibilityLabel(MapArrow.spoken(arrows, at: place))
        .accessibilityValue(place.clock.hhmm(time))
        .accessibilityHint(tr("Goes up to the map"))
        .accessibilityAddTraits(.isButton)
    }

    /// The place from above with the arrows on it: a still picture of the map, and the plain surface until
    /// it has been taken.
    private func picture(_ arrows: [MapArrow]) -> some View {
        ZStack {
            palette.surface
            if let image = still.image {
                Image(uiImage: image)
                    .resizable()
                    .transition(.opacity)
            }
            SmallArrows(arrows: onSatellite ? MapArrow.list(place, hour: marker.live ?? hour, ink: MapArrow.navy) : arrows, pin: palette.fireFill,
                        casing: onSatellite ? .white : palette.surface)
        }
        .frame(width: Self.picture.width, height: Self.picture.height)
        .clipShape(.rect(cornerRadius: 20, style: .continuous))
        .animation(.easeInOut(duration: 0.25), value: still.image == nil)
    }

    /// What an arrow's label says on the big map, behind a stroke like the arrow's own.
    private func reading(_ arrow: MapArrow) -> some View {
        HStack(spacing: 5) {
            Path { path in
                path.move(to: CGPoint(x: 0, y: 1.5))
                path.addLine(to: CGPoint(x: 14, y: 1.5))
            }
            .stroke(arrow.color, style: StrokeStyle(lineWidth: 3, dash: arrow.dashed ? [4, 2] : []))
            .frame(width: 14, height: 3)
            Text(arrow.label).foregroundStyle(palette.muted)
            Text(arrow.value).fontWeight(.bold).foregroundStyle(palette.ink)
            if !arrow.word.isEmpty {
                Text(arrow.word).fontWeight(.bold).foregroundStyle(arrow.color)
            }
        }
        .font(.footnote)
        .minimumScaleFactor(0.75)
    }
}

/// The small map where it is pinned, and the moment it comes and goes. It reads the pin itself, so that the
/// flip, which happens in the middle of a scroll, draws this and not the screen.
struct PinnedMap: View {
    let pin: MapPin
    let place: Place
    let hour: Int
    let marker: HourMarker
    let still: MapStill
    /// Goes up to the big map.
    let action: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var scheme
    @Environment(\.displayScale) private var scale
    @AppStorage private var look: MapLook

    init(pin: MapPin, place: Place, hour: Int, marker: HourMarker, still: MapStill, action: @escaping () -> Void) {
        self.pin = pin
        self.place = place
        self.hour = hour
        self.marker = marker
        self.still = still
        self.action = action
        _look = AppStorage(wrappedValue: .map, MapLook.key(place.world))
    }

    var body: some View {
        ZStack(alignment: .top) {
            if pin.shown {
                MapStrip(place: place, hour: hour, marker: marker, still: still, action: action)
                    .padding(.horizontal, 16)
                    .padding(.top, 2)
                    // it comes down from under the strip of days and goes back up under it
                    .transition(reduceMotion ? .opacity : .modifier(active: Slide(shown: 0), identity: Slide(shown: 1)))
            } else if pin.rehearsing {
                // Made once where nobody sees it, while the page stands still, and taken away again. Made for
                // the first time as it comes down, in the middle of a scroll, it cost that scroll two frames.
                MapStrip(place: place, hour: hour, marker: marker, still: still, action: {})
                    .padding(.horizontal, 16)
                    .padding(.top, 2)
                    .opacity(0)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
                    .transition(.identity)
                    .task { pin.rehearsed() }
            }
        }
        .animation(reduceMotion ? .easeInOut(duration: 0.2) : .smooth(duration: 0.32), value: pin.shown)       // no bounce: it stops where it rests
        .onChange(of: pin.shown, initial: true) {
            if pin.shown { still.take(of: place, look: look, dark: scheme == .dark, scale: scale) }
        }
        .onChange(of: scheme) {
            if pin.shown { still.take(of: place, look: look, dark: scheme == .dark, scale: scale) }
        }
        .onChange(of: look) {
            if pin.shown { still.take(of: place, look: look, dark: scheme == .dark, scale: scale) }
        }
    }
}

/// The small map on its way down from under the strip of days (`shown` from 0 to 1) and back up under it.
/// It is its own step-by-step move, so the record has every frame of it.
private struct Slide: ViewModifier, @preconcurrency Animatable {
    var shown: Double

    var animatableData: Double {
        get { shown }
        set { shown = newValue }
    }

    func body(content: Content) -> some View {
        let _ = Trace.log("strip slide=\(Trace.p(shown))")
        content
            .offset(y: -(1 - shown) * (MapStrip.height + 12))
            .opacity(shown)
    }
}

/// Whether the small map is pinned under the strip of days, and what decides it: where the big map and the
/// forecast lie in the page. It is asked on every step of a scroll, and it is an observable of its own, read
/// by the strip alone.
@MainActor
@Observable
final class MapPin {
    private(set) var shown = false
    /// Whether the small map is being made once, out of sight, before it is first needed (see `PinnedMap`).
    private(set) var rehearsing = false
    @ObservationIgnored private var made = false
    /// Whether the place has slid in and come to rest, and whether its page is being scrolled.
    @ObservationIgnored var arrived = false
    @ObservationIgnored var moving = false
    /// The big map and the forecast (the Table / Charts switch with what is under it), in the page.
    @ObservationIgnored var map: CGRect = .null
    @ObservationIgnored var forecast: CGRect = .null

    /// What a place in the page asks for: 1 to pin the small map, −1 to let it go, 0 to leave it as it is.
    /// `top` and `bottom` are the edges of what is seen of the page, under the strip of days and above the
    /// tab bar. The small map takes over when no more of the big one is left than it covers itself, and
    /// gives way when a little more than that is back, or when the forecast is not on screen: the stretch in
    /// between keeps it from flickering at the edge.
    func zone(top: CGFloat, bottom: CGFloat) -> Int {
        guard !map.isNull, !forecast.isNull else { return -1 }
        let left = map.maxY - top, ahead = forecast.maxY - top
        if left > MapStrip.room + 20 || ahead < MapStrip.room + 60 || forecast.minY > bottom - 60 { return -1 }
        if left <= MapStrip.room - 20, ahead > MapStrip.room + 100, forecast.minY < bottom - 100 { return 1 }
        return 0
    }

    /// The page stands still: the moment to make the small map for the first time, where it costs nothing
    /// that is seen. Not while the place is still opening: that is the one moment with no time to spare.
    func rehearse() {
        guard arrived, !made, !shown, !moving else { return }
        Trace.log("pin rehearsal")
        made = true
        rehearsing = true
    }

    func rehearsed() {
        rehearsing = false
    }

    func follow(_ zone: Int) {
        if zone > 0, !shown {
            Trace.log("pin on")
            made = true
            rehearsing = false
            shown = true
        } else if zone < 0, shown {
            Trace.log("pin off")
            shown = false
        }
    }
}

/// A still picture of a place's map for the small map: taken once per place, appearance and kind of map
/// (the reader's choice on the big one), and kept. A
/// second live map would cost MapKit's time again at every place, for a picture that never moves.
@MainActor
@Observable
final class MapStill {
    private(set) var image: UIImage?
    @ObservationIgnored private var wanted = ""
    @ObservationIgnored private var camera: MKMapSnapshotter?
    private static let kept: NSCache<NSString, UIImage> = {
        let cache = NSCache<NSString, UIImage>()
        cache.countLimit = 24
        return cache
    }()

    /// Asks for the picture of a place, light or dark. Asking again for the same one does nothing.
    func take(of place: Place, look: MapLook, dark: Bool, scale: CGFloat) {
        let name = "\(place.world.rawValue) \(place.id) \(look.rawValue) \(dark ? "dark" : "light")"
        guard name != wanted else { return }
        wanted = name
        camera?.cancel()
        camera = nil
        image = Self.kept.object(forKey: name as NSString)
        let size = MapStrip.picture
        guard image == nil, let region = place.mapRegion(aspect: size.height / size.width) else { return }
        // Taken as a larger picture at a lower resolution and shown small: the same pixels, with the names
        // of towns and roads as small on it as the map is. Taken at its own size, the names were written
        // for a reader and covered half the picture.
        let larger = 2.4
        let options = MKMapSnapshotter.Options()
        options.region = region
        options.size = CGSize(width: size.width * larger, height: size.height * larger)
        options.traitCollection = UITraitCollection { traits in
            traits.userInterfaceStyle = dark ? .dark : .light
            traits.displayScale = max(1, scale / larger)
        }
        let relief: MKMapConfiguration.ElevationStyle = place.world == .ski ? .realistic : .flat
        switch look {
        case .map:
            let style = MKStandardMapConfiguration(elevationStyle: relief)
            style.pointOfInterestFilter = .excludingAll
            options.preferredConfiguration = style
        case .satellite:
            // the picture alone: at this size the names of a hybrid map would cover it
            options.preferredConfiguration = MKImageryMapConfiguration(elevationStyle: relief)
        }
        let camera = MKMapSnapshotter(options: options)
        self.camera = camera
        let began = CACurrentMediaTime()
        camera.start(with: .main) { [weak self] snapshot, _ in
            let picture = snapshot?.image
            MainActor.assumeIsolated {      // asked to answer on the main queue
                guard let self, self.wanted == name else { return }
                self.camera = nil
                guard let picture else {
                    self.wanted = ""        // not taken (no network, say): asked for again the next time it is wanted
                    return
                }
                Trace.log("still \(name) ms=\(Int((CACurrentMediaTime() - began) * 1000))")
                Self.kept.setObject(picture, forKey: name as NSString)
                self.image = picture
            }
        }
    }
}
