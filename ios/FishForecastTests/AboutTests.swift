import Foundation
import Testing
import UIKit
@testable import FishForecast

/// What is known about a place besides its forecast: reading it, whatever is missing or new in the files, and
/// the months in words.
@Suite("About a place")
struct AboutTests {
    private static let index = """
    window.ABOUT={"pier":{"photo":{"x":50,"y":62,"tint":"#626772","alt":"A pier","by":"Ann","lic":"CC BY 2.0","licurl":"https://example.org/by","src":"https://example.org/pier"},
    "hook":"A pier.","busy":[7,8],"year":{"good":[9,7,6,5,4,4,5,5,7,9,10,10],"sea":[1,1,1,1,1,1,1,1,1,1,1,1],"water":[7,7,8,10,13,17,20,20,19,16,12,8],"best":[10,11,12,1]}},
    "bare":{},
    "months":{"busy":[12,1,13,1],"year":{"good":[1,2],"water":[7,null,8,10,13,17,20,20,19,16,12,8],"best":[]}},
    "odd":{"photo":"later","busy":"always","year":7,"new":{"a":1}},
    "broken":5};

    """

    private func read(_ text: String = index) throws -> [String: AboutEntry] { try AboutEntry.index(script: Data(text.utf8)) }

    @Test func theIndexReads() throws {
        let pier = try #require(try read()["pier"])
        let photo = try #require(pier.photo)
        #expect(photo.x == 50 && photo.y == 62 && photo.tint == 0x626772)
        #expect(photo.by == "Ann" && photo.licence == "CC BY 2.0" && photo.source?.absoluteString == "https://example.org/pier")
        #expect(pier.busy == [7, 8])
        #expect(pier.year?.good.count == 12 && pier.year?.water.first == 7)
        #expect(pier.year?.best == [1, 10, 11, 12])
        #expect(pier.year?.goodInTheBest == 10)          // 9, 10, 10 and 9 make nine and a half
        #expect(pier.speaks)
    }

    /// A part that is missing, unreadable or of a newer kind is left out, and takes nothing else with it.
    @Test func whatDoesNotReadIsLeftOut() throws {
        let all = try read()
        #expect(all["broken"] == nil)
        #expect(all["bare"] == AboutEntry() && all["bare"]?.speaks == false)
        #expect(all["odd"] == AboutEntry())
        let months = try #require(all["months"])
        #expect(months.busy == [1, 12])
        #expect(months.year?.good.isEmpty == true && months.year?.goodInTheBest == nil)
        #expect(months.year?.water.count == 12 && months.year?.water[1] == nil)
        #expect(throws: (any Error).self) { try read("not found") }
        #expect(throws: (any Error).self) { try read("window.ABOUT={") }
    }

    /// A place whose crowd nobody has written down still has its facts: the page's line about it says so.
    @Test func thePageLineOrTheBusyMonthsTellOfFacts() throws {
        let all = try read(#"window.ABOUT={"line":{"hook":"One."},"months":{"busy":[2]},"year":{"year":{"good":[1,1,1,1,1,1,1,1,1,1,1,1],"best":[1]}}};"#)
        #expect(all["line"]?.hasFacts == true && all["line"]?.speaks == true)
        #expect(all["months"]?.hasFacts == true)
        #expect(all["year"]?.hasFacts == false && all["year"]?.speaks == true && all["year"]?.year?.water.isEmpty == true)
    }

    @Test func aPhotographWithoutItsNumbersIsCroppedRoundTheMiddle() throws {
        let photo = try #require(try read(#"window.ABOUT={"a":{"photo":{"x":140}}};"#)["a"]?.photo)
        #expect(photo.x == 100 && photo.y == 50)
        #expect(AboutText.credit(photo) == nil)
    }

    @Test func theFactsComeInTheLanguageInUseOrInEnglish() throws {
        let file = #"{"facts":{"en":[["One.","And more."],["Two."]],"tr":[["Bir.","Dahası."]],"nl":"later","de":[]},"busy":[7]}"#
        let facts = try JSONDecoder().decode(AboutFacts.self, from: Data(file.utf8))
        #expect(facts.told(in: "tr").facts == [.init(head: "Bir.", body: "Dahası.")])
        #expect(facts.told(in: "en").facts == [.init(head: "One.", body: "And more."), .init(head: "Two.", body: "")])
        for code in ["nl", "de", "ar"] { #expect(facts.told(in: code).code == "en" && facts.told(in: code).facts.count == 2) }
        let none = try JSONDecoder().decode(AboutFacts.self, from: Data(#"{"busy":[7]}"#.utf8))
        #expect(none.told(in: "tr").facts.isEmpty)
    }

    /// The picture is as large as asked, and what is at its focus is in it.
    @Test func thePhotographIsCroppedRoundItsFocus() async throws {
        // 400 by 100: red, then blue from the middle on
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("about-\(UUID().uuidString).png")
        defer { try? FileManager.default.removeItem(at: file) }
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let drawn = UIGraphicsImageRenderer(size: CGSize(width: 400, height: 100), format: format).pngData { context in
            UIColor.red.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 200, height: 100))
            UIColor.blue.setFill()
            context.fill(CGRect(x: 200, y: 0, width: 200, height: 100))
        }
        try drawn.write(to: file)
        for (x, blue) in [(0.0, false), (1.0, true)] {
            let picture = try #require(await PhotoShelf.draw(file, focus: CGPoint(x: x, y: 0.5), size: CGSize(width: 50, height: 50), scale: 2))
            #expect(picture.size == CGSize(width: 50, height: 50) && picture.scale == 2)
            let image = try #require(picture.cgImage), bytes = try #require(image.dataProvider?.data as Data?)
            let middle = 50 * image.bytesPerRow + 50 * 4            // blue, green, red
            #expect((bytes[middle] > 200) == blue && (bytes[middle + 2] > 200) == !blue)
        }
        #expect(await PhotoShelf.draw(file.appendingPathExtension("none"), focus: .zero, size: CGSize(width: 50, height: 50), scale: 2) == nil)
    }

    // MARK: months

    @Test(arguments: [
        ([], []), ([4], [[4, 4]]), ([7, 8], [[7, 8]]), ([10, 11, 12, 1], [[10, 1]]), ([1, 12], [[12, 1]]), ([9, 1, 3, 2], [[1, 3], [9, 9]]),
        ([1, 2, 5, 11, 12], [[5, 5], [11, 2]]), (Array(1...12), [[1, 12]]), (Array(2...12), [[2, 12]]), ([0, 13, 6, 6], [[6, 6]]),
    ] as [([Int], [[Int]])])
    func stretches(_ months: [Int], _ runs: [[Int]]) {
        #expect(Months.runs(months).map { [$0.from, $0.to] } == runs)
    }

    /// In English as the app says it.
    @Test(arguments: [([10, 11, 12, 1], "October to January"), ([7, 8], "July and August"), ([12, 1], "December and January"), ([4], "April"),
                      ([6, 9], "June and September"), ([5, 6, 7, 9], "May to July and September"), ([1, 4, 7], "January, April and July"),
                      ([4, 10, 11, 12, 1], "April and October to January"), (Array(1...12), "All year"), (Array(2...12), "February to December"), ([], "")] as [([Int], String)])
    func inEnglish(_ months: [Int], _ words: String) {
        #expect(Months.words(months) == words)
    }

    /// In every other language with the app's own patterns: the months by their names in it, a capital first,
    /// and nothing of the pattern left over.
    @Test(arguments: [("tr", "Ekim ile Ocak arası", "Temmuz ve Ağustos", "Tüm yıl"), ("nl", "Oktober t/m januari", "Juli en augustus", "Het hele jaar"),
                      ("de", "Oktober bis Januar", "Juli und August", "Das ganze Jahr"), ("fr", "Octobre à janvier", "Juillet et août", "Toute l'année"),
                      ("es", "De octubre a enero", "Julio y agosto", "Todo el año"), ("pt", "De outubro a janeiro", "Julho e agosto", "Todo o ano"),
                      ("ar", "من أكتوبر إلى يناير", "يوليو وأغسطس", "طوال العام")])
    func inTheOtherLanguages(_ code: String, _ winter: String, _ summer: String, _ year: String) throws {
        let file = try #require(Bundle.main.url(forResource: code, withExtension: "json"))
        let table = try JSONDecoder().decode([String: String].self, from: Data(contentsOf: file))
        let pattern = try #require(table["months|%@ to %@"]), all = try #require(table["All year"])
        func words(_ months: [Int]) -> String {
            Months.words(months, locale: Locale(identifier: code), all: all) { Lang.fill(pattern, [$0, $1]) }
        }
        #expect(words([10, 11, 12, 1]) == winter)
        #expect(words([7, 8]) == summer)
        #expect(words(Array(1...12)) == year)
    }

    /// The same names as on the page (`nameOf` in `docs/index.html`).
    @Test(arguments: [("Praia do Sul (Ericeira)", "ericeira-praia-do-sul", "Ericeira", "Praia do Sul", ["Ericeira"], "Praia do Sul"),
                      ("Peniche (Supertubos)", "supertubos", "Peniche", "Supertubos", ["Peniche"], "Supertubos"),
                      ("Casablanca (Aïn Diab)", "ain-diab", "Casablanca coast", "Aïn Diab", ["Casablanca", "Casablanca coast"], "Aïn Diab"),
                      ("San Sebastián (Zurriola)", "zurriola", "Basque Country", "Zurriola", ["San Sebastián", "Basque Country"], "Zurriola"),
                      ("Imsouane (La Baie)", "imsouane-bay", "Imsouane", "Imsouane", ["La Baie"], "Imsouane (La Baie)"),
                      ("Texel (Paal 9)", "texel-paal-9", "Wadden Islands", "Texel", ["Paal 9", "Wadden Islands"], "Texel (Paal 9)"),
                      ("Scheveningen", "scheveningen", "Zuid-Holland", "Scheveningen", ["Zuid-Holland"], "Scheveningen"),
                      ("Peniche", "peniche", "", "Peniche", [], "Peniche")])
    func names(_ name: String, _ id: String, _ region: String, _ large: String, _ under: [String], _ full: String) {
        let said = PlaceName(name, id: id, region: region)
        #expect(said.large == large && said.under == under && said.full == full)
    }

    @Test func onlyASummerCrowdIsOnTheBeach() {
        #expect(AboutEntry(busy: [7, 8]).crowdIsOnTheBeach && AboutEntry(busy: [6, 7, 8, 9]).crowdIsOnTheBeach)
        #expect(!AboutEntry(busy: [1, 2, 12]).crowdIsOnTheBeach && !AboutEntry(busy: [5, 6]).crowdIsOnTheBeach && !AboutEntry().crowdIsOnTheBeach)
    }

    /// Facts that come while the reader is further down the page wait until the card is under what is seen again.
    @MainActor
    @Test func lateFactsDoNotMoveWhatIsRead() throws {
        let facts = try JSONDecoder().decode(AboutFacts.self, from: Data(#"{"facts":{"en":[["One.","More."]]}}"#.utf8))
        let words = AboutWords()
        words.card(at: 900)
        words.seen(1_300...1_900)
        words.came(facts)
        #expect(words.facts == nil)
        words.seen(950...1_550)
        #expect(words.facts == nil)
        words.seen(850...1_450)
        #expect(words.facts == facts)

        let early = AboutWords()        // they came before the page was laid out
        early.came(facts)
        #expect(early.facts == facts)
    }

    /// The bar and the strip of days against the page: the strip in the bar takes over as the one in the page
    /// gets there, the large name is gone before the small one comes, and pulled down everything goes along.
    @MainActor
    @Test func thePartsGoWithThePage() {
        let pose = BannerPose(), room = PlaceBanner.room
        #expect(pose.name == 1 && pose.title == 0 && !pose.pinned)
        pose.follow(-40)
        #expect(pose.photo == 1 && pose.name == 1 && !pose.pinned)
        for y in stride(from: CGFloat(0), through: 600, by: 1) {
            pose.follow(y)
            #expect(pose.pinned == (y >= room))
            #expect(pose.name == 0 || pose.title == 0, "both names at \(y)")
        }
        #expect(pose.photo == 0 && pose.title == 1 && pose.pinned)
        pose.follow(0)
        #expect(pose.name == 1 && pose.title == 0 && !pose.pinned)
    }

    /// With the words up the banner is higher by what they need, and everything waits for its longer way; the
    /// name in the bar is told to be light as long as the dark photograph is behind it.
    @MainActor
    @Test func openTheBannerIsLonger() {
        let pose = BannerPose()
        pose.needs = 300
        #expect(pose.extra == 0 && !pose.open)
        pose.toggle()
        #expect(pose.open && pose.extra == 300 && pose.wanted && pose.name == 1 && pose.title == 0 && !pose.soft)
        let room = PlaceBanner.room + 300
        for y in stride(from: CGFloat(0), through: 700, by: 1) {
            pose.follow(y)
            #expect(pose.pinned == (y >= room))
            #expect(pose.name == 0 || pose.title == 0, "both names at \(y)")
            #expect(!pose.onDark || pose.photo > 0.5)
            #expect(pose.onDark || pose.shade == 0)
        }
        pose.follow(200)
        #expect(pose.onDark && pose.title == 1 && pose.soft && pose.photo == 1)
        #expect(pose.shade == 1, "the light name in the bar needs the dark under it")
        pose.follow(0)
        pose.needs = 340        // facts that came later
        #expect(pose.extra == 340)
        pose.toggle()
        #expect(!pose.open && pose.extra == 0 && pose.name == 1 && !pose.onDark && !pose.soft && pose.shade == 0)
    }

    // MARK: a scene of its own on the day card

    /// The index names a scene for a few places; a file from before them, and one whose scene is of a kind this
    /// app does not know, read as places without one and keep the rest.
    @Test func aSceneOfItsOwnReads() throws {
        let all = try read("""
        window.ABOUT={"pier":{"busy":[7,8],"scene":{"w":390,"h":190,"line":139,"at":"right","room":56}},
        "crag":{"scene":{"w":390,"h":190,"line":166,"at":"left","room":56,"later":true}},
        "bare":{"scene":{"w":300,"h":100,"line":80}},
        "old":{"busy":[7,8],"hook":"A pier."},
        "odd":{"busy":[1],"scene":"later"},
        "sizeless":{"busy":[1],"scene":{"w":0,"h":190,"line":139,"at":"right","room":56}},
        "lineless":{"hook":"x","scene":{"w":390,"h":190,"at":"right","room":56}},
        "wild":{"scene":{"w":390,"h":190,"line":139,"at":"above","room":-4}}};
        """)
        #expect(all["pier"]?.scene == AboutScene(width: 390, height: 190, line: 139, edge: .right, room: 56))
        #expect(all["pier"]?.busy == [7, 8])
        #expect(all["crag"]?.scene == AboutScene(width: 390, height: 190, line: 166, edge: .left, room: 56))
        #expect(all["bare"]?.scene == AboutScene(width: 300, height: 100, line: 80, edge: .right, room: 0))
        #expect(all["old"] != nil && all["old"]?.scene == nil && all["old"]?.hasFacts == true)
        #expect(all["odd"]?.scene == nil && all["odd"]?.busy == [1])
        #expect(all["sizeless"]?.scene == nil && all["sizeless"]?.busy == [1])
        #expect(all["lineless"]?.scene == nil && all["lineless"]?.hasFacts == true)
        #expect(all["wild"]?.scene == AboutScene(width: 390, height: 190, line: 139, edge: .right, room: 0))
        #expect(try read()["pier"]?.scene == nil)         // the index as it was before there were scenes
    }

    /// The sums of the page's `layEgg`: on its 350-pixel card the drawing is 350 by 170.5 and the card 50 taller.
    @Test func aSceneLiesInTheCardAsOnThePage() {
        let scene = AboutScene(width: 390, height: 190, line: 139, edge: .right, room: 56)
        let page = scene.box(on: 350, line: 26.3)
        #expect(abs(page.width - 350) < 0.05 && abs(page.height - 170.5) < 0.05)
        #expect(abs(page.lift - (26.3 - 51 * 350 / 390)) < 0.001)
        #expect(scene.room(on: 350) == 50 && scene.room(on: 390) == 56 && scene.room(on: 370) == 53)
        // never under seven tenths of its size or over twelve
        #expect(scene.scale(on: 200) == 0.7 && scene.scale(on: 1_200) == 1.2 && scene.room(on: 1_200) == 67)
        // its line lies on the card's: the foot of the drawing is as far under it as the drawing has below its line
        let phone = scene.box(on: 370, line: 40.6)
        #expect(abs(phone.lift + (190 - 139) * phone.height / 190 - 40.6) < 0.001)
    }

    /// Only a drawing is taken for one, and the page it is shown in lets nothing in or out.
    @Test func aSceneFileIsADrawing() {
        let drawing = #"<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 390 190"><style>.e-a{animation:e-a 1s infinite}@media (prefers-reduced-motion:reduce){.e-a{animation:none}}</style><rect class="e-a"/></svg>"#
        #expect(SceneFile.reads(Data(drawing.utf8)) && SceneFile.reads(Data(("\n " + drawing + "\n").utf8)))
        #expect(!SceneFile.reads(Data("<!doctype html><html><body>404</body></html>".utf8)))
        #expect(!SceneFile.reads(Data("<html><svg></svg></html>".utf8)) && !SceneFile.reads(Data()) && !SceneFile.reads(Data("<svg>".utf8)))
        #expect(!SceneFile.reads(Data((drawing + String(repeating: " ", count: 600_000)).utf8)))
        let page = SceneFile.page(drawing, still: false)
        #expect(page.contains(drawing) && page.contains("default-src 'none'") && !page.contains("<script"))
        let still = SceneFile.page(drawing, still: true)
        #expect(still.contains("@media all{.e-a{animation:none}}") && !still.contains("prefers-reduced-motion"))
    }
}
