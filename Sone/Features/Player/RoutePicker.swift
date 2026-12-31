import AVKit
import SwiftUI

/// The system button for the choice of the output. It is invisible and lies over a view of the app, which
/// stands for it: only this button may open the system list.
struct RoutePicker: UIViewRepresentable {
    func makeUIView(context: Context) -> AVRoutePickerView {
        let view = AVRoutePickerView()
        view.tintColor = .clear
        view.activeTintColor = .clear
        view.backgroundColor = .clear
        view.prioritizesVideoDevices = false
        return view
    }

    func updateUIView(_ view: AVRoutePickerView, context: Context) {}
}

/// Name of the current output. A tap opens the list with AirPlay and Bluetooth devices.
struct OutputPill: View {
    var borderless = false
    var iconOnly = false
    var album = false
    @Environment(\.accessibilityReduceMotion) private var reduced
    @EnvironmentObject private var audio: AudioEngineManager
    @EnvironmentObject private var localization: LocalizationManager

    private var label: some View {
        ViewThatFits(in: .horizontal) {
            if !iconOnly { routeLabel }
            symbol.frame(width: Metrics.touchTarget)
        }
        .frame(minWidth: Metrics.touchTarget, minHeight: Metrics.touchTarget)
    }

    var body: some View {
        Group {
            if iconOnly {
                label
            } else if borderless {
                label
                    .foregroundStyle(album ? RGB(0x38291E).color : Color.white)
                    .background {
                        Capsule().fill(album ? RGB(0xFFF3D8).color : RGB(0x101926).color.opacity(0.84))
                            .frame(height: 32)
                    }
            } else {
                label.glassSurface(in: ControlShape(), interactive: true)
            }
        }
        .contentShape(Rectangle())
        .animation(reduced ? nil : Motion.snappy, value: audio.outputInfo)
        .overlay {
            RoutePicker()
                .accessibilityLabel(localization[.outputDevice])
                .accessibilityValue(audio.outputInfo.name ?? "")
        }
    }

    private var symbol: some View {
        Image(systemName: iconOnly ? "headphones" : audio.outputInfo.symbolName)
            .font(.system(size: 15, weight: .semibold))
            .contentTransition(.symbolEffect(.replace))
    }

    private var routeLabel: some View {
        HStack(spacing: 6) {
            symbol.foregroundStyle(borderless ? RGB(album ? 0x38291E : 0x93F0BF).color : Color.primary)
            Text(audio.outputInfo.name ?? localization[.output])
                .font(.footnote.weight(.semibold))
                .lineLimit(1)
        }
        .padding(.horizontal, borderless ? 8 : 12)
    }
}
