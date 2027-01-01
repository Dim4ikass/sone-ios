"""Independent guards for scrolling geometry and full-width effects. See UI_PARITY.md."""
from pathlib import Path
import re
import sys

root = Path(__file__).resolve().parents[1] / "Sone"


def source(name):
    return (root / (name + ".swift")).read_text(encoding="utf-8")


def require(ok, message):
    if not ok:
        raise SystemExit("FAIL " + message)


def scroll():
    shared = source("SharedUI/ScrollHeader").split("struct TabScroll<", 1)[1].split("private struct", 1)[0]
    require(re.search(r"ScrollView\s*\{\s*VStack\(spacing: 0\)\s*\{\s*Color.clear.frame\(height: top\).*?\s+header\s+content\s*\}", shared, re.S),
            "Safe area, header, avatar and content must be siblings inside one scroll view")
    require(".ignoresSafeArea(edges: .top)" in shared and not re.search(
        r"clipShape|\.clipped\(|\.offset\(|safeAreaInset\(|pinnedViews|floatingTopBar|\.padding\(\.top", shared),
        "The root viewport must reach the top")
    require("TabScroll(header: header" in source("SharedUI/ScreenScaffold"), "Shared root scaffold")
    require("TabScroll(header: row" in source("Features/Studio/StudioComponents"), "Studio root scaffold")
    for section in ("Home", "Search", "Library"):
        require("TabScaffold(." + section.lower() in source("Features/" + section + "/" + section + "Screen"), section)
        require("placement: .tab" in source("Features/Studio/Studio" + section), "Studio " + section)
    home = source("Features/Home/HomeScreen")
    require(home.index("TabScaffold(") < home.index("ProfileButton()") < home.index("StartGrid()"), "Avatar must scroll with tiles")
    studio = source("Features/Studio/StudioHome")
    require(studio.index("placement: .tab") < studio.index("StudioAvatar()") < studio.index("StudioHomeFilters("), "Studio avatar and filters")


def clear_wrapper(code):
    # Only the shared containers. Local fills with an explicit shape are valid.
    code = re.sub(r"\.background\([^{}\n]*,\s*in:\s*(?:Capsule|Circle|RoundedRectangle|ControlShape)\([^)]*\)\)", "", code)
    return not re.search(r"\.(?:navigationUnderlay|mask|blur|backgroundMaterial|background|overlay)\s*[(\{]|(?:Linear|Radial)Gradient\(", code)


def wrapper_guards():
    classic = source("App/TabPages")
    studio = source("Features/Studio/StudioRoot")
    for fragment in (classic.split(".overlay {", 1)[1].split(".onChange(of: router.tab", 1)[0],
                     classic.split("private var bars:", 1)[1].split("// MARK:", 1)[0],
                     studio.split(".overlay {", 1)[1].split(".ignoresSafeArea(.keyboard", 1)[0]):
        require(clear_wrapper(fragment), "An effect covers the space around navigation or the mini player")
        for mutation in (".background(.regularMaterial)", ".navigationUnderlay()", ".blur(radius: 8)",
                         ".mask(gradient)", ".background(LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom))"):
            require(not clear_wrapper(fragment + mutation), "Guard missed " + mutation)
    require(clear_wrapper(".background(.regularMaterial, in: Capsule())"), "Keep local materials")


def edges():
    wrapper_guards()
    shared = source("SharedUI/ScrollHeader")
    require("scrollEdgeEffectHidden(true, for: .all)" in shared and ".withoutScrollEffects()" in
            shared.split("struct TabScroll<")[1].split("private struct")[0], "Suppress both native edges")
    for path in [*root.glob("Features/**/*.swift"), *root.glob("App/**/*.swift"), *root.glob("SharedUI/**/*.swift")]:
        for line in path.read_text(encoding="utf-8").splitlines():
            if path.name == "CoverView.swift" and line.strip() == ".blur(radius: depth * 0.14, opaque: true)":
                continue
            require(not re.search(r"scrollEdgeEffectHidden\(false|ScrollHaze|BarBackdrop\(|\.blur\(", line)
                    or "appearance.wallpaperBlurred ?" in line, "Unexpected overlay " + path.name)
    edge = source("SharedUI/CoverView").split("struct NeonCoverEdge:", 1)[1]
    require(re.search(r"crop\.frame\(height: depth, alignment: \.bottom\)\s*\.clipped\(\)\s*\.blur\(", edge)
            and "min(56, max(0, height) / 9)" in edge and edge.count(".blur(") == 1,
            "Neon softening is confined to the bottom strip of the image")
    require("LinearGradient" not in shared and "LinearGradient" not in source("Features/Player/PlayerHeader"), "No substitute edge gradient")

def tiles():
    # GlassGroup coordinates independent controls. Only painted wrappers count.
    classic = source("Features/Home/HomeScreen")
    studio = source("Features/Studio/StudioHome")
    sample = source("Features/Settings/DesignSample")
    groups = [
        classic.split("case .pins:", 1)[1].split("case .resume:", 1)[0],
        source("Features/Home/StartGrid").split("struct StartGrid:", 1)[1].split("private func shortcut(", 1)[0],
        studio.split("private func shortcuts(", 1)[1].split("let tiles = layout", 1)[0],
        source("SharedUI/DesignPreview").split("private func tiles(", 1)[1].split("private func rows(", 1)[0],
        sample.split("private var home:", 1)[1].split("private func tile(", 1)[0],
    ]
    def bare(code):
        return not re.search(r"PreviewSurface|SamplePanel|\.(?:sectionCard|glassPanel|glassEffect|background|border|overlay|shadow)\b", code)
    require("StartGrid()" in groups[0] and ".insetSurface(" in groups[3], "Missing individual tiles")
    for group in groups:
        require(bare(group), "Unexpected second tile surface")
        for mutation in (".sectionCard()", ".modifier(PreviewSurface())", ".background(.regularMaterial)", ".shadow(radius: 4)"):
            require(not bare(group + mutation), "Unexpected acceptance of " + mutation)


def vinyl():
    # A multi-child overlay centres the page inside the oversized record.
    # CGRect tests alone cannot see this SwiftUI layout error.
    player = source("Features/Player/PlayerMeters").split("struct SilkPortraitVinyl:", 1)[1]
    layers = player.split("private func record(", 1)[0].split(".overlay(alignment: .topLeading)")
    require(len(layers) >= 3 and "record(diameter:" in layers[1] and "InteractiveCover(" in layers[2],
            "Silk record and interactive page must each use the viewport as their origin")


def rotation():
    policy = source("App/PlayerOrientation")
    require("router.isPlayerPresented && router.playerHasEntered && !router.playerPanelPresented" in policy
            and "allowLandscape ? .allButUpsideDown : .portrait" in policy, "Portrait outside main player")
    require("router.playerPanelPresented = shown" in source("Features/Player/PlayerScreen")
            and "router.playerPanelPresented = shown" in source("Features/Studio/StudioPlayer"), "Portrait player menus")
    require("if !open && router.playerHasEntered" in source("Features/Player/PlayerLayer"), "Restore on close")
    require("!lift.settled && router.playerHasEntered" in source("Features/Player/PlayerLayer"), "Restore during a drag")

def outputs():
    for path in ["Player/MiniPlayer", "Studio/StudioMini", "Radio/RadioMiniBar"]:
        bar = source("Features/" + path).split("struct StudioOutput:", 1)[0]
        require(not re.search(r"\b(?:OutputPill|RoutePicker|StudioOutput)\(", bar), "Unexpected mini output in " + path)
    for path, button in [("Player/PlayerScreen", "OutputPill("), ("Player/SilkPlayer", "OutputPill("),
                         ("Studio/StudioPlayer", "StudioOutput("), ("Radio/RadioPlayerScreen", "OutputPill(")]:
        require(button in source("Features/" + path), "Missing full player output in " + path)

def parity():
    menu = source("Features/Player/PlayerActions")
    for action in ("DislikeButton(", "LikeButton(", "RoundShareButton(", "present(.playlist)", "present(.lyrics)"):
        require(action in menu, "Missing shared music action " + action)
    for path in ("Player/PlayerFocus", "Player/SilkPlayer"):
        column = source("Features/" + path)
        require("PlayerColumn {" in column and "InlinePlayerLyrics(model:" in column, "Short landscape layout " + path)
    require("coverFocus: $coverFocus" in source("Features/Studio/StudioPlayer") and
            "title: .coverFocus" in source("Features/Studio/StudioTrackPanel"), "Studio cover carousel")
    for path in ("Home/HomeScreen", "Studio/StudioHome"):
        home = source("Features/" + path)
        require("homeStatusClearance, true" in home and "ArtistRadioViewport()" in home,
                "Local status clearance and portrait visibility " + path)
    for path in ("Studio/StudioLibrary", "Library/LibraryShelves", "Studio/StudioCollectionHero"):
        require("SmartArtwork(" in source("Features/" + path), "Shared smart art " + path)
    for path in ("Player/ArtistScreen", "Studio/StudioCollectionHero"):
        require("ArtistPortrait(" in source("Features/" + path), "Shared profile gallery " + path)
    for path in ("Player/PlayerScreen", "Studio/StudioPlayer"):
        require("PlayerSpacing.firstSection(" in source("Features/" + path), "Portrait lyrics preview " + path)
    portrait = source("Features/Player/ArtistPortrait")
    require(".overlay { captionBlur.padding(.top, max(0, height - 48)) }" in portrait and ".mask {" in portrait,
            "Blend the portrait and its material without masking artist details")
    backdrop = source("SharedUI/AppBackground").split("struct PlayerBackdrop:", 1)[1]
    require(backdrop.index("design == .neon") < backdrop.index("!appearance.isAdaptive"), "Neon has no app photo")
    neon = backdrop.split("design == .neon", 1)[1].split("else if design == .milk", 1)[0]
    require("appearance.isAdaptive ? theme.coverTones : nil" in neon and "ToneCurve(" in neon
            and "WallpaperView(" not in neon and "Gradient(" not in neon, "Solid Neon player surface")
    player = source("Features/Player/PlayerHeader").split("struct PlayerScrollEdge", 1)[1]
    studio = source("Features/Studio/StudioComponents").split("case .player:", 1)[1].split("case .navigation:", 1)[0]
    require(".playerTopBar" in player and ".playerTopBar" in studio and ".floatingTopBar" not in player,
            "Music, radio and Studio players scroll beneath the header")
    bar = source("SharedUI/ScrollHeader").split("private struct PlayerTopBar", 1)[1].split("private struct", 1)[0]
    require(".overlay(alignment: .top)" in bar and ".offset(y: compact ? 0 : -travel)" in bar,
            "Keep the full player viewport and move controls with the artwork")
    clock = source("Features/Player/SeekBar").split("private func clock(", 1)[1].split("private func bar(", 1)[0]
    require(".background" not in clock, "Keep elapsed and remaining time transparent in every design")
    require("fadesAtSides" not in "".join(source(path) for path in
            ("SharedUI/CoverShelf", "Features/Home/HomeScreen", "Features/Search/SearchFilter")),
            "No side fades on the carousels or source chips")
    require(".padding(.bottom, max(0, barHeight))" in source("SharedUI/ScrollHeader")
            and ".clearsBars()" not in source("SharedUI/ScreenScaffold").split("struct TabScaffold")[1],
            "Keep dock clearance inside tab content, never on the outer viewport")
    require(".background" not in source("Features/Player/PlayerDetails").split("struct PlayerTextContrast:")[1]
            and "AeroTransportGlass" not in source("Features/Player/PlayerArtwork")
            and ".background { BlockSlot() }" not in source("Features/Player/PlayerScreen")
            and "Capsule().fill" not in source("Features/Player/RoutePicker"),
            "No backing plates on credits, side transport controls or output route")
    require(".offset(y: -offset)" in source("Features/Player/PlayerSheet"),
            "Anchor the background to the same presentation sample as the moving clip")

if __name__ == "__main__":
    for check in (scroll, edges, tiles, vinyl, rotation, outputs, parity):
        if len(sys.argv) == 1 or check.__name__ in sys.argv[1:]:
            check()
            print("ok    " + check.__name__)
