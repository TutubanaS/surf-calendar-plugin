import SwiftUI
import UIKit

/// A sideways drag on a place's screen, anywhere that is not a row of days: it turns the days the way the
/// strip does, a screen's width for one day, and the strip and the charts go with the finger.
///
/// It is UIKit's own pan, because that one can be told to begin only for a sideways move. The screen under
/// it scrolls up and down, and a SwiftUI drag cannot leave the up and down to the scroll view.
struct DaySwipe: UIGestureRecognizerRepresentable {
    let track: DayTrack
    /// Another day came to the middle. `rested` is true once the finger is off and the rows are on their way to it.
    let pass: (Int, _ rested: Bool) -> Void
    /// On the charts a flick, however short, is the next day.
    var flick = false
    /// Off while a finger held on a chart is moving the hour line.
    var enabled = true

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator { Coordinator() }

    func makeUIGestureRecognizer(context: Context) -> UIPanGestureRecognizer {
        let pan = UIPanGestureRecognizer()
        pan.maximumNumberOfTouches = 1
        pan.delegate = context.coordinator
        return pan
    }

    func updateUIGestureRecognizer(_ pan: UIPanGestureRecognizer, context: Context) {
        pan.isEnabled = enabled
    }

    func handleUIGestureRecognizerAction(_ pan: UIPanGestureRecognizer, context: Context) {
        let width = max(1, pan.view?.window?.bounds.width ?? 390)
        let moved = pan.translation(in: pan.view).x
        switch pan.state {
        case .began:
            track.dragBegan()
        case .changed:
            if let index = track.drag(to: -moved / width) { pass(index, false) }
        case .ended:
            // a flick counts for where it would have carried the finger in the next moment
            let speed = pan.velocity(in: pan.view).x
            var carried = moved + speed * 0.18
            if flick, abs(speed) > 250 { carried = speed < 0 ? min(carried, -width * 0.55) : max(carried, width * 0.55) }
            if let index = track.dragEnded(at: -carried / width) { pass(index, true) }
        case .cancelled, .failed:
            if let index = track.dragEnded(at: -moved / width) { pass(index, true) }
        default:
            break
        }
    }

    @MainActor
    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        /// Only a move that is clearly sideways, and not from the left edge: that one goes back a screen.
        func gestureRecognizerShouldBegin(_ recognizer: UIGestureRecognizer) -> Bool {
            guard let pan = recognizer as? UIPanGestureRecognizer else { return false }
            let speed = pan.velocity(in: pan.view)
            return abs(speed.x) > abs(speed.y) * 1.4 && pan.location(in: nil).x > 28
        }
    }
}
