import SwiftUI

/// The part of the sound settings that lets the driving mode open by itself.
struct CarModeSettings: View {
    @EnvironmentObject private var car: CarModeController
    @EnvironmentObject private var localization: LocalizationManager

    init() {}

    var body: some View {
        VStack(alignment: .leading, spacing: Metrics.margin) {
            HStack(spacing: Metrics.gap) {
                Label(localization[.carMode], systemImage: "car.fill").font(.headline)
                Spacer(minLength: 0)
                Button { car.open() } label: { pill(localization[.carOpen]) }
                    .buttonStyle(.pressable(haptic: true))
            }
            Divider()
            HintedToggle(title: localization[.carAutomatic], hint: localization[.carAutomaticHint], isOn: $car.isAutomatic)
            if car.isAutomatic {
                device.transition(.opacity)
                HintedToggle(title: localization[.carResume], hint: localization[.carResumeHint], isOn: $car.resumes)
                    .transition(.opacity)
            }
        }
        .animation(Motion.smooth, value: car.isAutomatic)
        .animation(Motion.smooth, value: car.device)
        .animation(Motion.smooth, value: car.connected)
    }

    private var device: some View {
        VStack(alignment: .leading, spacing: Metrics.gap) {
            HStack(spacing: Metrics.gap) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(localization[.carDevice]).font(.footnote).foregroundStyle(.secondary)
                    Text(car.device?.name ?? localization[.carDeviceNone]).font(.subheadline.weight(.semibold)).lineLimit(1)
                }
                Spacer(minLength: 0)
                if car.device != nil, car.device?.id == car.connected?.id {
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(.tint).accessibilityHidden(true)
                }
            }
            if let connected = car.connected {
                if connected.id != car.device?.id {
                    Button { car.chooseConnected() } label: {
                        pill(String(format: localization[.carDeviceChoose], connected.name))
                    }
                    .buttonStyle(.pressable(haptic: true))
                }
            } else {
                Text(localization[.carDeviceHint]).font(.footnote).foregroundStyle(.secondary)
            }
        }
        .padding(Metrics.margin)
        .frame(maxWidth: .infinity, alignment: .leading)
        .insetSurface(in: RoundedRectangle(cornerRadius: Metrics.cardRadius, style: .continuous))
    }

    private func pill(_ title: String) -> some View {
        Text(title)
            .font(.subheadline.weight(.semibold))
            .lineLimit(1)
            .padding(.horizontal, Metrics.margin)
            .frame(minHeight: Metrics.touchTarget)
            .insetSurface(in: ControlShape())
            .contentShape(ControlShape())
    }
}
