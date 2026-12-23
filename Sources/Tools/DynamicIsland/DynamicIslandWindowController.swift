import AppKit
import Foundation

final class DynamicIslandPanel: NSPanel, NSDraggingDestination {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    // The window is a fallback destination even when a native control owns the hit view.
    func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        (contentView as? DynamicIslandContentView)?.draggingEntered(sender) ?? []
    }

    func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation {
        (contentView as? DynamicIslandContentView)?.draggingUpdated(sender) ?? []
    }

    func draggingExited(_ sender: NSDraggingInfo?) {
        (contentView as? DynamicIslandContentView)?.draggingExited(sender)
    }

    func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        (contentView as? DynamicIslandContentView)?.performDragOperation(sender) ?? false
    }
}


/// Manages the floating `DynamicIslandPanel` window and animates state/geometry transitions.
public final class DynamicIslandWindowController {
    private weak var manager: DynamicIslandManager?
    private let panel: DynamicIslandPanel
    private let contentView: DynamicIslandContentView

    public var currentPanelFrame: NSRect { panel.frame }

    var hasOpenEditor: Bool { contentView.hasOpenEditor }

    var blocksAutomaticCollapse: Bool { contentView.blocksAutomaticCollapse }
    var isPointerOverPill: Bool { contentView.containsPointer }

    public var currentCollapsedPillWidth: CGFloat {
        contentView.currentGeometry.pillSize.width
    }

    public init(manager: DynamicIslandManager) {
        self.manager = manager
        self.contentView = DynamicIslandContentView(manager: manager)

        let initialFrame = Self.computeCurrentGeometry(for: manager, contentView: contentView)?.panelFrame
            ?? NSRect(x: 400, y: 800, width: 256, height: 36)

        let panel = DynamicIslandPanel(
            contentRect: initialFrame,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.minSize = NSSize(width: 120, height: 24)
        panel.contentMinSize = NSSize(width: 120, height: 24)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue + 1)
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        panel.isMovable = false
        panel.acceptsMouseMovedEvents = true
        panel.hidesOnDeactivate = false
        panel.becomesKeyOnlyIfNeeded = true
        panel.contentView = contentView
        panel.registerForDraggedTypes([.fileURL])
        self.panel = panel
    }

    public func showIsland() {
        syncState(animated: false)
        panel.orderFrontRegardless()
    }

    public func ensureVisible() {
        panel.orderFrontRegardless()
    }

    public func hideIsland() {
        cancelPendingHoverExpansion()
        contentView.dismissTrackedMenu()
        panel.orderOut(nil)
    }

    func cancelPendingHoverExpansion() {
        contentView.cancelPendingHoverExpansion()
    }

    public func refreshContents() {
        contentView.refreshTelemetry()
        if let manager, manager.state == .collapsed,
           let newGeom = Self.computeCurrentGeometry(for: manager, contentView: contentView),
           (abs(contentView.currentGeometry.pillSize.width - newGeom.pillSize.width) >= 6
            || contentView.currentGeometry.collapsedCountdownCardRect?.size != newGeom.collapsedCountdownCardRect?.size
            || contentView.currentGeometry.collapsedShelfRect?.size != newGeom.collapsedShelfRect?.size) {
            syncState(animated: true)
        }
    }

    public func setExternalDropHighlight(_ active: Bool) {
        contentView.setExternalDropHighlight(active)
    }

    func applyMaterial(_ material: DynamicIslandMaterial) {
        contentView.applyMaterial(material)
    }

    public func syncState(animated: Bool) {
        guard let manager else { return }
        let shouldAnimate = animated && ToolAppearance.allowsMotion && panel.isVisible
        contentView.applyState(manager.state, animated: shouldAnimate)

        guard let geometry = Self.computeCurrentGeometry(for: manager, contentView: contentView) else {
            return
        }
        let geometryChanged = contentView.currentGeometry != geometry || panel.frame != geometry.panelFrame
        guard geometryChanged || !shouldAnimate else { return }
        contentView.applyGeometry(geometry, animated: shouldAnimate)

        if shouldAnimate {
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.26
                context.timingFunction = ToolAppearance.timing
                context.allowsImplicitAnimation = true
                panel.animator().setFrame(geometry.panelFrame, display: true)
            }
        } else {
            panel.setFrame(geometry.panelFrame, display: true)
        }
    }

    private static func computeCurrentGeometry(
        for manager: DynamicIslandManager,
        contentView: DynamicIslandContentView
    ) -> IslandGeometry? {
        guard let screen = NSScreen.main ?? NSScreen.screens.first else {
            return nil
        }
        let detectedNotch = IslandGeometry.detectNotchWidth(for: screen)
        let rawNotch = (manager.style != .floatingPill)
            ? IslandGeometry.effectiveNotchWidth(safeAreaTop: screen.safeAreaInsets.top, detectedNotchWidth: detectedNotch)
            : 0
        let notchReserved: CGFloat = (manager.state == .collapsed && rawNotch > 0) ? (rawNotch + 12) : 0
        let desiredCollapsedWidth: CGFloat = manager.collapsedCustomWidth > 0
            ? manager.collapsedCustomWidth
            : contentView.preferredCollapsedPillWidth(notchReservedWidth: notchReserved)
        let expandedCount: Int
        if manager.expandedLayout == .bento {
            expandedCount = contentView.bentoVisibleCardCount(for: manager)
        } else {
            expandedCount = manager.activeExpandedCardCount
        }
        return IslandGeometry.compute(
            screenFrame: screen.frame,
            safeAreaTop: screen.safeAreaInsets.top,
            notchWidth: detectedNotch,
            style: manager.style,
            state: manager.state,
            expandedCardCount: expandedCount,
            hasFileShelf: manager.isFileShelfVisible,
            showFooter: manager.isFeatureEnabled(.clipboardHistory) && manager.expandedLayout != .bento,
            collapsedDesiredWidth: desiredCollapsedWidth,
            expandedLayout: manager.expandedLayout,
            floatingTopInset: screen.frame.maxY - screen.visibleFrame.maxY,
            expandedBottomInset: screen.visibleFrame.minY - screen.frame.minY + 8,
            collapsedFileCount: manager.isFeatureEnabled(.fileShelf) ? manager.droppedFiles.count : 0,
            collapsedCountdownWidth: contentView.preferredCollapsedCountdownWidth()
        )
    }
}
