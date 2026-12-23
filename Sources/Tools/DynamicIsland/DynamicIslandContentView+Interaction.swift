import AppKit
import UniformTypeIdentifiers

extension DynamicIslandContentView {
    // MARK: - Mouse Hover & Click

    public override func updateTrackingAreas() {
        super.updateTrackingAreas()
        let rect = currentGeometry.interactionRect(for: effectivePillRect())
        if let trackingArea {
            guard trackingArea.rect != rect else { return }
            removeTrackingArea(trackingArea)
        }
        let area = NSTrackingArea(
            rect: rect,
            options: [.mouseEnteredAndExited, .mouseMoved, .activeAlways],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        trackingArea = area
    }

    var blocksAutomaticCollapse: Bool {
        trackedMenu != nil || containsPointer
            || (window?.isKeyWindow == true && shelfFolderPath.currentEditor() != nil)
    }

    var containsPointer: Bool {
        guard let window, window.isVisible else { return false }
        let mouseInWindow = window.convertPoint(fromScreen: NSEvent.mouseLocation)
        let point = convert(mouseInWindow, from: nil)
        let pill = effectivePillRect()
        if displayedState == .collapsed, !currentGeometry.isTopAttached {
            return makeCapsule(in: pill).contains(point)
        }
        return currentGeometry.interactionRect(for: pill).contains(point)
    }

    func makeCapsule(in rect: NSRect) -> CGPath {
        let radius = min(rect.width, rect.height) / 2
        return CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil)
    }

    public override func mouseEntered(with event: NSEvent) { updateHoverExpansion() }
    public override func mouseMoved(with event: NSEvent) { updateHoverExpansion() }

    func updateHoverExpansion() {
        guard containsPointer else { cancelPendingHoverExpansion(); return }
        hoverOutWorkItem?.cancel()
        hoverOutWorkItem = nil
        guard hoverInWorkItem == nil, let manager, manager.isEnabled, manager.hoverToExpand,
              manager.state != .expanded, NSEvent.pressedMouseButtons == 0 else { return }

        let item = DispatchWorkItem { [weak self] in
            guard let self else { return }
            hoverInWorkItem = nil
            guard let manager = self.manager, manager.isEnabled, manager.hoverToExpand,
                  manager.state != .expanded, NSEvent.pressedMouseButtons == 0,
                  containsPointer else { return }
            manager.expand()
        }
        hoverInWorkItem = item
        DispatchQueue.main.asyncAfter(deadline: .now() + manager.hoverDelay, execute: item)
    }

    func cancelPendingHoverExpansion() {
        hoverInWorkItem?.cancel()
        hoverInWorkItem = nil
    }

    public override func mouseExited(with event: NSEvent) {
        cancelPendingHoverExpansion()
        scheduleHoverCollapse()
    }

    func scheduleHoverCollapse() {
        guard trackedMenu == nil,
              let manager, manager.state == .expanded, !manager.isPinned,
              !manager.isExternalFileDragActive, !manager.isInternalDragInProgress else {
            return
        }
        hoverOutWorkItem?.cancel()
        let item = DispatchWorkItem { [weak self] in
            guard let self else { return }
            hoverOutWorkItem = nil
            self.manager?.collapse(force: false)
        }
        hoverOutWorkItem = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35, execute: item)
    }

    public override func mouseDown(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        guard currentGeometry.interactionRect(for: effectivePillRect()).contains(point) else {
            return
        }
        if let manager, manager.state != .expanded {
            manager.expand()
            return
        }
        super.mouseDown(with: event)
    }

    @objc func openLayoutEditor(_ sender: NSButton) {
        manager?.openLayoutEditor(from: sender)
    }

    // MARK: - Drag & Drop

    func canReceiveFiles(from sender: NSDraggingInfo) -> Bool {
        guard manager?.isFeatureEnabled(.fileShelf) == true,
              !(sender.draggingSource is ShelfFileDragView),
              sender.draggingSourceOperationMask.contains(.copy) else { return false }
        let point = convert(sender.draggingLocation, from: nil)
        return currentGeometry.interactionRect(for: effectivePillRect()).contains(point)
            || (!collapsedShelf.isHidden && collapsedShelf.frame.contains(point))
    }

    public override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        draggingUpdated(sender)
    }

    public override func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation {
        let accepted = canReceiveFiles(from: sender) && sender.draggingPasteboard.canReadObject(
            forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]
        )
        if isDragHighlighted != accepted { setExternalDropHighlight(accepted) }
        return accepted ? .copy : []
    }

    public override func draggingExited(_ sender: NSDraggingInfo?) {
        setExternalDropHighlight(false)
    }

    public override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        defer { setExternalDropHighlight(false) }
        guard canReceiveFiles(from: sender), let manager else { return false }
        let options: [NSPasteboard.ReadingOptionKey: Any] = [.urlReadingFileURLsOnly: true]
        guard let urls = sender.draggingPasteboard.readObjects(forClasses: [NSURL.self], options: options) as? [URL],
              !urls.isEmpty else { return false }
        manager.addDroppedFiles(urls)
        return true
    }


    // MARK: - Button Actions

    @objc func handleManageBookmarks(_ sender: NSButton) {
        webBookmarksWindow.show(from: sender)
        presentedBookmarks = webBookmarksWindow.window
    }

    @objc func handleOpenBookmark(_ sender: NSButton) {
        guard webBookmarks.indices.contains(sender.tag) else { return }
        if !webBookmarksWindow.openBookmark(webBookmarks[sender.tag]) {
            manager?.showHUD(title: L10n.text("island.cannotOpenBookmark", "无法打开书签"), detail: webBookmarks[sender.tag].title, symbolName: "bookmark")
        }
    }

    @objc func handleOpenCalendar(_ sender: NSButton) {
        guard let manager else { return }
        if calendarCountdown == nil {
            calendarCountdown = CalendarCountdownWindowController(manager: manager)
        }
        calendarCountdown?.show(from: sender)
    }

    @objc func handleOpenPasswordBook(_ sender: NSButton) {
        passwordBook.show(from: sender)
        presentedPasswordBook = passwordBook.window
    }
    @objc func handlePinTapped(_ sender: Any?) { manager?.togglePin() }
    @objc func handleOpenMainWindow(_ sender: Any?) { manager?.openMainWindow() }
    @objc func openShelfFolder(_ sender: NSTextField) {
        let path = (sender.stringValue as NSString).expandingTildeInPath
        guard path.hasPrefix("/") else {
            showShelfFolderError(sender)
            return
        }

        let url = URL(fileURLWithPath: path, isDirectory: true)
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: url.path, isDirectory: &isDirectory),
              isDirectory.boolValue, NSWorkspace.shared.open(url) else {
            showShelfFolderError(sender)
            return
        }

        window?.makeFirstResponder(nil)
        window?.resignKey()
        manager?.collapse(force: false)
    }

    func showShelfFolderError(_ sender: NSTextField) {
        let message = L10n.text("island.folderPathInvalid", "无法打开文件夹，请检查路径")
        NSAccessibility.post(element: sender, notification: .announcementRequested, userInfo: [
            .announcement: message,
            .priority: NSAccessibilityPriorityLevel.high.rawValue
        ])
        NSSound.beep()
        sender.selectText(nil)
    }

    @objc func handleCollapseTapped(_ sender: Any?) { manager?.collapse(force: true) }
    @objc func handleMuteToggle(_ sender: Any?) { manager?.toggleMute() }
    @objc func handleVolumeSliderChanged(_ sender: NSSlider) { manager?.setVolume(Float(sender.doubleValue)) }
    @objc func handleKeepAwakeToggle(_ sender: Any?) { manager?.toggleKeepAwake() }
    @objc func handleTimerToggle(_ sender: Any?) { manager?.toggleFocusTimer() }
    @objc func handleTimerReset(_ sender: Any?) { manager?.resetFocusTimer() }
    @objc func handlePreset5(_ sender: Any?) { manager?.setFocusDuration(minutes: 5) }
    @objc func handlePreset15(_ sender: Any?) { manager?.setFocusDuration(minutes: 15) }
    @objc func handlePreset25(_ sender: Any?) { manager?.setFocusDuration(minutes: 25) }
    @objc func handleOpenShelfFile(_ sender: Any?) { manager?.openSelectedDroppedFile() }
    @objc func handleShareShelfFiles(_ sender: NSView) { manager?.shareDroppedFiles(from: sender) }
    @objc func handleRemoveSelectedShelfFile(_ sender: Any?) { manager?.removeSelectedDroppedFile() }
    @objc func handleClearShelf(_ sender: Any?) { manager?.clearDroppedFiles() }
    func dismissTrackedMenu() {
        trackedMenu?.cancelTracking()
    }

    @objc func handleShowClipboardHistory(_ sender: NSButton) {
        guard let manager, sender.window != nil,
              manager.isFeatureEnabled(.clipboardHistory), trackedMenu == nil else { return }

        let menu = NSMenu(title: L10n.text("island.clipboardHistory", "剪贴板历史"))
        menu.autoenablesItems = false
        menu.minimumWidth = 220

        if manager.clipboardEntries.isEmpty {
            let item = NSMenuItem(title: L10n.text("island.noClipboardHistory", "暂无剪贴板历史"), action: nil, keyEquivalent: "")
            item.isEnabled = false
            menu.addItem(item)
        } else {
            for (index, entry) in manager.clipboardEntries.enumerated() {
                let item = NSMenuItem(
                    title: entry.preview,
                    action: #selector(handleCopyHistoryEntry(_:)),
                    keyEquivalent: ""
                )
                item.target = self
                item.representedObject = entry.id
                item.state = index == manager.clipboardHistoryIndex ? .on : .off
                menu.addItem(item)
            }
        }

        trackMenu(menu, from: sender)
    }

    func trackMenu(_ menu: NSMenu, from sender: NSButton) {
        hoverOutWorkItem?.cancel()
        hoverOutWorkItem = nil
        trackedMenu = menu
        let lowerEdge = sender.isFlipped ? sender.bounds.maxY : sender.bounds.minY
        menu.popUp(positioning: nil, at: NSPoint(x: sender.bounds.minX, y: lowerEdge), in: sender)
        trackedMenu = nil

        if !containsPointer { scheduleHoverCollapse() }
    }

    @objc func handleCopyHistoryEntry(_ sender: NSMenuItem) {
        guard let id = sender.representedObject as? UUID else { return }
        manager?.copyClipboardItem(id: id)
    }

    @objc func handlePrevClipboard(_ sender: Any?) { manager?.selectPreviousClipboard() }
    @objc func handleNextClipboard(_ sender: Any?) { manager?.selectNextClipboard() }
    @objc func handleCopyClipboard(_ sender: Any?) {
        guard let manager, !manager.clipboardEntries.isEmpty else { return }
        manager.copyCurrentClipboardItem()
        manager.showHUD(title: L10n.text("island.copiedFromHistory", "已复制历史记录"), detail: manager.currentClipboardItem, symbolName: "doc.on.clipboard.fill", duration: 1.8)
    }
}

