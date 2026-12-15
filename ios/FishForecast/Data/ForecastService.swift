import Foundation

/// Where everything comes from: files the bot and the owner commit to the GitHub repository.
enum ForecastSource {
    static let owner = "TutubanaS"
    static let repository = "surf-calendar-plugin"
    static let branch = "main"
    /// Where a reader's letter goes.
    static let mail = "tunahansari11@gmail.com"

    /// The folder the files are read from: `docs/` of the repository. A Debug build started with
    /// `-source http://localhost:8765/` reads a local preview instead (serve `docs/` from the working tree).
    static let base: URL = {
        #if DEBUG || TRACE
        if let custom = UserDefaults.standard.string(forKey: "source"), let url = URL(string: custom) { return url }
        #endif
        return URL(string: "https://raw.githubusercontent.com/\(owner)/\(repository)/\(branch)/docs/")!
    }()

    static func file(_ world: World) -> String { RepoFile(world).rawValue }
}

/// The files the app reads, by their path under `docs/`.
enum RepoFile: String, Sendable, CaseIterable {
    case surf = "data.js"
    case ski = "ski.js"
    /// What to take: the rules, and the code of the page that ranks them.
    case gear = "design/gear.js"
    case gearView = "design/gear-view.js"
    /// What the camera frame says on a day that is not today.
    case jokes = "design/jokes.js"
    /// What the repository asks of the app itself: the oldest version it still serves.
    case app = "app.json"

    init(_ world: World) { self = world == .surf ? .surf : .ski }

    var url: URL { ForecastSource.base.appendingPathComponent(rawValue) }
    fileprivate var cacheName: String { rawValue.replacingOccurrences(of: "/", with: "-") }
}

/// Fetches the files and keeps the last good copy of each on disk, so the app opens with a
/// forecast straight away and works without a connection.
actor ForecastService {
    enum Failure: Error, LocalizedError {
        case http(Int)

        var errorDescription: String? {
            switch self {
            case .http(let code): "GitHub answered with an error (\(code))."
            }
        }
    }

    private let session: URLSession
    private let folder: URL
    private let defaults = UserDefaults.standard

    init() {
        let config = URLSessionConfiguration.ephemeral
        config.requestCachePolicy = .reloadIgnoringLocalCacheData      // the copy on disk and its ETag are the cache
        config.timeoutIntervalForRequest = 20
        config.waitsForConnectivity = false
        session = URLSession(configuration: config)
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        folder = base.appendingPathComponent("Forecast", isDirectory: true)
    }

    private nonisolated func path(_ file: RepoFile) -> URL { folder.appendingPathComponent(file.cacheName) }
    private nonisolated func etagKey(_ file: RepoFile) -> String { "forecast.etag.\(file.cacheName)" }

    // MARK: the forecast

    /// The copy from the last successful fetch, if there is one and it still reads.
    /// Runs off every actor, so the two files are read side by side while the first screen draws.
    @concurrent
    nonisolated func cached(_ world: World) async -> Dataset? {
        guard let script = try? Data(contentsOf: path(RepoFile(world)), options: .mappedIfSafe) else { return nil }
        return try? Trace.time("decode \(world.rawValue) bytes=\(script.count)") { try Payload.decode(world, script: script) }
    }

    /// Asks GitHub for a data file. Returns nil when it has not changed since the copy on disk.
    func fetch(_ world: World, haveCopy: Bool) async throws -> Dataset? {
        var dataset: Dataset?
        // only a file that reads replaces the copy
        let changed = try await download(RepoFile(world), haveCopy: haveCopy) { script in
            dataset = try Trace.time("decode \(world.rawValue) bytes=\(script.count)") { try Payload.decode(world, script: script) }
        }
        return changed ? dataset : nil
    }

    // MARK: the page's own files

    /// A text file of the page, as last fetched.
    @concurrent
    nonisolated func cachedText(_ file: RepoFile) async -> String? {
        (try? Data(contentsOf: path(file))).map { String(decoding: $0, as: UTF8.self) }
    }

    /// Fetches a text file; returns the copy on disk when it has not changed.
    func text(_ file: RepoFile) async throws -> String? {
        _ = try await download(file, haveCopy: FileManager.default.fileExists(atPath: path(file).path)) { _ in }
        return await cachedText(file)
    }

    // MARK: fetching

    /// Downloads a file unless the copy on disk is current, checks it, and only then replaces the copy.
    /// Returns whether there is a new copy.
    private func download(_ file: RepoFile, haveCopy: Bool, check: (Data) throws -> Void) async throws -> Bool {
        var request = URLRequest(url: file.url)
        if haveCopy, let etag = defaults.string(forKey: etagKey(file)),
           FileManager.default.fileExists(atPath: path(file).path) {
            request.setValue(etag, forHTTPHeaderField: "If-None-Match")
        }
        let (body, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw Failure.http(0) }
        if http.statusCode == 304 { return false }
        guard http.statusCode == 200 else { throw Failure.http(http.statusCode) }
        try check(body)

        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        var target = path(file)
        try? body.write(to: target, options: .atomic)
        var values = URLResourceValues()
        values.isExcludedFromBackup = true                            // it can always be fetched again
        try? target.setResourceValues(values)
        defaults.set(http.value(forHTTPHeaderField: "ETag"), forKey: etagKey(file))
        return true
    }
}
