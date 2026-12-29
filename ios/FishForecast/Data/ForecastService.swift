import Foundation
import ImageIO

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
    /// The book of the boards: how each is made, and why.
    case boards = "design/boards.js"
    /// What the camera frame says on a day that is not today.
    case jokes = "design/jokes.js"
    /// What the repository asks of the app itself: the oldest version it still serves.
    case app = "app.json"
    /// Which places have a photograph, whose it is, and what the year is like there (`AboutEntry`).
    case about = "about/index.js"

    init(_ world: World) { self = world == .surf ? .surf : .ski }

    var url: URL { ForecastSource.base.appendingPathComponent(rawValue) }
    fileprivate var cacheName: String { rawValue.replacingOccurrences(of: "/", with: "-") }
}

/// Fetches the files and keeps the last good copy of each on disk, so the app opens with a
/// forecast straight away and works without a connection.
actor ForecastService {
    enum Failure: Error, LocalizedError {
        case http(Int)
        case notAPicture
        case notADrawing

        var errorDescription: String? {
            switch self {
            case .http(let code): "GitHub answered with an error (\(code))."
            case .notAPicture: "The photograph could not be read."
            case .notADrawing: "The drawing could not be read."
            }
        }
    }

    private let session: URLSession
    private let folder: URL
    /// Where photographs are kept: the system may clear it when the phone is full, and they are fetched again.
    private let pictures: URL
    private let defaults = UserDefaults.standard

    init() {
        let config = URLSessionConfiguration.ephemeral
        config.requestCachePolicy = .reloadIgnoringLocalCacheData      // the copy on disk and its ETag are the cache
        config.timeoutIntervalForRequest = 20
        config.waitsForConnectivity = false
        session = URLSession(configuration: config)
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        folder = base.appendingPathComponent("Forecast", isDirectory: true)
        stage = StageShelf(home: base.appendingPathComponent("Stage", isDirectory: true),
                           settle: ["localhost", "127.0.0.1"].contains(ForecastSource.base.host()) ? 2 : 330) { [session] path, tag in
            var request = URLRequest(url: ForecastSource.base.appendingPathComponent(path))
            if let tag { request.setValue(tag, forHTTPHeaderField: "If-None-Match") }
            let (body, response) = try await session.data(for: request)
            switch (response as? HTTPURLResponse)?.statusCode {
            case 200: return .file(body, tag: (response as? HTTPURLResponse)?.value(forHTTPHeaderField: "ETag"))
            case 304: return .same
            case 404: return .gone
            case let code: throw Failure.http(code ?? 0)
            }
        }
        pictures = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("Photos", isDirectory: true)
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

    // MARK: about the places

    /// What is known about the places besides their forecast, as last fetched.
    @concurrent
    nonisolated func cachedAbout() async -> [String: AboutEntry]? {
        guard let script = try? Data(contentsOf: path(.about)) else { return nil }
        return try? AboutEntry.index(script: script)
    }

    /// Asks GitHub for it. Returns nil when it has not changed since the copy on disk; only a file that reads
    /// replaces the copy.
    func fetchAbout(haveCopy: Bool) async throws -> [String: AboutEntry]? {
        var about: [String: AboutEntry]?
        let changed = try await download(.about, haveCopy: haveCopy) { about = try AboutEntry.index(script: $0) }
        return changed ? about : nil
    }

    // MARK: files of one place

    // Unlike the other files these are not fetched with the forecast: there is one per place, and only the
    // places that are opened need theirs.

    /// The wave map's ground for one spot (`docs/sea/<id>.json`). Nothing for a spot whose beach has no open
    /// water: it has no such file.
    func sea(_ id: String) async -> Data? {
        await kept("sea/\(id).json", in: folder) { _ = try JSONDecoder().decode(SeaFile.self, from: $0) }
            .flatMap { try? Data(contentsOf: $0) }
    }

    /// The facts about one place (`docs/about/<id>.json`).
    func facts(_ id: String) async -> AboutFacts? {
        await kept("about/\(id).json", in: folder) { _ = try JSONDecoder().decode(AboutFacts.self, from: $0) }
            .flatMap { try? Data(contentsOf: $0) }
            .flatMap { try? JSONDecoder().decode(AboutFacts.self, from: $0) }
    }

    /// The scene of its own a place has on its day card (`docs/scenes/<id>.svg`), as text.
    func scene(_ id: String) async -> String? {
        await kept("scenes/\(id).svg", in: folder) { guard SceneFile.reads($0) else { throw Failure.notADrawing } }
            .flatMap { try? Data(contentsOf: $0) }
            .flatMap { SceneFile.reads($0) ? String(decoding: $0, as: UTF8.self) : nil }
    }

    /// Where the copy of a place's photograph (`docs/about/<id>.webp`) lies.
    func photo(_ id: String) async -> URL? {
        await kept("about/\(id).webp", in: pictures) { data in
            guard let source = CGImageSourceCreateWithData(data as CFData, nil), CGImageSourceGetCount(source) > 0 else { throw Failure.notAPicture }
        }
    }

    // MARK: the stage beside "What to take"

    /// The page's own programs for the moving picture and the rider's body (`StageFiles`, under `docs/design/`).
    /// They are asked for when "What to take" is first opened and not before, and kept as whole sets.
    nonisolated let stage: StageShelf

    /// The copy on disk of a file under `docs/`. It answers at once, with or without a connection, and is asked
    /// after once per start of the app, for the next time; a file without a copy is fetched now. Nothing comes
    /// back for one the repository does not have.
    private func kept(_ path: String, in home: URL, check: @escaping @Sendable (Data) throws -> Void) async -> URL? {
        let name = path.replacingOccurrences(of: "/", with: "-"), url = ForecastSource.base.appendingPathComponent(path)
        let copy = home.appendingPathComponent(name)
        if FileManager.default.fileExists(atPath: copy.path) {
            if asked.insert(path).inserted {
                Task { _ = try? await self.download(url, name: name, in: home, haveCopy: true, gone: true, check: check) }
            }
            return copy
        }
        guard !missing.contains(path) else { return nil }
        asked.insert(path)
        do {
            _ = try await download(url, name: name, in: home, haveCopy: false, gone: true, check: check)
        } catch Failure.http(404) {
            missing.insert(path)        // not asked again until the next start
        } catch {
            return nil                  // no connection, say: asked again the next time the place is opened
        }
        return FileManager.default.fileExists(atPath: copy.path) ? copy : nil
    }

    /// The files asked after since the app started, and the ones GitHub does not have.
    private var asked: Set<String> = []
    private var missing: Set<String> = []

    /// The stage's files as versions before 29 December 2026 kept them, one by one beside the others.
    func dropOldStage() {
        for path in StageFiles.all {
            let name = path.replacingOccurrences(of: "/", with: "-")
            try? FileManager.default.removeItem(at: folder.appendingPathComponent(name))
            defaults.removeObject(forKey: "forecast.etag.\(name)")
        }
    }

    // MARK: fetching

    /// Downloads a file unless the copy on disk is current, checks it, and only then replaces the copy.
    /// Returns whether there is a new copy.
    private func download(_ file: RepoFile, haveCopy: Bool, check: (Data) throws -> Void) async throws -> Bool {
        try await download(file.url, name: file.cacheName, in: folder, haveCopy: haveCopy, check: check)
    }

    /// The same for any file under `docs/`, kept in `home` under `name`. With `gone`, a file that is no longer in the
    /// repository loses its copy here too.
    private func download(_ url: URL, name: String, in home: URL, haveCopy: Bool, gone: Bool = false,
                          check: (Data) throws -> Void) async throws -> Bool {
        var target = home.appendingPathComponent(name)
        let etagKey = "forecast.etag.\(name)"
        var request = URLRequest(url: url)
        if haveCopy, let etag = defaults.string(forKey: etagKey),
           FileManager.default.fileExists(atPath: target.path) {
            request.setValue(etag, forHTTPHeaderField: "If-None-Match")
        }
        let (body, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw Failure.http(0) }
        if http.statusCode == 304 { return false }
        if http.statusCode == 404, gone {
            try? FileManager.default.removeItem(at: target)
            defaults.removeObject(forKey: etagKey)
        }
        guard http.statusCode == 200 else { throw Failure.http(http.statusCode) }
        try check(body)

        try? FileManager.default.createDirectory(at: home, withIntermediateDirectories: true)
        try? body.write(to: target, options: .atomic)
        var values = URLResourceValues()
        values.isExcludedFromBackup = true                            // it can always be fetched again
        try? target.setResourceValues(values)
        defaults.set(http.value(forHTTPHeaderField: "ETag"), forKey: etagKey)
        return true
    }
}
