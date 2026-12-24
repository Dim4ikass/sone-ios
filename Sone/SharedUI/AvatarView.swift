import SwiftUI

/// Round picture of a person, or the initials.
struct AvatarView: View {
    @EnvironmentObject private var theme: ThemeManager
    @Environment(\.colorScheme) private var colorScheme

    let image: UIImage?
    let initials: String
    let size: CGFloat

    var body: some View {
        ZStack {
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .transition(.opacity)
            } else {
                Circle().fill(theme.accent(for: colorScheme))
                Group {
                    if initials.isEmpty {
                        Image(systemName: "person.fill")
                    } else {
                        Text(initials)
                    }
                }
                .font(.system(size: size * 0.4, weight: .semibold))
                .foregroundStyle(theme.onAccent(for: colorScheme))
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .overlay { Circle().strokeBorder(Color.white.opacity(0.25), lineWidth: 0.5) }
        .animation(Motion.reveal, value: image == nil)
    }
}
