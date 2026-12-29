import Foundation
import Testing
@testable import FishForecast

/// What the app does not do: ask for what it has, wake the phone for nothing, move what nobody sees.
@MainActor
@Suite("What the app leaves undone")
struct EnergyTests {
    /// Only Low Power Mode and real heat slow anything down.
    @Test func sparesWhenThePhoneAsks() {
        #expect(!Power.spares(lowPower: false, heat: .nominal) && !Power.spares(lowPower: false, heat: .fair))
        #expect(Power.spares(lowPower: false, heat: .serious) && Power.spares(lowPower: false, heat: .critical))
        #expect(Power.spares(lowPower: true, heat: .nominal))
    }

    /// The sea of the day card goes on from where it stood, however long it stood, and otherwise keeps time.
    @Test func theSeaDoesNotLeapAfterARest() {
        let clock = SceneClock(), frame = 1.0 / 60
        var now = 800_000_000.0, drawn = clock.time(at: now)
        #expect(drawn == now)               // before any rest it is the time itself
        func step(_ seconds: Double) -> Double {
            now += seconds
            let next = clock.time(at: now)
            defer { drawn = next }
            return next - drawn
        }
        for _ in 0..<120 { #expect(abs(step(frame) - frame) < 1e-6) }
        #expect(abs(step(12) - frame) < 1e-6)            // twelve seconds under a sheet are one picture on
        #expect(abs(step(0.05) - 0.05) < 1e-6)           // a frame or two lost is not a rest
        #expect(abs(step(3_600) - frame) < 1e-6)
        for _ in 0..<60 { #expect(abs(step(2 * frame) - 2 * frame) < 1e-6) }     // thirty a second run as fast as sixty
        // the card's second sheet may still ask for the moment before: that is no rest and moves nothing
        let before = clock.time(at: now - frame)
        #expect(before < drawn && drawn - before < 0.02)
        #expect(abs(step(frame) - frame) < 1e-6)
    }

    /// GitHub is asked when there may be something to have.
    @Test func asksWhenThereMayBeANewForecast() {
        let made = Date(timeIntervalSince1970: 1_798_502_400)
        func asks(_ minutesSinceMade: Double, last: Double?, failed: Bool = false, both: Bool = true) -> Bool {
            let now = made.addingTimeInterval(minutesSinceMade * 60)
            return ForecastStore.isTimeToAsk(last: last.map { now.addingTimeInterval(-$0 * 60) }, failed: failed, forecasts: [made, both ? made : nil], now: now)
        }
        #expect(asks(50, last: nil))                                    // never asked yet
        #expect(!asks(90, last: 20) && !asks(170, last: 59))            // the newest there is: once an hour
        #expect(asks(170, last: 61))
        #expect(!asks(185, last: 14) && asks(185, last: 16))            // three hours old: the next one may be out
        #expect(asks(90, last: 16, failed: true) && !asks(90, last: 14, failed: true))      // no connection the last time
        #expect(asks(90, last: 16, both: false))                        // one side is still missing
    }

    /// The system is asked to wake the app in the night before the morning note, and not during the day.
    @Test func wakesOnlyInTheNight() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "Europe/Amsterdam"))
        func at(_ day: Int, _ hour: Int, _ minute: Int = 0, month: Int = 1) -> Date {
            calendar.date(from: DateComponents(year: 2027, month: month, day: day, hour: hour, minute: minute))!
        }
        #expect(Morning.nextWake(after: at(5, 8), calendar: calendar) == at(6, 0))
        #expect(Morning.nextWake(after: at(5, 23, 59), calendar: calendar) == at(6, 0))
        #expect(Morning.nextWake(after: at(6, 0, 40), calendar: calendar) == at(6, 3))
        #expect(Morning.nextWake(after: at(6, 3, 10), calendar: calendar) == at(7, 0))
        // from any hour of a year, also when the clocks change, the next wake is in those hours and within a day
        var now = at(1, 0, 30)
        while now < at(31, 0, month: 12) {
            let wake = try #require(Morning.nextWake(after: now, calendar: calendar))
            #expect([0, 3].contains(calendar.component(.hour, from: wake)) && wake > now && wake.timeIntervalSince(now) <= 22 * 3_600)
            now = now.addingTimeInterval(5 * 3_600 + 1_200)
        }
    }

    /// The chip is handed the waves the canvas drew: the same height at every place across the card, at any time, on a
    /// calm day and a choppy one (`SceneDrawing.sea` is what a phone without the program still shows).
    @Test func theChipDrawsTheSameWaves() {
        let size = CGSize(width: 361, height: SceneDrawing.seaBand), unit = Double(SceneDrawing.seaBand) / 120
        for (waves, amp, chop) in [(6.0, 6.0, 0.0), (10, 24, 1), (4, 40, 0.6)] {
            var day = SceneValues()
            (day.waves, day.amp, day.chop) = (waves, amp, chop)
            for time in [0.0, 12.34, 3_599.5, 788_000_000.25] {
                let facts = WaveSheetView.facts(day, size: size, scale: 3, time: time)
                let clock = time.truncatingRemainder(dividingBy: 3_600), count = max(2, waves * 361 / 760)
                for (wave, base, high, phase, seconds) in [(0, 62.0, amp * 0.7, 1.3, 7.5), (1, 78, amp, 0, 4.5)] {
                    let roll = clock / seconds * 2 * .pi
                    for x in stride(from: 0.0, through: 361, by: 19) {
                        let t = x / 361 * 2 * .pi * count
                        let canvas = (base - high * (sin(t + roll + phase) + chop * (0.1 * sin(t * 4.3 + roll * 2 + phase * 3) + 0.06 * sin(t * 7.1 + roll * 3 + 1.7)))) * unit
                        let u = x * Double(facts.turns) * 2 * .pi / Double(facts.size.x)
                        let bumps = 0.1 * sin(u * 4.3 + Double(facts.bump[wave])) + 0.06 * sin(u * 7.1 + Double(facts.ripple[wave]))
                        let chip = Double(facts.level[wave]) - Double(facts.amp[wave]) * (sin(u + Double(facts.swell[wave])) + Double(facts.chop) * bumps)
                        #expect(abs(canvas - chip) < 0.01, "wave \(wave) at \(x), \(time) s")
                    }
                }
            }
        }
    }

    /// Snow and rain fall as the page has them: 70 flakes and 54 drops, near ones faster.
    @Test func whatFallsIsThePagesOwn() {
        #expect(FallView.snowflakes.count == 70 && FallView.raindrops.count == 54)
        #expect(FallView.snowflakes.allSatisfy { $0.period > 3.5 && $0.period <= 7 } && FallView.raindrops.allSatisfy { $0.period > 0.6 && $0.period <= 1.25 })
    }
}
