import Foundation
import Synchronization
import Testing
@testable import FishForecast

/// The stage's files on the phone: whole sets, never a script of one version beside a body of another, and a rider
/// file this build has never heard of fetched when the scripts ask for it.
@Suite("The stage's files on the phone")
struct StageShelfTests {
    /// GitHub, as far as the shelf knows it: what each file holds now, and which are answered from a cache that
    /// is still behind.
    private final class Hub: Sendable {
        struct Now {
            var files: [String: String] = [:]
            var stale: [String: String?] = [:]
            var offline = false
            var tags = true
            var asked: [String] = []
            var time = Date(timeIntervalSince1970: 1_800_000_000)
        }
        let now: Mutex<Now>

        init(_ version: String, more: [String] = []) {
            now = Mutex(Now(files: Dictionary((StageFiles.all + more).map { ($0, version) }) { a, _ in a }))
        }

        func body(_ path: String, _ version: String) -> Data {
            let head: Data = path.hasSuffix(".gz") ? Data([0x1F, 0x8B]) : path.hasSuffix(".webp") ? Data("RIFF0000WEBP".utf8)
                : Data((path.hasSuffix("figure.js") ? "window.FIGURE" : "window.RIDE").utf8)
            return head + Data(repeating: 0x20, count: 80) + Data("\(path) \(version)".utf8)
        }

        func ask(_ path: String, _ tag: String?) throws -> StageShelf.Answer {
            try now.withLock { now in
                now.asked.append(path)
                if now.offline { throw URLError(.notConnectedToInternet) }
                guard let version = now.stale[path] ?? now.files[path] else { return .gone }
                if now.tags, tag == version { return .same }
                return .file(body(path, version), tag: now.tags ? version : nil)
            }
        }

        func set(_ change: (inout Now) -> Void) { now.withLock { change(&$0) } }
        func push(_ version: String) { set { for path in $0.files.keys { $0.files[path] = version } } }
        func pass(_ seconds: TimeInterval) { set { $0.time += seconds } }
    }

    private func home() -> URL { FileManager.default.temporaryDirectory.appendingPathComponent("shelf-\(UUID().uuidString)", isDirectory: true) }
    private func shelf(_ hub: Hub, _ home: URL) -> StageShelf {
        StageShelf(home: home, clock: { hub.now.withLock { $0.time } }) { path, tag in try hub.ask(path, tag) }
    }
    /// The versions a set is made of, read off its files.
    private func versions(_ set: StageShelf.Handout?) throws -> Set<String> {
        Set(try #require(set).files.values.map { String(decoding: (try? Data(contentsOf: $0)) ?? Data(), as: UTF8.self).components(separatedBy: " ").last ?? "" })
    }

    @Test func theFirstSetIsWholeAndServesWithoutAConnection() async throws {
        let hub = Hub("v1"), home = home()
        defer { try? FileManager.default.removeItem(at: home) }
        let first = try #require(await shelf(hub, home).files())
        #expect(Set(first.files.keys) == Set(StageFiles.all) && first.files.keys.contains("design/rider/snow.bin.gz"))
        #expect(try versions(first) == ["v1"])
        hub.set { $0.offline = true }
        let again = try #require(await shelf(hub, home).files())        // the next start of the app
        #expect(again.id == first.id)
    }

    @Test func nothingWithoutAConnectionAndNoHalfSetIsKept() async throws {
        let hub = Hub("v1"), home = home()
        defer { try? FileManager.default.removeItem(at: home) }
        hub.set { $0.offline = true }
        #expect(await shelf(hub, home).files() == nil)
        hub.set { $0.offline = false; $0.files["design/ride.js"] = nil }
        #expect(await shelf(hub, home).files() == nil)
        hub.set { $0.files["design/ride.js"] = "v1" }
        #expect(await shelf(hub, home).files() != nil)
    }

    /// A new version is taken whole, once it has stood for longer than GitHub's cache.
    @Test func aNewVersionIsTakenWhole() async throws {
        let hub = Hub("v1"), home = home()
        defer { try? FileManager.default.removeItem(at: home) }
        _ = await shelf(hub, home).files()
        hub.push("v2")
        let second = shelf(hub, home)
        #expect(try versions(await second.files()) == ["v1"])
        await second.renew()
        #expect(try versions(await second.files()) == ["v1"])           // there, and not yet known to be of one piece
        hub.pass(400)
        await second.renew()
        #expect(try versions(await second.files()) == ["v2"])
        // and the opening after a start has it without a second one
        hub.push("v3")
        let third = shelf(hub, home)
        _ = await third.files()
        await third.renew()
        hub.pass(400)
        #expect(try versions(await shelf(hub, home).files()) == ["v3"])
    }

    /// On a line that hardly answers, the set that is there is handed out after a moment and not after every answer.
    @Test func aWeakLineDoesNotHoldUpTheSetThatIsThere() async throws {
        let hub = Hub("v1"), home = home()
        defer { try? FileManager.default.removeItem(at: home) }
        let first = shelf(hub, home)
        _ = await first.files()
        hub.push("v2")
        await first.renew()
        hub.pass(400)
        let slow = StageShelf(home: home, clock: { hub.now.withLock { $0.time } }) { path, tag in
            try await Task.sleep(for: .seconds(8))
            return try hub.ask(path, tag)
        }
        let start = ContinuousClock.now
        #expect(try versions(await slow.files()) == ["v1"])
        #expect(ContinuousClock.now - start < .seconds(5))
    }

    /// Right after a push some answers are old and some new: that mixture is never handed out.
    @Test func aMixtureOfTwoVersionsIsNeverHandedOut() async throws {
        let hub = Hub("v1"), home = home()
        defer { try? FileManager.default.removeItem(at: home) }
        let shelf = shelf(hub, home)
        _ = await shelf.files()
        hub.push("v2")
        hub.set { $0.stale = ["design/figure.js": "v1", "design/rider/snow.bin.gz": "v1"] }
        await shelf.renew()
        #expect(try versions(await shelf.files()) == ["v1"])
        hub.pass(400)
        hub.set { $0.stale = [:] }
        await shelf.renew()                                             // found to have been a mixture: waited for again
        #expect(try versions(await shelf.files()) == ["v1"])
        hub.pass(400)
        await shelf.renew()
        #expect(try versions(await shelf.files()) == ["v2"])
    }

    /// A lost connection half-way through leaves the set there was; a server without tags is compared by content.
    @Test func nothingIsLostOnTheWay() async throws {
        let hub = Hub("v1"), home = home()
        defer { try? FileManager.default.removeItem(at: home) }
        hub.set { $0.tags = false }
        let shelf = shelf(hub, home)
        let first = try #require(await shelf.files())
        hub.pass(400)
        await shelf.renew()
        #expect(await shelf.files()?.id == first.id)
        hub.push("v2")
        hub.set { $0.offline = true }
        await shelf.renew()
        #expect(await shelf.files()?.id == first.id)
        hub.set { $0.offline = false }
        await shelf.renew()
        hub.pass(400)
        await shelf.renew()
        #expect(try versions(await shelf.files()) == ["v2"])
        #expect(first.files.values.allSatisfy { FileManager.default.fileExists(atPath: $0.path) })      // (a web view may still read it)
    }

    /// The page's scripts change without a new app: what they ask for under `design/rider/` is fetched, kept and
    /// renewed with the rest.
    @Test func aRiderFileThisBuildDoesNotKnow() async throws {
        let cape = "design/rider/cape.bin.gz", hub = Hub("v1", more: [cape]), home = home()
        defer { try? FileManager.default.removeItem(at: home) }
        let shelf = shelf(hub, home)
        let set = try #require(await shelf.files())
        #expect(set.files[cape] == nil)
        let copy = try #require(await shelf.extra(cape, in: set.id))
        #expect(String(decoding: try Data(contentsOf: copy), as: UTF8.self).hasSuffix("\(cape) v1"))
        #expect(await self.shelf(hub, home).files()?.files[cape] != nil)        // the next start has it from the beginning
        hub.push("v2")
        await shelf.renew()
        hub.pass(400)
        await shelf.renew()
        let next = try #require(await shelf.files())
        #expect(next.files[cape] != nil)
        #expect(try versions(next) == ["v2"])
        // one the repository does not have is asked for once
        #expect(await shelf.extra("design/rider/none.webp", in: next.id) == nil)
        hub.set { $0.asked = [] }
        #expect(await shelf.extra("design/rider/none.webp", in: next.id) == nil)
        #expect(hub.now.withLock { $0.asked.isEmpty })
        // and one that is gone from the repository is left out: the stage goes on without it
        hub.set { $0.files["design/rider/coat.webp"] = nil }
        await shelf.renew()
        hub.pass(400)
        await shelf.renew()
        let less = try #require(await shelf.files())
        #expect(less.files["design/rider/coat.webp"] == nil && less.files.count == StageFiles.all.count)
    }

    /// Older scripts do not get a file of a newer version: the whole newer set is fetched.
    @Test func anExtraOfANewerVersionIsNotMixedIn() async throws {
        let cape = "design/rider/cape.bin.gz", hub = Hub("v1", more: [cape]), home = home()
        defer { try? FileManager.default.removeItem(at: home) }
        let shelf = shelf(hub, home)
        let set = try #require(await shelf.files())
        hub.push("v2")
        #expect(await shelf.extra(cape, in: set.id) == nil)
        await shelf.renew()
        hub.pass(400)
        await shelf.renew()
        let next = try #require(await shelf.files())
        #expect(next.files[cape] != nil)
        #expect(try versions(next) == ["v2"])
    }

    @Test func onlyPlainNamesUnderRiderAreFetched() async throws {
        for fine in ["design/rider/snow.bin.gz", "design/rider/cape-n.webp", "design/rider/a_2.bin.gz"] { #expect(StageFiles.isRider(fine), "\(fine)") }
        let refused = ["design/ride.js", "design/rider/x.js", "design/rider/../gear.js", "design/rider/sub/x.webp", "design/rider/.webp", "design/rider/a.b.webp",
                       "design/rider/x.webp?y", "design/rider/x.webp\n", "data.js", "/design/rider/x.webp", "design/rider/\(String(repeating: "x", count: 60)).webp", "design/rider/x.bin"]
        let hub = Hub("v1", more: refused), home = home()
        defer { try? FileManager.default.removeItem(at: home) }
        let shelf = shelf(hub, home)
        let set = try #require(await shelf.files())
        hub.set { $0.asked = [] }
        for path in refused {
            #expect(!StageFiles.isRider(path), "\(path)")
            #expect(await shelf.extra(path, in: set.id) == nil, "\(path)")
        }
        #expect(hub.now.withLock { $0.asked.isEmpty })
    }
}
