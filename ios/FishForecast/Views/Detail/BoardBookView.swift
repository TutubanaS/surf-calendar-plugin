import SwiftUI

/// The book of the boards ("How it is made, and why"), at the foot of "What to take": the board on the stage from
/// the drawing board, with where the weight goes for each thing one does on it, what it is for, what people ask (the
/// board it is mixed up with beside it, and the two tried on a day of the reader's own making), why it is made this
/// way and where it comes from. The page's own (`docs/design/boards.js` through `GearEngine`), drawn here.
struct BoardBookView: View {
    let page: BoardPage
    let engine: GearEngine
    /// The day's numbers, where the sliders begin.
    let facts: [String: Double]
    /// The thing one does on it that is on the drawing: the next board opens with the same one.
    @Binding var doing: String
    /// Brings one of its parts into view.
    let jump: (String) -> Void

    @Environment(\.palette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// The questions that are open: the first two are to begin with, as on the page.
    @State private var open: Set<Int> = [0, 1]
    /// The part whose number on the drawing was tapped, for a moment.
    @State private var lit: Int?
    @State private var litUp = 0

    private var change: Animation { reduceMotion ? .easeOut(duration: 0.15) : .easeInOut(duration: 0.3) }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 2) {
                Text(tr("\(BookWords.called(page.name)), from the drawing board"))
                    .font(.title3.weight(.bold))
                    .foregroundStyle(palette.ink)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("book-title")
                Text(tr(word: page.sum))
                    .font(.subheadline)
                    .foregroundStyle(palette.muted)
            }
            .fixedSize(horizontal: false, vertical: true)
            .padding(.top, 10)
            BlueprintCard(page: page, doing: $doing, tapped: show)
            section(tr("What it is for")) { words(tr(word: page.use)) }
            questions
            section(tr("Why it is made this way")) { parts }
            section(tr("Where it comes from")) { past }
        }
        .onChange(of: page.name) {
            open = [0, 1]
            lit = nil
        }
    }

    private func section(_ title: String, @ViewBuilder _ content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(.headline)
                .foregroundStyle(palette.ink)
                .accessibilityAddTraits(.isHeader)
            content()
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(palette.surface, in: .rect(cornerRadius: 22, style: .continuous))
    }

    private func words(_ text: String) -> some View {
        Text(text)
            .font(.callout)
            .foregroundStyle(palette.ink)
            .fixedSize(horizontal: false, vertical: true)
    }

    // MARK: what people ask

    private var questions: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(tr("Questions"))
                .font(.headline)
                .foregroundStyle(palette.ink)
                .accessibilityAddTraits(.isHeader)
                .padding(.bottom, 6)
            question(0, BookWords.question(page)) {
                words(tr(word: page.says))
                BoardsBeside(page: page).padding(.top, 4)
            }
            if engine.verdict(page.name, page.rival.name, BoardDay()) != nil {
                question(1, tr("Which one on which day? Try it")) {
                    words(tr("It starts on this day. Move the waves and the wind."))
                    BoardChooser(page: page, engine: engine, start: BoardDay(facts)).id(page.name)
                }
            }
            ForEach(Array(page.more.enumerated()), id: \.offset) { index, pair in
                question(index + 2, tr(word: pair.title)) { words(tr(word: pair.text)) }
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 16)
        .padding(.bottom, 6)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(palette.surface, in: .rect(cornerRadius: 22, style: .continuous))
    }

    /// A question that opens under itself: nothing above it moves.
    private func question(_ index: Int, _ title: String, @ViewBuilder _ content: () -> some View) -> some View {
        let shown = open.contains(index)
        return VStack(alignment: .leading, spacing: 0) {
            Rectangle().fill(palette.line).frame(height: 1)
            Button {
                withAnimation(change) { if shown { open.remove(index) } else { open.insert(index) } }
            } label: {
                HStack(spacing: 12) {
                    Text(title)
                        .font(.callout.weight(.semibold))
                        .foregroundStyle(palette.ink)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.down")
                        .font(.footnote.weight(.bold))
                        .foregroundStyle(palette.muted)
                        .rotationEffect(.degrees(shown ? -180 : 0))
                }
                .padding(.vertical, 10)
                .frame(minHeight: 48)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("book-question")
            .accessibilityValue(shown ? tr("open") : tr("closed"))
            if shown {
                VStack(alignment: .leading, spacing: 10, content: content)
                    .padding(.bottom, 16)
                    .transition(.opacity)
            }
        }
        .clipped()
    }

    // MARK: why, and where from

    private var parts: some View {
        VStack(alignment: .leading, spacing: 14) {
            ForEach(Array(page.parts.enumerated()), id: \.offset) { index, part in
                HStack(alignment: .top, spacing: 12) {
                    BookNumber(number: index + 1, lit: lit == index)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(tr(word: part.title)).font(.callout.weight(.semibold)).foregroundStyle(palette.ink)
                        words(tr(word: part.why))
                    }
                }
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("book-part")
                .id("part-\(index)")
            }
        }
    }

    private func show(_ index: Int) {
        jump("part-\(index)")
        litUp += 1
        let turn = litUp
        withAnimation(change) { lit = index }
        Task {
            try? await Task.sleep(for: .seconds(2))
            if litUp == turn { withAnimation(.easeOut(duration: 0.5)) { lit = nil } }
        }
    }

    private var past: some View {
        VStack(alignment: .leading, spacing: 12) {
            ForEach(Array(page.past.enumerated()), id: \.offset) { _, step in
                VStack(alignment: .leading, spacing: 2) {
                    Text(tr(word: step.title)).font(.callout.weight(.semibold)).foregroundStyle(palette.ink)
                    words(tr(word: step.text))
                }
                .accessibilityElement(children: .combine)
            }
            if !page.sources.isEmpty {
                Text(readOn)
                    .font(.footnote)
                    .foregroundStyle(palette.muted)
                    .tint(palette.tint)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 2)
            }
        }
    }

    /// "Read up at A, B, C.", each a link to its own page.
    private var readOn: AttributedString {
        let sources = page.sources, names = sources.map(\.name).joined(separator: ", ")
        var text = AttributedString(tr("Read up at \(names)."))
        for source in sources {
            if let place = text.range(of: source.name) {
                text[place].link = source.url
                text[place].underlineStyle = .single
            }
        }
        return text
    }
}

/// The number of a part, as it stands on the drawing.
private struct BookNumber: View {
    let number: Int
    let lit: Bool
    @Environment(\.palette) private var palette
    @ScaledMetric(relativeTo: .callout) private var side: CGFloat = 24

    var body: some View {
        Text(verbatim: "\(number)")
            .font(.footnote.weight(.heavy))
            .foregroundStyle(palette.surface)
            .frame(width: side, height: side)
            .background(lit ? palette.tint : palette.ink, in: .circle)
            .scaleEffect(lit ? 1.18 : 1)
    }
}

/// The colours of the drawing paper: dark in both appearances, like the page's.
private enum Blueprint {
    static let paper = Color(hex: 0x123B4C), ink = Color(hex: 0xE4F1F0), cool = Color(hex: 0x2C6E8C), fin = Color(hex: 0xF2A65A)
    static let grid = Color(hex: 0xBEE1E6, opacity: 0.09), foot = Color(hex: 0x0F252D), bar = Color(hex: 0x7CCB9A)
    static let scale = [0x2C6E8C, 0x7CCB9A, 0xEED65C, 0xF2762E, 0xE8432E].map { Color(hex: $0) }
}

/// The sheet of drawing paper: the board from above and from the side, a button for each thing one does on it, and
/// its measures. It is as high whichever is chosen.
private struct BlueprintCard: View {
    let page: BoardPage
    @Binding var doing: String
    let tapped: (Int) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var chosen: Int { page.doings.firstIndex { $0.name == doing } ?? 0 }
    private var isSUP: Bool { page.name.hasPrefix("SUP") }
    private func name(_ item: BoardPage.Doing) -> String { isSUP ? tr(word: item.name, in: "SUP") : tr(word: item.name) }

    var body: some View {
        let plan = BoardPlan(page.size), now = page.doings[chosen]
        VStack(alignment: .leading, spacing: 12) {
            drawing(plan, now)
            Text(tr("Where your weight goes"))
                .font(.headline)
                .accessibilityAddTraits(.isHeader)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: page.doings.count == 3 ? 3 : 2), spacing: 8) {
                ForEach(Array(page.doings.enumerated()), id: \.offset) { index, item in
                    button(index, item)
                }
            }
            ZStack(alignment: .topLeading) {
                ForEach(page.doings, id: \.name) { item in
                    Text(tr(word: item.how))
                        .fixedSize(horizontal: false, vertical: true)
                        .opacity(item.name == now.name ? 1 : 0)
                        .accessibilityHidden(item.name != now.name)
                }
            }
            .font(.callout)
            VStack(alignment: .leading, spacing: 6) {
                Capsule()
                    .fill(LinearGradient(colors: Blueprint.scale, startPoint: .leading, endPoint: .trailing))
                    .frame(height: 8)
                    .accessibilityHidden(true)
                small(tr("From light to heavy. Left foot in front, turning towards the toes. A rule of thumb, not a measurement."))
            }
            LazyVGrid(columns: [GridItem(.flexible(), alignment: .topLeading), GridItem(.flexible(), alignment: .topLeading)], alignment: .leading, spacing: 10) {
                measure(tr("Length"), BoardPlan.feet(page.size.l), BoardPlan.centimetres(page.size.l))
                measure(tr("Width"), BoardPlan.inch(page.size.w), BoardPlan.centimetres(page.size.w))
                measure(tr("Thickness"), BoardPlan.inch(page.size.t), BoardPlan.centimetres(page.size.t))
                measure(tr("Fins"), "\(page.size.fins)", nil)
            }
            small(tr("From above and from the side. The fins sit underneath. A typical size: yours goes by your weight. One mark on the middle line is one foot."))
        }
        .foregroundStyle(Blueprint.ink)
        .padding(14)
        .background {
            ZStack {
                Blueprint.paper
                Canvas { canvas, size in
                    var lines = Path()
                    for x in stride(from: 0.5, to: size.width, by: 18) { lines.addRect(CGRect(x: x, y: 0, width: 1, height: size.height)) }
                    for y in stride(from: 0.5, to: size.height, by: 18) { lines.addRect(CGRect(x: 0, y: y, width: size.width, height: 1)) }
                    canvas.fill(lines, with: .color(Blueprint.grid))
                }
            }
        }
        .clipShape(.rect(cornerRadius: 22, style: .continuous))
        .sensoryFeedback(.selection, trigger: doing)
    }

    private func drawing(_ plan: BoardPlan, _ now: BoardPage.Doing) -> some View {
        ZStack {
            BoardDrawing(plan: plan, marks: page.parts.map(\.at), weight: WeightFlow(plan, now.presses))
                .id(reduceMotion ? now.name : "")       // (under Reduce Motion one picture gives way to the next)
                .transition(.opacity)
                .accessibilityElement()
                .accessibilityLabel(BookWords.spoken(page))
                .accessibilityValue("\(name(now)): \(tr(word: now.how))")
                .accessibilityIdentifier("book-drawing")
            GeometryReader { box in
                let scale = box.size.width / BoardPlan.canvas.width
                ForEach(Array(page.parts.enumerated()), id: \.offset) { index, part in
                    if let mark = plan.mark(part.at) {
                        Button { tapped(index) } label: {
                            Color.clear.frame(width: 44, height: 44).contentShape(.circle)
                        }
                        .buttonStyle(.plain)
                        .position(x: mark.number.x * scale, y: mark.number.y * scale)
                        .accessibilityLabel(BookWords.spoken(part: index, part))
                        .accessibilityHint(tr("Shows why it is made this way"))
                        .accessibilityIdentifier("book-number")
                    }
                }
            }
        }
        .aspectRatio(BoardPlan.canvas.width / BoardPlan.canvas.height, contentMode: .fit)
        .animation(.easeInOut(duration: reduceMotion ? 0.2 : 0.45), value: now.name)
    }

    private func button(_ index: Int, _ item: BoardPage.Doing) -> some View {
        let on = index == chosen
        return Button {
            withAnimation(.easeInOut(duration: reduceMotion ? 0.15 : 0.3)) { doing = item.name }
        } label: {
            Text(name(item))
                .font(.subheadline.weight(.semibold))
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .minimumScaleFactor(0.7)
                .foregroundStyle(on ? Blueprint.paper : Blueprint.ink)
                .padding(.horizontal, 4)
                .frame(maxWidth: .infinity, minHeight: 44, maxHeight: .infinity)
                .background(Blueprint.ink.opacity(on ? 1 : 0), in: .rect(cornerRadius: 12, style: .continuous))
                .overlay { RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Blueprint.ink.opacity(0.32)) }
                .contentShape(.rect(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
        .accessibilityIdentifier("book-weight")
    }

    private func measure(_ title: String, _ value: String, _ metric: String?) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title).font(.caption).opacity(0.8)
            HStack(alignment: .firstTextBaseline, spacing: 5) {
                Text(value).font(.headline.monospacedDigit())
                if let metric { Text(metric).font(.footnote.monospacedDigit()).opacity(0.8) }
            }
            .lineLimit(1)
            .minimumScaleFactor(0.75)
        }
        .accessibilityElement(children: .combine)
    }

    private func small(_ text: String) -> some View {
        Text(text).font(.footnote).opacity(0.8).fixedSize(horizontal: false, vertical: true)
    }
}

/// The weight on the drawing as a row of numbers, so that one picture runs into the next: the two warm spots move,
/// grow and change colour, and the feet come out of where the body lay.
struct WeightFlow: VectorArithmetic, Sendable {
    /// For each of the two: middle, radii, four colours (16), and the foot's middle, radii, turn and strength (6).
    var numbers: [Double] = []

    static let each = 22

    init(_ plan: BoardPlan, _ presses: [BoardPlan.Press]) {
        for (press, foot) in zip(presses, plan.feet(presses)) {
            let spot = plan.warmth(press)
            numbers += [spot.centre.x, spot.centre.y, spot.radii.width, spot.radii.height]
            numbers += spot.colours.flatMap { [$0.r, $0.g, $0.b] }
            if let foot {
                numbers += [foot.centre.x, foot.centre.y, foot.radii.width, foot.radii.height, foot.turn, 1]
            } else {
                let size = plan.feet([.init(kind: "f", at: 0, side: 0, force: 0)])[0]!.radii
                numbers += [spot.centre.x, spot.centre.y, size.width, size.height, -4, 0]
            }
        }
    }

    private init(numbers: [Double]) { self.numbers = numbers }

    static var zero: WeightFlow { WeightFlow(numbers: []) }
    var magnitudeSquared: Double { numbers.reduce(0) { $0 + $1 * $1 } }

    mutating func scale(by factor: Double) { for i in numbers.indices { numbers[i] *= factor } }
    static func + (a: WeightFlow, b: WeightFlow) -> WeightFlow { join(a, b, +) }
    static func - (a: WeightFlow, b: WeightFlow) -> WeightFlow { join(a, b, -) }

    private static func join(_ a: WeightFlow, _ b: WeightFlow, _ how: (Double, Double) -> Double) -> WeightFlow {
        let n = max(a.numbers.count, b.numbers.count)
        return WeightFlow(numbers: (0..<n).map { how($0 < a.numbers.count ? a.numbers[$0] : 0, $0 < b.numbers.count ? b.numbers[$0] : 0) })
    }

    struct Spot {
        let centre: CGPoint, radii: CGSize, stops: [Gradient.Stop]
        let foot: CGPoint, sole: CGSize, turn: Double, strength: Double
    }

    /// The four colours of a spot from its middle outwards. The browser mixes colour and strength each for itself,
    /// SwiftUI the two together, which loses the green of the rim: so every step between two of them is given.
    private static func stops(_ c: [Double]) -> [Gradient.Stop] {
        var out: [Gradient.Stop] = []
        for i in 0..<3 {
            let a = BoardPlan.ramp[i], b = BoardPlan.ramp[i + 1]
            for step in 0..<(i == 2 ? 5 : 4) {
                let f = Double(step) / 4
                func mix(_ x: Double, _ y: Double) -> Double { x + (y - x) * f }
                out.append(.init(color: Color(.sRGB, red: mix(c[i * 3], c[i * 3 + 3]), green: mix(c[i * 3 + 1], c[i * 3 + 4]), blue: mix(c[i * 3 + 2], c[i * 3 + 5]),
                                              opacity: mix(a.share, b.share)), location: mix(a.at, b.at)))
            }
        }
        return out
    }

    var spots: [Spot] {
        stride(from: 0, to: numbers.count - Self.each + 1, by: Self.each).map { at in
            let n = numbers[at..<(at + Self.each)].map { $0 }
            return Spot(centre: CGPoint(x: n[0], y: n[1]), radii: CGSize(width: n[2], height: n[3]),
                        stops: Self.stops(Array(n[4..<16])),
                        foot: CGPoint(x: n[16], y: n[17]), sole: CGSize(width: n[18], height: n[19]), turn: n[20], strength: n[21])
        }
    }
}

/// The drawing itself, in the coordinates of `BoardPlan`, scaled to the width it gets; lines keep their thickness.
private struct BoardDrawing: View, Animatable {
    let plan: BoardPlan
    let marks: [String]
    var weight: WeightFlow

    nonisolated var animatableData: WeightFlow {
        get { weight }
        set { weight = newValue }
    }

    var body: some View {
        Canvas { canvas, size in
            let scale = size.width / BoardPlan.canvas.width, to = CGAffineTransform(scaleX: scale, y: scale)
            let ink = GraphicsContext.Shading.color(Blueprint.ink)
            func line(_ path: Path, _ width: CGFloat, _ opacity: Double = 1, dash: [CGFloat] = []) {
                canvas.stroke(path.applying(to), with: .color(Blueprint.ink.opacity(opacity)), style: StrokeStyle(lineWidth: width, lineJoin: .round, dash: dash))
            }
            let board = BoardDrawing.closed(plan.outline)
            canvas.fill(board.applying(to), with: .color(Blueprint.cool))
            let spots = weight.spots
            canvas.drawLayer { warm in
                warm.clip(to: board.applying(to))
                for spot in spots {
                    var one = warm
                    one.concatenate(to)
                    one.translateBy(x: spot.centre.x, y: spot.centre.y)
                    one.scaleBy(x: spot.radii.width, y: spot.radii.height)
                    one.fill(Path(ellipseIn: CGRect(x: -1, y: -1, width: 2, height: 2)),
                             with: .radialGradient(Gradient(stops: spot.stops), center: .zero, startRadius: 0, endRadius: 1))
                }
            }
            canvas.fill(board.applying(to), with: .color(Blueprint.ink.opacity(0.09)))
            line(board, 1.8)

            var middle = Path()
            middle.move(to: CGPoint(x: 24, y: BoardPlan.middle))
            middle.addLine(to: CGPoint(x: 336, y: BoardPlan.middle))
            for x in plan.feet {
                middle.move(to: CGPoint(x: x, y: BoardPlan.middle - 3))
                middle.addLine(to: CGPoint(x: x, y: BoardPlan.middle + 3))
            }
            line(middle, 1, 0.5)
            canvas.fill(BoardDrawing.above(plan).applying(to), with: .color(Blueprint.fin.opacity(0.6)))

            for spot in spots where spot.strength > 0.004 {
                let foot = Path(ellipseIn: CGRect(x: -spot.sole.width, y: -spot.sole.height, width: spot.sole.width * 2, height: spot.sole.height * 2))
                    .applying(CGAffineTransform(translationX: spot.foot.x, y: spot.foot.y).rotated(by: spot.turn * .pi / 180)).applying(to)
                canvas.fill(foot, with: .color(Blueprint.foot.opacity(0.28 * spot.strength)))
                canvas.stroke(foot, with: .color(Blueprint.foot.opacity(spot.strength)), lineWidth: 1.4)
            }

            var floor = Path()
            floor.move(to: CGPoint(x: 24, y: BoardPlan.floor))
            floor.addLine(to: CGPoint(x: 336, y: BoardPlan.floor))
            line(floor, 1, 0.5, dash: [4, 4])
            let side = BoardDrawing.closed(plan.side)
            canvas.fill(side.applying(to), with: .color(Blueprint.ink.opacity(0.09)))
            line(side, 1.8)
            canvas.fill(BoardDrawing.beside(plan).applying(to), with: .color(Blueprint.fin))

            for (index, part) in marks.enumerated() {
                guard let mark = plan.mark(part) else { continue }
                var lead = Path()
                lead.move(to: mark.from)
                lead.addLine(to: mark.to)
                line(lead, 1, 0.75)
                func dot(_ p: CGPoint, _ r: Double) -> Path { Path(ellipseIn: CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2)).applying(to) }
                canvas.fill(dot(mark.to, 2), with: ink)
                canvas.fill(dot(mark.number, 10), with: ink)
                canvas.draw(Text(verbatim: "\(index + 1)").font(.system(size: 12 * scale, weight: .heavy)).foregroundStyle(Blueprint.paper),
                            at: CGPoint(x: mark.number.x * scale, y: mark.number.y * scale))
            }
        }
    }

    static func closed(_ points: [CGPoint]) -> Path {
        var path = Path()
        path.addLines(points)
        path.closeSubpath()
        return path
    }

    static func above(_ plan: BoardPlan) -> Path {
        var path = Path()
        for fin in plan.finsAbove {
            path.move(to: fin[0])
            path.addQuadCurve(to: fin[2], control: fin[1])
            path.addQuadCurve(to: fin[0], control: fin[3])
            path.closeSubpath()
        }
        return path
    }

    static func beside(_ plan: BoardPlan) -> Path {
        var path = Path()
        for fin in plan.finsBeside {
            path.move(to: fin[0])
            path.addCurve(to: fin[3], control1: fin[1], control2: fin[2])
            path.addCurve(to: fin[6], control1: fin[4], control2: fin[5])
            path.closeSubpath()
        }
        return path
    }
}

/// The two boards beside each other, from below and to one scale, and what tells them apart.
private struct BoardsBeside: View {
    let page: BoardPage

    var body: some View {
        let rows: [(String, String, String)] = [(tr("A typical size"), measure(page.size), measure(page.rival.size))]
            + zip([tr("Tail and fins"), tr(word: "Feels", in: "board"), tr("At its best in"), tr("Struggles in")], zip(page.like, page.rival.like))
                .map { ($0, tr(word: $1.0), tr(word: $1.1)) }
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: 14) {
                column(page.name, page.size)
                column(page.rival.name, page.rival.size)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            ForEach(rows, id: \.0) { title, one, two in
                Rectangle().fill(Blueprint.ink.opacity(0.16)).frame(height: 1)
                VStack(alignment: .leading, spacing: 1) {
                    Text(title).font(.caption).opacity(0.8)
                    HStack(alignment: .top, spacing: 14) {
                        cell(one)
                        cell(two)
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(title). \(BookWords.called(page.name)): \(one). \(BookWords.called(page.rival.name)): \(two)")
            }
        }
        .foregroundStyle(Blueprint.ink)
        .background(Blueprint.paper, in: .rect(cornerRadius: 16, style: .continuous))
    }

    private func measure(_ size: BoardPlan.Size) -> String { "\(BoardPlan.feet(size.l)) × \(BoardPlan.inch(size.w))" }

    private func cell(_ text: String) -> some View {
        Text(text)
            .font(.subheadline.weight(.semibold))
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func column(_ name: String, _ size: BoardPlan.Size) -> some View {
        let plan = BoardPlan(size), wide = 312 * max(page.size.l, page.rival.size.l) / size.l + 48, said = BookWords.called(name)
        return VStack(alignment: .leading, spacing: 6) {
            Canvas { canvas, box in
                let scale = box.width / wide
                let to = CGAffineTransform(translationX: box.width / 2, y: box.height / 2).scaledBy(x: scale, y: scale).translatedBy(x: -180, y: -BoardPlan.middle)
                let board = BoardDrawing.closed(plan.outline).applying(to)
                canvas.fill(board, with: .color(Blueprint.ink.opacity(0.09)))
                canvas.stroke(board, with: .color(Blueprint.ink), style: StrokeStyle(lineWidth: 1.6, lineJoin: .round))
                canvas.fill(BoardDrawing.above(plan).applying(to), with: .color(Blueprint.fin))
            }
            .aspectRatio(1 / 0.34, contentMode: .fit)
            .accessibilityElement()
            .accessibilityLabel(tr("\(said) from below"))
            Text(said).font(.headline).lineLimit(1).minimumScaleFactor(0.75)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// The two on a day of the reader's own making: four sliders, and which to take on such a day by the same sum as the
/// ranking. It starts on the day at hand. The answer is as high whatever it says.
private struct BoardChooser: View {
    let page: BoardPage
    let engine: GearEngine
    @State private var day: BoardDay
    @Environment(\.palette) private var palette
    @Environment(\.dynamicTypeSize) private var textSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(page: BoardPage, engine: GearEngine, start: BoardDay) {
        self.page = page
        self.engine = engine
        _day = State(initialValue: start)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            slider(tr("Waves at the beach"), BoardDay.size, engine.sizeWords(day.size))
            slider(tr("Seconds between waves"), BoardDay.period, tr("\(Num.int(day.period)) s"))
            slider(tr("Wind"), BoardDay.wind, tr("\(Num.int(day.wind)) kn"))
            slider(tr("It blows"), BoardDay.from, BoardDay.blows(day.from))
            if let verdict = engine.verdict(page.name, page.rival.name, day) { answer(verdict) }
        }
    }

    private func slider(_ title: String, _ bar: BoardDay.Bar, _ said: String) -> some View {
        // side by side where both fit; with large text the number stands under its name
        let layout = textSize <= .xLarge ? AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 10)) : AnyLayout(VStackLayout(alignment: .leading, spacing: 0))
        return VStack(alignment: .leading, spacing: 0) {
            layout {
                Text(title).foregroundStyle(palette.muted).minimumScaleFactor(0.7)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text(said).fontWeight(.semibold).monospacedDigit().foregroundStyle(palette.ink).minimumScaleFactor(0.8).layoutPriority(1)
            }
            .font(.subheadline)
            .lineLimit(1)
            .accessibilityHidden(true)
            Slider(value: Binding(get: { day[keyPath: bar.key] }, set: { day[keyPath: bar.key] = bar.fit($0) }), in: bar.low...bar.high, step: bar.step)
                .tint(palette.tint)
                .frame(minHeight: 40)
                .accessibilityLabel(title)
                .accessibilityValue(said)
        }
    }

    private func answer(_ verdict: BoardVerdict) -> some View {
        let names = engine.boards, head = BookWords.head(verdict, names: names), why = BookWords.why(verdict, page: page, names: names)
        return VStack(alignment: .leading, spacing: 10) {
            ZStack(alignment: .topLeading) {
                room(heads)
                Text(head)
                    .contentTransition(.opacity)
                    .accessibilityIdentifier("book-verdict")
            }
            .font(.display(.title3))
            ForEach(verdict.sides, id: \.name) { side in
                VStack(spacing: 5) {
                    HStack(spacing: 10) {
                        Text(tr(word: side.name))
                        Spacer(minLength: 0)
                        Text(tr(word: side.grade)).fontWeight(.semibold).contentTransition(.opacity)
                    }
                    .font(.subheadline)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                    GeometryReader { box in
                        ZStack(alignment: .leading) {
                            Capsule().fill(Blueprint.ink.opacity(0.16))
                            Capsule().fill(Blueprint.bar).frame(width: max(6, box.size.width * side.share))
                        }
                    }
                    .frame(height: 8)
                }
                .accessibilityElement(children: .combine)
            }
            ZStack(alignment: .topLeading) {
                room(whys)
                Text(why).contentTransition(.opacity).accessibilityIdentifier("book-why")
            }
            .font(.subheadline)
        }
        .foregroundStyle(Blueprint.ink)
        .fixedSize(horizontal: false, vertical: true)
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Blueprint.paper, in: .rect(cornerRadius: 16, style: .continuous))
        .animation(reduceMotion ? nil : .easeOut(duration: 0.2), value: verdict)
        .sensoryFeedback(.selection, trigger: head)
    }

    /// Room for the longest of some texts.
    private func room(_ texts: [String]) -> some View {
        ForEach(texts, id: \.self) { Text($0).hidden().accessibilityHidden(true) }
    }

    /// The longest things the verdict can say of these two.
    private var heads: [String] {
        let names = engine.boards.map(BookWords.called)
        let all = [tr("Neither. Leave the board at home."), tr("Either one. Take the one you like.")] + names.map { tr("Neither. Take a \($0).") } + names.map { tr("Take the \($0).") }
        return Array(all.sorted { $0.count > $1.count }.prefix(3))
    }

    private var whys: [String] {
        let best = engine.boards.map(BookWords.called).map { tr("Best of all boards here: \($0).") }.max { $0.count < $1.count } ?? ""
        return [page.name, page.rival.name].map { name in
            let two = engine.reasons(against: name).map { tr(lines: $0) }.sorted { $0.count > $1.count }.prefix(2).joined(separator: " "), board = BookWords.called(name)
            return tr("The \(board): \(two)") + " " + best
        }
    }
}
