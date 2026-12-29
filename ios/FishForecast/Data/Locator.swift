import CoreLocation

/// Where the phone is: for how far each place is, for the lists that are sorted by it, and for the headline about
/// the nearest place. The system's question comes when the reader first asks for one of these. The position is
/// not stored and goes nowhere.
@MainActor
final class Locator: NSObject, CLLocationManagerDelegate {
    private let manager = CLLocationManager()
    private var waiting: [CheckedContinuation<CLLocation?, Never>] = []

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyKilometer
    }

    /// The reader has said yes before: asking again puts up no question.
    var allowed: Bool { manager.authorizationStatus == .authorizedWhenInUse || manager.authorizationStatus == .authorizedAlways }
    /// The reader has said no, or may not say yes: only the phone's settings can change that.
    var refused: Bool { manager.authorizationStatus == .denied || manager.authorizationStatus == .restricted }
    /// The last position the phone itself remembers: there at once, and good enough until a fresh one comes.
    var last: CLLocation? { allowed ? manager.location : nil }

    /// How long a position is good for: what it is used for is counted in whole kilometres.
    static let fresh: TimeInterval = 5 * 60

    /// The position, or nil when the reader says no or it cannot be had. One the phone has known for less than
    /// five minutes will do: it is not made to look again each time the app comes back.
    func once() async -> CLLocation? {
        if manager.authorizationStatus == .denied || manager.authorizationStatus == .restricted { return nil }
        if let last, abs(last.timestamp.timeIntervalSinceNow) < Self.fresh { return last }
        return await withCheckedContinuation { waiter in
            waiting.append(waiter)
            if manager.authorizationStatus == .notDetermined {
                manager.requestWhenInUseAuthorization()
            } else if waiting.count == 1 {        // (the phone is looking already for whoever asked before)
                manager.requestLocation()
            }
        }
    }

    private func answer(_ place: CLLocation?) {
        let all = waiting
        waiting = []
        for waiter in all { waiter.resume(returning: place) }
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        Task { @MainActor in
            guard !self.waiting.isEmpty else { return }
            switch status {
            case .authorizedWhenInUse, .authorizedAlways: self.manager.requestLocation()
            case .denied, .restricted: self.answer(nil)
            default: break
            }
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        let last = locations.last
        Task { @MainActor in self.answer(last) }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        Task { @MainActor in self.answer(nil) }
    }
}
