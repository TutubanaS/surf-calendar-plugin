import SwiftUI
import WebKit

/// The live camera of a place, under the day card. The player is the owner's own, shown as it is; it only
/// starts when asked to, and stops when it has been out of sight for a while or the app is put away.
struct CameraCard: View {
    let place: Place
    let day: ForecastDay
    let now: Date
    /// The site the app belongs to: what an embedded player is told it is shown on.
    let site: URL?
    let later: [CameraJoke]
    let earlier: [CameraJoke]
    /// Whether the player is running: it starts when asked to, never by itself.
    @Binding var playing: Bool
    let backToToday: () -> Void

    @Environment(\.palette) private var palette
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase
    /// A sheet lies over the page: the stream is as much out of sight as a screen further down.
    @Environment(\.underSheet) private var underSheet
    @State private var away: Task<Void, Never>?
    /// Whether the card is drawn as today's. It follows the chosen day only while the card is in view: its two
    /// forms differ in height, and changing that above the part of the screen being read (the charts, say)
    /// would move everything under the reader's eyes. Out of view it waits, and changes when it is seen again.
    @State private var drawnToday: Bool?
    @State private var inView = true
    /// The height of a card without a picture; `GearButton` has the same.
    @ScaledMetric(relativeTo: .body) private var shortCard: CGFloat = 92
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        let kind = CameraKind(place)
        let today = place.clock.dayNumber(now)
        let realToday = day.id == today
        let isToday = drawnToday ?? realToday
        // every line the short card can show on another day: it keeps room for the longest, so it is one height on all of them
        let lines = kind == .none ? [] : Array(Set(place.days.filter { $0.id != today }.map {
            PosterLine(title: tr(word: CameraWords.joke(place, day: $0, now: now, later: later, earlier: earlier).title),
                       hint: CameraWords.comeBack(place, day: $0, now: now).short)
        }))
        Group {
            if kind == .none {
                let card = CameraWords.missing(place.world)
                poster(card, hint: CameraWords.Hint(long: card.text, short: place.world == .ski ? tr("None found for this resort yet.") : tr("None found for this beach yet.")),
                       symbol: "video.slash.fill", dimmed: true)
            } else if !isToday {
                // a camera films today only: the card says so, and a tap anywhere on it brings the days back to today
                Button(action: backToToday) {
                    poster(CameraWords.otherDay(place, day: day, now: now, later: later, earlier: earlier),
                           hint: CameraWords.comeBack(place, day: day, now: now), symbol: "video.fill", room: lines,
                           mark: "arrow.uturn.backward")
                }
                .buttonStyle(.plain)
                .accessibilityHint(tr("Goes back to today, when the camera is live"))
            } else if case .play(let player, let page) = kind {
                live(player: player, page: page, host: kind.host)
            } else if case .link(let page) = kind {
                // one card that is the button, like the way back to today: the same room as on other days, so
                // with no picture to show, today's card is no taller than theirs
                Button {
                    openURL(page)
                } label: {
                    poster(CameraWords.onItsOwnSite(host: kind.host), hint: CameraWords.ownSite(place.world), symbol: "video.fill",
                           room: lines, mark: "arrow.up.right")
                }
                .buttonStyle(.plain)
                .accessibilityHint(tr("Opens the camera on its own site"))
            }
        }
        .transition(.opacity)
        .onChange(of: realToday, initial: true) {
            if !realToday { playing = false } else if case .play = kind, inView { start() }      // today, and a player to show: it plays without being asked
            if drawnToday == nil || !inView {
                if drawnToday == nil { drawnToday = realToday }
            } else {
                withAnimation(.smooth(duration: 0.45)) { drawnToday = realToday }      // grows or shrinks in place, and what is below moves with it
            }
        }
        .onChange(of: place.id) { playing = false; drawnToday = realToday }
        .onChange(of: scenePhase) { if scenePhase != .active { playing = false } }
        .onDisappear { playing = false }
        .onScrollVisibilityChange(threshold: 0.01) { visible in
            inView = visible
            if visible, realToday, case .play = kind { start() }
            if visible, drawnToday != realToday {
                withAnimation(.smooth(duration: 0.45)) { drawnToday = realToday }
            }
            leave(!visible)
        }
        .onChange(of: underSheet) {
            guard inView else { return }
            if !underSheet, realToday, case .play = kind { start() }
            leave(underSheet)
        }
    }

    /// It plays without being asked, unless the phone saves power: a stream is the dearest thing on the page, and
    /// the card then says "Watch the live camera" and waits for the tap.
    private func start() {
        if !Power.shared.sparing { playing = true }
    }

    /// Out of sight for 15 s, scrolled away or under a sheet: it stops pulling video.
    private func leave(_ gone: Bool) {
        away?.cancel()
        guard playing, gone else { return }
        away = Task {
            try? await Task.sleep(for: .seconds(15))
            if !Task.isCancelled { playing = false }
        }
    }

    // MARK: playing here

    private func live(player: URL, page: URL, host: String) -> some View {
        let panorama = player.absoluteString.contains("panomax") || player.absoluteString.contains("kriegerhorn")
        return VStack(alignment: .leading, spacing: 8) {
            Widescreen {
                if playing {
                    CameraPlayer(source: player, title: tr("Live camera at \(place.name)"), site: site)
                } else {
                    Button {
                        playing = true
                    } label: {
                        ZStack {
                            LinearGradient(colors: [palette.heroTop, palette.heroBottom], startPoint: .top, endPoint: .bottom)
                            VStack(spacing: 10) {
                                Image(systemName: "play.fill")
                                    .font(.title2)
                                    .foregroundStyle(palette.heroBottom)
                                    .frame(width: 60, height: 60)
                                    .background(palette.heroInk, in: .circle)
                                Text(panorama ? tr("Show the panorama") : tr("Watch the live camera"))
                                    .font(.headline)
                                    .foregroundStyle(palette.heroInk)
                                Text(tr("Plays from \(host)"))
                                    .font(.footnote)
                                    .foregroundStyle(palette.heroMuted)
                            }
                            .padding()
                        }
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(panorama ? tr("Show the panorama of \(place.name)") : tr("Watch the live camera at \(place.name)"))
                }
            }
            .clipShape(.rect(cornerRadius: 26, style: .continuous))

            HStack(spacing: 8) {
                Label(panorama ? tr("Panorama, renewed every few minutes") : tr("Live"), systemImage: "circle.fill")
                    .labelStyle(StatusLabel(dot: playing ? palette.fireFill : palette.muted))
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(palette.ink)
                Spacer(minLength: 8)
                Link(destination: page) {
                    Label(tr("Open at \(host)"), systemImage: "arrow.up.right")
                        .labelStyle(.titleAndIcon)
                        .font(.footnote.weight(.semibold))
                }
            }
            .padding(.horizontal, 4)
        }
    }

    // MARK: a card instead of a picture

    /// An icon, what the card is about in three lines, and a mark for what a tap does. The words are a title
    /// and a plain line under it, in the longest form that fits: a title of one line gets two lines under it,
    /// a title of two lines gets one, so the card is always full and always the same height.
    private func poster(_ card: CameraWords.Card, hint: CameraWords.Hint, symbol: String, dimmed: Bool = false,
                        room: [PosterLine] = [], mark: String? = nil) -> some View {
        HStack(spacing: 14) {
            Image(systemName: symbol)
                .font(.body.weight(.semibold))
                .foregroundStyle(dimmed ? palette.muted : palette.ink)
                .frame(width: 44, height: 44)
                .background(palette.ink.opacity(0.08), in: .circle)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(card.status)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(palette.muted)
                // With the phone's text turned up the card grows with it and the screen does not get wider: the
                // title then takes the second line the card has room for, instead of being cut short.
                Text(tr(word: card.title))
                    .font(.headline)
                    .foregroundStyle(palette.ink)
                    .lineLimit(textSize > .large ? 2 : 1)
                Text(hint.short)
                    .font(.subheadline)
                    .foregroundStyle(palette.muted)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .frame(maxWidth: .infinity, alignment: .leading)
            if let mark {
                Image(systemName: mark)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(palette.muted)
                    .accessibilityHidden(true)
            }
        }
        .padding(.horizontal, 16)
        .frame(height: shortCard)       // the height of the gear button under it: two cards of a kind
        .background(palette.surface, in: .rect(cornerRadius: 26, style: .continuous))
        .contentShape(.rect(cornerRadius: 26, style: .continuous))
        .accessibilityElement(children: .combine)
    }

}

/// A title and the short line under it: what the short card keeps room for.
private struct PosterLine: Hashable {
    let title: String
    let hint: String
}

/// A box as wide as it is given and nine sixteenths as tall, in whole points. A height with a fraction lands
/// on one pixel or the next depending on where the card sits on screen, and everything below it shifts by that.
private struct Widescreen: Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? 320
        return CGSize(width: width, height: (width * 9 / 16).rounded())
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for view in subviews {
            view.place(at: bounds.origin, proposal: ProposedViewSize(bounds.size))
        }
    }
}

/// A small dot before a status word: lit while the camera plays.
private struct StatusLabel: LabelStyle {
    let dot: Color

    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 6) {
            Circle().fill(dot).frame(width: 8, height: 8)
            configuration.title
        }
    }
}

/// The owner's player in a frame, the way the page embeds it: untouched, told which site shows it,
/// with nothing kept afterwards. A link inside it opens in the browser, not in the frame.
private struct CameraPlayer: UIViewRepresentable {
    let source: URL
    let title: String
    let site: URL?

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.allowsInlineMediaPlayback = true
        configuration.mediaTypesRequiringUserActionForPlayback = []
        configuration.websiteDataStore = .nonPersistent()
        let view = WKWebView(frame: .zero, configuration: configuration)
        view.isOpaque = false
        view.backgroundColor = .black
        view.scrollView.isScrollEnabled = false
        view.scrollView.bounces = false
        view.navigationDelegate = context.coordinator
        view.uiDelegate = context.coordinator
        view.loadHTMLString(Self.page(source: source, title: title), baseURL: site)
        return view
    }

    func updateUIView(_ view: WKWebView, context: Context) {}

    static func dismantleUIView(_ view: WKWebView, coordinator: Coordinator) {
        view.stopLoading()
        view.loadHTMLString("", baseURL: nil)           // ends the stream at once
    }

    /// YouTube plays by itself only when muted and asked to stay in the page.
    static func address(_ source: URL) -> String {
        let text = source.absoluteString
        guard text.contains("youtube") else { return text }
        return text + (text.contains("?") ? "&" : "?") + "autoplay=1&mute=1&playsinline=1&rel=0"
    }

    static func page(source: URL, title: String) -> String {
        func escape(_ text: String) -> String {
            text.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "\"", with: "&quot;")
                .replacingOccurrences(of: "<", with: "&lt;")
        }
        return """
        <!doctype html><meta name="viewport" content="width=device-width,initial-scale=1">
        <style>html,body{margin:0;height:100%;background:#000}iframe{border:0;width:100%;height:100%;display:block}</style>
        <iframe src="\(escape(address(source)))" title="\(escape(title))" allow="autoplay; fullscreen; encrypted-media; picture-in-picture" allowfullscreen scrolling="no" sandbox="allow-scripts allow-same-origin allow-presentation allow-popups" referrerpolicy="strict-origin-when-cross-origin"></iframe>
        """
    }

    @MainActor
    final class Coordinator: NSObject, WKNavigationDelegate, WKUIDelegate {
        private var loaded = false

        func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction) async -> WKNavigationActionPolicy {
            // the frame's own page loads once; anything else that wants the whole frame is a link, and goes to the browser
            guard action.targetFrame?.isMainFrame == true else { return .allow }
            if !loaded {
                loaded = true
                return .allow
            }
            if let url = action.request.url, ["http", "https"].contains(url.scheme) { await UIApplication.shared.open(url) }
            return .cancel
        }

        func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                     for action: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
            if let url = action.request.url, ["http", "https"].contains(url.scheme) { UIApplication.shared.open(url) }
            return nil
        }
    }
}
