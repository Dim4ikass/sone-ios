import SwiftUI

/// The colors of a cover, from which the player mixes its background.
struct CoverPalette: Hashable {
    /// The strongest color, or the average of a gray cover.
    let main: RGB
    /// Another hue of the same cover. Equal to `main` when there is only one.
    let second: RGB
    let average: RGB

    /// Tones for one theme. Their brightness is limited, so that text and controls stay readable on
    /// any cover.
    func tones(for scheme: ColorScheme) -> BackdropTones {
        let base = main.mixed(with: average, amount: 0.35)
        if scheme == .dark {
            return BackdropTones(
                light: main.toned(to: 0.022...0.045),
                second: second.toned(to: 0.018...0.04),
                middle: base.toned(to: 0.012...0.026),
                shadow: base.toned(to: 0.004...0.009)
            )
        }
        return BackdropTones(
            light: main.toned(to: 0.86...0.93),
            second: second.toned(to: 0.8...0.88),
            middle: base.toned(to: 0.78...0.86),
            shadow: base.toned(to: 0.72...0.78)
        )
    }
}

struct BackdropTones: Hashable {
    let light: RGB
    let second: RGB
    let middle: RGB
    let shadow: RGB
}
