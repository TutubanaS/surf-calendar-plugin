import SwiftUI

/// How an hour came by its score, played out: each thing the score looks at comes in turn, its bar grows to
/// the right when it adds and to the left when it takes away, and the sum counts along underneath. A ceiling
/// comes down on the sum where a rule stops the score, and says where it stops.
struct ScoreStoryView: View {
    let story: ScoreStory
    let place: Place
    let when: String
    let minScore: Double

    @Environment(\.palette) private var palette
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// How many steps have come in.
    @State private var shown = 0
    @State private var run = 0

    /// The foot of the list.
    private static let end = "end"

    /// Points as they are in the tables: a quarter stays a quarter (0.75, not 0.8), so the steps on screen
    /// add up to the total beside them.
    private static func points(_ x: Double) -> String {
        let hundredths = Int((abs(x) * 100).rounded())
        return hundredths % 10 == 0 ? Num.short(abs(x)) : "\(hundredths / 100).\(hundredths % 100 < 10 ? "0" : "")\(hundredths % 100)"
    }

    /// The sum after the steps shown so far.
    private var sum: Double {
        var total = 0.0
        for step in story.steps.prefix(shown) {
            if let points = step.points { total += points }
            if let cap = step.cap { total = min(total, cap) }
        }
        return max(0, min(10, total))
    }

    var body: some View {
        NavigationStack {
            ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(tr("Why \(Num.short(story.score))?"))
                            .font(.display(.title2))
                            .foregroundStyle(palette.ink)
                        Text(tr("\(place.name), \(when). A score starts at nothing and every hour is judged on the same few things."))
                            .font(.subheadline)
                            .foregroundStyle(palette.muted)
                    }
                    VStack(spacing: 12) {
                        ForEach(Array(story.steps.enumerated()), id: \.element.id) { index, step in
                            if index < shown {
                                row(step)
                                    .transition(.move(edge: .bottom).combined(with: .opacity))
                            }
                        }
                    }
                    if shown >= story.steps.count {
                        if !story.agrees {
                            Text(tr("The forecast works with finer numbers than are shown here, and came to \(Num.short(story.score))."))
                                .font(.footnote)
                                .foregroundStyle(palette.muted)
                                .transition(.opacity)
                        }
                        Text(place.world == .ski ? tr("From \(Num.short(minScore)) an hour goes into the calendar. 8 and up is the best there is, and pink.") : tr("From \(Num.short(minScore)) an hour goes into the calendar. 8 and up is the best there is, and orange."))
                            .font(.footnote)
                            .foregroundStyle(palette.muted)
                            .transition(.opacity)
                        // The rules are open and anyone who knows the place can better them: the sum goes along
                        // into a GitHub issue, so whoever reads it sees exactly what was judged.
                        VStack(alignment: .leading, spacing: 10) {
                            Label(tr("Know this place better? Tell us what it was really like"), systemImage: "bubble.left.and.text.bubble.right")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(palette.ink)
                                .multilineTextAlignment(.leading)
                            ReportLinks(report: report)
                        }
                        .transition(.opacity)
                    }
                    Color.clear.frame(height: 1).id(Self.end)
                }
                .padding(.horizontal, 22)
                .padding(.top, 8)
                .padding(.bottom, 16)
            }
            .safeAreaInset(edge: .bottom) { total }
            // The list follows the step that has just come in. The last one is often the rule that decides the
            // score, and on a long sum it came in below the total, out of sight.
            .onChange(of: shown) { _, now in
                guard now > 0, story.steps.indices.contains(now - 1) else { return }
                let last = now >= story.steps.count
                withAnimation(.easeInOut(duration: 0.45)) {
                    if last { proxy.scrollTo(Self.end, anchor: .bottom) } else { proxy.scrollTo(story.steps[now - 1].id, anchor: .bottom) }
                }
            }
            }
            .background(palette.ground.ignoresSafeArea())
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(tr("Again"), systemImage: "arrow.counterclockwise") { run += 1 }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(tr("Done")) { dismiss() }
                }
            }
        }
        .tint(palette.tint)
        .task(id: run) {
            shown = reduceMotion ? story.steps.count : 0
            guard !reduceMotion else { return }
            for _ in story.steps {
                try? await Task.sleep(for: .milliseconds(650))
                if Task.isCancelled { return }
                withAnimation(.spring(duration: 0.5, bounce: 0.2)) { shown += 1 }
            }
        }
    }

    /// A new issue in the forecast's repository, with this hour and its sum already written in.
    private var report: Report {
        var lines = ["**\(place.name)** (`\(place.id)`), \(when). The app gave it **\(Num.short(story.score))**.", ""]
        for step in story.steps {
            let points = step.cap.map { "the score stops at \(Self.points($0))" } ?? (step.points.map { ($0 > 0 ? "+" : $0 < 0 ? "−" : "") + Self.points($0) } ?? "")
            lines.append("- \(step.name)\(step.value.isEmpty ? "" : " \(step.value)"): \(points)")
        }
        lines += ["", "What it was really like, and the score I would give it:", ""]
        return Report(title: "Score at \(place.name): \(Num.short(story.score)) feels off", body: lines.joined(separator: "\n"))
    }

    /// The total, counting along as the steps come in: one bar at the foot of the sheet, the words on the
    /// left and the number on the right, in orange when it is among the best.
    private var total: some View {
        let done = shown >= story.steps.count
        let value = done ? story.score : sum       // at the end the forecast's own score, to the tenth
        return HStack(alignment: .center, spacing: 12) {
            Text(tr("The total score"))
                .font(.headline)
                .foregroundStyle(palette.ink)
            Spacer(minLength: 8)
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(verbatim: Num.one(value))
                    .font(.figure(.largeTitle, weight: .score(value)))
                    .foregroundStyle(value >= 8 ? palette.band(.fire) : palette.ink)
                    .contentTransition(.numericText(value: value))
                Text(verbatim: "/10")
                    .font(.figure(.title3, weight: .semibold))
                    .foregroundStyle(palette.muted)
            }
        }
        .padding(.horizontal, 22)
        .frame(height: 68)
        .glassEffect(.regular.tint(palette.tint.opacity(0.18)), in: .capsule)
        .padding(.horizontal, 16)
        .padding(.top, 14)
        .padding(.bottom, 8)
        // the steps scroll away behind the ground's own colour, not through the bar
        .background {
            LinearGradient(stops: [.init(color: palette.ground.opacity(0), location: 0), .init(color: palette.ground, location: 0.22),
                                   .init(color: palette.ground, location: 1)], startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea(edges: .bottom)
        }
        .animation(.snappy(duration: 0.35), value: value)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(tr("The total score: \(Num.one(value)) out of 10"))
    }

    /// The line under a step. A ceiling also says what it did to the sum: the rule alone left the reader
    /// to work that out.
    private func words(_ step: ScoreStory.Step) -> String {
        guard let cap = step.cap else { return step.why }
        if let from = step.from {
            return tr("\(step.why) Whatever else is good, the score stops at \(Self.points(cap)): here it came down from \(Self.points(from)).")
        }
        return tr("\(step.why) Whatever else is good, the score stops at \(Self.points(cap)).")
    }

    private func row(_ step: ScoreStory.Step) -> some View {
        let points = step.points ?? 0
        let color = step.cap != nil ? Signal.bad : points > 0 ? Signal.good : points < 0 ? Signal.bad : Signal.fair
        return VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Text(step.name).font(.headline).foregroundStyle(palette.ink)
                Text(step.value).font(.subheadline).foregroundStyle(palette.muted)
                Spacer(minLength: 8)
                // a ceiling says in words what it does: "max 2" on its own read like a riddle
                Text(verbatim: step.cap.map { tr("stops at \(Self.points($0))") } ?? (points > 0 ? "+\(Self.points(points))" : points < 0 ? "−\(Self.points(points))" : "0"))
                    .font(.figure(.title3))
                    .foregroundStyle(color)
            }
            if step.cap == nil {
                // from the middle: to the right what it adds, to the left what it takes
                GeometryReader { box in
                    let half = box.size.width / 2, width = half * min(1, abs(points) / 4)
                    ZStack(alignment: .leading) {
                        Capsule().fill(palette.ink.opacity(0.08))
                        Rectangle().fill(palette.ink.opacity(0.25)).frame(width: 1).offset(x: half)
                        Capsule().fill(color)
                            .frame(width: max(points == 0 ? 6 : 0, width))
                            .offset(x: points >= 0 ? half : half - width)
                    }
                }
                .frame(height: 8)
            } else {
                Rectangle().fill(color).frame(height: 2)      // the ceiling
            }
            Text(verbatim: words(step)).font(.footnote).foregroundStyle(palette.muted).fixedSize(horizontal: false, vertical: true)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(palette.surface, in: .rect(cornerRadius: 18, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}
