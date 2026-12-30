import AppIntents
import SwiftUI
import WidgetKit

@main
struct SoneControls: WidgetBundle {
    var body: some Widget {
        ImportWidget()
        HideSongControl()
        FavoriteSongControl()
    }
}

struct HideSongControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "com.dim4ikass.sone.hide") {
            ControlWidgetButton(action: SoneHideIntent()) {
                Label("Don't suggest song", systemImage: "minus.circle")
            }
        }
        .displayName("Don't suggest song")
        .description("Hide the current song from recommendations or allow it again.")
    }
}

struct FavoriteSongControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "com.dim4ikass.sone.favorite") {
            ControlWidgetButton(action: SoneFavoriteIntent()) {
                Label("Favorite song", systemImage: "plus.circle")
            }
        }
        .displayName("Favorite song")
        .description("Add the current song to Favorites or remove it.")
    }
}
