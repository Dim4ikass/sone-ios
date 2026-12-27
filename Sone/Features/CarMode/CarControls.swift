import SwiftUI

/// The colors of the driving mode. They do not follow the theme: white on black is what a driver reads fastest.
enum CarStyle {
    static let surface = Color.white.opacity(0.16)
    static let secondary = Color.white.opacity(0.78)
    static let margin: CGFloat = 16
    static let rowHeight: CGFloat = 68
}

/// A button that is hit without aiming.
struct CarButton: View {
    let symbolName: String
    /// Read by VoiceOver only.
    let title: String
    var iconSize: CGFloat = 30
    var height: CGFloat = 74
    /// White with a black symbol on a round plate: the most important button. The others are bare symbols.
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
                .frame(width: isProminent ? height : nil, height: height)
                .background(isProminent ? Color.white : Color.clear, in: ControlShape())
                // The whole column is hit, not only what is drawn.
                .frame(maxWidth: .infinity)
                .contentShape(Rectangle())
        }
        .buttonStyle(.pressable(haptic: true))
        .disabled(!isEnabled)
        .opacity(isEnabled ? 1 : 0.35)
        .accessibilityLabel(title)
    }
}

/// One part of the bar at the bottom, and the way back from its list.
struct CarTab: View {
    let title: String
    let symbolName: String
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 3) {
                Image(systemName: symbolName).font(.system(size: 21, weight: .bold))
                Text(title)
                    .font(.system(size: 15, weight: .bold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            }
            .foregroundStyle(isSelected ? Color.black : .white)
            .padding(.horizontal, 6)
            .frame(maxWidth: .infinity)
            .frame(height: 62)
            .background(isSelected ? Color.white : Color.clear, in: ControlShape())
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
                picture.frame(width: 48, height: 48)
                VStack(alignment: .leading, spacing: 3) {
                    Text(title)
                        .font(.system(size: 19, weight: .bold))
                        .foregroundStyle(isCurrent ? AnyShapeStyle(.tint) : AnyShapeStyle(Color.white))
                    if !subtitle.isEmpty {
                        Text(subtitle)
                            .font(.system(size: 16, weight: .semibold))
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
