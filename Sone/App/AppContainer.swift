import Combine
import Foundation

/// Creates the services and connects them. The services do not know each other, so a database or a
/// stream resolver can be added here without touching the screens.
@MainActor
final class AppContainer: ObservableObject {
    let localization = LocalizationManager()
    let theme = ThemeManager()
    let audio = AudioEngineManager()
    let library = LibraryStore()
    let sound = SoundStore()
    let router = AppRouter()

    private var cancellables = Set<AnyCancellable>()

    init() {
        let localization = self.localization
        audio.presentation = { track in
            TrackPresentation(
                title: localization.title(of: track),
                artist: localization.artist(of: track),
                artwork: PlaceholderArtwork.image(for: track)
            )
        }

        audio.onListen = { [library] session in library.record(session) }

        sound.onChange = { [audio] equalizer, enhancements in audio.apply(equalizer, enhancements) }
        Task { [sound] in await sound.load() }

        // A backup brings its own equalizer.
        library.$summary
            .compactMap { $0 }
            .sink { [sound] _ in Task { await sound.load() } }
            .store(in: &cancellables)

        audio.$currentTrack
            .removeDuplicates()
            .sink { [theme] track in theme.updateAccent(from: track?.artwork) }
            .store(in: &cancellables)

        // `@Published` fires before the value changes, the main queue delivers it right after.
        localization.$language
            .dropFirst()
            .receive(on: DispatchQueue.main)
            .sink { [audio] _ in audio.updateNowPlaying() }
            .store(in: &cancellables)
    }
}
