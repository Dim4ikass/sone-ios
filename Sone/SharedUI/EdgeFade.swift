import SwiftUI

extension View {
    /// Let the row extend into the outer margins without dimming the first or last item.
    func sharpShelf() -> some View {
        scrollClipDisabled().withoutScrollEffects()
    }
}
