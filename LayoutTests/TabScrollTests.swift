import SwiftUI
import XCTest
@testable import Sone

/// Runs against a hosted SwiftUI scroll view, without access to the user's tracks.
@MainActor
final class TabScrollTests: XCTestCase {
    private struct Marker: UIViewRepresentable {
        let marker: Int
        func makeUIView(context: Context) -> UIView {
            let view = UIView()
            view.tag = marker
            view.backgroundColor = marker % 2 == 0 ? .black : .white
            return view
        }
        func updateUIView(_ uiView: UIView, context: Context) {}
    }

    private func settle(_ root: UIView) {
        root.layoutIfNeeded()
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.1))
        root.layoutIfNeeded()
    }

    /// Exercise SwiftUI's actual overlay layout, including the oversized record.
    func testSilkArtworkUsesViewportOrigin() {
        let engine = AudioEngineManager()
        let labels = LocalizationManager()
        for wide in [false, true] {
            let lift = PlayerLift()
            let side: CGFloat = wide ? 320 : 390
            let top: CGFloat = wide ? 0 : 125
            let page = SilkPortraitVinyl(side: side, landscape: wide, viewport: side, top: top)
                .padding(.top, top)
                .coordinateSpace(.named(ArtworkSlots.surface))
                .environmentObject(engine)
                .environmentObject(labels)
                .environmentObject(lift)
            let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 800))
            window.rootViewController = UIHostingController(rootView: page)
            window.isHidden = false
            defer { window.isHidden = true }
            settle(window)
            let expected = SilkArc(side: side, landscape: wide).coverFrame.offsetBy(dx: 0, dy: top)
            XCTAssertEqual(lift.slots.full.minX, expected.minX, accuracy: 0.5)
            XCTAssertEqual(lift.slots.full.minY, expected.minY, accuracy: 0.5)
            XCTAssertEqual(lift.slots.full.width, expected.width, accuracy: 0.5)
            XCTAssertEqual(lift.slots.full.height, expected.height, accuracy: 0.5)
        }
    }

    func testTitleAndAvatarScrollWithFirstCard() throws {
        let page = TabScroll(header: HStack(spacing: 0) {
            Marker(marker: 3141)
            Marker(marker: 3142).frame(width: 48)
        }.frame(height: 60), content: VStack(spacing: 0) {
            Marker(marker: 3143).frame(height: 180)
            Color.white.frame(height: 1800)
            Marker(marker: 3144).frame(height: 70)
            Color.clear.frame(height: 156)
        })
        let host = UIHostingController(rootView: page)
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 800))
        window.rootViewController = host
        window.isHidden = false
        defer { window.isHidden = true }
        settle(window)
        let markers = try (3141...3144).map { try XCTUnwrap(window.viewWithTag($0)) }
        func frame(_ i: Int) -> CGRect { markers[i].convert(markers[i].bounds, to: window) }
        var ancestor: UIView? = markers[2]
        while let view = ancestor, !(view is UIScrollView) { ancestor = view.superview }
        let scroll = try XCTUnwrap(ancestor as? UIScrollView)
        XCTAssertTrue(markers.allSatisfy { $0.isDescendant(of: scroll) })
        let origin = scroll.contentOffset.y
        let first = markers.indices.map { frame($0).minY }
        XCTAssertGreaterThanOrEqual(first[0], window.safeAreaInsets.top - 0.5)
        let edge = scroll.convert(scroll.bounds, to: window).minY
        XCTAssertEqual(edge, 0, accuracy: 0.5)
        func move(_ y: CGFloat) {
            scroll.setContentOffset(CGPoint(x: 0, y: y), animated: false)
            settle(window)
        }
        move(origin + 2)
        for i in 0...2 { XCTAssertEqual(frame(i).minY, first[i] - 2, accuracy: 0.5) }
        move(origin + first[2])
        XCTAssertLessThanOrEqual(frame(0).maxY, 0.5)
        XCTAssertLessThanOrEqual(frame(1).maxY, 0.5)
        XCTAssertEqual(frame(2).minY, 0, accuracy: 0.5)
        move(scroll.contentSize.height - scroll.bounds.height)
        XCTAssertLessThanOrEqual(frame(3).maxY, window.bounds.height - 155)
        XCTAssertGreaterThan(frame(3).minY, 0)
        move(origin)
        for i in 0...2 { XCTAssertEqual(frame(i).minY, first[i], accuracy: 0.5) }
    }
}
