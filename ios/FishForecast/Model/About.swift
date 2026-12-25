import Foundation
import os

/// What is known about a place besides its forecast: a photograph, when it is busy and what the year is like
/// there. `docs/about/index.js` has it for every place that has any, and is read with the forecast; the facts,
/// in eight languages, are in a file per place that is read when the place is opened (`AboutFacts`).
///
/// Everything in it may be missing, and a part that does not read counts as missing: the file is written by
/// hand and by tools, installed copies of the app read newer versions of it, and a banner less is no reason
/// for an error.
struct AboutEntry: Decodable, Sendable, Equatable {
    var photo: AboutPhoto?
    /// The months the place is fullest, 1 to 12.
    var busy: [Int] = []
    var year: AboutYear?
    /// Whether the place has a file of facts: the index then has its busy months or the page's line about it.
    var hasFacts = false
    /// A drawing of its own that stands behind the waves of the day card, at the few places that have one.
    var scene: AboutScene?

    private enum Key: String, CodingKey { case photo, busy, year, hook, scene }

    init(photo: AboutPhoto? = nil, busy: [Int] = [], year: AboutYear? = nil, scene: AboutScene? = nil) {
        self.photo = photo
        self.busy = busy
        self.year = year
        self.scene = scene
        hasFacts = !busy.isEmpty
    }

    init(from decoder: Decoder) throws {
        let box = try decoder.container(keyedBy: Key.self)
        photo = try? box.decode(AboutPhoto.self, forKey: .photo)
        busy = Months.known((try? box.decode([Int].self, forKey: .busy)) ?? [])
        year = try? box.decode(AboutYear.self, forKey: .year)
        scene = try? box.decode(AboutScene.self, forKey: .scene)
        hasFacts = !busy.isEmpty || box.contains(.hook)
    }

    /// Whether the busy months are the summer's: a summer crowd is on the sand, a winter one is the surfers.
    var crowdIsOnTheBeach: Bool { !busy.isEmpty && busy.allSatisfy { (6...9).contains($0) } }

    /// Whether the card about the place has something to say from here, before the facts have come.
    var speaks: Bool { photo != nil || hasFacts || year != nil }

    /// Reads the index, a script like the forecast's own (`window.ABOUT={…};`): the JSON between the first `{`
    /// and the last `}`. A place that does not read is left out, the others stay.
    static func index(script: Data) throws -> [String: AboutEntry] {
        guard let open = script.firstIndex(of: UInt8(ascii: "{")), let close = script.lastIndex(of: UInt8(ascii: "}")), open < close else {
            throw Payload.Failure.notAScript
        }
        return try JSONDecoder().decode([String: Lenient<AboutEntry>].self, from: script[open...close]).compactMapValues(\.value)
    }
}

/// The photograph of a place and whose it is.
struct AboutPhoto: Decodable, Sendable, Equatable {
    /// The point of the picture that stays in view when it is cropped, in per cent from its left and its top.
    let x: Double
    let y: Double
    /// Its average colour, "#626772": what is seen until it has come.
    let tint: UInt32
    /// What is to be seen, in English.
    let alt: String?
    let by: String?
    let licence: String?
    let licenceURL: URL?
    let source: URL?

    private enum Key: String, CodingKey { case x, y, tint, alt, by, lic, licurl, src }

    init(from decoder: Decoder) throws {
        let box = try decoder.container(keyedBy: Key.self)
        func words(_ key: Key) -> String? { (try? box.decode(String.self, forKey: key)).flatMap { $0.isEmpty ? nil : $0 } }
        func share(_ key: Key) -> Double { min(max((try? box.decode(Double.self, forKey: key)) ?? 50, 0), 100) }
        x = share(.x)
        y = share(.y)
        tint = words(.tint).flatMap { UInt32($0.drop { $0 == "#" }, radix: 16) } ?? 0x6B7F86
        alt = words(.alt)
        by = words(.by)
        licence = words(.lic)
        licenceURL = words(.licurl).flatMap(URL.init(string:))
        source = words(.src).flatMap(URL.init(string:))
    }
}

/// A scene of its own on the day card (`docs/scenes/<id>.svg`, see `notes/about.md`): the pier behind the waves
/// at Scheveningen, the eagle over its rock at Kartalkaya. The index says how the drawing lies in the card; the
/// sums are the page's `layEgg`.
struct AboutScene: Decodable, Sendable, Equatable {
    /// The edge of a card wider than the drawing that it keeps to.
    enum Edge: String, Sendable { case left, right, center }

    /// The size of the drawing in its own units.
    let width: Double
    let height: Double
    /// The height in the drawing that lies on the water line of the card's back wave, or on the top of the
    /// near range on a mountain: what is under it is hidden by what the card draws in front.
    let line: Double
    let edge: Edge
    /// The points the card grows for it, at the drawing's own size.
    let room: Double

    private enum Key: String, CodingKey { case w, h, line, at, room }

    init(width: Double, height: Double, line: Double, edge: Edge = .right, room: Double = 0) {
        self.width = width
        self.height = height
        self.line = line
        self.edge = edge
        self.room = room
    }

    /// A scene without a size or a line cannot be laid out and does not read; the rest has its usual answer.
    init(from decoder: Decoder) throws {
        let box = try decoder.container(keyedBy: Key.self)
        width = try box.decode(Double.self, forKey: .w)
        height = try box.decode(Double.self, forKey: .h)
        line = try box.decode(Double.self, forKey: .line)
        guard width > 0, height > 0, width.isFinite, height.isFinite, (0...height).contains(line) else {
            throw DecodingError.dataCorruptedError(forKey: .w, in: box, debugDescription: "a scene without a size")
        }
        edge = (try? box.decode(String.self, forKey: .at)).flatMap(Edge.init(rawValue:)) ?? .right
        room = min(max((try? box.decode(Double.self, forKey: .room)) ?? 0, 0), 200)
    }

    /// How large the drawing is on a card of a width: its own size on 390 points, a little smaller or larger
    /// with the card, never under 0.7 or over 1.2.
    func scale(on card: Double) -> Double { max(0.7, min(1.2, card / width)) }

    /// The points a card of that width is taller for it.
    func room(on card: Double) -> Double { (room * scale(on: card)).rounded() }

    /// Where the drawing lies on a card: its size, and how far its foot is over the card's (under it, where that
    /// is less than nothing), when `line` in the card is that far over the foot.
    func box(on card: Double, line over: Double) -> (width: Double, height: Double, lift: Double) {
        let k = scale(on: card)
        return (width * k, height * k, over - (height - line) * k)
    }
}

/// The year at a place, month by month, January first.
struct AboutYear: Decodable, Sendable, Equatable {
    /// Days a month with good hours. Twelve of them, or none.
    var good: [Double] = []
    /// Water temperature in °C. A month without a measurement is nil.
    var water: [Double?] = []
    /// The best months, 1 to 12.
    var best: [Int] = []

    private enum Key: String, CodingKey { case good, water, best }

    init(good: [Double] = [], water: [Double?] = [], best: [Int] = []) {
        self.good = good
        self.water = water
        self.best = best
    }

    init(from decoder: Decoder) throws {
        let box = try decoder.container(keyedBy: Key.self)
        let days = (try? box.decode([Double].self, forKey: .good)) ?? []
        good = days.count == 12 ? days.map { max(0, $0) } : []
        let warmth = (try? box.decode([Double?].self, forKey: .water)) ?? []
        water = warmth.count == 12 && warmth.contains { $0 != nil } ? warmth : []
        best = Months.known((try? box.decode([Int].self, forKey: .best)) ?? [])
    }

    /// How many good days one of the best months has, on average.
    var goodInTheBest: Int? {
        guard good.count == 12, !best.isEmpty else { return nil }
        let days = best.map { good[$0 - 1] }.reduce(0, +) / Double(best.count)
        return Int(days.rounded())
    }
}

/// The facts about a place (`docs/about/<id>.json`): each a first sentence and what follows it, by language.
struct AboutFacts: Decodable, Sendable, Equatable {
    struct Fact: Sendable, Equatable {
        let head: String
        let body: String
    }

    private let facts: [String: [Fact]]

    private enum Key: String, CodingKey { case facts }

    init(from decoder: Decoder) throws {
        let box = try decoder.container(keyedBy: Key.self)
        let rows = (try? box.decode([String: Lenient<[[String]]>].self, forKey: .facts)) ?? [:]
        facts = rows.compactMapValues { rows in
            let read = (rows.value ?? []).filter { !($0.first ?? "").isEmpty }.map { Fact(head: $0[0], body: $0.dropFirst().joined(separator: " ")) }
            return read.isEmpty ? nil : read
        }
    }

    /// The facts in a language, in English where it is missing, with the language they are in.
    func told(in code: String) -> (facts: [Fact], code: String) {
        if let own = facts[code] { return (own, code) }
        return (facts["en"] ?? [], "en")
    }
}

/// A value that may not read: nil instead of an error, so that one bad entry does not take the others with it.
private struct Lenient<Value: Decodable & Sendable>: Decodable, Sendable {
    let value: Value?

    init(from decoder: Decoder) throws { value = try? Value(from: decoder) }
}

/// Months in words: "October to January", "July and August", "May to July and September".
enum Months {
    /// The months of a list that exist, each once, from January on.
    static func known(_ months: [Int]) -> [Int] { Set(months).filter { (1...12).contains($0) }.sorted() }

    /// The stretches a list of months falls into, first and last month of each. The year is a ring: December
    /// and January are neighbours, and a stretch over New Year comes where it starts.
    static func runs(_ months: [Int]) -> [(from: Int, to: Int)] {
        let months = Set(known(months))
        guard months.count < 12 else { return [(1, 12)] }
        // a stretch starts at a month whose neighbour before it is not in the list
        return months.filter { !months.contains($0 == 1 ? 12 : $0 - 1) }.sorted().map { first in
            var last = first
            while months.contains(last % 12 + 1) { last = last % 12 + 1 }
            return (first, last)
        }
    }

    /// The months in the language in use, with the calendar's own names for them.
    static func words(_ months: [Int]) -> String {
        words(months, locale: locale, all: tr("All year"), stretch: stretch)
    }

    /// The same in a language given by its parts: what the whole year is called, and a stretch from one month to another.
    static func words(_ months: [Int], locale: Locale, all: String, stretch: (String, String) -> String) -> String {
        let runs = runs(months), names = names(locale)
        guard let first = runs.first else { return "" }
        if first == (1, 12) { return all }
        // two months side by side are named, three or more are a stretch
        let parts = runs.flatMap { run -> [String] in
            let from = names[run.from - 1], to = names[run.to - 1]
            if run.from == run.to { return [from] }
            if run.from % 12 + 1 == run.to { return [from, to] }
            return [stretch(from, to)]
        }
        let list = ListFormatter()
        list.locale = locale
        let text = list.string(from: parts) ?? parts.joined(separator: ", ")
        return text.prefix(1).uppercased(with: locale) + text.dropFirst()       // some languages write months small
    }

    /// "October to January". The language files have it as "months|…": plain "%@ to %@" is from one hour to another.
    private static func stretch(_ from: String, _ to: String) -> String {
        let text = tr("months|\(from) to \(to)")
        return text.hasPrefix("months|") ? String(text.dropFirst(7)) : text
    }

    /// The names of the months in a language, and one letter each for under the bars. Asked of the system once a
    /// language: the first time it takes long enough to be felt while a place slides in.
    private struct Names { let long: [String], letters: [String] }
    private static let kept = OSAllocatedUnfairLock(initialState: [String: Names]())

    private static func all(_ locale: Locale) -> Names {
        kept.withLock { kept in
            if let known = kept[locale.identifier] { return known }
            var calendar = Calendar(identifier: .gregorian)
            calendar.locale = locale
            let names = Names(long: calendar.standaloneMonthSymbols, letters: calendar.veryShortStandaloneMonthSymbols)
            kept[locale.identifier] = names
            return names
        }
    }

    static func names(_ locale: Locale) -> [String] { all(locale).long }
    static var letters: [String] { all(locale).letters }

    /// Has the system's words for the language in use ready before a place is opened.
    @concurrent
    static func prepare() async { _ = words([7, 8]) }

    /// The language in use. English as in Britain, where a list has no comma before its last "and".
    static var locale: Locale { Locale(identifier: Lang.code == "en" ? "en_GB" : Lang.code) }
}

/// The name of a place as it stands on its photograph: `nameOf()` of the page. "Praia do Sul (Ericeira)" is
/// "Praia do Sul" in large letters, and what is in the brackets goes with the region under it.
struct PlaceName: Equatable, Sendable {
    let large: String
    /// What goes under it, before the country: the other half of the name and the region, nothing twice.
    let under: [String]
    /// The name over the words about the place: the large one where it says enough, else the whole.
    let full: String

    init(_ name: String, id: String, region: String) {
        guard name.hasSuffix(")"), let open = name.range(of: " ("), open.lowerBound > name.startIndex else {
            large = name
            full = name
            under = region.isEmpty || region == name ? [] : [region]
            return
        }
        let first = String(name[..<open.lowerBound]), second = String(name[open.upperBound...].dropLast())
        // "Peniche (Supertubos)", whose id is supertubos: there the beach is the one in brackets, and the town goes under it
        let turned = id.contains(Self.slug(second)) && !id.contains(Self.slug(first))
        let large = turned ? second : first, other = turned ? first : second
        self.large = large
        under = [other, region].enumerated().filter { !$1.isEmpty && $1 != large && ($0 == 0 || $1 != other) }.map(\.element)
        full = turned || second == region ? large : name
    }

    /// A name the way ids are written: "Aïn Diab" is "ain-diab".
    static func slug(_ name: String) -> String {
        name.folding(options: .diacriticInsensitive, locale: Locale(identifier: "en")).lowercased()
            .split { !($0.isASCII && ($0.isLetter || $0.isNumber)) }.joined(separator: "-")
    }
}

extension Place {
    var spokenName: PlaceName { PlaceName(name, id: id, region: region) }

    /// Where it is, in the language in use: region and country.
    var whereabouts: String { Self.line([region], country: Lang.country(country, countryName)) }

    /// The same for under the large name on the photograph, with the half of the name that is not in it.
    var whereaboutsUnderName: String { Self.line(spokenName.under, country: Lang.country(country, countryName)) }

    private static func line(_ parts: [String], country: String) -> String {
        (parts + [country]).filter { !$0.isEmpty }.joined(separator: ", ")
    }
}
