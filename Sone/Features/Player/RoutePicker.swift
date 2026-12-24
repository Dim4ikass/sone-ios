import AVKit
import SwiftUI

/// The system button for the choice of the output. It is invisible and lies over a view of the app, which
/// stands for it: only this button may open the system list.
private struct RoutePicker: UIViewRepresentable {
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
    @EnvironmentObject private var audio: AudioEngineManager
    @EnvironmentObject private var localization: LocalizationManager

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: symbolName)
                .font(.system(size: 15, weight: .semibold))
                .contentTransition(.symbolEffect(.replace))
            Text(audio.outputInfo.name ?? localization[.output])
                .font(.footnote.weight(.semibold))
                .lineLimit(1)
        }
        .padding(.horizontal, 16)
        .frame(minHeight: Metrics.touchTarget)
        .glassSurface(in: Capsule(), interactive: true)
        .animation(Motion.snappy, value: audio.outputInfo)
        .overlay {
            RoutePicker()
                .accessibilityLabel(localization[.outputDevice])
                .accessibilityValue(audio.outputInfo.name ?? "")
        }
    }

    private var symbolName: String {
        switch audio.outputInfo.kind {
        case .speaker: return "iphone"
        case .headphones: return "headphones"
        case .wireless: return "airplayaudio"
        }
    }
}
