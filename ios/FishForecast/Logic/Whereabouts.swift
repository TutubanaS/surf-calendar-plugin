import Foundation

/// Where the phone is, as far as the app wants to know: enough to say how far a place is. It is kept in memory
/// while the app runs and nowhere else.
struct Whereabouts: Equatable, Sendable {
    let latitude: Double
    let longitude: Double

    /// Kilometres in a straight line; nil for a place without coordinates.
    func kilometres(to place: Place) -> Double? {
        guard let latitude = place.latitude, let longitude = place.longitude else { return nil }
        return kilometres(latitude, longitude)
    }

    func kilometres(_ toLatitude: Double, _ toLongitude: Double) -> Double {
        let rad = Double.pi / 180
        let a = sin((toLatitude - latitude) * rad / 2), b = sin((toLongitude - longitude) * rad / 2)
        let h = a * a + cos(latitude * rad) * cos(toLatitude * rad) * b * b
        return 2 * 6_371 * asin(min(1, h.squareRoot()))
    }

    /// "4 km", "1862 km" (a mark for the thousands reads as a decimal one in half of the languages), and "<1 km" at the beach itself.
    static func words(_ kilometres: Double) -> String {
        let whole = Num.int(kilometres)
        return whole < 1 ? "<1 km" : "\(whole) km"
    }

    /// Nearest first; places without coordinates last, names break ties.
    func nearestFirst(_ places: [Place]) -> [Place] {
        let away: [(place: Place, km: Double)] = places.map { ($0, kilometres(to: $0) ?? .infinity) }
        let sorted = away.sorted { a, b in
            if a.km != b.km { return a.km < b.km }
            return a.place.name.localizedCompare(b.place.name) == .orderedAscending
        }
        return sorted.map(\.place)
    }
}

/// What the lists are sorted by.
enum Order: String, CaseIterable, Sendable {
    case best, nearest
}

/// The ways to a place in the reader's map app. Google's link opens its app where that is installed, and its page
/// where it is not.
enum MapsLink {
    static func apple(_ place: Place) -> URL? {
        link("https://maps.apple.com/", place) { ["ll": $0, "q": place.name] }
    }

    static func google(_ place: Place) -> URL? {
        link("https://www.google.com/maps/search/", place) { ["api": "1", "query": $0] }
    }

    private static func link(_ base: String, _ place: Place, _ items: (String) -> [String: String]) -> URL? {
        guard let latitude = place.latitude, let longitude = place.longitude else { return nil }
        var parts = URLComponents(string: base)
        parts?.queryItems = items("\(latitude),\(longitude)").sorted { $0.key < $1.key }.map { URLQueryItem(name: $0.key, value: $0.value) }
        return parts?.url
    }
}
