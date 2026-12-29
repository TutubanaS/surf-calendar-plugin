import Foundation

/// The files of the stage beside "What to take": the page's own programs for the moving picture
/// (`docs/design/ride.js`), the rider (`figure.js`) and the rider's body (`rider/`). The app keeps a copy of
/// each and hands them to a web view that can reach nothing else.
enum StageFiles {
    /// The scheme the web view asks for them under; nothing outside the app answers to it.
    static let scheme = "fishstage"
    static let page = URL(string: "\(scheme)://app/index.html")!
    static let shim = "stage.js"

    static let programs = ["design/figure.js", "design/ride.js"]
    /// What `figure.js` asks for: head, wetsuit and coat with their two pictures each, and what is worn on the
    /// snow, which it paints itself.
    static let body = ["coat", "head", "suit"].flatMap { ["design/rider/\($0).bin.gz", "design/rider/\($0).webp", "design/rider/\($0)-n.webp"] }
        + ["design/rider/snow.bin.gz"]
    /// By their path under `docs/`: what is fetched before the stage opens. The scripts may ask for more under
    /// `design/rider/` than this build knows; that is fetched when they do (`isRider`, `StageShelf.extra`).
    static let all = programs + body

    /// Whether a downloaded file is what its name says: a script that has its object in it, a packed body, a picture.
    static func reads(_ data: Data, _ path: String) -> Bool {
        guard data.count > 64 else { return false }
        if path.hasSuffix(".gz") { return data.starts(with: [0x1F, 0x8B]) }
        if path.hasSuffix(".webp") { return data.starts(with: Array("RIFF".utf8)) && data.dropFirst(8).starts(with: Array("WEBP".utf8)) }
        return String(decoding: data, as: UTF8.self).contains(path.hasSuffix("figure.js") ? "window.FIGURE" : "window.RIDE")
    }

    /// Whether a path is a rider's file by its name alone: a plain name right under `design/rider/` with one of
    /// the two endings the scripts read there.
    static func isRider(_ path: String) -> Bool {
        path.wholeMatch(of: /design\/rider\/[A-Za-z0-9][A-Za-z0-9_\-]{0,39}(\.bin\.gz|\.webp)/) != nil
    }

    /// The file a web view's request is for: one of the list or a rider's file, by its exact address. Nothing
    /// else is answered.
    static func path(of url: URL) -> String? {
        guard url.scheme == scheme, url.host == "app", url.query == nil else { return nil }
        let path = String(url.path.dropFirst())
        return all.contains(path) || isRider(path) ? path : nil
    }

    /// The stage's own page, with or without the mark that asks it to count its frames.
    static func isPage(_ url: URL) -> Bool {
        url.scheme == scheme && url.host == "app" && url.path == "/index.html" && (url.query == nil || url.query == "trace")
    }

    /// What the web view gets for an address: the page, the lines that stand between it and the app, or one
    /// of the files from where its copy lies. Nothing for any other address.
    static func answer(to url: URL, from files: [String: URL]) -> (body: Data, kind: String)? {
        if isPage(url) { return (Data(html.utf8), kind("index.html")) }
        guard url.scheme == scheme, url.host == "app", url.query == nil else { return nil }
        if url.path == "/" + shim { return (Data(script.utf8), kind(shim)) }
        guard let path = path(of: url), let copy = files[path], let body = try? Data(contentsOf: copy) else { return nil }
        return (body, kind(path))
    }

    static func kind(_ path: String) -> String {
        path.hasSuffix(".js") ? "text/javascript; charset=utf-8" : path.hasSuffix(".webp") ? "image/webp"
            : path.hasSuffix(".html") ? "text/html; charset=utf-8" : "application/octet-stream"
    }

    /// The page in the web view: a box as large as the view, the page's two programs and the few lines below.
    /// Its policy lets it load from the app's own scheme and from nowhere else, whatever a script asks for.
    static let html = """
        <!doctype html><html><head><meta charset="utf-8">
        <meta http-equiv="Content-Security-Policy" content="default-src 'none'; script-src \(scheme):; connect-src \(scheme):; img-src \(scheme): blob:; style-src 'unsafe-inline'">
        <meta name="viewport" content="width=device-width, initial-scale=1, maximum-scale=1, user-scalable=no">
        <style>html,body{margin:0;padding:0;height:100%;background:transparent;overflow:hidden;-webkit-user-select:none;-webkit-touch-callout:none;-webkit-tap-highlight-color:transparent}
        #v{position:fixed;left:0;top:0;right:0;bottom:0;overflow:hidden}</style></head>
        <body><div id="v"></div>
        <script src="design/figure.js"></script><script src="design/ride.js"></script><script src="\(shim)"></script>
        </body></html>
        """

    /// What stands between the app and `RIDE`: it says whether the picture can be drawn here at all, shows
    /// what the app orders, and says when a picture is there. With `?trace` in the page's address it also
    /// counts the frames and what each cost the page (for the record of a Debug build).
    static let script = """
        window.STAGE = (() => {
          const tell = m => { try { webkit.messageHandlers.stage.postMessage(m); } catch (e) {} };
          const host = document.getElementById('v');
          let can = false, watch = 0, ticks = 0, drawn = 1, edge = [0, 0];
          if (location.search.includes('trace')) {
            const raf = window.requestAnimationFrame.bind(window); let n = 0, cost = 0, since = performance.now();
            window.requestAnimationFrame = f => raf(t => { const a = performance.now(); f(t); const b = performance.now(); cost += b - a; n++;
              if (b - since >= 1000) { const c = host.querySelector('canvas'); tell({frames: n, ms: cost / n, over: b - since, w: c ? c.width : 0, h: c ? c.height : 0}); n = 0; cost = 0; since = b; } });
          }
          try { can = !!(window.RIDE && window.FIGURE && window.WebGL2RenderingContext && window.DecompressionStream && RIDE.can()); } catch (e) { tell({error: String(e)}); }
          const seen = () => { const c = host.querySelector('canvas'); return !!c && c.style.opacity === '1'; };
          function open(w) {
            if (!can) return;
            clearInterval(watch); clearInterval(ticks); ticks = setInterval(look, 1000);
            if (w.play) w.inset = edge;
            try { RIDE.open(host, w); } catch (e) { tell({error: String(e)}); return; }
            // (whether it can be ridden: on these numbers, and on those it was made for)
            tell({rides: !!RIDE.rides && RIDE.rides(w), made: !!RIDE.rides && !!w.best && RIDE.rides({...w, facts: w.best})});
            watch = setInterval(() => { if (seen()) { clearInterval(watch); tell({shown: w.name}); } }, 40);
          }
          function close() { clearInterval(watch); clearInterval(ticks); if (can) try { RIDE.close(); } catch (e) {} }
          // the reader rides: how far, whether they lie in the snow or the water, and what it was
          if (window.RIDE) RIDE.say = r => tell({ride: r.m, down: !!r.down, how: r.how || '', power: r.power || 0, airs: r.airs || 0, flew: r.flew || 0,
            gates: r.gates || 0, turns: r.turns || 0, flip: !!r.flip, turbo: !!r.turbo, left: r.left || 0, v: r.v || 0});
          function steer(degrees) { if (can && RIDE.steer) RIDE.steer(degrees); }
          window.addEventListener('error', e => tell({error: String(e.message)}));
          window.addEventListener('unhandledrejection', e => tell({error: String(e.reason)}));
          tell({can});
          // how fine the picture is drawn for sixty a second: the app remembers it, so the next one does not begin with finding out
          const pace = k => { if (can && RIDE.ease) { RIDE.ease.k = Math.min(1, Math.max(0.7, k)); drawn = RIDE.ease.k; } };
          const look = () => { if (RIDE.ease && RIDE.ease.k !== drawn) { drawn = RIDE.ease.k; tell({pace: drawn}); } };
          // a phone that is hot gets thirty pictures a second
          const calm = on => { if (can) RIDE.calm = !!on; };
          return {open, close, steer, pace, calm, inset: (top, foot) => { edge = [top, foot]; }};
        })();
        """
}

/// What the picture is asked to show: the argument of the page's `RIDE.open`.
struct StageOrder: Equatable, Sendable {
    let sport: String
    let name: String
    let facts: [String: Double]
    let trouble: String?
    let cause: [String]
    /// Under Reduce Motion: one picture, of the ride after so many seconds.
    let still: Double?
    /// The numbers it was made for, from which the page says whether that day can be ridden.
    let best: [String: Double]?
    /// The reader rides it: nothing goes wrong by itself then, and the tilt of the phone says where to.
    let play: Bool
    /// This day, or the one it was made for.
    let day: Bool

    /// As the page's `showRide` puts it together: on this day the day's numbers and what goes wrong, at its
    /// best the numbers it was made for and nothing going wrong; how cold it feels is the day's either way.
    init(_ stage: GearStage, world: World, day: Bool, still: Bool, play: Bool = false) {
        let wrong = day ? stage.trouble : nil
        var facts = day ? stage.facts : stage.best ?? stage.facts
        facts["felt"] = stage.facts["felt"]
        sport = world == .ski ? "ski" : "surf"
        name = stage.name
        self.facts = facts
        trouble = wrong
        cause = wrong == nil ? [] : stage.cause
        self.still = still ? (wrong == "wild" ? 3.6 : 4.4) : nil
        best = stage.best
        self.play = play && !still
        self.day = day
    }

    /// The same ride goes on: another hour or a newer forecast changes the day's numbers, and that must not throw
    /// anybody who is riding back to the start.
    func goesOn(from other: StageOrder?) -> Bool {
        guard let other else { return false }
        return play && other.play && sport == other.sport && name == other.name && day == other.day
    }

    /// The call into the page.
    var call: String {
        // (with what the fish says between two rides, in the reader's language)
        var order: [String: Any] = ["sport": sport, "name": name, "facts": facts, "trouble": trouble ?? NSNull(), "cause": cause,
                                    "words": ["rewind": tr("Rewinding")]]
        if let still { order["still"] = still }
        if let best { order["best"] = best }
        if play { order["play"] = true }
        guard let data = try? JSONSerialization.data(withJSONObject: order, options: [.sortedKeys]) else { return "" }
        return "STAGE.open(\(String(decoding: data, as: UTF8.self)))"
    }
}

/// What stands around the picture for one thing on one of its two days: the page's `openRide` and `showRide`.
struct StageShow: Equatable {
    struct Band: Equatable, Identifiable {
        let key: String
        /// "Waves at the beach"
        let label: String
        /// "1.5 m, head high"
        let say: String
        /// Where the dot stands, 0 to 1.
        let at: Double
        /// The number suits the thing less than half: the dot and the words are marked.
        let low: Bool
        /// The band from end to end: places along it, and how full it is there (0 to 1).
        let fit: [[Double]]

        var id: String { key }
    }

    /// The thing's name, or "Stay ashore" when the advice is to take nothing.
    let title: String
    /// Whether it has a day it was made for, and with it the switch between the two.
    let hasBest: Bool
    let day: Bool
    let sentence: String
    let bands: [Band]

    /// The day a row opens on: the day's pick on this day, any other at its best; the advice to take nothing
    /// has only this day.
    static func opensOnDay(_ stage: GearStage, pick: String) -> Bool { stage.best == nil || stage.name == pick }

    init(_ stage: GearStage, day asked: Bool) {
        let made = stage.best != nil, day = asked || !made
        hasBest = made
        self.day = day
        title = made ? tr(word: stage.name) : tr("Stay ashore")
        sentence = tr(lines: day && made ? stage.why ?? stage.text : stage.text)
        bands = stage.gauges.map { gauge in
            let mark = day ? gauge.day : gauge.best
            return Band(key: gauge.key, label: StageWords.label(gauge.label), say: StageWords.say(mark.say), at: min(1, max(0, mark.at)),
                        low: mark.m < 0.5, fit: gauge.fit.filter { $0.count == 2 })
        }
    }

    /// Every sentence the thing can have under its picture: the card keeps room for the longest.
    static func sentences(_ stage: GearStage) -> [String] {
        Array(Set([stage.text, stage.best == nil ? nil : stage.why].compactMap { $0 })).sorted().map { tr(lines: $0) }
    }

    /// What VoiceOver reads for a band.
    static func spoken(_ band: Band) -> String { "\(band.label): \(band.say)" }
}

/// The words on a band, which `gear-view.js` writes in English.
enum StageWords {
    /// A band's name, with a capital: "waves at the beach".
    static func label(_ text: String) -> String {
        let word = tr(word: text)
        return String(word.prefix(1)).uppercased(with: Locale(identifier: Lang.code)) + word.dropFirst()
    }

    /// A number in words: "12 kn" stays, "fair" is looked up, and of "1.5 m, head high" the words after the
    /// comma are.
    static func say(_ text: String) -> String {
        guard Lang.code != "en" else { return text }
        if let comma = text.range(of: ", "), text.first?.isNumber == true || text.hasPrefix("−") {
            return text[..<comma.upperBound] + tr(word: String(text[comma.upperBound...]))
        }
        return text.contains(where: \.isNumber) ? text : tr(word: text)
    }
}
