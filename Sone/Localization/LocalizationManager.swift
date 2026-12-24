import Combine
import Foundation

/// In-app localization. Views observe this object, so changing `language` redraws the whole
/// interface at once, without a restart.
@MainActor
final class LocalizationManager: ObservableObject {
    private static let storageKey = "settings.language"

    @Published var language: AppLanguage {
        didSet {
            strings = language.strings
            defaults.set(language.rawValue, forKey: Self.storageKey)
        }
    }

    private var strings: [L10nKey: String]
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        let stored = defaults.string(forKey: Self.storageKey).flatMap(AppLanguage.init(rawValue:))
        let language = stored ?? AppLanguage.deviceDefault
        self.defaults = defaults
        self.strings = language.strings
        self.language = language
        assertDictionariesAreComplete()
    }

    var locale: Locale { language.locale }

    subscript(_ key: L10nKey) -> String {
        strings[key] ?? Strings.en[key] ?? key.rawValue
    }

    // MARK: - Track texts

    func title(of track: Track) -> String {
        switch track.source {
        case .testTone: return self[.testToneTitle]
        case .file, .online: return track.title
        }
    }

    func artist(of track: Track) -> String {
        switch track.source {
        case .testTone: return self[.testToneArtist]
        case .file, .online: return track.artist ?? self[.unknownArtist]
        }
    }

    func title(of platform: AudioPlatform) -> String {
        switch platform {
        case .youtube: return OnlineSite.youtube.title
        case .soundcloud: return OnlineSite.soundcloud.title
        case .local: return self[.sourceLocal]
        case .synthesizer: return self[.synthesizer]
        }
    }

    // MARK: - Imports

    func summary(of result: PlaylistImportResult) -> String {
        let text = String(format: self[.playlistImported], result.title, result.added, result.total)
        return result.isPartial ? text + "\n" + self[.playlistPartial] : text
    }

    func summary(of result: ImportSummary) -> String {
        String(format: self[.backupSummary], result.playlists, result.favorites, result.subscriptions,
               result.history, result.eqKeys)
    }

    // MARK: - Formatting

    /// "44.1 kHz" / "44,1 кГц".
    func sampleRate(_ hertz: Double) -> String {
        let value = (hertz / 1000).formatted(
            .number.precision(.fractionLength(0...1)).locale(locale)
        )
        return "\(value) \(self[.kilohertz])"
    }

    /// "+3.5", "0" or "-7,5".
    func signedNumber(_ value: Double) -> String {
        value.formatted(
            .number
                .precision(.fractionLength(0...1))
                .sign(strategy: .always(includingZero: false))
                .locale(locale)
        )
    }

    func decibels(_ value: Double) -> String {
        "\(signedNumber(value)) \(self[.decibel])"
    }

    func seconds(_ value: Double) -> String {
        let number = value.formatted(.number.precision(.fractionLength(0...1)).locale(locale))
        return "\(number) \(self[.secondsShort])"
    }

    func channels(_ count: Int) -> String {
        switch count {
        case 1: return self[.mono]
        case 2: return self[.stereo]
        default: return "\(count) \(self[.channelsShort])"
        }
    }

    private func assertDictionariesAreComplete() {
        #if DEBUG
        for language in AppLanguage.allCases {
            let missing = L10nKey.allCases.filter { language.strings[$0] == nil }
            assert(missing.isEmpty, "Missing \(language.rawValue) strings: \(missing)")
        }
        #endif
    }
}
