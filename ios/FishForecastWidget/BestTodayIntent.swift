import AppIntents
import WidgetKit

/// The side of the app a widget is about.
enum WidgetSide: String, AppEnum {
    case surf, ski

    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Sport"
    static let caseDisplayRepresentations: [WidgetSide: DisplayRepresentation] = [.surf: "Surf", .ski: "Ski"]
}

/// A spot or a resort of `today.json`, to choose in the widget's settings.
struct PlaceEntity: AppEntity {
    let id: String
    let name: String
    let country: String

    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Place"
    static let defaultQuery = PlaceQuery()

    var displayRepresentation: DisplayRepresentation {
        let land = Locale.current.localizedString(forRegionCode: country) ?? country
        return land.isEmpty ? DisplayRepresentation(title: "\(name)") : DisplayRepresentation(title: "\(name)", subtitle: "\(land)")
    }

    init(id: String, name: String, country: String) {
        self.id = id
        self.name = name
        self.country = country
    }

    init(_ place: TodayPlace) {
        self.init(id: place.id, name: place.name, country: place.country)
    }
}

/// The places of the chosen side, by name.
struct PlaceQuery: EntityStringQuery {
    @IntentParameterDependency<BestTodayIntent>(\.$side) var intent

    private func side() async -> [PlaceEntity] {
        let world = (intent?.side ?? .surf).rawValue
        guard let file = await TodayStore.recent() else { return [] }
        return file.places.filter { $0.world == world }.map(PlaceEntity.init)
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    /// The chosen places as they were stored. A place of the other side stays chosen, it only is not shown;
    /// without a file to look the names up in, the ids stand in for them.
    func entities(for identifiers: [String]) async throws -> [PlaceEntity] {
        guard let file = await TodayStore.recent() else { return identifiers.map { PlaceEntity(id: $0, name: $0, country: "") } }
        return identifiers.compactMap { id in file.places.first { $0.id == id }.map(PlaceEntity.init) }
    }

    func suggestedEntities() async throws -> [PlaceEntity] { await side() }

    func entities(matching string: String) async throws -> [PlaceEntity] {
        await side().filter { $0.name.range(of: string, options: [.caseInsensitive, .diacriticInsensitive]) != nil }
    }
}

struct BestTodayIntent: WidgetConfigurationIntent {
    static let title: LocalizedStringResource = "Best today"
    static let description = IntentDescription("Which of your places is best today, and when.")

    @Parameter(title: "Sport", default: .surf)
    var side: WidgetSide

    /// Without any, the widget is about the forecast's own places of that side.
    @Parameter(title: "Places")
    var places: [PlaceEntity]?
}
