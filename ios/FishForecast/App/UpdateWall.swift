import SwiftUI

/// What the repository tells the copies of the app that read it: `docs/app.json`, edited by hand.
///
///     { "minimum": "1.1", "message": "…", "url": "https://…",
///       "notes": [ { "place": "kartalkaya", "kind": "memory", "title": "…", "text": "…" } ] }
///
/// A copy older than `minimum` is asked to update and shows nothing else until it has: raising that number
/// on GitHub is how everyone is moved on to a new version. `message` and `url` are optional: a line to
/// show, and where the new version is to be had. `notes` are words for the readers, shown by the app as soon
/// as it has read the file again (within a quarter of an hour): no new version of the app is needed.
struct AppRequirement: Decodable, Sendable, Equatable {
    var minimum: String?
    var message: String?
    var url: String?
    var notes: [PlaceNote]?

    /// Whether a version of the app is older than the minimum: compared number by number, so 1.10 is newer than 1.9.
    func outdates(_ version: String) -> Bool {
        guard let minimum, !minimum.isEmpty else { return false }
        func parts(_ text: String) -> [Int] { text.split(separator: ".").map { Int($0.filter(\.isNumber)) ?? 0 } }
        let mine = parts(version), wanted = parts(minimum)
        for index in 0..<max(mine.count, wanted.count) {
            let a = index < mine.count ? mine[index] : 0, b = index < wanted.count ? wanted[index] : 0
            if a != b { return a < b }
        }
        return false
    }

    /// The version of this copy of the app.
    static var installed: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"
    }
}

/// A few words from the people behind the forecast, written into `docs/app.json`.
///
/// `place` is the id of a spot or a resort, and the note is then shown on that place's screen, under the day
/// card; without it the note is shown on both home screens. `kind` is "memory" for words of remembrance
/// (drawn quietly, without a symbol) and anything else, or nothing, for a notice. `link` is an address to
/// read more at. `from` and `until` are days (2026-01-21) between which it is shown; either may be left out.
struct PlaceNote: Decodable, Sendable, Equatable, Identifiable {
    var place: String?
    var kind: String?
    var title: String?
    var text: String?
    var link: String?
    var from: String?
    var until: String?

    var id: String { "\(place ?? "")|\(title ?? "")|\(text ?? "")" }
    var isMemory: Bool { kind == "memory" }

    /// Whether there is anything to show, on this day.
    func shows(on date: Date) -> Bool {
        guard !(title ?? "").isEmpty || !(text ?? "").isEmpty else { return false }
        let day = String(ISO8601DateFormatter().string(from: date).prefix(10))
        if let from, !from.isEmpty, day < from { return false }
        if let until, !until.isEmpty, day > until { return false }
        return true
    }
}

/// A note, as a card.
struct NoteCard: View {
    let note: PlaceNote
    @Environment(\.palette) private var palette

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            if note.isMemory {
                // words of remembrance: a quiet line beside them, no picture
                RoundedRectangle(cornerRadius: 1.5).fill(palette.ink.opacity(0.55)).frame(width: 3)
            } else {
                Image(systemName: "info.circle.fill")
                    .font(.title3)
                    .foregroundStyle(palette.tint)
                    .accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: 4) {
                if let title = note.title, !title.isEmpty {
                    Text(title)
                        .font(.headline)
                        .foregroundStyle(palette.ink)
                }
                if let text = note.text, !text.isEmpty {
                    Text(text)
                        .font(.subheadline)
                        .foregroundStyle(note.isMemory ? palette.ink.opacity(0.8) : palette.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if let link = note.link.flatMap({ $0.isEmpty ? nil : URL(string: $0) }) {
                    Link(tr("Read more"), destination: link)
                        .font(.subheadline.weight(.semibold))
                        .padding(.top, 2)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(palette.surface, in: .rect(cornerRadius: 22, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}

/// The whole screen, when this copy of the app is older than the repository allows.
struct UpdateWall: View {
    let requirement: AppRequirement
    @Environment(\.openURL) private var openURL

    var body: some View {
        let palette = Palette.surf
        let mine = AppRequirement.installed, wanted = requirement.minimum ?? ""
        VStack(spacing: 18) {
            Spacer()
            FishShape()
                .fill(Color(hex: 0xFF8E37))
                .overlay { FishShape.eye.fill(palette.ground) }
                .frame(width: 84, height: 84)
            Text(tr("A new Fish Forecast is ready"))
                .font(.display(.title2))
                .foregroundStyle(palette.ink)
                .multilineTextAlignment(.center)
            Text(requirement.message.flatMap { $0.isEmpty ? nil : $0 }
                 ?? tr("This is version \(mine). The forecast now needs version \(wanted) or newer: update, and you are back in a moment."))
                .font(.body)
                .foregroundStyle(palette.muted)
                .multilineTextAlignment(.center)
            if let link = requirement.url.flatMap({ $0.isEmpty ? nil : URL(string: $0) }) {
                Button {
                    openURL(link)
                } label: {
                    Text(tr("Get the update"))
                        .font(.headline)
                        .foregroundStyle(palette.ink)
                        .padding(.horizontal, 28)
                        .frame(height: 54)
                        .glassEffect(.regular.tint(palette.tint.opacity(0.28)).interactive(), in: .capsule)
                }
                .buttonStyle(.plain)
                .padding(.top, 6)
            }
            Spacer()
            Spacer()
        }
        .padding(.horizontal, 32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(palette.ground.ignoresSafeArea())
        .accessibilityAddTraits(.isModal)
    }
}
