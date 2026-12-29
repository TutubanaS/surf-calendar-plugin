import Foundation

/// A board's page in the book of the boards, as `docs/design/boards.js` has it: its measures, what it is for, why it
/// is made that way, where the weight goes, what people ask and where it comes from. Everything in it is English and
/// translated where it is shown.
struct BoardPage: Decodable, Sendable, Equatable {
    struct Part: Decodable, Sendable, Equatable {
        /// "nose", "rail", "tail", "fins" or "rocker": the place on the drawing.
        let at: String
        let title: String
        let why: String
    }

    /// One thing one does on it, how, and what presses where.
    struct Doing: Decodable, Sendable, Equatable {
        let name: String
        let how: String
        let press: [[Value]]

        /// "b", 0.5, 0, 0.8
        enum Value: Decodable, Sendable, Equatable {
            case word(String), number(Double)

            init(from decoder: Decoder) throws {
                let box = try decoder.singleValueContainer()
                if let number = try? box.decode(Double.self) { self = .number(number) } else { self = .word(try box.decode(String.self)) }
            }
        }

        var presses: [BoardPlan.Press] {
            press.compactMap { spot in
                guard spot.count == 4, case .word(let kind) = spot[0], case .number(let at) = spot[1], case .number(let side) = spot[2],
                      case .number(let force) = spot[3] else { return nil }
                return BoardPlan.Press(kind: kind, at: at, side: side, force: force)
            }
        }
    }

    struct Pair: Decodable, Sendable, Equatable {
        let title: String
        let text: String
    }

    /// The board it is mixed up with, beside it.
    struct Rival: Decodable, Sendable, Equatable {
        let name: String
        let size: BoardPlan.Size
        let like: [String]
    }

    let name: String
    let size: BoardPlan.Size
    let sum: String
    let use: String
    let parts: [Part]
    let past: [Pair]
    let from: [Pair]
    let doings: [Doing]
    /// This board in four short answers: tail and fins, how it feels, where it is at its best, where it struggles.
    let like: [String]
    let rival: Rival
    /// The difference between the two in words.
    let says: String
    let more: [Pair]

    /// The places to read on, those with a plain web address.
    var sources: [(name: String, url: URL)] {
        from.compactMap { source in
            guard let url = URL(string: source.text), ["https", "http"].contains(url.scheme), url.host() != nil else { return nil }
            return (source.title, url)
        }
    }

    /// Enough of it to be drawn: three things to do or so, each with two that press, and four answers a board.
    var whole: Bool {
        !doings.isEmpty && doings.allSatisfy { $0.presses.count == 2 } && like.count == 4 && rival.like.count == 4 && size.l > 0.5 && rival.size.l > 0.5
    }
}

/// The day the two boards are tried on: the page's four sliders.
struct BoardDay: Equatable, Sendable {
    /// Metres at the beach, seconds between waves, knots, and where the wind blows from: 0 the sea, 180 the land.
    var size = 1.0
    var period = 8.0
    var wind = 8.0
    var from = 180.0

    struct Bar: Sendable {
        let key: WritableKeyPath<BoardDay, Double> & Sendable
        let low: Double
        let high: Double
        let step: Double

        func fit(_ value: Double) -> Double {
            let steps = Num.round(min(high, max(low, value)) / step) * step
            return Num.round(steps * 10) / 10
        }
    }

    static let size = Bar(key: \.size, low: 0.3, high: 3, step: 0.1), period = Bar(key: \.period, low: 4, high: 16, step: 1)
    static let wind = Bar(key: \.wind, low: 0, high: 35, step: 1), from = Bar(key: \.from, low: 0, high: 180, step: 5)

    init() {}

    /// The day at hand, from the numbers "What to take" was ranked on.
    init(_ facts: [String: Double]) {
        guard let size = facts["size"] else { return }
        self.size = Self.size.fit(size)
        period = Self.period.fit(facts["period"] ?? period)
        wind = Self.wind.fit(facts["wind"] ?? wind)
        if let blows = facts["wind"], blows != 0 {
            from = Self.from.fit(atan2(facts["cross"] ?? 0, (facts["onshore"] ?? 0) - (facts["offshore"] ?? 0)) * 180 / .pi)
        }
    }

    var values: [String: Double] { ["size": size, "period": period, "wind": wind, "from": from] }

    /// Where the wind comes from, in words.
    static func blows(_ from: Double) -> String {
        from < 25 ? tr("from the sea") : from < 65 ? tr("from the sea, at an angle") : from <= 115 ? tr("along the beach")
            : from <= 155 ? tr("from the land, at an angle") : tr("from the land")
    }
}

/// Which of the two to take on that day, as `verdict()` of `boards.js` says it. That only comes as a piece of the
/// page (`<b>head</b>`, a `<div>` a board, a `<p>`): it is taken apart here, and anything of another make is nothing.
struct BoardVerdict: Equatable, Sendable {
    struct Side: Equatable, Sendable {
        let name: String
        /// How well it fits, 0 to 1.
        let share: Double
        let grade: String
    }

    let head: String
    let sides: [Side]
    let why: String

    init?(html: String) {
        guard let match = html.wholeMatch(of: /<b>([^<]*)<\/b>((?:<div>.*?<\/div>)+)<p>([^<]*)<\/p>/.dotMatchesNewlines()) else { return nil }
        var sides: [Side] = []
        for side in match.2.matches(of: /<div><span>([^<]*)<\/span><i><u style="width:(\d{1,3})%"><\/u><\/i><em>([^<]*)<\/em><\/div>/) {
            sides.append(Side(name: Self.plain(side.1), share: min(1, (Double(side.2) ?? 0) / 100), grade: Self.plain(side.3)))
        }
        guard sides.count == 2, match.2.components(separatedBy: "<div>").count == 3 else { return nil }
        head = Self.plain(match.1)
        self.sides = sides
        why = Self.plain(match.3)
    }

    private static func plain(_ text: Substring) -> String {
        text.replacingOccurrences(of: "&lt;", with: "<").replacingOccurrences(of: "&gt;", with: ">")
            .replacingOccurrences(of: "&quot;", with: "\"").replacingOccurrences(of: "&#39;", with: "'").replacingOccurrences(of: "&amp;", with: "&")
    }
}

/// The book's words in the reader's language.
enum BookWords {
    /// "SUP, or a swim" is called SUP in a sentence.
    static func short(_ name: String) -> String { name.components(separatedBy: ",")[0] }
    static func called(_ name: String) -> String { tr(word: short(name)) }

    /// As `boards.js` writes a board inside a sentence: "fish", "SUP".
    private static func low(_ name: String) -> String {
        let short = short(name)
        return short.hasPrefix("SUP") ? "SUP" : short.lowercased()
    }

    /// A board of the book by the name it has in a sentence of the scripts, called what the reader calls it.
    private static func board(_ word: Substring, _ names: [String]) -> String? {
        names.first { low($0) == word || short($0) == word }.map(called)
    }

    static func question(_ page: BoardPage) -> String {
        // (English writes the second one small, as the page does; the other languages have their own way)
        let one = called(page.name), two = Lang.code == "en" ? low(page.rival.name) : called(page.rival.name)
        return tr("\(one) or \(two): what is the difference?")
    }

    /// "Take the fish.": the sentence of the scripts, or the reader's language's own.
    static func head(_ verdict: BoardVerdict, names: [String]) -> String {
        let text = verdict.head
        guard Lang.code != "en" else { return text }
        if text == key("Neither. Leave the board at home.") || text == key("Either one. Take the one you like.") { return tr(word: text) }
        if let found = text.wholeMatch(of: /Neither\. Take a (.+)\./), let board = board(found.1, names) { return tr("Neither. Take a \(board).") }
        if let found = text.wholeMatch(of: /Take the (.+)\./), let board = board(found.1, names) { return tr("Take the \(board).") }
        return tr(lines: text)
    }

    /// The reasons under it: why the other one loses, or how the two feel when either will do, and the board that
    /// would be better than both.
    static func why(_ verdict: BoardVerdict, page: BoardPage, names: [String]) -> String {
        guard Lang.code != "en" else { return verdict.why }
        var rest = Substring(verdict.why), best = ""
        if let found = rest.firstMatch(of: /(?:^| )Best of all boards here: ([^.]+)\.$/), let board = board(found.1, names) {
            best = tr("Best of all boards here: \(board).")
            rest = rest[..<found.range.lowerBound]
        }
        var said = tr(lines: String(rest))
        let feels = [(page.name, page.like[1]), (page.rival.name, page.rival.like[1])]
        if rest == feels.map({ "\(short($0.0)): \($0.1.lowercased())." }).joined(separator: " ") {
            said = feels.map { name, feel in
                let board = called(name), words = small(tr(word: feel))
                return tr("\(board): \(words).")
            }.joined(separator: " ")
        } else if let found = rest.wholeMatch(of: /The ([^:]+): (.+)/), let board = board(found.1, names) {
            let reason = tr(lines: String(found.2))
            said = tr("The \(board): \(reason)")
        }
        return [said, best].filter { !$0.isEmpty }.joined(separator: " ")
    }

    /// After a colon: the first letter small (German keeps the rest of its capitals).
    private static func small(_ text: String) -> String {
        text.prefix(1).lowercased(with: Locale(identifier: Lang.code)) + text.dropFirst()
    }

    /// What the drawing shows, for someone who does not see it.
    static func spoken(_ page: BoardPage) -> String {
        let name = called(page.name)
        return tr("\(name), drawn from above and from the side")
    }

    /// Where the numbers on the drawing lead: "1, Wide all along".
    static func spoken(part index: Int, _ part: BoardPage.Part) -> String { "\(index + 1), \(tr(word: part.title))" }
}
