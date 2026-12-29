import Foundation
import Synchronization

/// The stage's files on the phone (`StageFiles`), kept as whole sets.
///
/// The page's programs and the rider's files belong together: a script of today reads a body of last week
/// wrongly. So they are never renewed one by one. Every set has a folder of its own, is written once and handed
/// out whole; a newer one is put together beside it and takes its place only when it is known to be of one piece.
///
/// GitHub serves each file from a cache that may be five minutes behind, and says so for no two files alike: right
/// after a push one answer can be old and the next one new. A set that is asked after again `settle` seconds later
/// (longer than that cache keeps anything) and has not changed in any file was therefore all there at one moment.
/// Until then the set before it is used. Only a phone without any set takes the first one as it comes.
///
/// The programs change on GitHub without a new version of the app. A rider file this build has never heard of is
/// fetched when they ask for it (`extra`), belongs to the set from then on, and is renewed with it.
actor StageShelf {
    /// What the repository says of a file under `docs/`.
    enum Answer: Sendable {
        /// As the copy with that tag.
        case same
        case gone
        case file(Data, tag: String?)
    }
    typealias Ask = @Sendable (_ path: String, _ tag: String?) async throws -> Answer

    /// What the web view is handed: one set, by the files' paths under `docs/`.
    struct Handout: Sendable {
        let id: String
        let files: [String: URL]
    }

    private struct Entry: Codable {
        let id: String
        /// When it was put together.
        let made: Date
        /// The files it has, each with the tag GitHub gave it ("" where there was none).
        var tags: [String: String]
        /// The ones asked for that the repository does not have.
        var absent: Set<String>
    }

    private struct State: Codable {
        var current: Entry?
        /// Newer, and not yet known to be of one piece.
        var next: Entry?
        /// Files a script asked for beyond the ones this build knows.
        var heard: Set<String> = []
    }

    private let home: URL
    private let ask: Ask
    private let settle: TimeInterval
    private let clock: @Sendable () -> Date
    private var state = State()
    private var opened = false
    private var renewing: Task<Void, Never>?
    private var renewed = false
    private var later: Task<Void, Never>?
    private var fetchingFirst: Task<Entry?, Never>?
    private var extras: [String: Task<URL?, Never>] = [:]

    /// More files than this, or a larger one, is no rider.
    private static let most = 40, largest = 6_000_000

    init(home: URL, settle: TimeInterval = 330, clock: @escaping @Sendable () -> Date = { Date() }, ask: @escaping Ask) {
        self.home = home
        self.settle = settle
        self.clock = clock
        self.ask = ask
    }

    /// The set to use now: the one on the phone at once, or on the first time the one fetched for it. Nothing when
    /// it could not be had whole. The first call after a start also asks after a newer one.
    func files() async -> Handout? {
        open()
        if state.current == nil {
            if fetchingFirst == nil { fetchingFirst = Task { await self.gather(from: nil)?.entry } }
            let first = await fetchingFirst?.value
            fetchingFirst = nil
            if state.current == nil {
                guard let first else { return nil }
                state.current = first
                save()
                renewed = true
                again()
            }
        } else if !renewed {
            // one that has waited long enough is asked after now, so that this opening has it already
            let ripe = state.next.map { clock().timeIntervalSince($0.made) >= settle } ?? false
            let asking = Task { await self.renew() }
            if ripe {
                // (not a task group: that waits for all of its tasks, and on a weak line the asking takes very long)
                await withCheckedContinuation { go in
                    let once = Once(go)
                    Task {
                        _ = await asking.value
                        once.done()
                    }
                    Task {
                        try? await Task.sleep(for: .seconds(1.5))
                        once.done()
                    }
                }
            }
        }
        return state.current.map(handout)
    }

    /// A rider file the scripts of a set ask for and the set does not have. It is fetched into that set, once
    /// GitHub has said that the set's scripts are still the ones it serves: a file of a newer version is not
    /// handed to older scripts, the whole newer set is fetched instead.
    func extra(_ path: String, in id: String) async -> URL? {
        guard StageFiles.isRider(path) else { return nil }
        open()
        guard let entry = state.current?.id == id ? state.current : nil else { return nil }      // (only a set that is no longer the newest lacks one now)
        if entry.tags[path] != nil { return place(path, in: id) }
        guard !entry.absent.contains(path), entry.tags.count < Self.most else { return nil }
        if let running = extras[path] { return await running.value }
        let task = Task { await self.fetchExtra(path, entry) }
        extras[path] = task
        defer { extras[path] = nil }
        return await task.value
    }

    private func fetchExtra(_ path: String, _ entry: Entry) async -> URL? {
        guard let answer = try? await ask(path, nil) else { return nil }
        state.heard.insert(path)
        guard case .file(let body, let tag) = answer, body.count <= Self.largest, StageFiles.reads(body, path) else {
            if state.current?.id == entry.id { state.current?.absent.insert(path) }
            save()
            return nil
        }
        for script in StageFiles.programs {
            guard let answer = try? await ask(script, entry.tags[script].flatMap { $0.isEmpty ? nil : $0 }) else { return nil }
            guard unchanged(answer, script, in: entry.id) else {
                save()
                Task { await self.renew() }
                return nil
            }
        }
        guard state.current?.id == entry.id, write(body, path, in: entry.id) else { return nil }
        state.current?.tags[path] = tag ?? ""
        save()
        return place(path, in: entry.id)
    }

    /// Asks after every file of the newest set there is. A change in any of them makes a new set; no change in
    /// one that has waited long enough puts it in use.
    func renew() async {
        if let renewing { return await renewing.value }
        let task = Task { await self.look() }
        renewing = task
        await task.value
        renewing = nil
    }

    private func look() async {
        open()
        guard let base = state.next ?? state.current else { return }
        guard let (entry, changed) = await gather(from: base) else { return }        // no connection, say: another time
        renewed = true
        if changed {
            let old = state.next
            state.next = entry
            if let old { try? FileManager.default.removeItem(at: folder(old.id)) }
            again()
        } else if let next = state.next {
            if clock().timeIntervalSince(next.made) >= settle {
                state.current = next
                state.next = nil
                Trace.log("stage set new \(next.id)")
            } else {
                again()
            }
        }
        save()
    }

    /// Once more when the cache in between cannot hold anything older any longer.
    private func again() {
        guard later == nil else { return }
        later = Task { [settle] in
            try? await Task.sleep(for: .seconds(settle + 1))
            self.later = nil
            guard !Task.isCancelled else { return }
            await self.renew()
        }
    }

    /// A whole set: what has not changed since `base` is taken from there. Nothing unless every file was answered
    /// for and both programs are among them. A rider file the repository no longer has is left out: the programs it
    /// serves do without it.
    private func gather(from base: Entry?) async -> (entry: Entry, changed: Bool)? {
        let paths = Set(StageFiles.all).union(base?.tags.keys.map { $0 } ?? []).union(base?.absent ?? []).union(state.heard)
        var answers: [String: Answer] = [:]
        await withTaskGroup(of: (String, Answer?).self) { [ask] group in
            for path in paths {
                let tag = base?.tags[path].flatMap { $0.isEmpty ? nil : $0 }
                group.addTask { (path, try? await ask(path, tag)) }
            }
            for await (path, answer) in group { answers[path] = answer }
        }
        guard answers.count == paths.count else { return nil }
        var tags: [String: String] = [:], bodies: [String: Data] = [:], absent: Set<String> = [], changed = base == nil
        for (path, answer) in answers {
            if let base, base.tags[path] != nil, unchanged(answer, path, in: base.id) {
                tags[path] = base.tags[path]
                if case .file(_, let tag?) = answer { tags[path] = tag }
                continue
            }
            switch answer {
            case .file(let body, let tag):
                guard body.count <= Self.largest, StageFiles.reads(body, path) else { return nil }
                bodies[path] = body
                tags[path] = tag ?? ""
                changed = true
            case .gone, .same:
                absent.insert(path)
                if base?.tags[path] != nil { changed = true }
            }
        }
        guard StageFiles.programs.allSatisfy({ tags[$0] != nil }) else { return nil }
        if let base, !changed { return (base, false) }
        let entry = Entry(id: UUID().uuidString, made: clock(), tags: tags, absent: absent)
        for path in tags.keys {
            let done: Bool
            if let body = bodies[path] {
                done = write(body, path, in: entry.id)
            } else if let base {
                done = (try? FileManager.default.copyItem(at: place(path, in: base.id), to: place(path, in: entry.id, make: true))) != nil
            } else {
                done = false
            }
            guard done else {
                try? FileManager.default.removeItem(at: folder(entry.id))
                return nil
            }
        }
        return (entry, true)
    }

    private func unchanged(_ answer: Answer, _ path: String, in id: String) -> Bool {
        switch answer {
        case .same: true
        case .gone: false
        case .file(let body, _): body == (try? Data(contentsOf: place(path, in: id)))        // (a server without tags)
        }
    }

    // MARK: the disk

    private func folder(_ id: String) -> URL { home.appendingPathComponent(id, isDirectory: true) }

    private func place(_ path: String, in id: String, make: Bool = false) -> URL {
        if make { try? FileManager.default.createDirectory(at: folder(id), withIntermediateDirectories: true) }
        return folder(id).appendingPathComponent(path.replacingOccurrences(of: "/", with: "-"))
    }

    private func write(_ body: Data, _ path: String, in id: String) -> Bool {
        (try? body.write(to: place(path, in: id, make: true), options: .atomic)) != nil
    }

    private func handout(_ entry: Entry) -> Handout {
        Handout(id: entry.id, files: Dictionary(uniqueKeysWithValues: entry.tags.keys.map { ($0, place($0, in: entry.id)) }))
    }

    private var ledger: URL { home.appendingPathComponent("sets.json") }

    private func save() {
        try? FileManager.default.createDirectory(at: home, withIntermediateDirectories: true)
        if let data = try? JSONEncoder().encode(state) { try? data.write(to: ledger, options: .atomic) }
        var values = URLResourceValues(), home = home
        values.isExcludedFromBackup = true                            // it can always be fetched again
        try? home.setResourceValues(values)
    }

    /// Reads what there is, once a start. A set that lacks a file is none, and the folders of sets that are no
    /// longer in use go now: while the app runs, a web view may still be reading from them.
    private func open() {
        guard !opened else { return }
        opened = true
        if let data = try? Data(contentsOf: ledger), let saved = try? JSONDecoder().decode(State.self, from: data) { state = saved }
        func whole(_ entry: Entry?) -> Entry? {
            guard let entry, StageFiles.programs.allSatisfy({ entry.tags[$0] != nil }),
                  entry.tags.keys.allSatisfy({ FileManager.default.fileExists(atPath: place($0, in: entry.id).path) }) else { return nil }
            return entry
        }
        state.current = whole(state.current)
        state.next = whole(state.next)
        let used = Set([state.current?.id, state.next?.id, ledger.lastPathComponent].compactMap { $0 })
        for name in (try? FileManager.default.contentsOfDirectory(atPath: home.path)) ?? [] where !used.contains(name) {
            try? FileManager.default.removeItem(at: home.appendingPathComponent(name))
        }
    }
}

/// Lets somebody go on, once, whoever says so first.
private final class Once: Sendable {
    private let waiting: Mutex<CheckedContinuation<Void, Never>?>

    init(_ go: CheckedContinuation<Void, Never>) { waiting = Mutex(go) }

    func done() {
        let go = waiting.withLock { held in
            defer { held = nil }
            return held
        }
        go?.resume()
    }
}
