import AudioToolbox
import ImageIO
import SwiftUI

/// A short local effect, entirely separate from music, audio focus and the playback queue.
actor BlockTap {
    static let shared = BlockTap()
    static let key = "settings.blockClicks"
    private var sound: SystemSoundID?

    func play() {
        if sound == nil {
            guard let url = Bundle.main.url(forResource: "BlockTap", withExtension: "wav") else { return }
            var id: SystemSoundID = 0
            guard AudioServicesCreateSystemSoundID(url as CFURL, &id) == noErr else { return }
            sound = id
        }
        if let sound { AudioServicesPlaySystemSound(sound) }
    }
}

struct BlockClickSetting: View {
    @EnvironmentObject private var localization: LocalizationManager
    @State private var enabled = UserDefaults.standard.bool(forKey: BlockTap.key)

    var body: some View {
        Toggle(isOn: $enabled) { Text(localization[.blockClicks]) }
            .onChange(of: enabled) { _, value in
                UserDefaults.standard.set(value, forKey: BlockTap.key)
                if value { Task { await BlockTap.shared.play() } }
            }
    }
}
