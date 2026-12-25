import SwiftUI

/// The colors of the driving mode. They do not follow the theme: white on black is what a driver reads fastest.
enum CarStyle {
    static let surface = Color.white.opacity(0.16)
    static let secondary = Color.white.opacity(0.78)
    static let margin: CGFloat = 20
    static let rowHeight: CGFloat = 84
}

/// A button that is hit without aiming.
struct CarButton: View {
    let symbolName: String
    /// Read by VoiceOver only.
    let title: String
    var iconSize: CGFloat = 40
    var height: CGFloat = 104
    /// White with a black symbol: the most important button.
    var isProminent = false
    var tint: Color? = nil
    var isEnabled = true
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbolName)
                .font(.system(size: iconSize, weight: .bold))
                .contentTransition(.symbolEffect(.replace))
                .offset(x: symbolName == "play.fill" ? Metrics.playShift(iconSize) : 0)
                .foregroundStyle(isProminent ? Color.black : tint ?? .white)
                .frame(maxWidth: .infinity)
                .frame(height: height)
                .background(isProminent ? Color.white : CarStyle.surface, in: ControlShape())
                .contentShape(Rectangle())
        }
        .buttonStyle(.pressable(haptic: true))
        .disabled(!isEnabled)
        .opacity(isEnabled ? 1 : 0.35)
        .accessibilityLabel(title)
    }
}

/// One of the large buttons at the bottom, and the way back from its list.
struct CarTab: View {
    let title: String
    let symbolName: String
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 6) {
                Image(systemName: symbolName).font(.system(size: 26, weight: .bold))
                Text(title)
                    .font(.system(size: 17, weight: .bold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            }
            .foregroundStyle(isSelected ? Color.black : .white)
            .padding(.horizontal, 6)
            .frame(maxWidth: .infinity)
            .frame(height: 80)
            .background(isSelected ? Color.white : CarStyle.surface, in: ControlShape())
            .contentShape(Rectangle())
        }
        .buttonStyle(.pressable(haptic: true))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// A row of a list: picture, one large line and a smaller one.
struct CarRow<Picture: View>: View {
    private let title: String
    private let subtitle: String
    private let isCurrent: Bool
    private let action: () -> Void
    private let picture: Picture

    init(
        title: String, subtitle: String, isCurrent: Bool, action: @escaping () -> Void, @ViewBuilder picture: () -> Picture
    ) {
        self.title = title
        self.subtitle = subtitle
        self.isCurrent = isCurrent
        self.action = action
        self.picture = picture()
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 16) {
                picture.frame(width: 60, height: 60)
                VStack(alignment: .leading, spacing: 3) {
                    Text(title)
                        .font(.system(size: 23, weight: .bold))
                        .foregroundStyle(isCurrent ? AnyShapeStyle(.tint) : AnyShapeStyle(Color.white))
                    if !subtitle.isEmpty {
                        Text(subtitle)
                            .font(.system(size: 18, weight: .semibold))
                            .foregroundStyle(CarStyle.secondary)
                    }
                }
                .lineLimit(1)
                Spacer(minLength: 0)
                if isCurrent {
                    Image(systemName: "waveform").font(.system(size: 22, weight: .bold)).foregroundStyle(.tint)
                }
            }
            .padding(.horizontal, 14)
            .frame(minHeight: CarStyle.rowHeight)
            .background(CarStyle.surface, in: RoundedRectangle(cornerRadius: Metrics.cardRadius, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.pressable(haptic: true))
    }
}
