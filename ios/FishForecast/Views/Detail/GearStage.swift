import SwiftUI
import WebKit

/// The stage beside a ranking of boards, skis or snowboards: the thing on a wave or a slope with a rider on
/// it, on this day or on the day it was made for. The picture comes first (the page's own, `StagePicture`)
/// with the switch between the two days laid over its top; under it every thing of the group as a chip with
/// its drawing and its name, then a sentence and a band per number. The card is as high for every choice and
/// either day: the chips are the same whichever is chosen, and it keeps room for the longest sentence and the
/// most bands.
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

    private var change: Animation { reduceMotion ? .easeOut(duration: 0.15) : .easeInOut(duration: 0.28) }

    var body: some View {
        let show = StageShow(current, day: day)
        let order = StageOrder(current, world: world, day: show.day, still: reduceMotion)
        let playing = inSight && scenePhase == .active && !covered
        VStack(alignment: .leading, spacing: 0) {
            ZStack {
                // the ground the picture comes over, and the one its own card has between two rides: the fish on
                // the side's dark, so nothing changes when the web view's card lies over it
                Color(hex: world == .ski ? 0x26365C : 0x18343F)
                FishShape().fill(Color(hex: 0xFF8E37))
                    .overlay { FishShape.eye.fill(Color(hex: world == .ski ? 0x26365C : 0x18343F)) }
                    .frame(width: 88, height: 88)
                    .offset(y: -15)             // (where the card's fish swims, over its ripple and its words)
                    .accessibilityHidden(true)
                StagePicture(runner: runner)
            }
            .aspectRatio(8 / 7, contentMode: .fit)
            .onGeometryChange(for: Bool.self) { box in
                // whether any of the picture is in the sheet's page
                guard let page = box.bounds(of: .scrollView), box.size.height > 1 else { return true }
                return page.intersects(box.frame(in: .local).insetBy(dx: 0, dy: 8))
            } action: { inSight = $0 }
            .overlay(alignment: .top) {
                // this day or at its best, over the top of the picture. The advice to take nothing has one day only.
                if show.hasBest {
                    Picker(tr("Day shown"), selection: Binding(get: { show.day }, set: setDay)) {
                        Text(tr("This day")).tag(true)
                        Text(tr("At its best")).tag(false)
                    }
                    .pickerStyle(.segmented)
                    .fixedSize()
                    .padding(3)
                    .background(.regularMaterial, in: .capsule)
                    .padding(.top, 10)
                    .padding(.horizontal, 10)
                    .transition(.opacity)
                }
            }
            VStack(alignment: .leading, spacing: 12) {
                StageFlow(spacing: 7) {
                    ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in
                        chip(row, pick: index == 0)
                    }
                }
                .accessibilityElement(children: .contain)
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
            .padding(14)
        }
        .background(palette.surface)
        .clipShape(.rect(cornerRadius: 22, style: .continuous))
        .animation(change, value: show)
        .sensoryFeedback(.selection, trigger: current.name)
        .onChange(of: order, initial: true) { runner.show(order) }
        .onChange(of: playing, initial: true) { runner.playing = playing }
        .task { await runner.begin(store) }
        .onDisappear { runner.playing = false }
    }

    /// One thing of the group: its drawing, its name, how well it fits the day, and a check on the day's
    /// pick. The one on the stage stands on the accent's ground. It is as wide as its name, whichever is chosen.
    private func chip(_ row: GearRanking.Row, pick: Bool) -> some View {
        let on = row.name == current.name
        return Button {
            guard !on else { return }
            withAnimation(change) { choose(row.name) }
        } label: {
            HStack(spacing: 7) {
                GearArtView(art: row.art, small: true)
                    .frame(width: 18, height: 28)
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 4) {
                        Text(tr(word: row.name))
                            .font(.subheadline.weight(.semibold))
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                        if pick {
                            Image(systemName: "checkmark")
                                .font(.caption2.weight(.heavy))
                                .foregroundStyle(palette.tint)
                        }
                    }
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
        .accessibilityLabel(pick ? "\(tr(word: row.name)), \(tr(word: row.grade)), \(tr("The pick of the day"))" : "\(tr(word: row.name)), \(tr(word: row.grade))")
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

/// Chips side by side, as many as fit a row, then the next row. A chip wider than the row gets the row.
private struct StageFlow: Layout {
    var spacing: CGFloat = 8

    private func rows(_ subviews: Subviews, in width: CGFloat) -> (frames: [CGRect], size: CGSize) {
        var frames: [CGRect] = [], x: CGFloat = 0, y: CGFloat = 0, tall: CGFloat = 0, wide: CGFloat = 0
        for view in subviews {
            var size = view.sizeThatFits(.unspecified)
            if size.width > width { size = view.sizeThatFits(ProposedViewSize(width: width, height: nil)) }
            if x > 0, x + size.width > width + 0.5 {
                x = 0
                y += tall + spacing
                tall = 0
            }
            frames.append(CGRect(origin: CGPoint(x: x, y: y), size: size))
            x += size.width + spacing
            tall = max(tall, size.height)
            wide = max(wide, x - spacing)
        }
        return (frames, CGSize(width: wide, height: y + tall))
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? .infinity
        let size = rows(subviews, in: width).size
        return CGSize(width: width.isFinite ? width : size.width, height: size.height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (view, frame) in zip(subviews, rows(subviews, in: bounds.width).frames) {
            view.place(at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY), proposal: ProposedViewSize(frame.size))
        }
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
