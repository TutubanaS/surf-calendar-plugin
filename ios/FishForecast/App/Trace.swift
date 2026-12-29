import QuartzCore
import SwiftUI

/// A record of what moves on screen and what it costs, so motion and speed can be checked by numbers instead
/// of by eye. A Debug build started with `-trace <file>` writes one line per event to that file: the time in
/// seconds, a name, the values. In the simulator the file can be anywhere on the Mac. Other builds write
/// nothing and compile the calls away, unless they are built with the `TRACE` condition, which is how an
/// optimised build is measured (`SWIFT_ACTIVE_COMPILATION_CONDITIONS=TRACE`).
enum Trace {
    #if DEBUG || TRACE
    private static let file: FileHandle? = {
        guard let path = UserDefaults.standard.string(forKey: "trace"), !path.isEmpty else { return nil }
        // (a bare name lands in the app's own tmp folder: on a phone nothing else can be written, and it is fetched from there)
        let file = path.contains("/") ? path : NSTemporaryDirectory() + path
        FileManager.default.createFile(atPath: file, contents: nil)
        return FileHandle(forWritingAtPath: file)
    }()
    private static let start = CACurrentMediaTime()
    private static let lock = NSLock()
    #endif

    /// Whether anything is being written. Checked before work that only the record needs.
    static var on: Bool {
        #if DEBUG || TRACE
        file != nil
        #else
        false
        #endif
    }

    static func log(_ line: @autoclosure () -> String) {
        #if DEBUG || TRACE
        guard let file else { return }
        let stamp = String(format: "%8.3f ", CACurrentMediaTime() - start)
        let text = Data((stamp + line() + "\n").utf8)
        lock.lock()
        file.write(text)
        lock.unlock()
        #endif
    }

    /// Runs `work` and records how long it took, in milliseconds.
    @inline(__always)
    static func time<T>(_ name: @autoclosure () -> String, _ work: () throws -> T) rethrows -> T {
        #if DEBUG || TRACE
        guard on else { return try work() }
        let began = CACurrentMediaTime()
        defer { log("time \(name()) ms=\(String(format: "%.2f", (CACurrentMediaTime() - began) * 1000))") }
        return try work()
        #else
        return try work()
        #endif
    }

    /// A length in points, to a hundredth: a pixel is a third of a point at most.
    static func n(_ value: CGFloat) -> String { String(format: "%.2f", value) }

    /// A place on the row of days: 2.500 is half-way from the third day to the fourth.
    static func p(_ value: CGFloat) -> String { String(format: "%.3f", value) }

    /// The coordinate space of the content of a place's screen.
    static let space = "detail"

    /// Starts the record, and with it a watch on the screen's frames: every frame that came late is written
    /// down with how long the main thread was away ("late ms=48" is three frames lost at 60 a second).
    @MainActor
    static func begin() {
        #if DEBUG || TRACE
        guard on, watch == nil else { return }
        log("begin wall=\(String(format: "%.3f", Date().timeIntervalSince1970))")
        let watch = FrameWatch()
        let link = CADisplayLink(target: watch, selector: #selector(FrameWatch.frame))
        link.add(to: .main, forMode: .common)
        self.watch = watch
        #endif
    }

    #if DEBUG || TRACE
    @MainActor private static var watch: FrameWatch?

    @MainActor
    private final class FrameWatch: NSObject {
        private var last: CFTimeInterval?
        private var frames = 0, late = 0
        private var since = CACurrentMediaTime()

        @objc func frame(_ link: CADisplayLink) {
            let now = CACurrentMediaTime()
            let period = link.targetTimestamp - link.timestamp
            if let last, now - last > period * 1.6 {
                late += 1
                Trace.log("late ms=\(Int((now - last) * 1000))")
            }
            last = now
            frames += 1
            if now - since >= 1 {       // once a second: how many frames there were, and how many of them late
                Trace.log("frames n=\(frames) late=\(late)")
                frames = 0
                late = 0
                since = now
            }
        }
    }
    #endif
}

extension View {
    /// Records where this part of a place's screen sits in the scrolled content, whenever that changes.
    func traced(_ name: String) -> some View {
        #if DEBUG || TRACE
        onGeometryChange(for: CGRect.self) { $0.frame(in: .named(Trace.space)) } action: { frame in
            Trace.log("frame \(name) y=\(Trace.n(frame.minY)) h=\(Trace.n(frame.height)) x=\(Trace.n(frame.minX)) w=\(Trace.n(frame.width))")
        }
        #else
        self
        #endif
    }
}
