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
        let setup = URLSessionConfiguration.ephemeral
        setup.timeoutIntervalForRequest = 10
        setup.timeoutIntervalForResource = 20
        setup.waitsForConnectivity = false
        let session = URLSession(configuration: setup)
        defer { session.finishTasksAndInvalidate() }
        guard let (data, response) = try? await session.data(from: address),
              (response as? HTTPURLResponse)?.statusCode == 200,
              let file = try? JSONDecoder().decode(TodayFile.self, from: data) else { return cached() }
        try? data.write(to: copy, options: .atomic)
        return file
    }

    /// For the list of places to choose from: the copy when it is younger than the bot's three hours, else a fetch.
    static func recent() async -> TodayFile? {
        if let copy = cached(), Date().timeIntervalSince1970 - copy.generated < 3 * 3600 { return copy }
        return await fresh()
    }
}
