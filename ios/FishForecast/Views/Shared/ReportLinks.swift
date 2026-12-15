import SwiftUI

/// Something a reader wants to tell the makers: a title and a text already written out for them, to finish
/// and send where they like. On GitHub it becomes an issue, for anyone to read and answer; by mail it goes
/// to the maintainer alone. Nothing leaves the phone unless they send it.
struct Report: Equatable {
    let title: String
    let body: String
    /// GitHub labels for the issue.
    var labels: String?

    var github: URL? {
        var parts = URLComponents(string: "https://github.com/\(ForecastSource.owner)/\(ForecastSource.repository)/issues/new")
        parts?.queryItems = [URLQueryItem(name: "title", value: title), URLQueryItem(name: "body", value: body)]
            + (labels.map { [URLQueryItem(name: "labels", value: $0)] } ?? [])
        return parts?.url
    }

    /// The same as a letter. Mail reads Markdown as plain text: the stars and backticks are taken out.
    var mail: URL? {
        var parts = URLComponents()
        parts.scheme = "mailto"
        parts.path = ForecastSource.mail
        let plain = body.replacingOccurrences(of: "**", with: "").replacingOccurrences(of: "`", with: "")
        parts.queryItems = [URLQueryItem(name: "subject", value: "Fish Forecast: \(title)"), URLQueryItem(name: "body", value: plain)]
        return parts.url
    }
}

/// The two ways to send a report, side by side: GitHub and mail.
struct ReportLinks: View {
    let report: Report
    /// Called when one of the two was opened.
    var sent: (() -> Void)?
    @Environment(\.palette) private var palette
    @Environment(\.openURL) private var openURL

    var body: some View {
        HStack(spacing: 10) {
            way("GitHub", symbol: "chevron.left.forwardslash.chevron.right", report.github)
            way(tr("Mail"), symbol: "envelope", report.mail)
        }
    }

    @ViewBuilder
    private func way(_ name: String, symbol: String, _ url: URL?) -> some View {
        if let url {
            Button {
                openURL(url)
                sent?()
            } label: {
                Label(name, systemImage: symbol)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                    .foregroundStyle(palette.ink)
                    .frame(maxWidth: .infinity)
                    .frame(height: 46)
                    .glassEffect(.regular.tint(palette.tint.opacity(0.22)).interactive(), in: .capsule)
            }
            .buttonStyle(.plain)
        }
    }
}
