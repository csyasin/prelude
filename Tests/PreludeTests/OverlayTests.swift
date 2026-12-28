import AppKit
import XCTest
import PreludeCore
@testable import Prelude

final class OverlayTests: XCTestCase {
    func testIslandFollowsCameraGapAndUsesGlobalScreenCoordinates() {
        let placement = OverlayPlacement(screen: CGRect(x: -1600, y: 200, width: 1600, height: 1000),
                                         topInset: 36,
                                         left: CGRect(x: -1600, y: 1164, width: 680, height: 36),
                                         right: CGRect(x: -720, y: 1164, width: 720, height: 36))
        XCTAssertEqual(placement.frame.midX, -820)
        XCTAssertEqual(placement.frame.maxY, 1200)
        XCTAssertTrue(placement.metrics.hasNotch)
        XCTAssertEqual(placement.metrics.notchWidth, 200)
        XCTAssertEqual(placement.metrics.notchDepth, 36)
        XCTAssertEqual(placement.metrics.maximumWidth, 648)
    }

    func testNonNotchedDisplayUsesScreenCenter() {
        let placement = OverlayPlacement(screen: CGRect(x: 2048, y: -600, width: 640, height: 480),
                                         topInset: 0, left: .zero, right: .zero)
        XCTAssertFalse(placement.metrics.hasNotch)
        XCTAssertEqual(placement.frame.midX, 2368)
        XCTAssertEqual(placement.frame.maxY, -120)
        XCTAssertEqual(placement.metrics.maximumWidth, 584)
    }

    private func group(size: Int) throws -> Configuration {
        let keys = (32...126).map { String(UnicodeScalar($0)!) }.filter(SequenceKey.isValid)
        let actions = keys.prefix(size).map { key in
            "    \(key == " " ? "<space>" : key) Item : true"
        }
        return try Configuration.parse((["g Group"] + actions).joined(separator: "\n"))
    }

    @MainActor
    func testIslandKeepsBalancedColumnsWhenMoreHostSpaceIsAvailable() throws {
        for (count, columns) in [(11, [6, 5]), (26, [13, 13])] {
            let config = try group(size: count)
            XCTAssertEqual(config.largestGroupSize, count)
            let placement = OverlayPlacement(screen: CGRect(x: 0, y: 0, width: 1920, height: 1080),
                                             topInset: 0, left: .zero, right: .zero, largestGroupSize: count)
            let menu = MenuCatalog(config).page(at: ["g"]).islandLayout(for: placement.metrics)
            XCTAssertEqual(menu.columns.map(\.count), columns)
            XCTAssertEqual(menu.grid.scale, 1)
            XCTAssertLessThanOrEqual(menu.grid.height, placement.metrics.availableRowsHeight)
            if count == 26 { XCTAssertGreaterThan(placement.frame.height, 640) }
        }
    }

    @MainActor
    func testDenseMenusFitSmallScreensWithoutDroppingOrReorderingKeys() throws {
        let config = try group(size: 68)
        let expected = config.bindings.map(\.sequence)
        XCTAssertEqual(expected.count, 68)
        let page = MenuCatalog(config).page(at: ["g"])
        func check(_ grid: MenuGrid, width: CGFloat, height: CGFloat) {
            XCTAssertEqual(grid.columns.flatMap { $0.map(\.path) }, expected)
            XCTAssertGreaterThan(grid.scale, 0)
            XCTAssertLessThanOrEqual(grid.scale, 1)
            XCTAssertLessThanOrEqual(grid.height, height + 0.001)
            let columnCount = CGFloat(grid.columns.count)
            let minWidth = MenuGrid.minimumColumnWidth * columnCount + MenuGrid.columnGap * (columnCount - 1)
            XCTAssertLessThanOrEqual(minWidth * grid.scale, width + 0.001)
        }
        for (width, height) in [(1440, 900), (1024, 768), (800, 600), (640, 480)] {
            let screen = CGRect(x: 0, y: 0, width: width, height: height)
            let placement = OverlayPlacement(screen: screen, topInset: 0, left: .zero, right: .zero,
                                             largestGroupSize: config.largestGroupSize)
            XCTAssertTrue(screen.contains(placement.frame))
            let island = page.islandLayout(for: placement.metrics)
            XCTAssertGreaterThan(island.columns.count, 2)
            check(island.grid, width: island.width - 2 * IslandMenuLayout.sideInset,
                  height: placement.metrics.availableRowsHeight)
            let available = screen.insetBy(dx: 24, dy: 24).size
            let hud = page.hudLayout(available: available)
            let header = HUDMenuLayout.inset + HUDMenuLayout.headerHeight + HUDMenuLayout.spacing
            check(hud.grid, width: hud.width - 2 * HUDMenuLayout.inset,
                  height: available.height - header - HUDMenuLayout.bottomInset)
        }
    }

    @MainActor
    func testPageCacheIsScopedToConfigurationAndLayoutFollowsScreen() throws {
        let config = try Configuration.parse("s System\n    a Audio\n        x A Very Long Action [flash] : true")
        let menu = MenuCatalog(config)
        let page = menu.page(at: ["s", "a"])
        XCTAssertEqual(page.labels, ["System", "Audio"])
        XCTAssertTrue(page === menu.page(at: ["s", "a"]))
        XCTAssertFalse(page === menu.page(at: []))
        XCTAssertFalse(page === MenuCatalog(config).page(at: ["s", "a"]))
        guard case .huge("flash") = page.icons.values.first else { return XCTFail("Missing explicit icon") }

        let narrow = IslandScreenMetrics(notchWidth: 0, notchDepth: 12, maximumWidth: 240)
        let wide = IslandScreenMetrics(notchWidth: 180, notchDepth: 32, maximumWidth: 648, hasNotch: true)
        XCTAssertEqual(page.islandLayout(for: narrow).width, 240)
        XCTAssertGreaterThan(page.islandLayout(for: wide).width, 240)
        XCTAssertEqual(page.islandLayout(for: wide).centerGap, 200)
        XCTAssertEqual(page.hudLayout(available: CGSize(width: 160, height: 600)).width, 160)
        XCTAssertGreaterThan(page.hudLayout(available: CGSize(width: 420, height: 600)).width, 160)
    }

    func testLightPressureCompletesShortTapAndHoldsLongPress() {
        var pressure = LightPressure()
        XCTAssertEqual(pressure.value(at: 0), 0)
        pressure.setPressed(true, at: 0)
        pressure.setPressed(false, at: 0.02)
        XCTAssertTrue(pressure.isChanging(at: 0.04))
        XCTAssertEqual(pressure.value(at: 0.105), 1, accuracy: 0.001)
        let halfway = pressure.value(at: 0.33)
        XCTAssertTrue((0.01...0.99).contains(halfway))
        pressure.setPressed(true, at: 0.33)
        XCTAssertEqual(pressure.value(at: 0.33), halfway)
        XCTAssertEqual(pressure.value(at: 4), 1)
        XCTAssertFalse(pressure.isChanging(at: 4))
        pressure.setPressed(false, at: 4)
        XCTAssertTrue(pressure.isChanging(at: 4.2))
        XCTAssertEqual(pressure.value(at: 4.7), 0)
        XCTAssertFalse(pressure.isChanging(at: 4.7))
    }

    @MainActor
    func testEdgeLightLimitsResolutionAndStopsWhenDetached() {
        XCTAssertEqual(EdgeLightSurface.renderSize(for: CGSize(width: 3840, height: 2160)),
                       CGSize(width: 1280, height: 720))
        XCTAssertEqual(EdgeLightSurface.renderSize(for: CGSize(width: 900, height: 1440)),
                       CGSize(width: 800, height: 1280))
        let view = EdgeLightSurface(frame: CGRect(x: 0, y: 0, width: 800, height: 600))
        view.configure(active: true, reduceMotion: false, pressed: false)
        XCTAssertTrue(view.isPaused)
        view.configure(active: true, reduceMotion: false, pressed: true)
        XCTAssertEqual(view.preferredFramesPerSecond, 60)
        view.configure(active: true, reduceMotion: true, pressed: true)
        XCTAssertTrue(view.isPaused)
        view.configure(active: false, reduceMotion: false, pressed: false)
        XCTAssertTrue(view.isPaused)
    }
}
