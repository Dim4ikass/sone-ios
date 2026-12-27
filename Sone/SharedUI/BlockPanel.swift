import SwiftUI

private struct BlockNightKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    var blockNightPalette: Bool {
        get { self[BlockNightKey.self] }
        set { self[BlockNightKey.self] = newValue }
    }
}

/// A constant number of layers even for long lists.
struct BlockPanel: View {
    @Environment(\.blockNightPalette) private var night

    var body: some View {
        Rectangle()
            .fill(RGB(night ? 0x221936 : 0x38261A).color.opacity(0.94))
            .overlay(alignment: .top) { Color.white.opacity(0.22).frame(height: 3) }
            .overlay(alignment: .leading) { Color.white.opacity(0.14).frame(width: 3) }
            .overlay(alignment: .bottom) { Color.black.opacity(0.42).frame(height: 4) }
            .overlay(alignment: .trailing) { Color.black.opacity(0.22).frame(width: 3) }
            .overlay { Rectangle().strokeBorder(Color.black.opacity(0.85), lineWidth: 1.5) }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}
