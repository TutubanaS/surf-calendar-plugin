import Foundation

/// Works out the wave map away from the screen and keeps what it has worked out: the sea around the last few
/// spots, and for each the swells that were asked for. A day has a handful of swells (the direction counts to
/// 5 degrees, the period to a second), so a finger running over the hours of a chart meets the same ones
/// again and again, and none is solved twice.
actor SeaEngine {
    private let service: ForecastService
    /// The sea of a spot; nil inside for a spot that has none.
    private var fields: [String: SeaField?] = [:]
    private var fieldOrder: [String] = []

    private struct Name: Hashable {
        let spot: String
        let swell: SeaSwell
    }
    private var solutions: [Name: SeaSolution] = [:]
    private var order: [Name] = []

    init(service: ForecastService) {
        self.service = service
    }

    /// The sea around a spot, from its file: fetched when the spot's map is first needed, afterwards from the
    /// copy on the phone. Nothing for a spot without a wave map.
    func field(_ id: String, latitude: Double) async -> SeaField? {
        if let known = fields[id] { return known }
        var field: SeaField?
        if let data = await service.sea(id), let file = try? JSONDecoder().decode(SeaFile.self, from: data) {
            field = Trace.time("sea field \(id)") { SeaField(file, latitude: latitude) }
        }
        if fields[id] == nil {
            // not kept when nothing came and that may be the connection: asked again the next time
            guard field != nil else { return nil }
            fields[id] = .some(field)
            fieldOrder.append(id)
            if fieldOrder.count > 3 {
                let old = fieldOrder.removeFirst()
                fields[old] = nil
                solutions = solutions.filter { $0.key.spot != old }
                order.removeAll { $0.spot == old }
            }
        }
        return field
    }

    /// A swell that was solved before, if it still is kept.
    func solved(_ id: String, _ swell: SeaSwell) -> SeaSolution? {
        solutions[Name(spot: id, swell: swell)]
    }

    /// A swell over a spot's sea. Nothing when the task that asked was cancelled on the way.
    func solution(_ id: String, _ field: SeaField, _ swell: SeaSwell) -> SeaSolution? {
        let name = Name(spot: id, swell: swell)
        if let have = solutions[name] { return have }
        guard let solution = Trace.time("sea solve \(id) dir=\(swell.direction) per=\(swell.period)", { SeaSolution.solve(field, swell) { Task.isCancelled } }) else { return nil }
        solutions[name] = solution
        order.append(name)
        if order.count > 12 { solutions[order.removeFirst()] = nil }
        return solution
    }

    /// The rays of a swell for a part of the map: the paths its streaks travel. They run beside the engine, not
    /// in it: rays are asked for while a finger moves or pinches the map, and must not wait for a sea that is
    /// being solved. `keeping` are the rays the map has, to be followed on where they still serve.
    @concurrent
    nonisolated func rays(_ field: SeaField, _ solution: SeaSolution, frame: SeaFrame, high: Double, keeping: SeaRays?) async -> SeaRays {
        Trace.time("sea rays\(keeping == nil ? "" : " kept")") { SeaRays.trace(field, solution, frame: frame, high: high, keeping: keeping) }
    }
}
