import AppKit
import Foundation

extension DynamicIslandTests {
    static func testNotchGeometry() {
        let screen = NSRect(x: 0, y: 0, width: 1512, height: 982)

        let collapsed = IslandGeometry.compute(
            screenFrame: screen,
            safeAreaTop: 37,
            notchWidth: 180,
            style: .auto,
            state: .collapsed
        )
        check(collapsed.isTopAttached, "Notch screen in .auto mode should attach to top")
        check(collapsed.earRadius == 10, "Top-attached notch should have 10pt concave ear radius")
        check(collapsed.panelFrame.maxY == screen.maxY, "Top-attached collapsed island should flush with top edge")
        check(collapsed.notchReservedWidth == 192, "Notched screen with 180pt notch should reserve 192pt center gap")
        check(collapsed.pillSize.width >= 288, "Collapsed notch island should wrap notch gap with symmetric wings")
        check(collapsed.pillSize.height == 37, "Collapsed notch height should match safeAreaTop 37")
        check(abs(collapsed.panelFrame.midX - screen.midX) <= 1.0, "Collapsed island should be horizontally centered")

        let collapsedFallback = IslandGeometry.compute(
            screenFrame: screen,
            safeAreaTop: 37,
            notchWidth: nil,
            style: .auto,
            state: .collapsed
        )
        check(collapsedFallback.notchReservedWidth == 204, "Notched screen without auxiliary area should reserve fallback 204pt center gap")

        let collapsedManualWide = IslandGeometry.compute(
            screenFrame: screen,
            safeAreaTop: 37,
            notchWidth: 180,
            style: .auto,
            state: .collapsed,
            collapsedDesiredWidth: 480
        )
        check(collapsedManualWide.pillSize.width == 480, "Collapsed notch island should respect custom 480pt width")
        check(collapsedManualWide.notchReservedWidth == 192, "Wide collapsed notch island should preserve 192pt center notch gap")

        let expanded = IslandGeometry.compute(
            screenFrame: screen,
            safeAreaTop: 37,
            notchWidth: 180,
            style: .auto,
            state: .expanded
        )
        check(expanded.pillSize.width == 512, "Expanded pill width should be 512 when 3x3 shelf + left cards are active")
        check(expanded.expandedContentTopInset == 37, "Expanded notch island should clear the 37pt camera cutout")
        check(expanded.pillSize.height == 353, "Expanded pill height should include 37pt camera clearance + 316pt content")
        check(expanded.cornerRadius == 24, "Expanded corner radius should be 24")
    }

    static func testHUDSafeArea() {
        let screen = NSRect(x: 1440, y: -120, width: 1512, height: 982)
        let state = DynamicIslandState.hud(title: "已复制", detail: "剪贴板内容", symbolName: "doc.on.clipboard.fill")
        let safeTop: CGFloat = 37.5
        let notchBottom = screen.maxY - safeTop

        for style in DynamicIslandStyle.allCases {
            let hud = IslandGeometry.compute(
                screenFrame: screen, safeAreaTop: safeTop, notchWidth: 180, style: style, state: state
            )
            let pillTop = hud.panelFrame.minY + hud.pillRect.maxY
            let rowTop = pillTop - hud.hudContentTopInset
            let rowBottom = rowTop - IslandGeometry.hudRowHeight
            check(rowTop < notchBottom, "HUD content should be below the camera cutout for \(style)")
            check(rowBottom >= hud.panelFrame.minY + hud.pillRect.minY,
                  "The full HUD row should fit inside the pill for \(style)")
            check(hud.pillSize.width == 308, "The HUD should keep its width for \(style)")
            if style == .floatingPill {
                check(hud.hudContentTopInset == 0, "The floating HUD should move its entire pill below the cutout")
            } else {
                check(pillTop == screen.maxY, "The attached HUD should remain anchored to the top edge")
            }
        }

        let noNotch = IslandGeometry.compute(
            screenFrame: screen, safeAreaTop: 0, notchWidth: nil, style: .auto, state: state
        )
        check(noNotch.hudContentTopInset == 0, "A screen without a notch should not reserve a camera band")
        check(noNotch.pillSize.height == IslandGeometry.hudRowHeight, "The HUD remains compact without a notch")
    }

    static func testCustomExpandedLayout() {
        let screen = NSRect(x: 0, y: 0, width: 1512, height: 982)
        let order = IslandExpandedCard.restoredOrder(from: ["shelf", "shelf", "unknown", "focus"])
        check(order == [.shelf, .focus, .performance, .audio, .serverConnections, .calendar, .bookmarks, .lanTransfer, .shortcutCommands],
              "Saved layouts should keep unique cards and append new cards")
        check(IslandExpandedCard.restoredOrder(from: []) == IslandExpandedCard.allCases,
              "An existing installation should keep the default order")
        check(IslandExpandedLayout.grid.gridRows(for: order) == [[.shelf, .focus], [.performance, .audio], [.serverConnections, .calendar],
                                                              [.bookmarks, .lanTransfer], [.shortcutCommands]],
              "Grid fills rows from left to right according to the saved order")
        check(IslandExpandedLayout.grid.gridRows(for: [.audio, .shelf, .focus]) == [[.audio, .shelf], [.focus]],
              "A grid with an odd number of active cards should include a final single-card row")

        let enabled = Set(IslandExpandedCard.allCases)
        var draft = IslandLayoutDraft.defaults
        draft.hidden.insert(.focus)
        check(!draft.visible(in: enabled).contains(.focus), "Removed cards should leave the preview")
        draft.place(.focus, nextTo: .performance)
        check(draft.visible(in: enabled).prefix(2) == [.focus, .performance] && !draft.hidden.contains(.focus),
              "Adding a card should insert it at the selected position")
        draft.place(.focus, nextTo: .audio, after: true)
        check(draft.visible(in: enabled).prefix(3) == [.performance, .audio, .focus],
              "Dropping after a card should place the source immediately after it")
        let excludesAudio: Set<IslandExpandedCard> = enabled.subtracting([.audio])
        draft.move(.focus, by: -1, enabled: excludesAudio)
        check(draft.visible(in: excludesAudio).first == .focus && draft.order.contains(.audio),
              "Keyboard order should skip disabled cards without losing their saved position")
        let beforePinnedMove = draft
        draft.move(.shelf, by: -1, enabled: enabled)
        check(draft == beforePinnedMove, "Shelf position is controlled by its selected side outside the grid")
        let left = IslandGeometry.compute(screenFrame: screen, safeAreaTop: 0, notchWidth: nil,
                                          style: .auto, state: .expanded, expandedLayout: .shelfLeft)
        let right = IslandGeometry.compute(screenFrame: screen, safeAreaTop: 0, notchWidth: nil,
                                           style: .auto, state: .expanded, expandedLayout: .shelfRight)
        check(left.pillSize == right.pillSize, "Moving the shelf between sides should preserve the panel size")

        let grid = IslandGeometry.compute(screenFrame: screen, safeAreaTop: 0, notchWidth: nil,
                                          style: .auto, state: .expanded, expandedLayout: .grid)
        check(grid.pillSize == NSSize(width: 512, height: 430), "The grid should fit a shelf row and a compact row")

        let gridWithoutShelf = IslandGeometry.compute(
            screenFrame: screen, safeAreaTop: 0, notchWidth: nil, style: .auto, state: .expanded,
            expandedCardCount: 3, hasFileShelf: false, showFooter: false, expandedLayout: .grid
        )
        check(gridWithoutShelf.pillSize.height == 276, "The grid should fit two compact rows when the shelf is off")

        for layout in IslandExpandedLayout.allCases {
            let full = IslandGeometry.compute(
                screenFrame: screen, safeAreaTop: 0, notchWidth: nil, style: .auto, state: .expanded,
                expandedCardCount: 9, expandedLayout: layout
            )
            let moreCards = IslandGeometry.compute(
                screenFrame: screen, safeAreaTop: 0, notchWidth: nil, style: .auto, state: .expanded,
                expandedCardCount: 30, expandedLayout: layout
            )
            check(full.pillSize.height == moreCards.pillSize.height && full.pillSize.height <= 438,
                  "Adding tools must grow only the scrollable content in the \(layout) layout")
        }
        let shortScreen = NSRect(x: 0, y: 80, width: 1024, height: 360)
        let bounded = IslandGeometry.compute(
            screenFrame: shortScreen, safeAreaTop: 0, notchWidth: nil, style: .floatingPill, state: .expanded,
            expandedCardCount: 12, expandedLayout: .grid, floatingTopInset: 26, expandedBottomInset: 40
        )
        check(bounded.panelFrame.minY >= shortScreen.minY + 40 && bounded.panelFrame.maxY <= shortScreen.maxY - 26,
              "The expanded window must respect the menu bar and bottom inset on short screens")
    }

    static func testExpandedInteractionRect() {
        let geometry = IslandGeometry.compute(
            screenFrame: NSRect(x: 0, y: 0, width: 1512, height: 982),
            safeAreaTop: 37, notchWidth: 180, style: .notch, state: .expanded
        )
        let duringResize = NSRect(x: 26, y: 22, width: 420, height: 244)
        let interactionRect = geometry.interactionRect(for: duringResize)
        check(interactionRect.contains(NSPoint(x: duringResize.midX, y: duringResize.midY)),
              "The pointer in the card area should be treated as inside the panel")
        check(interactionRect.contains(NSPoint(x: duringResize.minX - 5, y: duringResize.maxY - 1)),
              "The pointer on the notch shoulder should be treated as inside the panel")
        check(!interactionRect.contains(NSPoint(x: duringResize.midX, y: duringResize.minY - 1)),
              "The pointer below the panel should be treated as outside")
        check(!interactionRect.contains(NSPoint(x: duringResize.midX, y: duringResize.maxY + 1)),
              "Tracking should follow the visible panel during a resize")
    }

    static func testAdaptiveExpandedGeometry() {
        let screen = NSRect(x: 0, y: 0, width: 1920, height: 1080)

        let noShelfTwoCards = IslandGeometry.compute(
            screenFrame: screen,
            safeAreaTop: 0,
            notchWidth: nil,
            style: .auto,
            state: .expanded,
            expandedCardCount: 2,
            hasFileShelf: false,
            showFooter: true
        )
        check(noShelfTwoCards.pillSize.width == 456, "No-shelf 2-card layout should use 456pt width")
        check(noShelfTwoCards.pillSize.height == 192, "No-shelf 2-card layout with footer should be 192pt tall")

        let noShelfNoFooter = IslandGeometry.compute(
            screenFrame: screen,
            safeAreaTop: 0,
            notchWidth: nil,
            style: .auto,
            state: .expanded,
            expandedCardCount: 2,
            hasFileShelf: false,
            showFooter: false
        )
        check(noShelfNoFooter.pillSize.height == 162, "No-shelf 2-card layout without footer should be 162pt tall")

        let shelfOnly = IslandGeometry.compute(
            screenFrame: screen,
            safeAreaTop: 0,
            notchWidth: nil,
            style: .auto,
            state: .expanded,
            expandedCardCount: 1,
            hasFileShelf: true,
            showFooter: true
        )
        check(shelfOnly.pillSize.width == 360, "Shelf-only layout should use compact 360pt width")
        check(shelfOnly.pillSize.height == 316, "Shelf-only layout should keep 3x3 grid height")

        let zeroCardsWithFooter = IslandGeometry.compute(
            screenFrame: screen,
            safeAreaTop: 0,
            notchWidth: nil,
            style: .auto,
            state: .expanded,
            expandedCardCount: 0,
            hasFileShelf: false,
            showFooter: true
        )
        check(zeroCardsWithFooter.pillSize.width == 360, "0-card layout should use compact 360pt width")
        check(zeroCardsWithFooter.pillSize.height == 78, "0-card layout with footer should be 78pt tall")
    }

    static func testNonNotchGeometry() {
        let screen = NSRect(x: 0, y: 0, width: 1920, height: 1080)

        let autoNotch = IslandGeometry.compute(
            screenFrame: screen,
            safeAreaTop: 0,
            notchWidth: nil,
            style: .auto,
            state: .collapsed
        )
        check(autoNotch.isTopAttached, "Non-notch screen in .auto mode should render sleek top-attached notch silhouette")
        check(autoNotch.pillSize.height == 28, "Collapsed pill height on non-notch display should be slim 28pt")
        check(autoNotch.panelFrame.height <= 42, "Collapsed panel height including shadow padding should be <= 42pt")
        check(autoNotch.panelFrame.maxY == screen.maxY, "Top-attached notch should flush with top edge")

        let forcedFloating = IslandGeometry.compute(
            screenFrame: screen,
            safeAreaTop: 37,
            notchWidth: 180,
            style: .floatingPill,
            state: .collapsed
        )
        check(!forcedFloating.isTopAttached, "Explicit .floatingPill style should detach from top even on notch display")
        check(forcedFloating.panelFrame.minY + forcedFloating.pillRect.maxY == screen.maxY - 41,
              "A floating capsule should sit below the hardware camera cutout")
        let belowMenu = IslandGeometry.compute(screenFrame: screen, safeAreaTop: 0, notchWidth: nil,
            style: .floatingPill, state: .collapsed, floatingTopInset: 24)
        check(belowMenu.panelFrame.maxY == screen.maxY - 24,
              "The floating window itself must not cover the menu bar")
        check(belowMenu.panelFrame.minY + belowMenu.pillRect.maxY == screen.maxY - 28,
              "A floating capsule should sit below the menu bar on a notchless screen")
        let withFiles = IslandGeometry.compute(screenFrame: screen, safeAreaTop: 37, notchWidth: 180,
            style: .floatingPill, state: .collapsed, collapsedFileCount: 9)
        let shelf = withFiles.collapsedShelfRect!
        check(shelf.width > withFiles.pillRect.width && shelf.midX == withFiles.pillRect.midX,
              "A wide shelf should remain centered without stretching the capsule")
        check(shelf.maxY < withFiles.pillRect.minY &&
              !withFiles.interactionRect(for: withFiles.pillRect).contains(NSPoint(x: shelf.midX, y: shelf.midY)),
              "The file shelf must stay outside the capsule hover region")
        check(withFiles.panelFrame.minY + withFiles.pillRect.maxY == forcedFloating.panelFrame.minY + forcedFloating.pillRect.maxY,
              "Revealing the shelf must preserve the capsule's screen position")
        let expandedWithFiles = IslandGeometry.compute(screenFrame: screen, safeAreaTop: 37, notchWidth: 180,
            style: .floatingPill, state: .expanded, collapsedFileCount: 9)
        check(expandedWithFiles.collapsedShelfRect == nil, "The collapsed shelf should only appear when collapsed")
        check(forcedFloating.earRadius == 0, "Floating pill should have zero concave ear radius")
        check(forcedFloating.cornerRadius == forcedFloating.pillSize.height / 2.0, "Floating collapsed pill should have full capsule radius")
    }

}
