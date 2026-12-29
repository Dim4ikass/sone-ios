import SwiftUI

/// The profile, photo cropper and validation belong to Sone in both shells.
struct StudioProfileEditor: View {
    var body: some View {
        ProfileEditSheet()
            .tint(Studio.green)
            .environment(\.colorScheme, .dark)
    }
}
