import SwiftUI
import WebKit

/// The stage beside a ranking of boards, skis or snowboards: the thing on a wave or a slope with a rider on
/// it, on this day or on the day it was made for. The picture comes first (the page's own, `StagePicture`),
/// under it the rack with every thing of the group, then the chosen one's name with the switch between its
/// two days, a sentence and a band per number. The card is as high for every row and either day: it keeps
/// room for the longest name, the longest sentence and the most bands.
struct GearStageCard: View {
    let world: World
    /// The rows that have a stage, best first, each with what the scripts say of it on this day.
    let rows: [GearRanking.Row]
    let stages: [GearStage]
    let current: GearStage
    let day: Bool
    let runner: StageRunner
    /// The reader's own gear is over the sheet: nothing moves under it.
    let covered: Bool
    let choose: (String) -> Void
    let setDay: (Bool) -> Void

    @Environment(ForecastStore.self) private var store
    @Environment(\.palette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var inSight = true
    /// The way the choice last moved along the rack: the name slides in from there.
    @State private var forward = true
    /// A finger is sliding along the rack: the picture waits until it rests or lifts.
    @State private var sliding = false
    @State private var waiting: Task<Void, Never>?

    private var change: Animation { reduceMotion ? .easeOut(duration: 0.15) : .easeInOut(duration: 0.28) }

    var body: some View {
        let show = StageShow(current, day: day)
        let order = StageOrder(current, world: world, day: show.day, still: reduceMotion)
        let playing = inSight && scenePhase == .active && !covered
        VStack(alignment: .leading, spacing: 0) {
            ZStack {
                LinearGradient(stops: world == .ski
                    ? [.init(color: Color(hex: 0xA9C9EA), location: 0.14), .init(color: Color(hex: 0xEEF3FA), location: 0.15), .init(color: Color(hex: 0xDDE7F4), location: 1)]
                    : [.init(color: Color(hex: 0xF3E3C6), location: 0.24), .init(color: Color(hex: 0x2E7F88), location: 0.25), .init(color: Color(hex: 0x0E5561), location: 1)],
                               startPoint: .top, endPoint: .bottom)
                StagePicture(runner: runner)
            }
            .aspectRatio(8 / 7, contentMode: .fit)
            .onGeometryChange(for: Bool.self) { box in
                // whether any of the picture is in the sheet's page
                guard let page = box.bounds(of: .scrollView), box.size.height > 1 else { return true }
                return page.intersects(box.frame(in: .local).insetBy(dx: 0, dy: 8))
            } action: { inSight = $0 }
            GearRack(rows: rows, chosen: current.name, sliding: $sliding, still: reduceMotion) { pick($0) }
                .padding(.horizontal, 10)
                .padding(.top, 10)
            VStack(alignment: .leading, spacing: 12) {
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .center, spacing: 12) {
                        name(show)
                        daySwitch(show).fixedSize()
                    }
                    VStack(alignment: .leading, spacing: 10) {
                        name(show)
                        daySwitch(show)
                    }
                }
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
            }
            .padding(.horizontal, 14)
            .padding(.top, 10)
            .padding(.bottom, 14)
        }
        .background(palette.surface)
        .clipShape(.rect(cornerRadius: 22, style: .continuous))
        .animation(change, value: show)
        .sensoryFeedback(.selection, trigger: current.name)
        .onChange(of: order, initial: true) { old, new in
            waiting?.cancel()
            guard sliding, old.name != new.name else { return runner.show(new) }
            // a finger on its way along the rack: the picture follows where it rests
            waiting = Task {
                try? await Task.sleep(for: .milliseconds(250))
                if !Task.isCancelled { runner.show(new) }
            }
        }
        .onChange(of: sliding) {
            guard !sliding else { return }          // lifted: the picture follows now
            waiting?.cancel()
            runner.show(order)
        }
        .onChange(of: playing, initial: true) { runner.playing = playing }
        .task { await runner.begin(store) }
        .onDisappear {
            waiting?.cancel()
            runner.playing = false
        }
    }

    private func pick(_ name: String) {
        guard name != current.name, let from = rows.firstIndex(where: { $0.name == current.name }),
              let to = rows.firstIndex(where: { $0.name == name }) else { return }
        forward = to > from
        withAnimation(change) { choose(name) }
    }

    /// The chosen thing's name; another slides in from the side the choice moved to. Its room is the same for
    /// every thing of the group, so the line is laid out one way whichever is chosen: it asks for the width of
    /// the group's longest name at two thirds of its size (a long name shrinks before it would wrap), and the
    /// switch stands beside it where that fits.
    private func name(_ show: StageShow) -> some View {
        ZStack(alignment: .leading) {
            ForEach(Array(Set(stages.map { StageShow($0, day: true).title })).sorted(), id: \.self) { longest in
                Text(longest).font(.display(.subheadline))
            }
            Text(verbatim: " ").font(.display(.title2))
        }
        .lineLimit(1)
        .hidden()
        .accessibilityHidden(true)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .leading) {
            Text(show.title)
                .font(.display(.title2))
                .foregroundStyle(palette.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.55)
                .frame(maxWidth: .infinity, alignment: .leading)
                .id(show.title)
                .transition(reduceMotion ? .opacity : .asymmetric(
                    insertion: .offset(x: forward ? 28 : -28).combined(with: .opacity),
                    removal: .offset(x: forward ? -28 : 28).combined(with: .opacity)))
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("stage-title")
        }
    }

    /// This day or at its best. The advice to take nothing has one day only: the switch keeps its room and is gone.
    private func daySwitch(_ show: StageShow) -> some View {
        Picker(tr("Day shown"), selection: Binding(get: { show.day }, set: setDay)) {
            Text(tr("This day")).tag(true)
            Text(tr("At its best")).tag(false)
        }
        .pickerStyle(.segmented)
        .opacity(show.hasBest ? 1 : 0)
        .disabled(!show.hasBest)
        .accessibilityHidden(!show.hasBest)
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

/// The rack under the picture: every thing of the group side by side, best first, each standing upright as
/// its own outline at its true length beside the others, with a bar for how well it fits the day and a mark
/// on the day's pick. The one on the stage is lifted and in the accent colour. A tap chooses, and so does a
/// finger sliding along it. One height whatever the group; with few things the slots are wider and centred.
private struct GearRack: View {
    let rows: [GearRanking.Row]
    let chosen: String
    @Binding var sliding: Bool
    let still: Bool
    let choose: (String) -> Void

    @Environment(\.palette) private var palette
    @Namespace private var ground
    /// Whether a stroke that began on the rack runs along it (and not up or down the sheet).
    @State private var along: Bool?

    /// Points for one unit of the drawings (`outline()` of gear-view.js draws on 48 units): a gun is 72 points long.
    private static let scale = 1.64
    private static let tall: CGFloat = 76
    private static let lift: CGFloat = 6

    var body: some View {
        GeometryReader { box in
            let slot = min(68, box.size.width / CGFloat(max(1, rows.count)))
            HStack(spacing: 0) {
                ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in
                    let on = row.name == chosen
                    Button { choose(row.name) } label: {
                        VStack(spacing: 5) {
                            GearArtView(art: row.art, rack: Self.scale)
                                .foregroundStyle(on ? palette.tint : row.off ? palette.muted.opacity(0.75) : palette.ink.opacity(0.8))
                                .frame(width: slot, height: Self.tall)
                                .offset(y: on ? 0 : Self.lift)
                            FitBar(score: row.score ?? 0, lit: !row.off)
                                .frame(width: max(12, slot - 14))
                                .padding(.top, Self.lift)
                            // the day's pick, whichever stands on the stage
                            Image(systemName: "checkmark")
                                .font(.system(size: 8, weight: .heavy))
                                .foregroundStyle(palette.tint)
                                .opacity(index == 0 ? 1 : 0)
                                .frame(height: 8)
                        }
                        .padding(.vertical, 7)
                        .frame(width: slot)
                        .background {
                            if on {
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .fill(palette.tint.opacity(0.14))
                                    .padding(.horizontal, 1)
                                    .matchedGeometryEffect(id: "ground", in: ground)
                            }
                        }
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("\(tr(word: row.name)), \(tr(word: row.grade))")
                    .accessibilityValue(index == 0 ? tr("The pick of the day") : "")
                    .accessibilityAddTraits(on ? .isSelected : [])
                    .accessibilityHint(tr("Shows it in the picture"))
                    .accessibilityAdjustableAction { way in step(way == .increment ? 1 : -1) }
                    .accessibilityIdentifier("stage-slot")
                }
            }
            .frame(maxWidth: .infinity)
            .contentShape(.rect)
            // a finger sliding along the rack chooses as it goes; one that sets off up or down scrolls the sheet
            .simultaneousGesture(DragGesture(minimumDistance: 10)
                .onChanged { drag in
                    if along == nil { along = abs(drag.translation.width) > abs(drag.translation.height) }
                    guard along == true, !rows.isEmpty else { return }
                    sliding = true
                    let first = (box.size.width - slot * CGFloat(rows.count)) / 2
                    let index = min(rows.count - 1, max(0, Int((drag.location.x - first) / slot)))
                    if rows[index].name != chosen { choose(rows[index].name) }
                }
                .onEnded { _ in
                    along = nil
                    sliding = false
                })
        }
        .frame(height: Self.tall + Self.lift + 5 + 5 + 5 + 8 + 14)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(tr("Choose what stands in the picture"))
        .accessibilityIdentifier("stage-rack")
    }

    private func step(_ by: Int) {
        guard let at = rows.firstIndex(where: { $0.name == chosen }), rows.indices.contains(at + by) else { return }
        choose(rows[at + by].name)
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

    func makeUIView(context: Context) -> UIView {
        let box = UIView()
        box.backgroundColor = .clear
        box.clipsToBounds = true
        // the sentence under it says what it shows; the box has a name for the tests
        box.isAccessibilityElement = false
        box.accessibilityIdentifier = "stage-picture"
        runner.settle(in: box)
        return box
    }

    func updateUIView(_ box: UIView, context: Context) {
        runner.settle(in: box)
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

    /// Once a web view has said it cannot draw the stage, no later one is made to ask again.
    @ObservationIgnored private static var unable = false

    @ObservationIgnored private var web: WKWebView?
    @ObservationIgnored private var keeper: Keeper?
    @ObservationIgnored private weak var box: UIView?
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
        guard let files = await store.stageFiles() else {
            Trace.log("stage files none")
            absent = true
            return
        }
        Trace.log("stage files ms=\(ms(asked))")
        let start = CACurrentMediaTime()
        let keeper = Keeper(files: files) { [weak self] in self?.heard($0) } ended: { [weak self] in self?.reload() }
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
    func settle(in box: UIView) {
        guard self.box !== box || (playing && web?.superview !== box) else { return }
        self.box = box
        place()
    }

    /// Lets go of the web view and everything it made.
    func end() {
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
        web.frame = box.bounds
        box.addSubview(web)
        tell()
    }

    private func push() {
        guard loaded, playing, let web, let want, want != sent else { return }
        sent = want
        asked = CACurrentMediaTime()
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
                push()
            } else {
                Self.unable = true
                absent = true
                end()
            }
        }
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
        let files: [String: URL]
        let heard: ([String: Any]) -> Void
        let ended: () -> Void

        init(files: [String: URL], heard: @escaping ([String: Any]) -> Void, ended: @escaping () -> Void) {
            self.files = files
            self.heard = heard
            self.ended = ended
        }

        func webView(_ webView: WKWebView, start task: any WKURLSchemeTask) {
            guard let url = task.request.url, let answer = StageFiles.answer(to: url, from: files),
                  let response = HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: [
                      "Content-Type": answer.kind, "Content-Length": "\(answer.body.count)", "Cache-Control": "no-store",
                  ]) else {
                Trace.log("stage refused \(task.request.url?.absoluteString ?? "")")
                task.didFailWithError(URLError(.fileDoesNotExist))
                return
            }
            task.didReceive(response)
            task.didReceive(answer.body)
            task.didFinish()
        }

        func webView(_ webView: WKWebView, stop task: any WKURLSchemeTask) {}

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
