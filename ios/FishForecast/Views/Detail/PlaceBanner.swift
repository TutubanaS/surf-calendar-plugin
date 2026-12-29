import SwiftUI

/// The photograph a place opens with, where it has one: up behind the status bar and as wide as the screen,
/// the name large on it, its foot cut by paper waves, on the mountain by paper peaks (`PaperWaves`), that end in the page's own ground.
///
/// It is the first thing in the page and scrolls with it, and so does the strip of days under it. What takes part
/// in that from outside the page (the strip in the bar, which takes over; the name in the bar, which comes as
/// the large one goes) is told by `BannerPose`. The bar's buttons keep their own colours, and the system picks
/// the status bar's from the picture under it.
///
/// "See more", or a tap on the photograph or the name, brings what there is to say about the place in the
/// photograph's place: that goes dark, the name moves up under the bar, and the banner grows by what the words
/// need, with the whole page under it moving down in the same ease.
struct PlaceBanner: View {
    let place: Place
    let entry: AboutEntry
    let photo: AboutPhoto
    /// The line under the name: where the place is.
    let whereabouts: String
    let words: AboutWords
    let pose: BannerPose
    let shelf: PhotoShelf
    /// Opens the banner, or closes it.
    let toggle: () -> Void

    /// How high the photograph stands on a phone whose bar ends 116 points down. Its foot is always in one
    /// place under the bar; on a phone with a shallower bar a little less of its sky is seen.
    static let height: CGFloat = 318
    /// The room it takes at the head of the page, under the bar and the strip's own place in it.
    static let room: CGFloat = 202
    /// Where the bar ends, from the top of the photograph: there the name stands when the banner is open.
    private static let bar: CGFloat = 120
    /// The air under the name when it stands at the foot, clear of the waves.
    private static let foot: CGFloat = 43

    /// How high the name with the line under it is, and the words about the place.
    @State private var nameHigh: CGFloat = 0
    @State private var wordsHigh: CGFloat = 0
    @Environment(\.palette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let extra = pose.extra
        Color.clear
            .frame(height: Self.room + extra)
            .overlay(alignment: .bottom) {
                ZStack(alignment: .topLeading) {
                    BannerPicture(place: place, photo: photo, open: pose.open, shelf: shelf)
                        .frame(height: Self.height + extra, alignment: .top)
                        .contentShape(.rect)
                        .onTapGesture(perform: toggle)
                    about
                        .frame(height: Self.height + extra, alignment: .top)
                        .clipped()                  // while it grows nothing of them lies on the page under it
                    WavesAtFoot(pose: pose)
                        .frame(height: Self.height + extra, alignment: .bottom)
                    name
                }
                .frame(height: Self.height + extra)
                .modifier(Fades(pose: pose, part: \.photo))
                .padding(.bottom, DayBar.height)        // the strip of days lies between it and the day card
            }
            .onChange(of: nameHigh + wordsHigh) { measure() }
    }

    /// How much the banner has to grow for its words. Told as they are laid out, before anybody asks for them;
    /// facts that come over the network while it is open make it grow once more.
    private func measure() {
        let needs = max(0, Self.bar + nameHigh + 20 + wordsHigh + 54 - Self.height)
        guard abs(needs - pose.needs) > 0.3 else { return }
        withAnimation(pose.open && !reduceMotion ? BannerPose.ease : nil) { pose.needs = needs }
    }

    // MARK: the name

    private var name: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(place.spokenName.large)
                .font(.display(.largeTitle))
                .lineLimit(2)
                .minimumScaleFactor(0.6)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("banner-name")
                .modifier(Fades(pose: pose, part: \.name))
            // on one line where they fit, the words that open it under it where they do not
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline, spacing: 9) { region; more }
                VStack(alignment: .leading, spacing: 5) { region; more }
            }
            .modifier(Fades(pose: pose, part: \.line))
        }
        .foregroundStyle(.white)
        .shadow(color: BannerPicture.dusk.opacity(0.45), radius: 6, y: 1)
        .padding(.horizontal, 20)
        .contentShape(.rect)
        .onTapGesture(perform: toggle)
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { nameHigh = $0 }
        .frame(maxWidth: .infinity, alignment: .leading)
        .frame(height: Self.height - Self.foot, alignment: .bottom)
        .offset(y: pose.open ? Self.bar + nameHigh - (Self.height - Self.foot) : 0)
    }

    private var region: some View {
        Text(whereabouts)
            .font(.subheadline.weight(.medium))
            .lineLimit(1)
            .accessibilityIdentifier("banner-where")
    }

    private var more: some View {
        Button(action: toggle) {
            // both are laid out, so the line breaks the same with the one as with the other, each with its own chevron
            ZStack(alignment: .leading) {
                asked(tr("See more")).opacity(pose.open ? 0 : 1)
                asked(tr("See less")).opacity(pose.open ? 1 : 0)
            }
            .font(.footnote)
            .lineLimit(1)
            .fixedSize()
            .opacity(0.82)
            .contentShape(.rect.inset(by: -14))         // plain words, with the room a finger needs around them
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(pose.open ? tr("See less") : tr("See more"))
        .accessibilityHint(tr("About \(place.spokenName.full)"))
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("banner-more")
    }

    private func asked(_ words: String) -> some View {
        HStack(spacing: 4) {
            Text(words)
            Image(systemName: "chevron.down")
                .font(.system(size: 9, weight: .medium))
                .rotationEffect(.degrees(pose.open ? 180 : 0))
        }
    }

    // MARK: the words

    /// They are laid out once the place stands still, out of sight, so their height is known when they are asked for.
    @ViewBuilder private var about: some View {
        if pose.wanted {
            AboutText(place: place, entry: entry, words: words,
                      ink: AboutInk(words: .white, quiet: .white.opacity(0.74), best: palette.fireFill, bar: .white.opacity(0.24)))
                .equatable()
                .environment(\.colorScheme, .dark)
                .padding(.horizontal, 20)
                .fixedSize(horizontal: false, vertical: true)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { wordsHigh = $0 }
                .padding(.top, Self.bar + nameHigh + 20)
                .opacity(pose.open ? 1 : 0)
                .animation(reduceMotion ? nil : pose.open ? .easeOut(duration: 0.33).delay(0.12) : .easeOut(duration: 0.18), value: pose.open)
                .allowsHitTesting(pose.open)
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier(pose.open ? "about-words" : "")
                .accessibilityHidden(!pose.open)
        }
    }
}

/// The photograph over the colour that holds its place, darker towards the head and the foot, where words stand on
/// it. Pulled down it grows with the pull instead of leaving a gap. With the banner open it is dark, and runs out
/// into the page's own ground on a dark phone, into the deep colour of the headline card on a light one.
private struct BannerPicture: View {
    let place: Place
    let photo: AboutPhoto
    let open: Bool
    let shelf: PhotoShelf

    @State private var picture: UIImage?
    @Environment(\.palette) private var palette
    @Environment(\.displayScale) private var scale
    @Environment(\.colorScheme) private var scheme

    static let dusk = Color(hex: 0x0E1E26)

    init(place: Place, photo: AboutPhoto, open: Bool, shelf: PhotoShelf) {
        self.place = place
        self.photo = photo
        self.open = open
        self.shelf = shelf
        _picture = State(initialValue: shelf.ready(place.id))
    }

    var body: some View {
        let deep = scheme == .dark ? palette.ground : palette.heroTop
        GeometryReader { box in
            // the photograph keeps its place and size when the banner grows; under it is what it runs out into
            let size = CGSize(width: box.size.width, height: PlaceBanner.height)
            deep.opacity(open ? 1 : 0)
            ZStack {
                Color(hex: photo.tint)
                if let picture {
                    Image(uiImage: picture)
                        .resizable()
                        .transition(.opacity)
                }
                // on a dark phone the bar's buttons are light on dark glass, and need more of it behind them
                let head = scheme == .dark ? (top: 0.6, bar: 0.5, end: 0.52) : (top: 0.32, bar: 0.08, end: 0.4)
                LinearGradient(stops: [.init(color: Self.dusk.opacity(head.top), location: 0), .init(color: Self.dusk.opacity(head.bar), location: 0.3),
                                       .init(color: Self.dusk.opacity(0), location: head.end), .init(color: Self.dusk.opacity(0.68), location: 1)],
                               startPoint: .top, endPoint: .bottom)
                LinearGradient(stops: [.init(color: deep.opacity(0.78), location: 0), .init(color: deep, location: 0.92)], startPoint: .top, endPoint: .bottom)
                    .opacity(open ? 1 : 0)
            }
            .frame(width: size.width, height: size.height)
            .animation(.easeOut(duration: 0.3), value: picture == nil)
            .visualEffect { content, proxy in
                let high = proxy.size.height, gap = max(0, proxy.frame(in: .global).minY)
                return content.scaleEffect(high > 0 ? (high + gap) / high : 1, anchor: .bottom)
            }
            .task(id: size.width) {
                guard picture == nil, size.width > 0 else { return }
                picture = await shelf.picture(place.id, photo, size: size, scale: scale)
            }
        }
        // what is to be seen is written in English only
        .accessibilityElement()
        .accessibilityLabel(Lang.code == "en" ? photo.alt ?? "" : "")
        .accessibilityHidden(Lang.code != "en" || photo.alt == nil)
        .accessibilityAddTraits(.isImage)
        .accessibilityIdentifier("place-banner")
    }
}

extension View {
    /// The page with something above it, right at its head.
    func headed(@ViewBuilder by head: () -> some View) -> some View {
        VStack(spacing: 0) {
            head()
            self
        }
    }
}

// MARK: - what goes with it

/// How the banner stands: open or not, and how far the page has been scrolled over it, for the few things outside
/// the page that go with it. Each is a number of its own, set only when it changes, and read by a modifier that
/// draws nothing else again: the screen is not redrawn while the page scrolls, and once the photograph is gone
/// nothing is.
@MainActor
@Observable
final class BannerPose {
    /// How much there is of the photograph, of the large name on it, of the line under that, and of the name in the bar, 0 to 1.
    private(set) var photo = 1.0
    private(set) var name = 1.0
    private(set) var line = 1.0
    private(set) var title = 0.0
    /// Whether the name in the bar stands on the darkened photograph.
    private(set) var onDark = false
    /// How much of the dark lies under the bar while the words about the place pass behind it.
    private(set) var shade = 0.0
    /// Whether the strip of days has reached its place in the bar.
    private(set) var pinned = false
    /// Whether anything but the photograph lies under the bar, which then has a soft edge.
    private(set) var soft = false
    /// Whether the parts nobody sees at first are made yet, the strip in the bar and the words about the place: once
    /// the place has slid in, or as soon as its page moves. While it slides in there is no time to spare for them.
    var wanted = false

    /// Whether the words about the place are up in the photograph's place.
    private(set) var open = false
    /// How much higher than the photograph the banner has to be for them.
    var needs: CGFloat = 0 { didSet { if open { follow(y) } } }
    /// How much higher it is.
    var extra: CGFloat { open ? needs : 0 }
    @ObservationIgnored private var y: CGFloat = 0

    /// The page's own ease (`slideBan`).
    static let ease = Animation.timingCurve(0.3, 0.7, 0.2, 1, duration: 0.45)

    func toggle() {
        set(\.wanted, true)
        open.toggle()
        Trace.log("banner \(open ? "open" : "closed") extra=\(Trace.n(extra))")
        follow(y)
    }

    /// `y` is how far the page is scrolled from its top; below 0 while it is pulled down.
    func follow(_ y: CGFloat) {
        self.y = y
        let room = PlaceBanner.room + extra
        func share(_ from: CGFloat, _ to: CGFloat) -> Double { Double(min(max((y - from) / (to - from), 0), 1)) }
        // The last of the photograph goes into the page's ground as it passes behind the bar, and only then the
        // small name comes, in the bar's own colour: a strip in its place has the same ground behind it as at a
        // place without a photograph.
        let photo = 1 - share(room - 82, room - 18)
        set(\.photo, photo)
        if open {
            // the large name stands right under the bar: it goes first, and the small one is white as long as the
            // dark photograph is behind it
            set(\.name, 1 - share(6, 40))
            set(\.line, 1)
            set(\.onDark, photo > 0.5)
            set(\.shade, share(2, 30) * max(0, 2 * photo - 1))
            set(\.title, photo > 0.5 ? share(44, 76) * (2 * photo - 1) : share(room - 34, room))
        } else {
            set(\.name, 1 - share(80, 130))         // gone before the bar's buttons reach it
            set(\.line, name)
            set(\.onDark, false)
            set(\.shade, 0)
            set(\.title, share(room - 34, room))
        }
        set(\.pinned, y >= room)
        set(\.soft, y >= room || (open && y > 2))
        if y > 1 { set(\.wanted, true) }
    }

    private func set<Value: Equatable>(_ part: ReferenceWritableKeyPath<BannerPose, Value>, _ value: Value) {
        if self[keyPath: part] != value { self[keyPath: part] = value }
    }
}

/// The waves or the peaks at the foot of the photograph. They drift while any of it is seen; the banner itself is not drawn
/// again when they stop.
private struct WavesAtFoot: View {
    let pose: BannerPose
    @Environment(\.palette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.underSheet) private var underSheet

    var body: some View {
        PaperWaves(world: palette.world, ground: palette.ground, behind: palette.world == .ski ? Color(light: 0x9DB2D9, dark: 0x3F527F) : Color(light: 0x7FA9AB, dark: 0x34656F),
                   drifting: pose.photo > 0 && !reduceMotion, held: underSheet || Power.shared.sparing)
            .frame(height: PaperWaves.height)
            .accessibilityHidden(true)
            .allowsHitTesting(false)
    }
}

/// A part that goes with the photograph.
private struct Fades: ViewModifier {
    let pose: BannerPose
    let part: KeyPath<BannerPose, Double>

    func body(content: Content) -> some View {
        let shown = pose[keyPath: part]
        content
            .opacity(shown)
            .accessibilityHidden(shown < 0.5)
    }
}

/// A line of the bar's title: at a place with a photograph it comes as the large name goes, else it is simply there.
struct ComesIntoBar: ViewModifier {
    let pose: BannerPose?
    @Environment(\.colorScheme) private var scheme

    func body(content: Content) -> some View {
        let shown = pose?.title ?? 1
        if shown > 0 {
            content
                .environment(\.colorScheme, pose?.onDark == true ? .dark : scheme)
                .opacity(shown)
        } else {
            content.hidden()        // the bar goes on telling VoiceOver of a line that is only clear
        }
    }
}

/// One of the two strips of days of a page with a photograph: the one under the picture scrolls with the page,
/// and the one in the bar takes over the moment that one reaches its place. Both stand on the same day at the
/// same spot then, so nothing is seen of it. (One strip moved from the bar down to the photograph would look
/// the same, but could not be tapped there, and a stroke up the page that began on it would not scroll.)
struct StandsIn: ViewModifier {
    let pose: BannerPose?
    /// Whether this is the one in the bar.
    let bar: Bool

    func body(content: Content) -> some View {
        let here = pose.map { $0.pinned == bar } ?? bar
        content
            .opacity(here ? 1 : 0)
            .allowsHitTesting(here)
            .accessibilityHidden(!here)
    }
}

/// The strip of days in the bar, and until it is made the room it takes there.
struct StripInBar<Strip: View>: View {
    let pose: BannerPose?
    @ViewBuilder let strip: Strip

    var body: some View {
        if pose?.wanted ?? true {
            strip.modifier(StandsIn(pose: pose, bar: true))
        } else {
            Color.clear.frame(height: DayBar.height)
        }
    }
}

/// The bar over a page that opens with a photograph has no soft edge while there is only the photograph behind it:
/// it would blur the picture. Over the open banner's words it has a dark one of its own: the system's is as light
/// as the page on a light phone, and the white name was lost on it.
struct BarOnBanner: ViewModifier {
    let pose: BannerPose?

    func body(content: Content) -> some View {
        content
            .scrollEdgeEffectHidden(pose.map { !$0.soft || $0.onDark } ?? false, for: .top)
            .overlay(alignment: .top) { if let pose { DuskUnderBar(pose: pose) } }
    }
}

/// The dark under the bar's name while the words about the place pass behind it.
private struct DuskUnderBar: View {
    let pose: BannerPose
    @Environment(\.palette) private var palette
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        if pose.shade > 0 {
            let deep = scheme == .dark ? palette.ground : palette.heroTop
            // the bar's own height is the safe area's; what is added here runs out under it
            Color.clear
                .frame(height: 26)
                .background {
                    LinearGradient(stops: [.init(color: deep, location: 0), .init(color: deep.opacity(0.96), location: 0.74), .init(color: deep.opacity(0), location: 1)],
                                   startPoint: .top, endPoint: .bottom)
                        .ignoresSafeArea(edges: .top)
                }
                .opacity(pose.shade)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }
}
