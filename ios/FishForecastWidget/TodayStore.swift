import Foundation

/// Where the widget's forecast comes from: one small file of the repository, fetched by the widget itself
/// (the app and its widget share no container), with the last good copy kept in the widget's own caches.
enum TodayStore {
    /// `docs/today.json` of the repository the app reads (`ForecastSource` in the app's `ForecastService.swift`).
    static let address = URL(string: "https://raw.githubusercontent.com/TutubanaS/surf-calendar-plugin/main/docs/today.json")!

    private static var folder: URL {
        FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first ?? FileManager.default.temporaryDirectory
    }

    private static var copy: URL { folder.appending(path: "today.json") }

    /// A copy asked after this lately is not asked after again: several widgets, or one that is put up and drawn at once,
    /// share one answer.
    private static let lately: TimeInterval = 60
    /// The tag GitHub gave the copy, and when it was last asked after.
    private static let tagKey = "today.etag", askedKey = "today.asked"

    private static func read(_ url: URL) -> TodayFile? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(TodayFile.self, from: data)
    }

    /// The last good copy, when there is one.
    static func cached() -> TodayFile? { read(copy) }

    /// The repository's file; the last good copy when it cannot be had or read.
    static func fresh() async -> TodayFile? {
        #if DEBUG
        // For looking at the widget with made-up days: a file put into the widget's caches by hand is shown as it is.
        if let staged = read(folder.appending(path: "today-override.json")) { return staged }
        #endif
        let kept = UserDefaults.standard, held = cached()
        if let held, abs(Date().timeIntervalSince1970 - kept.double(forKey: askedKey)) < lately { return held }
        let setup = URLSessionConfiguration.ephemeral
        setup.timeoutIntervalForRequest = 10
        setup.timeoutIntervalForResource = 20
        setup.waitsForConnectivity = false
        setup.requestCachePolicy = .reloadIgnoringLocalCacheData
        let session = URLSession(configuration: setup)
        defer { session.finishTasksAndInvalidate() }
        var request = URLRequest(url: address)
        if held != nil, let tag = kept.string(forKey: tagKey) { request.setValue(tag, forHTTPHeaderField: "If-None-Match") }
        guard let (data, response) = try? await session.data(for: request), let answer = response as? HTTPURLResponse else { return held }
        if answer.statusCode == 304 {       // nothing new: the copy is the newest there is
            kept.set(Date().timeIntervalSince1970, forKey: askedKey)
            return held
        }
        guard answer.statusCode == 200, let file = try? JSONDecoder().decode(TodayFile.self, from: data) else { return held }
        if (try? data.write(to: copy, options: .atomic)) != nil {
            kept.set(answer.value(forHTTPHeaderField: "ETag"), forKey: tagKey)
            kept.set(Date().timeIntervalSince1970, forKey: askedKey)
        }
        return file
    }

    /// For the list of places to choose from: the copy when it is younger than the bot's three hours, else a fetch.
    static func recent() async -> TodayFile? {
        if let copy = cached(), Date().timeIntervalSince1970 - copy.generated < 3 * 3600 { return copy }
        return await fresh()
    }
}
