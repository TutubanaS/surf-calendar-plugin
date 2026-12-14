import SwiftUI

/// "Does this match what you see?" at the bottom of a place. A yes is a thank-you; a no asks what is off
/// and opens a report on the project's GitHub page, filled in with the place, the hour and the numbers the
/// app showed, for the reader to send. Nothing leaves the phone unless they send it there.
struct FeedbackCard: View {
    let place: Place
    let data: Dataset
    let day: ForecastDay
    let hour: Int

    @Environment(\.palette) private var palette
    @Environment(\.openURL) private var openURL
    @State private var answer: Bool?
    @State private var asking = false

    private var reasons: [String] {
        place.world == .ski
            ? ["The snow", "The weather or the wind", "The score", "The camera", "Something else"]
            : ["The wave size", "The wind", "The score", "The camera", "Something else"]
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(answer == true ? "Good to know. Thanks." : answer == false ? "Thanks. The report opened in your browser: send it there."
                 : "Does this match what you see at \(place.name)?")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(palette.ink)
                .fixedSize(horizontal: false, vertical: true)
            if answer == nil {
                HStack(spacing: 10) {
                    Button {
                        answer = true
                    } label: {
                        Label("Looks right", systemImage: "checkmark")
                    }
                    Button {
                        asking = true
                    } label: {
                        Label("Something is off", systemImage: "xmark")
                    }
                }
                .font(.subheadline.weight(.semibold))
                .buttonStyle(.bordered)
                .buttonBorderShape(.capsule)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(palette.surface, in: .rect(cornerRadius: 26, style: .continuous))
        .confirmationDialog("What is off?", isPresented: $asking, titleVisibility: .visible) {
            ForEach(reasons, id: \.self) { reason in
                Button(reason) {
                    if let url = report(reason) { openURL(url) }
                    answer = false
                }
            }
        }
        .onChange(of: place.id) { answer = nil }
        .sensoryFeedback(.success, trigger: answer)
    }

    /// A new issue on the repository, with what the app showed written out.
    private func report(_ reason: String) -> URL? {
        let core = place.hours[hour], clock = place.clock
        var lines = [
            "What is off: \(reason.lowercased())",
            "",
            "Place: \(place.name) (`\(place.id)`), \(place.countryName)",
            "Hour: \(clock.dateLabel(core.time)) \(clock.hhmm(core.time)) local, score \(Num.short(core.score))/10",
        ]
        switch place.kind {
        case .surf(let info):
            let h = info.hours[hour]
            lines.append("Shown: \(Num.one(h.surf)) m at the beach, \(Num.one(h.height)) m at sea, \(Num.int(h.period)) s from \(Geo.compass(h.swellDir)); wind \(h.wind) kn \(Geo.compass(h.windDir)) (\(h.kind.word))"
                + (h.sea.map { "; water \(Num.int($0)) °C" } ?? ""))
        case .ski(let info):
            let h = info.hours[hour]
            lines.append("Shown: \(h.fresh) cm new in 24 h, \(h.depth.map { "\($0) cm" } ?? "no depth") on the ground, \(Num.minus(h.temp)) °C, wind \(h.wind) km/h, gusts \(h.gust)")
        }
        if let camera = place.webcam ?? place.cam { lines.append("Camera: \(camera.absoluteString)") }
        lines += ["Forecast of: \(Overview.stamp(data.generated))", "", "What I saw instead:", ""]
        var parts = URLComponents(string: "https://github.com/\(ForecastSource.owner)/\(ForecastSource.repository)/issues/new")
        parts?.queryItems = [URLQueryItem(name: "title", value: "\(place.name): \(reason.lowercased()) looks off"),
                             URLQueryItem(name: "body", value: lines.joined(separator: "\n"))]
        return parts?.url
    }
}
