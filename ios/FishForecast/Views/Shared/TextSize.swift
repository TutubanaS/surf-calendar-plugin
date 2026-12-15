import SwiftUI

extension DynamicTypeSize {
    /// The largest text the app's screens are made for: the largest of the standard sizes. Every screen has
    /// been looked at with it. At the accessibility sizes above it the cards, chips and choices cut their
    /// words short, so those sizes get this one until the screens have been made for them.
    static let largestMade: DynamicTypeSize = .xxxLarge
}

extension View {
    /// Follows the phone's text size as far as the screens are made for. The root has it, and every sheet
    /// and cover needs it again: a sheet takes its text size from the phone, not from the view that put it up.
    func textSizeTheAppIsMadeFor() -> some View {
        dynamicTypeSize(...DynamicTypeSize.largestMade)
    }
}
