import SwiftUI
import WebKit

/// The file of a scene of its own (`docs/scenes/<id>.svg`): one drawing with its own CSS animations, no script.
enum SceneFile {
    /// Whether a file is such a drawing: an SVG of a size a card can carry.
    static func reads(_ data: Data) -> Bool {
        guard data.count < 600_000 else { return false }
        let text = String(decoding: data, as: UTF8.self)
        guard let open = text.range(of: "<svg"), text.range(of: "</svg>", options: .backwards) != nil else { return false }
        return text[..<open.lowerBound].allSatisfy { $0.isWhitespace || $0 == "\u{FEFF}" }
    }

    /// The page the web view shows: the drawing and nothing else, as large as the view, on no ground. Its
    /// policy lets nothing be fetched and no script run, whatever a file says. `still` makes the drawing's own
    /// rule for Reduce Motion hold whatever the web view thinks of the phone's setting.
    static func page(_ drawing: String, still: Bool) -> String {
        let drawing = still ? drawing.replacingOccurrences(of: "@media (prefers-reduced-motion:reduce)", with: "@media all") : drawing
        return """
            <!doctype html><html><head><meta charset="utf-8">
            <meta http-equiv="Content-Security-Policy" content="default-src 'none'; style-src 'unsafe-inline'">
            <meta name="viewport" content="width=device-width, initial-scale=1, user-scalable=no">
            <style>html,body{margin:0;padding:0;background:transparent;overflow:hidden;-webkit-user-select:none;-webkit-touch-callout:none}
            svg{display:block;position:fixed;left:0;top:0;width:100%;height:100%}
            .held *{animation-play-state:paused!important}</style></head><body>\(drawing)</body></html>
            """
    }
}

/// A scene of its own behind the waves of the day card: the drawing in a web view that runs no script, fetches
/// nothing, goes nowhere and takes no touch. It plays while `playing`: off screen and with the app away the web
/// view is taken out of the window, which is what stops WebKit drawing it, and put back as it was. While `held` (a
/// sheet lies over the page, the phone saves power) it stays where it is and stands still, and goes on from there.
/// A change of day changes nothing here, so the drawing is loaded once for a place.
struct PlaceScene: UIViewRepresentable {
    let drawing: String
    /// Whether it moves at all: not under Reduce Motion.
    let still: Bool
    let playing: Bool
    var held = false
    /// Called once the drawing is there to be seen.
    let shown: () -> Void

    func makeCoordinator() -> Keeper { Keeper() }

    func makeUIView(context: Context) -> UIView {
        let start = CACurrentMediaTime()
        let box = UIView()
        box.backgroundColor = .clear
        box.isUserInteractionEnabled = false
        box.clipsToBounds = true
        // no part of it is for VoiceOver (it is a surprise without a name); the box has a name for the tests
        box.isAccessibilityElement = false
        box.accessibilityIdentifier = "day-scene"
        box.accessibilityValue = "coming"

        let settings = WKWebViewConfiguration()
        settings.defaultWebpagePreferences.allowsContentJavaScript = false
        settings.websiteDataStore = .nonPersistent()
        settings.suppressesIncrementalRendering = true
        settings.dataDetectorTypes = []
        settings.allowsInlineMediaPlayback = false
        settings.mediaTypesRequiringUserActionForPlayback = .all
        let web = WKWebView(frame: box.bounds, configuration: settings)
        web.isOpaque = false
        web.backgroundColor = .clear
        web.underPageBackgroundColor = .clear
        web.scrollView.backgroundColor = .clear
        web.scrollView.isScrollEnabled = false
        web.scrollView.bounces = false
        web.scrollView.contentInsetAdjustmentBehavior = .never
        web.scrollView.showsVerticalScrollIndicator = false
        web.scrollView.showsHorizontalScrollIndicator = false
        web.isUserInteractionEnabled = false
        web.allowsLinkPreview = false
        web.allowsBackForwardNavigationGestures = false
        web.accessibilityElementsHidden = true
        web.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        web.navigationDelegate = context.coordinator
        context.coordinator.web = web
        context.coordinator.box = box
        context.coordinator.shown = shown
        Trace.log("scene web made ms=\(String(format: "%.1f", (CACurrentMediaTime() - start) * 1000))")
        return box
    }

    func updateUIView(_ box: UIView, context: Context) {
        let keeper = context.coordinator
        keeper.shown = shown
        guard let web = keeper.web else { return }
        if keeper.drawing != drawing || keeper.still != still {        // the first time, another place's drawing, Reduce Motion switched
            let page = SceneFile.page(drawing, still: still)
            keeper.drawing = drawing
            keeper.still = still
            keeper.page = page
            keeper.loaded = false
            web.loadHTMLString(page, baseURL: nil)
        }
        if playing, web.superview == nil {
            web.frame = box.bounds
            box.addSubview(web)
            Trace.log("scene plays")
        } else if !playing, web.superview != nil {
            web.removeFromSuperview()
            Trace.log("scene rests")
        }
        keeper.hold(held)
        keeper.tell()
    }

    static func dismantleUIView(_ box: UIView, coordinator: Keeper) {
        coordinator.web?.navigationDelegate = nil
        coordinator.web?.stopLoading()
        coordinator.web?.removeFromSuperview()
        coordinator.web = nil
    }

    @MainActor
    final class Keeper: NSObject, WKNavigationDelegate {
        var web: WKWebView?
        weak var box: UIView?
        var drawing: String?
        var still = false
        var page: String?
        var loaded = false
        var shown: (() -> Void)?
        private var held = false

        /// Stops the drawing's motion where it is, or lets it go on. (The app may do this to a page that runs no
        /// script of its own.)
        func hold(_ now: Bool) {
            guard now != held else { return }
            held = now
            if loaded { halt() }
        }

        private func halt() {
            web?.evaluateJavaScript("document.documentElement.classList.toggle('held', \(held))")
            Trace.log(held ? "scene held" : "scene goes on")
        }

        /// What the tests read off the box: whether the drawing has come, and whether it is in the window.
        func tell() {
            box?.accessibilityValue = !loaded ? "coming" : web?.superview == nil ? "resting" : "shown"
        }

        /// Only the page that was handed over is shown: nothing in a drawing leads anywhere.
        func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction) async -> WKNavigationActionPolicy {
            let own = action.navigationType == .other && action.targetFrame?.isMainFrame == true
                && (action.request.url?.scheme == "about" || action.request.url == nil)
            return own ? .allow : .cancel
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            loaded = true
            if held { halt() }
            tell()
            Trace.log("scene shown")
            shown?()
            #if DEBUG || TRACE
            if Trace.on { audit(webView) }
            #endif
        }

        #if DEBUG || TRACE
        /// For the record: what of the drawing's motion WebKit took. Per animation name how many elements run
        /// it and which properties its keyframes carry, then how many elements have a path to move along and
        /// their own box to turn in. (The app may ask the page this although the page itself runs no script.)
        private func audit(_ web: WKWebView) {
            let ask = """
                (() => { const by = {};
                  for (const a of document.getAnimations()) { const n = a.animationName || '?', k = a.effect.getKeyframes();
                    const props = [...new Set(k.flatMap(f => Object.keys(f)))].filter(p => !['offset','easing','composite','computedOffset'].includes(p)).sort().join('+');
                    by[n] = by[n] || {n: 0, run: 0, props}; by[n].n++; if (a.playState === 'running') by[n].run++; }
                  let path = 0, box = 0; for (const e of document.querySelectorAll('svg *')) { const c = getComputedStyle(e);
                    if (c.offsetPath && c.offsetPath !== 'none') path++; if (c.transformBox === 'fill-box') box++; }
                  return Object.entries(by).map(([n, v]) => n + ':' + v.run + '/' + v.n + ':' + v.props).sort().join(' ') + ' | paths=' + path + ' boxes=' + box
                    + ' still=' + matchMedia('(prefers-reduced-motion:reduce)').matches; })()
                """
            web.evaluateJavaScript(ask) { answer, problem in
                Trace.log("scene motion \(answer as? String ?? "none: \(problem?.localizedDescription ?? "")")")
            }
        }
        #endif

        /// The web view's own process was ended, by the phone for its memory: the drawing is loaded again.
        func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
            Trace.log("scene process ended")
            if let page { webView.loadHTMLString(page, baseURL: nil) }
        }
    }
}
