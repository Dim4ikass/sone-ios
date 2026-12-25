import SwiftUI

/// The full-screen player while a station is on. `PlayerLayer` moves it like `PlayerScreen`.
struct RadioPlayerScreen: View {
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var radio: LiveRadioPlayer
    @EnvironmentObject private var router: AppRouter
    @EnvironmentObject private var theme: ThemeManager
    @EnvironmentObject private var toasts: ToastCenter
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme

    let station: RadioStation
    let insets: EdgeInsets
    let isCoverHidden: Bool
    let onCoverPlace: (CGRect) -> Void

    private static let sideMargin: CGFloat = 24
    /// Everything on the page except the logo.
    private static let controlsHeight: CGFloat = 400

    var body: some View {
        VStack(spacing: 0) {
            PlayerHeader(title: localization[.radio])
            GeometryReader { geometry in
                ScrollView {
                    VStack(spacing: 26) {
                        logo(side: logoSide(in: geometry.size))
                        titles
                        status
                        RadioPlayButton(iconSize: 32, targetSize: 78)
                            .glassSurface(in: ControlShape(), interactive: true)
                        services
                        Text(localization[.radioSoundHint])
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                    }
                    .padding(.horizontal, Self.sideMargin)
                    .padding(.top, 8)
                    .padding(.bottom, 24 + insets.bottom)
                    .frame(maxWidth: 560)
                    .frame(maxWidth: .infinity)
                }
                .scrollIndicators(.hidden)
            }
        }
        .padding(.top, insets.top)
        .padding(.leading, insets.leading)
        .padding(.trailing, insets.trailing)
        .tint(theme.accent(for: colorScheme))
    }

    private func logo(side: CGFloat) -> some View {
        StationLogo(station: station, cornerRadius: Metrics.panelRadius)
            .shadow(color: PlayerScreen.coverShadow(isDark: colorScheme == .dark), radius: 18, y: 10)
            .frame(width: side, height: side)
            .scaleEffect(radio.isActive ? 1 : PlayerScreen.pausedScale)
            .animation(Motion.smooth, value: radio.isActive)
            .opacity(isCoverHidden ? 0 : 1)
            .onGeometryChange(for: CGRect.self) { geometry in
                geometry.frame(in: .named(PlayerScreen.space))
            } action: { frame in
                onCoverPlace(frame)
            }
    }

    private func logoSide(in size: CGSize) -> CGFloat {
        max(180, min(size.width - Self.sideMargin * 2, 512, size.height - insets.bottom - Self.controlsHeight))
    }

    private var titles: some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 4) {
                MarqueeText(station.name).font(.title2.weight(.bold))
                Text(station.summary.isEmpty ? localization[.radio] : station.summary)
                    .font(.title3)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
            .contextMenu { StartPinButton(.station(station)) }
            StationStar(station: station)
        }
    }

    /// Stands where the tracks have their progress bar.
    private var status: some View {
        HStack(spacing: Metrics.gap) {
            line
            LiveBadge()
            line
        }
        .frame(height: 32)
        .overlay(alignment: .bottom) {
            if let key = radio.state.messageKey {
                Text(localization[key])
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(.secondary)
                    .offset(y: 18)
                    .transition(.opacity)
            }
        }
        .animation(reduceMotion ? nil : Motion.snappy, value: radio.state)
    }

    private var line: some View {
        Capsule().fill(Color.primary.opacity(0.16)).frame(height: 6)
    }

    private var services: some View {
        HStack(spacing: 10) {
            OutputPill()
            Spacer(minLength: 0)
            GlassGroup(spacing: 10) {
                HStack(spacing: 10) {
                    RoundGlassButton(symbolName: "speedometer", title: localization[.speed], action: explain)
                        .opacity(0.45)
                    RoundGlassButton(symbolName: "slider.vertical.3", title: localization[.equalizer], action: explain)
                        .opacity(0.45)
                    RoundGlassButton(symbolName: "list.bullet", title: localization[.radioStations]) {
                        router.open(.category(.radio))
                    }
                }
            }
            .fixedSize()
        }
    }

    /// A live stream does not run through the audio engine of the tracks.
    private func explain() {
        toasts.show(localization[.radioSoundHint], symbolName: "info.circle.fill")
    }
}
