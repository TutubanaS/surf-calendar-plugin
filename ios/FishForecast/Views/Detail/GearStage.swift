import CoreMotion
import SwiftUI
import WebKit

/// The stage beside a ranking of boards, skis or snowboards: the thing on a wave or a slope with a rider on
/// it, on this day or on the day it was made for. The picture comes first (the page's own, `StagePicture`)
/// under the row with the switch between the two days and the way to ride it; under it every thing of the group as a chip with
/// its drawing, its name and its bar in one row from best to worst, then a sentence and a band per number. The card is as high for every choice and
/// either day: the chips are the same whichever is chosen, and it keeps room for the longest sentence and the
/// most bands.
struct GearStageCard: View {
    let world: World
    /// The rows that have a stage, best first, each with what the scripts say of it on this day.
    let rows: [GearRanking.Row]
    let stages: [GearStage]
    /// What the reader owns of this group: their names by the kind.
    var yours: [String: [String]] = [:]
    let current: GearStage
    let day: Bool
    let runner: StageRunner
    /// The reader's own gear is over the sheet: nothing moves under it.
    let covered: Bool
    /// The group is the snowboards: the button that hands them over says so.
    var boarding = false
    let choose: (String) -> Void
    let setDay: (Bool) -> Void
    /// The way to the book of the boards, for a group that has one: whether the thing on the stage has a page in
    /// it, and what leads there.
    var book: (has: Bool, open: () -> Void)?

    @Environment(ForecastStore.self) private var store
    @Environment(\.palette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var inSight = true
    /// The picture fills the whole screen (`RideScreen`): first how it goes, then the ride, in which the tilt of the
    /// phone steers whoever is on the stage.
    @State private var full = false
    @State private var riding = false
    @Namespace private var zoom
    /// Whether the picture can be ridden at all: on the day shown, or on the one the thing was made for.
    private var rideable: Bool { !reduceMotion && (runner.rides.now || runner.rides.made) }
    /// Whether the row of chips goes on to the left and to the right of what is seen.
    @State private var more = [false, true]

    private var change: Animation { reduceMotion ? .easeOut(duration: 0.15) : .easeInOut(duration: 0.28) }

    var body: some View {
        let show = StageShow(current, day: day)
        let order = StageOrder(current, world: world, day: show.day, still: reduceMotion, play: riding && rideable)
        let playing = (inSight || full) && scenePhase == .active && !covered
        VStack(alignment: .leading, spacing: 0) {
            controls(show)
            ZStack {
                // the ground the picture comes over; the fish swims in on it with the web view's own card
                Color(hex: world == .ski ? 0x26365C : 0x18343F)
                StagePicture(runner: runner)
            }
            .aspectRatio(8 / 7, contentMode: .fit)
            .matchedTransitionSource(id: "stage", in: zoom)
            .onGeometryChange(for: Bool.self) { box in
                // whether any of the picture is in the sheet's page
                guard let page = box.bounds(of: .scrollView), box.size.height > 1 else { return true }
                return page.intersects(box.frame(in: .local).insetBy(dx: 0, dy: 8))
            } action: { inSight = $0 }
            VStack(alignment: .leading, spacing: 12) {
                chips.padding(.horizontal, -14)
                ZStack(alignment: .topLeading) {
                    ForEach(Array(Set(stages.flatMap(StageShow.sentences))).sorted(), id: \.self) { longest in
                        Text(longest).hidden().accessibilityHidden(true)
                    }
                    Text(show.sentence)
                        .contentTransition(.opacity)
                        .accessibilityIdentifier("stage-sentence")
                }
                .font(.callout)
                .foregroundStyle(palette.ink)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                ZStack(alignment: .topLeading) {
                    bands(Array(repeating: nil, count: stages.map(\.gauges.count).max() ?? 0)).hidden().accessibilityHidden(true)
                    bands(show.bands)
                }
                if let book {
                    Button(action: book.open) {
                        HStack(spacing: 6) {
                            Text(tr("How it is made, and why"))
                            Image(systemName: "chevron.down").font(.footnote.weight(.bold)).accessibilityHidden(true)
                        }
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(palette.tint)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .opacity(book.has ? 1 : 0)              // (the advice to take nothing has no page: its room stays)
                    .disabled(!book.has)
                    .accessibilityHidden(!book.has)
                    .accessibilityIdentifier("stage-book")
                }
            }
            .padding(14)
            .padding(.bottom, book == nil ? 0 : -8)
        }
        // (the card has round corners, but nothing in it is cut by them: a clip over the moving picture made the phone lay the whole card together twice for every picture)
        .background(palette.surface, in: .rect(cornerRadius: 22, style: .continuous))
        .animation(change, value: show)
        .sensoryFeedback(.selection, trigger: current.name)
        .onChange(of: order, initial: true) { runner.show(order) }
        .onChange(of: playing, initial: true) { runner.playing = playing }
        .onChange(of: riding && playing && rideable) { _, now in runner.riding = now }
        .onChange(of: Power.shared.sparing, initial: true) { _, sparing in runner.calm = sparing }
        .onChange(of: runner.alone) { _, alone in if alone { leave() } }
        .onChange(of: rideable) { _, can in
            if !can { leave() }
        }
        .onChange(of: runner.shown) { _, shown in       // (for measuring a ride on a real phone, which nobody holds then)
            if shown, rideable, Trace.on, UserDefaults.standard.bool(forKey: "ride"), !full {
                enter()
                riding = true
            }
        }
        .task { await runner.begin(store) }
        .onDisappear {
            guard !full else { return }         // (the ride lies over it)
            runner.riding = false
            runner.playing = false
        }
        .fullScreenCover(isPresented: $full, onDismiss: { runner.wide = false }) {
            RideScreen(runner: runner, name: tr(word: current.name), title: rideName, waves: world == .surf, riding: riding) {
                withAnimation(change) { riding = true }
            } leave: {
                leave()
            }
            .navigationTransition(.zoom(sourceID: "stage", in: zoom))
            .environment(\.palette, palette)
            .textSizeTheAppIsMadeFor()
        }
    }

    /// The picture goes over into the screen of its own; it stays the one picture there is.
    private func enter() {
        runner.wide = true
        full = true
    }

    private func leave() {
        riding = false
        runner.wide = false
        full = false
    }

    /// The row over the picture, on the card and not on the picture: this day or at its best, and beside it the way to
    /// ride it. It is as high whatever stands in it. The advice to take nothing has
    /// one day only. Where the two do not fit beside each other the button has a shorter name.
    private func controls(_ show: StageShow) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 10) {
                days(show)
                if rideable { ride(rideName) }
            }
            HStack(spacing: 10) {
                days(show)
                if rideable { ride(tr("Ride it")) }
            }
        }
        .frame(maxWidth: .infinity, minHeight: 60, maxHeight: 60)
        .padding(.horizontal, 14)
        .animation(change, value: rideable)
    }

    @ViewBuilder
    private func days(_ show: StageShow) -> some View {
        if show.hasBest {
            Picker(tr("Day shown"), selection: Binding(get: { show.day }, set: setDay)) {
                Text(tr("This day")).tag(true)
                Text(tr("At its best")).tag(false)
            }
            .pickerStyle(.segmented)
            .frame(maxWidth: .infinity)
            .layoutPriority(1)
        } else {
            Text(tr("This day"))
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(palette.muted)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var rideName: String { world == .surf ? tr("Surf yourself") : boarding ? tr("Snowboard yourself") : tr("Ski yourself") }

    private func ride(_ name: String) -> some View {
        Button {
            // a day without a wave to ride: the one the board was made for
            if !runner.rides.now { setDay(false) }
            enter()
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "gamecontroller.fill").font(.footnote)
                Text(name).font(.footnote.weight(.semibold)).lineLimit(1)
            }
            .fixedSize()
            .foregroundStyle(palette.tint)
            .padding(.horizontal, 13)
            .frame(minHeight: 34)
            .background(palette.tint.opacity(0.14), in: .capsule)
            .frame(minHeight: 44)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(rideName)
        .accessibilityIdentifier("ride-start")
        .transition(.opacity)
    }

    /// Every thing of the group in one row, best to worst, that is moved sideways: it runs from edge to edge of
    /// the card and fades out on the side that has more. The one on the stage is brought to the middle.
    private var chips: some View {
        ScrollViewReader { row in
            ScrollView(.horizontal) {
                HStack(spacing: 8) {
                    ForEach(Array(rows.enumerated()), id: \.element.id) { index, item in
                        chip(item, pick: index == 0).id(item.name)
                    }
                }
            }
            .scrollIndicators(.hidden)
            .contentMargins(.horizontal, 14, for: .scrollContent)
            .onScrollGeometryChange(for: [Bool].self) { box in
                [box.contentOffset.x + box.contentInsets.leading > 4,
                 box.contentOffset.x + box.containerSize.width - box.contentInsets.trailing < box.contentSize.width - 4]
            } action: { _, now in more = now }
            .mask {
                HStack(spacing: 0) {
                    LinearGradient(colors: [.black.opacity(more[0] ? 0 : 1), .black], startPoint: .leading, endPoint: .trailing).frame(width: 30)
                    Color.black
                    LinearGradient(colors: [.black, .black.opacity(more[1] ? 0 : 1)], startPoint: .leading, endPoint: .trailing).frame(width: 30)
                }
                .animation(.easeOut(duration: 0.2), value: more)
            }
            .onChange(of: current.name) { _, name in
                withAnimation(change) { row.scrollTo(name, anchor: .center) }
            }
            .onAppear { row.scrollTo(current.name, anchor: .center) }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("stage-chips")
    }

    /// One thing of the group: its drawing, its name, how well it fits the day, and a check on the day's
    /// pick. The one on the stage stands on the accent's ground. It is as wide as its name, whichever is chosen,
    /// but never narrow: the bars are there to be held against each other.
    private func chip(_ row: GearRanking.Row, pick: Bool) -> some View {
        let on = row.name == current.name
        return Button {
            guard !on else { return }
            withAnimation(change) { choose(row.name) }
        } label: {
            HStack(spacing: 7) {
                GearArtView(art: row.art, small: true)
                    .frame(width: 22, height: 36)
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 4) {
                        Text(tr(word: row.name))
                            .font(.subheadline.weight(.semibold))
                            .lineLimit(1)
                            .fixedSize()
                        if pick {
                            Image(systemName: "checkmark")
                                .font(.caption2.weight(.heavy))
                                .foregroundStyle(palette.tint)
                        }
                        if yours[row.name] != nil {
                            Image(systemName: "person.fill")
                                .font(.caption2)
                                .foregroundStyle(palette.tint)
                        }
                    }
                    .frame(minWidth: 88, alignment: .leading)
                    FitBar(score: row.score ?? 0, lit: !row.off)
                }
            }
            .foregroundStyle(on ? palette.tint : row.off ? palette.muted : palette.ink)
            .padding(.leading, 8)
            .padding(.trailing, 11)
            .padding(.vertical, 7)
            .background(on ? palette.tint.opacity(0.16) : palette.ink.opacity(0.06), in: .rect(cornerRadius: 13, style: .continuous))
            .overlay { RoundedRectangle(cornerRadius: 13, style: .continuous).strokeBorder(palette.tint.opacity(on ? 0.7 : 0), lineWidth: 1.5) }
            .contentShape(.rect(cornerRadius: 13, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(([tr(word: row.name), tr(word: row.grade)] + (pick ? [tr("The pick of the day")] : [])
                             + (yours[row.name].map { [tr("Yours: \($0.joined(separator: ", "))")] } ?? [])).joined(separator: ", "))
        .accessibilityAddTraits(on ? .isSelected : [])
        .accessibilityRemoveTraits(on ? [] : .isSelected)       // (said outright: the pick, chosen from the start, kept the trait)
        .accessibilityHint(tr("Shows it in the picture"))
        .accessibilityIdentifier("stage-chip")
    }

    /// The bands two abreast; without a band, the room of one.
    private func bands(_ list: [StageShow.Band?]) -> some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 18, alignment: .topLeading), GridItem(.flexible(), alignment: .topLeading)], alignment: .leading, spacing: 12) {
            ForEach(Array(list.enumerated()), id: \.offset) { _, band in
                StageBand(band: band ?? StageShow.Band(key: "", label: " ", say: " ", at: 0, low: false, fit: []), still: reduceMotion)
            }
        }
    }
}

/// The ride over the whole screen: the picture from edge to edge, over it first how it goes, and then a head with what
/// is ridden and the one thing to press, the way out. Another board or another day would begin another ride.
private struct RideScreen: View {
    let runner: StageRunner
    let name: String
    let title: String
    let waves: Bool
    let riding: Bool
    let start: () -> Void
    let leave: () -> Void
    @Environment(\.palette) private var palette

    var body: some View {
        ZStack {
            Color(hex: waves ? 0x18343F : 0x26365C)
            StagePicture(runner: runner, wide: true)
        }
        .ignoresSafeArea()
        .overlay {
            if riding {
                VStack(spacing: 0) {
                    head
                    RideOverlay(runner: runner, waves: waves)
                }
                .transition(.opacity)
            } else {
                RideLesson(title: title, waves: waves, start: start, close: leave)
                    .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.35), value: riding)
        .onGeometryChange(for: [CGFloat].self) { [$0.safeAreaInsets.top, $0.safeAreaInsets.bottom] } action: { edge in
            runner.inset = [edge[0] + 52, edge[1] + 58]        // (the camera's frame at the start stands between the head and the metres)
        }
        .statusBarHidden()
        .persistentSystemOverlays(.hidden)
        .interactiveDismissDisabled()
    }

    private var head: some View {
        HStack(spacing: 12) {
            Text(name)
                .font(.headline)
                .foregroundStyle(.white)
                .shadow(color: .black.opacity(0.35), radius: 3, y: 1)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Spacer(minLength: 0)
            Button(action: leave) {
                Label(tr("Stop"), systemImage: "stop.fill")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(palette.ink)
                    .padding(.horizontal, 16)
                    .frame(minHeight: 38)
                    .background(palette.surface.opacity(0.9), in: .capsule)
                    .frame(minHeight: 44)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(tr("Stop riding"))
            .accessibilityIdentifier("ride-stop")
        }
        .padding(.horizontal, 18)
        .frame(height: 48)
        .background(alignment: .bottom) {
            LinearGradient(colors: [.black.opacity(0.34), .black.opacity(0)], startPoint: .top, endPoint: .bottom)
                .frame(height: 150)
                .offset(y: 30)
                .ignoresSafeArea()
                .allowsHitTesting(false)
        }
    }
}

/// How it goes, before the first metre: what a tilt of the phone does, and on the waves how to get speed and what to do
/// with it. It lies over the picture, which goes on under it.
private struct RideLesson: View {
    let title: String
    let waves: Bool
    let start: () -> Void
    let close: () -> Void
    @Environment(\.palette) private var palette

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(title).font(.headline)
                Spacer(minLength: 8)
                Button(action: close) {
                    Image(systemName: "xmark").font(.footnote.weight(.bold)).frame(width: 44, height: 44).contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(tr("Close"))
                .padding(.trailing, -12)
            }
            // (with large text the steps are taller than the picture: they are moved, the title and the way on stay)
            ScrollView {
              VStack(alignment: .leading, spacing: 13) {
                if waves {
                    step(tr("Tilt right to go down the wave, left to go up it."), .tilt(0.9))
                    step(tr("Swing left and right in a quick rhythm: you pump, and the bar fills."), .tilt(0.38))
                    step(tr("Bar full? Go left over the lip and fly. Tilt right to land."), .sign("arrow.up.right"))
                    step(tr("Stay ahead of the white water."), .sign("water.waves"))
                } else {
                    step(tr("Tilt left and right to turn."), .tilt(0.9))
                    step(tr("Go round the stones and the trees."), .sign("tree.fill"))
                    step(tr("Ride through the gates: they fill the bar, and a full bar makes you fast."), .sign("flag.fill"))
                    step(tr("The ramp sends you spinning. Tilt hard for two turns, a full bar makes it a backflip. Land level."), .sign("arrow.up.right"))
                }
              }
              .frame(maxWidth: .infinity, alignment: .leading)
              .padding(.vertical, 4)
            }
            .scrollBounceBehavior(.basedOnSize)
            .defaultScrollAnchor(.center, for: .alignment)
            .padding(.bottom, 10)
            Button(action: start) {
                Text(tr("Go"))
                    .font(.headline)
                    .foregroundStyle(palette.surface)
                    .frame(maxWidth: .infinity, minHeight: 46)
                    .background(palette.tint, in: .capsule)
                    .contentShape(.capsule)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("ride-go")
        }
        .padding(.horizontal, 18)
        .padding(.top, 4)
        .padding(.bottom, 14)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(palette.surface.opacity(0.94))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("ride-lesson")
    }

    private enum Mark { case tilt(Double), sign(String) }

    private func step(_ text: String, _ mark: Mark) -> some View {
        HStack(alignment: .center, spacing: 14) {
            Group {
                switch mark {
                case .tilt(let seconds): TiltingPhone(seconds: seconds)
                case .sign(let name): Image(systemName: name)
                }
            }
            .font(.title3.weight(.semibold))
            .foregroundStyle(palette.tint)
            .frame(width: 30, height: 26)
            .accessibilityHidden(true)
            Text(text).font(.subheadline).fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// A phone that is tilted from one side to the other and back.
private struct TiltingPhone: View {
    let seconds: Double
    @State private var right = false

    var body: some View {
        Image(systemName: "iphone.gen3")
            .rotationEffect(.degrees(right ? 24 : -24))
            .animation(.easeInOut(duration: seconds).repeatForever(autoreverses: true), value: right)
            .onAppear { right = true }
    }
}

/// What lies over the picture while the reader rides: how far they have come, how far they ever came, on the waves
/// how much speed they have pumped up. After a fall it begins again by itself; the way out is over the picture.
private struct RideOverlay: View {
    let runner: StageRunner
    let waves: Bool
    @Environment(\.palette) private var palette
    @State private var flown: String?

    var body: some View {
        let ride = runner.ride
        let word = ride.down ? ride.record ? tr("Your best so far!") : tr("And again, from the top") : flown
        // (plain grounds: a blur over a picture that changes sixty times a second is worked out as often)
        return VStack {
            ZStack {
                if let word {
                    Text(word)
                        .font(.subheadline.weight(.semibold))
                        .contentTransition(.opacity)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(palette.surface.opacity(0.88), in: .capsule)
                        .transition(.opacity.combined(with: .offset(y: -8)))
                }
            }
            .padding(.top, 10)
            Spacer(minLength: 0)
            HStack(alignment: .bottom, spacing: 10) {
                VStack(alignment: .leading, spacing: 0) {
                    Text("\(ride.metres) m")
                        .font(.figure(.title2))
                        .accessibilityIdentifier("ride-metres")
                    Text(ride.down && ride.best > 0 ? tr("Best \(ride.best) m") : "\(ride.speed) km/h")
                        .font(.caption.weight(.semibold).monospacedDigit())
                        .opacity(0.75)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 6)
                .frame(minWidth: 104, minHeight: 44, alignment: .leading)
                .background(palette.surface.opacity(0.88), in: .rect(cornerRadius: 16, style: .continuous))
                .accessibilityElement(children: .contain)
                power(ride)
            }
            .padding(.horizontal, 18)
            .padding(.bottom, 6)
        }
        .foregroundStyle(.primary)
        .animation(.easeInOut(duration: 0.3), value: word)
        .sensoryFeedback(.impact(weight: .heavy), trigger: ride.falls)
        .sensoryFeedback(.impact(weight: .medium), trigger: ride.airs)
        .sensoryFeedback(.impact(weight: .light), trigger: ride.power >= 1)
        .sensoryFeedback(.impact(weight: .light), trigger: ride.gates)
        .task(id: ride.airs) {
            guard ride.airs > 0 else { return flown = nil }
            flown = ride.flip ? tr("Backflip! \(Num.one(ride.flew)) s") : ride.turns > 0 ? "\(ride.turns * 360)° · \(Num.one(ride.flew)) s" : tr("Air! \(Num.one(ride.flew)) s")
            try? await Task.sleep(for: .seconds(1.8))
            if !Task.isCancelled { flown = nil }
        }
    }

    /// What has been pumped up, or collected at the gates: a bar that turns to the colour of the best once it is
    /// enough to fly, or as long as it makes them fast.
    private func power(_ ride: StageRunner.Ride) -> some View {
        let full = ride.power
        return GeometryReader { box in
            ZStack(alignment: .leading) {
                Capsule().fill(palette.surface.opacity(0.88))
                Capsule()
                    .fill(full >= 1 || ride.turbo ? Color(hex: 0xFF8E37) : Color.primary.opacity(0.75))
                    .frame(width: max(12, (box.size.width - 6) * min(1, full)))
                    .padding(3)
                    .animation(.linear(duration: 0.2), value: full)
            }
        }
        .frame(height: 16)
        .padding(.bottom, 14)
        .accessibilityElement()
        .accessibilityLabel(waves ? tr("Speed for an air") : tr("Speed from the gates"))
        .accessibilityValue("\(Int(min(1, full) * 100)) %")
        .accessibilityIdentifier("ride-power")
    }
}

/// How much a number suits the thing: a band that is full where the thing is at its best, a dot for the day
/// shown, and the number in words above it. A number that suits it less than half is marked.
private struct StageBand: View {
    let band: StageShow.Band
    let still: Bool
    @Environment(\.palette) private var palette

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(band.label)
                .font(.caption)
                .foregroundStyle(palette.muted)
            Text(band.say)
                .font(.footnote.weight(.bold).monospacedDigit())
                .foregroundStyle(band.low ? Signal.bad : palette.ink)
                .contentTransition(.opacity)
            GeometryReader { box in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(LinearGradient(stops: band.fit.map { .init(color: Signal.good.opacity(0.14 + 0.86 * min(1, max(0, $0[1]))), location: min(1, max(0, $0[0]))) },
                                             startPoint: .leading, endPoint: .trailing))
                        .frame(height: 8)
                        .padding(.horizontal, 4)
                    Circle()
                        .fill(band.low ? Signal.bad : palette.ink)
                        .overlay { Circle().strokeBorder(palette.surface, lineWidth: 3) }
                        .frame(width: 18, height: 18)
                        .shadow(color: .black.opacity(0.22), radius: 3, y: 1)
                        .offset(x: band.at * (box.size.width - 18))
                        .animation(still ? .easeOut(duration: 0.15) : .spring(response: 0.6, dampingFraction: 0.62), value: band.at)
                }
                .frame(maxHeight: .infinity)
            }
            .frame(height: 20)
            .padding(.top, 3)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.75)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(StageShow.spoken(band))
        .accessibilityIdentifier("stage-band")
    }
}

/// Where the moving picture goes: a box the runner puts its web view into while it plays.
private struct StagePicture: UIViewRepresentable {
    let runner: StageRunner
    /// The place on the screen of the ride, and not the one in the card.
    var wide = false

    func makeUIView(context: Context) -> UIView {
        let box = UIView()
        box.backgroundColor = .clear
        box.clipsToBounds = true
        // the sentence under it says what it shows; the box has a name for the tests
        box.isAccessibilityElement = false
        box.accessibilityIdentifier = wide ? "ride-picture" : "stage-picture"
        runner.settle(in: box, wide: wide)
        return box
    }

    func updateUIView(_ box: UIView, context: Context) {
        runner.settle(in: box, wide: wide)
    }

    static func dismantleUIView(_ box: UIView, coordinator: ()) {
        box.subviews.forEach { $0.removeFromSuperview() }
    }
}

/// Runs the page's own stage (`docs/design/ride.js` with `figure.js` and the rider's body) in one web view,
/// for as long as "What to take" is open. The web view gets its files from the app's copies through a scheme
/// of the app's own (`StageFiles`) and can reach nothing else: its page's policy allows no other source, it
/// may go to no other address, it keeps no data. Nothing is fetched or made before `begin`; it draws while
/// `playing` and is taken out of the window otherwise, which is what stops WebKit; `end` lets go of all of it.
@MainActor
@Observable
final class StageRunner {
    /// There is no stage here: the files could not be had, or this phone cannot draw it.
    private(set) var absent = StageRunner.unable
    /// A picture is there to be seen.
    private(set) var shown = false

    /// Whether what is on the stage can be ridden: on the numbers shown, and on those it was made for.
    private(set) var rides = (now: false, made: false)
    /// The reader's ride: how far down the slope or along the wave, and the furthest on this side, which stays on the phone.
    struct Ride: Equatable {
        var metres = 0, best = 0, falls = 0, airs = 0, gates = 0, turns = 0
        /// Kilometres an hour.
        var speed = 0
        var down = false, record = false, turbo = false, flip = false
        /// What has been pumped up, 0 to 1, and how many seconds the last air was.
        var power = 0.0, flew = 0.0
    }
    private(set) var ride = Ride()
    /// They have put the phone down in the middle of a ride: the card ends it.
    private(set) var alone = false
    @ObservationIgnored private let motion = CMMotionManager()

    /// The phone is hot or saves power: thirty pictures a second.
    @ObservationIgnored var calm = false {
        didSet { if calm != oldValue, loaded { web?.evaluateJavaScript("STAGE.calm(\(calm))") } }
    }

    /// The reader rides. The phone says how far it is tilted to the side, and stays awake, because nobody touches it.
    @ObservationIgnored var riding = false {
        didSet {
            guard riding != oldValue else { return }
            Trace.log(riding ? "stage ridden" : "stage rides by itself")
            UIApplication.shared.isIdleTimerDisabled = riding
            if riding {
                alone = false
                ride = Ride(best: UserDefaults.standard.integer(forKey: bestKey))
                guard motion.isDeviceMotionAvailable else { return }
                motion.deviceMotionUpdateInterval = 1 / 30
                motion.startDeviceMotionUpdates(to: .main) { [weak self] now, _ in
                    guard let gravity = now?.gravity else { return }
                    MainActor.assumeIsolated { self?.steer(gravity.x) }
                }
            } else {
                motion.stopDeviceMotionUpdates()
                keep(ride.metres)           // (whoever stops while they are still up has come as far)
            }
        }
    }

    private var paceKey: String { "stage.fine.\(want?.sport ?? "surf")" }
    private var bestKey: String { "ride.best.\(want?.sport ?? "surf")" }

    /// How much of the earth's pull goes to the phone's side is the sine of its tilt, however far it leans back.
    private func steer(_ side: Double) {
        guard loaded, let web else { return }
        let degrees = asin(min(1, max(-1, side))) * 180 / .pi
        web.evaluateJavaScript("STAGE.steer(\(String(format: "%.2f", degrees)))")
    }

    /// The furthest so far, which stays on the phone.
    private func keep(_ metres: Int) {
        if metres > UserDefaults.standard.integer(forKey: bestKey) { UserDefaults.standard.set(metres, forKey: bestKey) }
    }

    private func rode(_ metres: Double, down: Bool, _ message: [String: Any]) {
        guard riding, metres.isFinite else { return }
        var now = ride
        if !(down && ride.down) { now.metres = Int(metres) }        // (whoever has fallen slides on; it is where they fell that counts)
        now.power = ((message["power"] as? Double ?? 0) * 50).rounded() / 50
        now.airs = message["airs"] as? Int ?? 0
        now.flew = message["flew"] as? Double ?? 0
        now.gates = message["gates"] as? Int ?? 0
        if let v = message["v"] as? Double, v.isFinite { now.speed = Int((v * 3.6).rounded()) }
        now.turns = message["turns"] as? Int ?? 0
        now.flip = message["flip"] as? Bool ?? false
        now.turbo = message["turbo"] as? Bool ?? false
        // nobody holds the phone any more: it rode, fell and began again for as long as the battery lasted, with the screen kept on
        if down, message["left"] as? Double ?? 0 > 25 { alone = true }
        if down, !ride.down {
            now.falls += 1
            now.record = now.metres > now.best
            if now.record {
                now.best = now.metres
                keep(now.best)
            }
            Trace.log("ride fell metres=\(now.metres)")
        }
        now.down = down
        if now != ride { ride = now }
    }

    /// Once a web view has said it cannot draw the stage, no later one is made to ask again.
    @ObservationIgnored private static var unable = false

    @ObservationIgnored private var web: WKWebView?
    @ObservationIgnored private var keeper: Keeper?
    @ObservationIgnored private weak var card: UIView?
    @ObservationIgnored private weak var screen: UIView?
    private var box: UIView? { wide ? screen : card }

    /// The picture is on the screen of the ride. There is one web view, and it goes from one place to the other.
    @ObservationIgnored var wide = false {
        didSet {
            guard wide != oldValue else { return }
            // the last picture stays where it was while one place goes over into the other
            if let web, let from = oldValue ? screen : card, web.superview === from, let still = web.snapshotView(afterScreenUpdates: false) {
                still.frame = from.bounds
                still.tag = Self.still
                from.addSubview(still)
            }
            place()
        }
    }
    private static let still = 77

    /// How far from the screen's upper and lower edge the frame of the camera stands that is switched on.
    @ObservationIgnored var inset: [CGFloat] = [0, 0]
    @ObservationIgnored private var began = false
    @ObservationIgnored private var loaded = false
    @ObservationIgnored private var want: StageOrder?
    @ObservationIgnored private var sent: StageOrder?
    @ObservationIgnored private var asked = CACurrentMediaTime()

    @ObservationIgnored var playing = false {
        didSet {
            guard playing != oldValue else { return }
            Trace.log(playing ? "stage plays" : "stage rests")
            if playing {
                place()
                sent = nil
                push()
            } else {
                web?.evaluateJavaScript("window.STAGE && STAGE.close()")
                web?.removeFromSuperview()
                tell()
            }
        }
    }

    /// Fetches the files (the copies on disk answer at once), makes the web view and loads the page.
    func begin(_ store: ForecastStore) async {
        guard !began, !absent else { return }
        began = true
        asked = CACurrentMediaTime()
        Trace.log("stage asked")
        guard let set = await store.stageFiles() else {
            Trace.log("stage files none")
            absent = true
            return
        }
        Trace.log("stage files ms=\(ms(asked))")
        let start = CACurrentMediaTime()
        let keeper = Keeper(files: set.files) { await store.stageExtra($0, in: set.id) } heard: { [weak self] in self?.heard($0) } ended: { [weak self] in self?.reload() }
        let settings = WKWebViewConfiguration()
        settings.websiteDataStore = .nonPersistent()
        settings.setURLSchemeHandler(keeper, forURLScheme: StageFiles.scheme)
        settings.userContentController.add(Listener(keeper), name: "stage")
        settings.suppressesIncrementalRendering = true
        settings.dataDetectorTypes = []
        settings.allowsInlineMediaPlayback = false
        settings.mediaTypesRequiringUserActionForPlayback = .all
        settings.defaultWebpagePreferences.preferredContentMode = .mobile
        let web = WKWebView(frame: box?.bounds ?? CGRect(x: 0, y: 0, width: 340, height: 300), configuration: settings)
        web.isOpaque = false
        web.backgroundColor = .clear
        web.underPageBackgroundColor = .clear
        web.scrollView.backgroundColor = .clear
        web.scrollView.isScrollEnabled = false
        web.scrollView.bounces = false
        web.scrollView.contentInsetAdjustmentBehavior = .never
        web.scrollView.showsVerticalScrollIndicator = false
        web.scrollView.showsHorizontalScrollIndicator = false
        web.scrollView.pinchGestureRecognizer?.isEnabled = false
        web.allowsLinkPreview = false
        web.allowsBackForwardNavigationGestures = false
        web.accessibilityElementsHidden = true
        web.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        web.navigationDelegate = keeper
        self.keeper = keeper
        self.web = web
        place()
        reload()
        Trace.log("stage web made ms=\(ms(start))")
    }

    /// What the picture should show from now on.
    func show(_ order: StageOrder) {
        want = order
        push()
    }

    /// The box of the card, when there is one (again).
    func settle(in box: UIView, wide: Bool) {
        if wide { screen = box } else { card = box }
        if wide == self.wide { place() }
    }

    /// Lets go of the web view and everything it made.
    func end() {
        riding = false
        guard let web else { return }
        Trace.log("stage ended")
        web.evaluateJavaScript("window.STAGE && STAGE.close()")
        web.configuration.userContentController.removeScriptMessageHandler(forName: "stage")
        web.navigationDelegate = nil
        web.stopLoading()
        web.removeFromSuperview()
        self.web = nil
        keeper = nil
        loaded = false
        began = false
        shown = false
        sent = nil
    }

    private func ms(_ since: CFTimeInterval) -> String { String(format: "%.1f", (CACurrentMediaTime() - since) * 1000) }

    private func reload() {
        loaded = false
        shown = false
        sent = nil
        var page = StageFiles.page
        if Trace.on { page = URL(string: page.absoluteString + "?trace")! }
        web?.load(URLRequest(url: page))
        tell()
    }

    private func place() {
        guard playing, let web, let box, web.superview !== box else { return }
        box.subviews.filter { $0.tag == Self.still }.forEach { $0.removeFromSuperview() }
        web.frame = box.bounds
        box.addSubview(web)
        tell()
    }

    private func push() {
        guard loaded, playing, let web, let want, want != sent, !want.goesOn(from: sent) else { return }
        sent = want
        asked = CACurrentMediaTime()
        if want.play { web.evaluateJavaScript("STAGE.inset(\(inset[0]), \(inset[1]))") }
        web.evaluateJavaScript(want.call)
    }

    /// What the tests read off the box.
    private func tell() {
        box?.accessibilityValue = !playing || web?.superview == nil ? "resting" : shown ? "shown" : "coming"
    }

    private func heard(_ message: [String: Any]) {
        if let can = message["can"] as? Bool {
            Trace.log("stage can=\(can) ms=\(ms(asked))")
            if can {
                loaded = true
                let known = UserDefaults.standard.double(forKey: paceKey), age = Date.now.timeIntervalSince1970 - UserDefaults.standard.double(forKey: paceKey + ".at")
                if calm { web?.evaluateJavaScript("STAGE.calm(true)") }
                if known > 0, age < 86_400 { web?.evaluateJavaScript("STAGE.pace(\(known))") }        // (a day later it tries at full sharpness again)
                push()
            } else {
                Self.unable = true
                absent = true
                end()
            }
        }
        if let pace = message["pace"] as? Double {
            Trace.log("stage pace \(pace)")
            UserDefaults.standard.set(pace, forKey: paceKey)
            UserDefaults.standard.set(Date.now.timeIntervalSince1970, forKey: paceKey + ".at")
        }
        if let now = message["rides"] as? Bool { rides = (now, message["made"] as? Bool ?? false) }
        if let metres = message["ride"] as? Double { rode(metres, down: message["down"] as? Bool ?? false, message) }
        if let name = message["shown"] as? String {
            Trace.log("stage shown name=\(name) ms=\(ms(asked))")
            shown = true
            tell()
        }
        if let frames = message["frames"] as? Double, let cost = message["ms"] as? Double, let over = message["over"] as? Double {
            Trace.log("stage frames n=\(Int(frames)) ms=\(String(format: "%.2f", cost)) over=\(Int(over)) px=\(message["w"] as? Int ?? 0)x\(message["h"] as? Int ?? 0)")
        }
        if let problem = message["error"] as? String { Trace.log("stage problem \(problem)") }
    }

    /// Answers the web view: its files, where it may go, what its page says.
    @MainActor
    private final class Keeper: NSObject, WKURLSchemeHandler, WKNavigationDelegate {
        private var files: [String: URL]
        /// Fetches a rider file that is not among them.
        private let extra: (String) async -> URL?
        /// The requests that are still waiting for an answer.
        private var open: Set<ObjectIdentifier> = []
        let heard: ([String: Any]) -> Void
        let ended: () -> Void

        init(files: [String: URL], extra: @escaping (String) async -> URL?, heard: @escaping ([String: Any]) -> Void, ended: @escaping () -> Void) {
            self.files = files
            self.extra = extra
            self.heard = heard
            self.ended = ended
        }

        func webView(_ webView: WKWebView, start task: any WKURLSchemeTask) {
            guard let url = task.request.url else { return refuse(task) }
            if let answer = StageFiles.answer(to: url, from: files) { return give(answer, to: task, url) }
            // a rider file this build does not know: the app fetches it, the web view only waits
            guard let path = StageFiles.path(of: url), files[path] == nil, StageFiles.isRider(path) else { return refuse(task) }
            let id = ObjectIdentifier(task)
            open.insert(id)
            Task {
                let copy = await extra(path)
                Trace.log("stage extra \(path) \(copy == nil ? "none" : "fetched")")
                if let copy { files[path] = copy }
                guard open.remove(id) != nil else { return }        // (WebKit no longer waits for it)
                if let answer = StageFiles.answer(to: url, from: files) { give(answer, to: task, url) } else { refuse(task) }
            }
        }

        func webView(_ webView: WKWebView, stop task: any WKURLSchemeTask) { open.remove(ObjectIdentifier(task)) }

        private func give(_ answer: (body: Data, kind: String), to task: any WKURLSchemeTask, _ url: URL) {
            guard let response = HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: [
                "Content-Type": answer.kind, "Content-Length": "\(answer.body.count)", "Cache-Control": "no-store",
            ]) else { return refuse(task) }
            task.didReceive(response)
            task.didReceive(answer.body)
            task.didFinish()
        }

        private func refuse(_ task: any WKURLSchemeTask) {
            Trace.log("stage refused \(task.request.url?.absoluteString ?? "")")
            task.didFailWithError(URLError(.fileDoesNotExist))
        }

        /// Only the stage's own page is shown: nothing in it leads anywhere.
        func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction) async -> WKNavigationActionPolicy {
            guard let url = action.request.url, action.targetFrame?.isMainFrame == true, StageFiles.isPage(url) else { return .cancel }
            return .allow
        }

        /// The web view's own process was ended, by the phone for its memory: the page is loaded again.
        func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
            Trace.log("stage process ended")
            ended()
        }
    }

    /// Hands the page's messages on without holding the runner, which the web view would otherwise keep alive.
    @MainActor
    private final class Listener: NSObject, WKScriptMessageHandler {
        weak var keeper: Keeper?

        init(_ keeper: Keeper) { self.keeper = keeper }

        func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
            guard message.frameInfo.isMainFrame, let body = message.body as? [String: Any] else { return }
            keeper?.heard(body)
        }
    }
}
