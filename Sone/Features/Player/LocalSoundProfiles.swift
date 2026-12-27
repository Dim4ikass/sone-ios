import SwiftUI

/// Named curves stay on this phone. Only the selected ten-band curve participates in sync.
struct LocalSoundProfiles: View {
    private static let key = "equalizer.localProfiles.v1"
    @EnvironmentObject private var sound: SoundStore
    @EnvironmentObject private var localization: LocalizationManager
    @State private var profiles = load()
    @State private var name = ""
    @State private var removing = ""
    @State private var confirm = false

    private static func load() -> [String: EqualizerCurve] {
        guard let data = UserDefaults.standard.data(forKey: key) else { return [:] }
        let saved = (try? JSONDecoder().decode([String: EqualizerCurve].self, from: data)) ?? [:]
        return saved.filter { $0.value.isValidProfile }
    }

    private var trimmed: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var canSave: Bool { !trimmed.isEmpty && trimmed.count <= 48 && profiles[trimmed] == nil }

    var body: some View {
        SectionView(localization[.eqLocal]) {
            VStack(spacing: 8) {
                choice(localization[.underwater], EqualizerCurve.underwater)
                if let previous = profiles[""] { choice(localization[.eqPrevious], previous) }
                ForEach(profiles.keys.sorted().filter { !$0.isEmpty }, id: \.self) { key in
                    if let profile = profiles[key] {
                        HStack {
                            choice(key, profile)
                            Button {
                                removing = key
                                confirm = true
                            } label: {
                                Image(systemName: "trash").frame(width: 44, height: 44)
                            }
                            .accessibilityLabel(localization[.delete] + " " + key)
                        }
                    }
                }
                HStack {
                    TextField(localization[.eqName], text: $name)
                    Button(localization[.save]) {
                        guard canSave else { return }
                        profiles[trimmed] = sound.equalizer.curve
                        name = ""
                        persist()
                    }
                    .disabled(!canSave)
                }
                .frame(minHeight: 44)
            }
            .padding(Metrics.margin)
            .glassPanel()
        }
        .alert(localization[.delete], isPresented: $confirm) {
            Button(localization[.cancel], role: .cancel) {}
            Button(localization[.delete], role: .destructive) {
                profiles[removing] = nil
                persist()
            }
        } message: { Text(removing) }
    }

    private func persist() {
        if let data = try? JSONEncoder().encode(profiles) {
            UserDefaults.standard.set(data, forKey: Self.key)
        }
    }

    private func choice(_ label: String, _ curve: EqualizerCurve) -> some View {
        Button {
            let previous = sound.equalizer.custom
            if previous != curve && previous != .flat && previous != EqualizerCurve.underwater &&
                !profiles.filter({ !$0.key.isEmpty }).values.contains(previous) {
                profiles[""] = previous
                persist()
            }
            sound.applyProfile(curve)
        } label: {
            HStack {
                Text(label)
                Spacer()
                if sound.equalizer.isEnabled && sound.equalizer.curve == curve {
                    Image(systemName: "checkmark")
                }
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
    }
}
