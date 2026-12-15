import SwiftUI

/// One of the explanations behind an info button, as a sheet.
struct GuideSheet: View {
    let guide: Guide
    /// Starts the tour of the app again, where the card is the one about the whole app.
    var tour: (() -> Void)?
    @Environment(\.palette) private var palette
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(guide.title)
                            .font(.display(.title2))
                            .foregroundStyle(palette.ink)
                        Text(guide.tag)
                            .font(.body)
                            .foregroundStyle(palette.muted)
                    }
                    if let tour {
                        Button(action: tour) {
                            HStack(spacing: 12) {
                                Image(systemName: "play.circle.fill")
                                    .font(.title2)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(tr("Take me through it")).font(.headline)
                                    Text(tr("The tour from the first day: what the app does, and your choices"))
                                        .font(.footnote)
                                        .foregroundStyle(palette.muted)
                                        .multilineTextAlignment(.leading)
                                }
                                Spacer(minLength: 8)
                                Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(palette.muted)
                            }
                            .foregroundStyle(palette.ink)
                            .padding(14)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .glassEffect(.regular.tint(palette.tint.opacity(0.22)).interactive(), in: .rect(cornerRadius: 20, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }
                    if !guide.steps.isEmpty {
                        VStack(alignment: .leading, spacing: 14) {
                            ForEach(Array(guide.steps.enumerated()), id: \.offset) { index, step in
                                HStack(alignment: .firstTextBaseline, spacing: 12) {
                                    Text(verbatim: "\(index + 1)")
                                        .font(.figure(.title3))
                                        .foregroundStyle(palette.tint)
                                        .frame(minWidth: 16, alignment: .leading)
                                    Text("\(Text(verbatim: step.0).fontWeight(.semibold)) \(Text(verbatim: step.1).foregroundStyle(palette.muted))")
                                        .foregroundStyle(palette.ink)
                                }
                            }
                        }
                    }
                    if !guide.read.isEmpty { list(tr("How to read it"), guide.read) }
                    if !guide.tips.isEmpty { list(tr("How to use it"), guide.tips) }
                    VStack(alignment: .leading, spacing: 4) {
                        Label(tr("Watch out"), systemImage: "exclamationmark.triangle.fill")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(palette.fire)
                        Text(guide.watch)
                            .font(.subheadline)
                            .foregroundStyle(palette.ink)
                    }
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(palette.fire.opacity(0.1), in: .rect(cornerRadius: 14, style: .continuous))
                }
                .padding(.horizontal, 22)
                .padding(.top, 8)
                .padding(.bottom, 32)
            }
            .scrollBounceBehavior(.basedOnSize)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(tr("Done")) { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }

    private func list(_ title: String, _ items: [String]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(.headline)
                .foregroundStyle(palette.ink)
            ForEach(items, id: \.self) { item in
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Circle()
                        .fill(palette.muted)
                        .frame(width: 5, height: 5)
                        .alignmentGuide(.firstTextBaseline) { $0[.bottom] + 4 }
                    Text(item)
                        .font(.subheadline)
                        .foregroundStyle(palette.ink)
                }
            }
        }
    }
}

/// The small "i" that opens a guide.
struct InfoButton: View {
    let key: Guide.Key
    let about: String
    let action: (Guide.Key) -> Void
    @Environment(\.palette) private var palette

    var body: some View {
        Button {
            action(key)
        } label: {
            Image(systemName: "info.circle")
                .font(.body)
                .foregroundStyle(palette.muted)
                .frame(width: 44, height: 44)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(tr("How to read \(about)"))
    }
}
