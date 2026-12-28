import Foundation
import os

/// The app's languages. Every text the reader sees is written in English in the code, wrapped in `tr("…")`,
/// and looked up by that English text in `Lang/<code>.json`: a missing line simply stays English. English
/// itself has no file, so the wording the page is held to (`PageParity`) cannot drift.
///
/// Sentences are built from parts in many places ("Today is" + "rainy" + "and choppy"). The parts keep their
/// English form inside the code, where they are also compared ("sunny" decides the sun of the day card), and
/// are only translated where they are put into a sentence.
enum Lang {
    /// Code and the language's own name, in the order they are offered.
    static let all: [(code: String, name: String)] = [
        ("en", "English"), ("tr", "Türkçe"), ("nl", "Nederlands"), ("de", "Deutsch"), ("fr", "Français"),
        ("es", "Español"), ("pt", "Português"), ("ar", "العربية"),
    ]

    private struct State {
        var code = "en"
        var table: [String: String] = [:]
    }

    private static let state = OSAllocatedUnfairLock(initialState: State())

    /// The language in use.
    static var code: String { state.withLock { $0.code } }

    /// The first of the phone's languages the app has.
    static var phone: String {
        for preferred in Locale.preferredLanguages {
            let short = String(preferred.prefix(2)).lowercased()
            if all.contains(where: { $0.code == short }) { return short }
        }
        return "en"
    }

    /// `choice` is a code, or empty for the phone's language.
    static func use(_ choice: String) {
        let code = all.contains { $0.code == choice } ? choice : phone
        var table: [String: String] = [:]
        if code != "en", let url = Bundle.main.url(forResource: code, withExtension: "json"),
           let data = try? Data(contentsOf: url), let read = try? JSONDecoder().decode([String: String].self, from: data) {
            table = read
        }
        let read = table
        state.withLock { $0 = State(code: code, table: read) }
    }

    /// For tests: a table given directly.
    static func use(code: String, table: [String: String]) {
        state.withLock { $0 = State(code: code, table: table) }
    }

    /// The translation of an English text or pattern, when there is one.
    static func lookup(_ key: String) -> String? {
        state.withLock { $0.table.isEmpty ? nil : $0.table[key] }
    }

    /// A country's name in the language in use; the data file's own (English) name in English or when the
    /// system has none.
    static func country(_ code: String, _ name: String) -> String {
        let language = self.code
        guard language != "en", code.count == 2 else { return name }
        return Locale(identifier: language).localizedString(forRegionCode: code) ?? name
    }

    /// A pattern with its values put in: `%@` in order, `%1$@` by number, `%%` a per cent sign.
    static func fill(_ pattern: String, _ values: [String]) -> String {
        guard pattern.contains("%") else { return pattern }
        var out = "", next = 0
        var rest = Substring(pattern)
        while let at = rest.firstIndex(of: "%") {
            out += rest[..<at]
            rest = rest[rest.index(after: at)...]
            if rest.hasPrefix("%") {
                out += "%"
                rest = rest.dropFirst()
            } else if rest.hasPrefix("@") {
                if next < values.count { out += values[next] }
                next += 1
                rest = rest.dropFirst()
            } else if let dollar = rest.firstIndex(of: "$"), let number = Int(rest[..<dollar]), rest[rest.index(after: dollar)...].hasPrefix("@") {
                if number >= 1, number <= values.count { out += values[number - 1] }
                rest = rest[rest.index(dollar, offsetBy: 2)...]
            } else {
                out += "%"
            }
        }
        return out + rest
    }
}

/// A text with values in it, as written in the code: `tr("Go between \(a) and \(b).")`. Its key is the text
/// with `%@` for every value ("Go between %@ and %@."), which is what the language files are looked up by.
struct Phrase: ExpressibleByStringInterpolation {
    var key = ""
    var values: [String] = []

    init(stringLiteral value: String) {
        key = value.replacingOccurrences(of: "%", with: "%%")
    }

    init(stringInterpolation: Interpolation) {
        key = stringInterpolation.key
        values = stringInterpolation.values
    }

    struct Interpolation: StringInterpolationProtocol {
        var key = ""
        var values: [String] = []

        init(literalCapacity: Int, interpolationCount: Int) {
            key.reserveCapacity(literalCapacity + interpolationCount * 2)
        }

        mutating func appendLiteral(_ literal: String) {
            key += literal.contains("%") ? literal.replacingOccurrences(of: "%", with: "%%") : literal
        }

        mutating func appendInterpolation<T>(_ value: T) {
            key += "%@"
            values.append("\(value)")
        }
    }
}

/// The text in the reader's language. Values inside it are put in as they are: translate those where they
/// are made (`tr("…\(tr(word))…")` reads badly; give the part a name first).
func tr(_ phrase: Phrase) -> String {
    Lang.fill(Lang.lookup(phrase.key) ?? phrase.key, phrase.values)
}

/// A text that arrives in a variable: a part kept in English inside the code (a label that is also an id,
/// a word that is also compared), or a line of `gear.js` and `jokes.js`. Unknown texts stay as they are.
func tr(word: String) -> String {
    Lang.lookup(word.replacingOccurrences(of: "%", with: "%%")) ?? word
}

/// The same for a word that means different things in different places ("light" is a wind and a kind of
/// daylight): the language files can carry it as "wind|light", and without that line it is looked up plain.
func tr(word: String, in context: String) -> String {
    Lang.lookup("\(context)|\(word)") ?? tr(word: word)
}

/// Marks an English text that is kept as it is here and translated later with `tr(word:)`, so that the
/// list of texts to translate (`tools/lang_keys.py`) finds it.
func key(_ text: String) -> String { text }

/// A text made by `gear.js` and `gear-view.js`, which glue theirs together in English: reasons sentence
/// after sentence, the day's numbers with " · " between them ("waves chest high · 12 s apart"). It is
/// looked up whole, then part by part; a part with a number in it by its pattern ("%@ s apart"), also when
/// it is one sentence of several. What has no translation stays as it is.
func tr(lines text: String) -> String {
    guard Lang.code != "en" else { return text }
    return Lang.lines(text) { Lang.lookup($0) }
}

extension Lang {
    /// `tr(lines:)` against any table of a language (`lookup`: what it has for an English text or pattern).
    static func lines(_ text: String, lookup: (String) -> String?) -> String {
        guard !text.isEmpty else { return text }
        if let whole = sentence(text, lookup: lookup) { return whole }
        if text.contains(" · ") {
            return text.components(separatedBy: " · ").map { lines($0, lookup: lookup) }.joined(separator: " · ")
        }
        // sentence by sentence
        var parts: [String] = [], start = text.startIndex
        var index = text.startIndex
        while index < text.endIndex {
            let next = text.index(after: index)
            if ".!?".contains(text[index]), next < text.endIndex, text[next] == " " {
                let after = text.index(after: next)
                if after < text.endIndex, text[after].isUppercase || text[after].isNumber || text[after] == "−" {
                    parts.append(String(text[start...index]))
                    start = after
                }
            }
            index = next
        }
        guard !parts.isEmpty else { return text }
        parts.append(String(text[start...]))
        return parts.map { sentence($0, lookup: lookup) ?? $0 }.joined(separator: " ")
    }

    /// One text of the scripts as a language has it: whole, or by its pattern with the first number in it
    /// taken out ("%@ s apart"; a number with its minus sign and decimals), or with every number.
    static func sentence(_ text: String, lookup: (String) -> String?) -> String? {
        if let whole = lookup(text.replacingOccurrences(of: "%", with: "%%")) { return whole }
        var numbers: [Range<String.Index>] = [], from = text.startIndex
        while let found = text.range(of: #"−?\d+(\.\d+)?"#, options: .regularExpression, range: from..<text.endIndex) {
            numbers.append(found)
            from = found.upperBound
        }
        for taken in [Array(numbers.prefix(1)), numbers] where !taken.isEmpty {
            var pattern = "", at = text.startIndex
            for number in taken {
                pattern += text[at..<number.lowerBound].replacingOccurrences(of: "%", with: "%%") + "%@"
                at = number.upperBound
            }
            pattern += text[at...].replacingOccurrences(of: "%", with: "%%")
            if let found = lookup(pattern) { return fill(found, taken.map { String(text[$0]) }) }
        }
        return nil
    }
}
