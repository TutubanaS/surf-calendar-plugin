import Foundation
import Observation

/// Whether the phone asks for less: its Low Power Mode is on, or it has become hot.
///
/// What only decorates goes slower or rests then: the sea on the day card and the streaks on the map are drawn
/// thirty times a second instead of sixty, the drawing behind the waves and the paper waves under a photograph
/// stand still where they are, and the live camera waits to be asked. What the reader moves by hand and what says
/// something never changes. In every other state the app looks as it was drawn.
@MainActor
@Observable
final class Power {
    static let shared = Power()

    private(set) var sparing = false

    /// The longest a picture that moves by itself may stand on the screen before the next one.
    var frame: Double { sparing ? 1.0 / 30 : 1.0 / 60 }

    @ObservationIgnored private var watches: [NSObjectProtocol] = []

    private init() {
        look()
        for change in [Notification.Name.NSProcessInfoPowerStateDidChange, ProcessInfo.thermalStateDidChangeNotification] {
            // (the system tells of both on a queue of its own)
            watches.append(NotificationCenter.default.addObserver(forName: change, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.look() }
            })
        }
    }

    private func look() {
        var now = Self.spares(lowPower: ProcessInfo.processInfo.isLowPowerModeEnabled, heat: ProcessInfo.processInfo.thermalState)
        #if DEBUG || TRACE
        if UserDefaults.standard.string(forKey: "power") == "low" { now = true }        // `-power low`: a simulator has neither
        #endif
        guard now != sparing else { return }
        sparing = now
        Trace.log("power sparing=\(now)")
    }

    /// A phone that is only warm (`fair`) still has all it needs; from `serious` on the system itself holds back.
    nonisolated static func spares(lowPower: Bool, heat: ProcessInfo.ThermalState) -> Bool {
        lowPower || heat == .serious || heat == .critical
    }
}
