import SwiftUI

/// Named curves stay on this phone. Only the selected ten-band curve participates in sync.
struct LocalSoundProfiles: View {
    private static let key = "equalizer.localProfiles.v1"
    @EnvironmentObject private var sound: SoundStore
    @EnvironmentObject private var localization: LocalizationManager
    @Binding var profiles: [String: EqualizerCurve]
    @State private var name = ""
    @State private var removing = ""
    @State private var confirm = false

    static func load() -> [String: EqualizerCurve] {
        guard let data = UserDefaults.standard.data(forKey: key) else { return [:] }
        let saved = (try? JSONDecoder().decode([String: EqualizerCurve].self, from: data)) ?? [:]
        return saved.filter { $0.value.isValidProfile }
    }

    private var trimmed: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var canSave: Bool { !trimmed.isEmpty && trimmed.count <= 48 && profiles[trimmed] == nil }

    var body: some View {
        SectionView(localization[.eqLocal]) {
            VStack(spacing: 8) {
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
                HStack(spacing: 8) {
                    HStack(spacing: 8) {
                        Image(systemName: "pencil").foregroundStyle(.tint)
                        TextField(localization[.eqName], text: $name)
                            .foregroundStyle(.primary)
                    }
                    .padding(.horizontal, 12)
                    .frame(minHeight: 46)
                    .background { ControlShape().fill(Color.primary.opacity(0.08)) }
                    .overlay { ControlShape().strokeBorder(.tint, lineWidth: 1).opacity(0.6) }
                    Button {
                        guard canSave else { return }
                        profiles[trimmed] = sound.equalizer.curve
                        name = ""
                        Self.persist(profiles)
                    } label: {
                        Image(systemName: "square.and.arrow.down")
                            .font(.headline)
                            .frame(width: 46, height: 46)
                            .glassSurface(in: ControlShape(), interactive: true)
                    }
                    .buttonStyle(.pressable(haptic: true))
                    .accessibilityLabel(localization[.save])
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
                Self.persist(profiles)
            }
        } message: { Text(removing) }
    }

    private static func persist(_ profiles: [String: EqualizerCurve]) {
        if let data = try? JSONEncoder().encode(profiles) {
            UserDefaults.standard.set(data, forKey: Self.key)
        }
    }

    static func apply(_ curve: EqualizerCurve, to sound: SoundStore, profiles: inout [String: EqualizerCurve]) {
        let previous = sound.equalizer.custom
        if previous != curve && previous != .underwater && (previous != .flat || curve == .underwater) {
            profiles[""] = previous
            persist(profiles)
        }
        sound.applyProfile(curve)
    }

    private func choice(_ label: String, _ curve: EqualizerCurve) -> some View {
        Button {
            Self.apply(curve, to: sound, profiles: &profiles)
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
