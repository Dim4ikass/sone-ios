import SwiftUI

struct StudioSwatch: View {
    var body: some View {
        Studio.background.overlay {
            Image(systemName: "waveform")
                .font(.system(size: 17, weight: .bold))
                .foregroundStyle(Studio.green)
        }
    }
}

/// A static preview. No player, catalog queries or background timers in the gallery.
struct StudioDesignSample: View {
    @EnvironmentObject private var localization: LocalizationManager
    let page: L10nKey

    var body: some View {
        VStack(spacing: 10) {
            if page == .designPlayer {
                player
            } else {
                if page == .home { home } else { library }
                Spacer(minLength: 0)
                dock
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.65)
        .font(.system(size: 11, weight: .semibold))
        .padding(14)
        .frame(width: 244, height: 374)
        .foregroundStyle(Color.white)
        .background {
            if page == .designPlayer {
                LinearGradient(colors: [RGB(0x706294).color, RGB(0x32294A).color], startPoint: .top, endPoint: .bottom)
            } else {
                Studio.background
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
        .allowsHitTesting(false)
    }

    private func cover(_ index: Int, _ side: CGFloat) -> some View {
        WallpaperPreview(wallpaper: index == 0 ? .loopSilk : .standard, isDark: index == 0)
            .overlay {
                Image(systemName: index == 0 ? "sun.max.fill" : "moon.fill")
                    .font(.system(size: side * 0.24))
            }
            .frame(width: side, height: side)
            .clipShape(RoundedRectangle(cornerRadius: 3))
    }

    private var home: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                StudioSwatch().frame(width: 22, height: 22).clipShape(Circle())
                HStack(spacing: 5) {
                    ForEach(StudioHome.Section.allCases, id: \.self) { item in
                        Text(localization[item.title])
                            .padding(.horizontal, item == .music ? 6 : 0).padding(.vertical, 4)
                            .foregroundStyle(item == .music ? Color.black : Color.white)
                            .background(item == .music ? Studio.green : Color.clear, in: Capsule())
                    }
                }
                .font(.system(size: 8, weight: .medium))
                .padding(.horizontal, 6).padding(.vertical, 2)
                .background(Studio.badge, in: Capsule())
            }
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 5) {
                ForEach([L10nKey.favorites, .mixChill, .categoryAlbums, .mixEnergy], id: \.self) { key in
                    HStack(spacing: 5) {
                        cover(key == .favorites || key == .mixEnergy ? 0 : 1, 32)
                        Text(localization[key]).font(.system(size: 9, weight: .medium))
                        Spacer(minLength: 2)
                    }
                    .background(Studio.surface, in: RoundedRectangle(cornerRadius: 3))
                }
            }
            Text(localization[.mixes]).font(.system(size: 16, weight: .bold))
            HStack(spacing: 8) { cover(0, 104); cover(1, 104) }
        }
    }

    private var library: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(localization[.library]).font(.system(size: 16, weight: .bold))
                Spacer()
                Image(systemName: "magnifyingglass")
                Image(systemName: "plus")
            }
            ForEach([L10nKey.favorites, .mixDaily, .mixChill, .categoryAlbums, .mixEnergy], id: \.self) { key in
                HStack {
                    cover(key == .mixDaily || key == .categoryAlbums ? 1 : 0, 36)
                    Text(localization[key])
                }
            }
        }
    }

    private var player: some View {
        VStack(spacing: 11) {
            HStack {
                Image(systemName: "chevron.down")
                Spacer()
                Text(localization[.designPlayer])
                Spacer()
                Image(systemName: "ellipsis")
            }
            cover(0, 194)
            HStack {
                Text(localization[.mixDaily]).font(.system(size: 15, weight: .bold))
                Spacer()
                Image(systemName: "checkmark.circle.fill").foregroundStyle(Studio.green)
            }
            Capsule().fill(Color.white.opacity(0.24)).frame(height: 3)
                .overlay(alignment: .leading) { Capsule().fill(Color.white).frame(width: 82) }
            HStack(spacing: 18) {
                Image(systemName: "shuffle")
                Image(systemName: "backward.end.fill")
                Image(systemName: "play.circle.fill").font(.system(size: 38))
                Image(systemName: "forward.end.fill")
                Image(systemName: "repeat")
            }
        }
    }

    private var dock: some View {
        VStack(spacing: 10) {
            HStack {
                cover(0, 23)
                Text(localization[.mixDaily])
                Spacer(minLength: 0)
                Image(systemName: "headphones")
                Image(systemName: "plus.circle")
                Image(systemName: "play.fill")
            }
            .padding(5)
            .background(RGB(0x52466F).color, in: RoundedRectangle(cornerRadius: 5))
            .overlay(alignment: .bottom) {
                Capsule().fill(Color.white.opacity(0.5)).frame(height: 1).padding(.horizontal, 5)
            }
            HStack {
                ForEach(AppTab.allCases, id: \.self) { tab in
                    tabIcon(tab.symbolName, tab.titleKey)
                }
                tabIcon("plus", .create)
            }
        }
    }

    private func tabIcon(_ symbol: String, _ key: L10nKey) -> some View {
        VStack(spacing: 3) {
            Image(systemName: symbol)
            Text(localization[key]).font(.system(size: 8))
        }
        .foregroundStyle(page == key ? Color.white : Studio.secondary)
        .frame(maxWidth: .infinity)
    }
}
