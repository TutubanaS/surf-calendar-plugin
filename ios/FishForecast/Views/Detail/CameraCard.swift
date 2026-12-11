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
    @State private var away: Task<Void, Never>?

    var body: some View {
        let kind = CameraKind(place)
        let isToday = day.id == place.clock.dayNumber(now)
        Group {
            if kind == .none {
                poster(CameraWords.missing(place.world), symbol: "video.slash.fill", dimmed: true) { EmptyView() }
            } else if !isToday {
                let card = CameraWords.otherDay(place, day: day, now: now, later: later, earlier: earlier)
                poster(card, symbol: "video.fill", link: page(kind).map { ("See it now at \(kind.host)", $0) }) {
                    Button("Back to today", action: backToToday)
                        .buttonStyle(.bordered)
                        .buttonBorderShape(.capsule)
                }
            } else if case .play(let player, let page) = kind {
                live(player: player, page: page, host: kind.host)
            } else if case .link(let page) = kind {
                poster(CameraWords.onItsOwnSite(host: kind.host), symbol: "video.fill") {
                    Button {
                        openURL(page)
                    } label: {
                        Label("Watch", systemImage: "arrow.up.right")
                    }
                    .buttonStyle(.borderedProminent)
                    .buttonBorderShape(.capsule)
                }
            }
        }
        .onChange(of: isToday) { if !isToday { playing = false } }
        .onChange(of: place.id) { playing = false }
        .onChange(of: scenePhase) { if scenePhase != .active { playing = false } }
        .onDisappear { playing = false }
        .onScrollVisibilityChange(threshold: 0.1) { visible in
            away?.cancel()
            guard playing, !visible else { return }
            away = Task {                      // out of sight for 15 s: stop pulling video
                try? await Task.sleep(for: .seconds(15))
                if !Task.isCancelled { playing = false }
            }
        }
    }

    private func page(_ kind: CameraKind) -> URL? {
        switch kind {
        case .play(_, let page), .link(let page): page
        case .none: nil
        }
    }

    // MARK: playing here

    private func live(player: URL, page: URL, host: String) -> some View {
        let panorama = player.absoluteString.contains("panomax") || player.absoluteString.contains("kriegerhorn")
        return VStack(alignment: .leading, spacing: 8) {
            ZStack {
                if playing {
                    CameraPlayer(source: player, title: "Live camera at \(place.name)", site: site)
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
                                Text(panorama ? "Show the panorama" : "Watch the live camera")
                                    .font(.headline)
                                    .foregroundStyle(palette.heroInk)
                                Text("Plays from \(host)")
                                    .font(.footnote)
                                    .foregroundStyle(palette.heroMuted)
                            }
                            .padding()
                        }
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(panorama ? "Show the panorama of \(place.name)" : "Watch the live camera at \(place.name)")
                }
            }
            .aspectRatio(16 / 9, contentMode: .fit)
            .clipShape(.rect(cornerRadius: 26, style: .continuous))

            HStack(spacing: 8) {
                Label(panorama ? "Panorama, renewed every few minutes" : "Live", systemImage: "circle.fill")
                    .labelStyle(StatusLabel(dot: playing ? palette.fireFill : palette.muted))
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(palette.ink)
                Spacer(minLength: 8)
                Link(destination: page) {
                    Label("Open at \(host)", systemImage: "arrow.up.right")
                        .labelStyle(.titleAndIcon)
                        .font(.footnote.weight(.semibold))
                }
            }
            .padding(.horizontal, 4)
        }
    }

    // MARK: a card instead of a picture

    private func poster<Action: View>(_ card: CameraWords.Card, symbol: String, dimmed: Bool = false,
                                      link: (String, URL)? = nil, @ViewBuilder action: () -> Action) -> some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: symbol)
                .font(.body.weight(.semibold))
                .foregroundStyle(dimmed ? palette.muted : palette.ink)
                .frame(width: 44, height: 44)
                .background(palette.ink.opacity(0.08), in: .circle)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(card.status)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(palette.muted)
                Text(card.title)
                    .font(.headline)
                    .foregroundStyle(palette.ink)
                Text(card.text)
                    .font(.subheadline)
                    .foregroundStyle(palette.muted)
                    .fixedSize(horizontal: false, vertical: true)
                if let link {
                    Link(destination: link.1) {
                        Label(link.0, systemImage: "arrow.up.right")
                            .labelStyle(.titleAndIcon)
                            .font(.subheadline.weight(.semibold))
                    }
                    .padding(.top, 2)
                }
                action()
                    .font(.subheadline.weight(.semibold))
                    .padding(.top, 6)
            }
            Spacer(minLength: 0)
        }
        .padding(16)
        .background(palette.surface, in: .rect(cornerRadius: 26, style: .continuous))
        .accessibilityElement(children: .contain)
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
