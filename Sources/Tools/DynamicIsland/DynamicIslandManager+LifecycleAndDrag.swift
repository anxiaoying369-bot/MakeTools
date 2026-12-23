import AppKit
import Foundation

extension DynamicIslandManager {
    // MARK: - Feature Toggles

    public func isFeatureEnabled(_ feature: DynamicIslandFeature) -> Bool {
        featureStates[feature] ?? feature.defaultEnabled
    }

    public func setFeature(_ feature: DynamicIslandFeature, enabled: Bool) {
        featureStates[feature] = enabled
        UserDefaults.standard.set(enabled, forKey: DefaultsKey.featurePrefix + feature.rawValue)

        if !enabled {
            if feature == .keepAwake {
                _ = keepAwakeController.setActive(false)
            } else if feature == .focusTimer {
                focusTimer.pause()
                syncFocusTicker()
            } else if feature == .fileShelf {
                endExternalFileDrag(shouldCollapseIfNeeded: false)
            }
        }

        windowController?.syncState(animated: state == .expanded)
        notifyUpdated()
    }

    public func isCollapsedMetricEnabled(_ item: CollapsedMetricItem) -> Bool {
        collapsedMetrics.contains(item)
    }

    public func setCollapsedMetric(_ item: CollapsedMetricItem, enabled: Bool) {
        guard enabled != collapsedMetrics.contains(item) else { return }
        if enabled {
            collapsedMetrics.insert(item)
        } else {
            collapsedMetrics.remove(item)
        }
        collapsedMetricRotation = CollapsedMetricRotation()
        UserDefaults.standard.set(collapsedMetrics.map(\.rawValue), forKey: DefaultsKey.collapsedMetrics)
        windowController?.syncState(animated: state == .collapsed)
        notifyUpdated()
    }

    var currentCollapsedMetric: CollapsedMetricItem? {
        collapsedMetricRotation.current(in: orderedEnabledCollapsedMetrics, uptime: ProcessInfo.processInfo.systemUptime)
    }

    public func collapsedDisplayContent(now: Date = Date()) -> (leftText: String?, rightText: String?) {
        (collapsedStatusText, currentCollapsedMetric.map { latestSnapshot.formatCollapsedMetric($0, now: now) })
    }

    var collapsedStatusText: String? {
        let leftText: String?
        if isFeatureEnabled(.focusTimer), focusTimer.isRunning {
            leftText = L10n.text("island.focus", "专注 {arg1}", ["arg1": String(describing: focusTimer.formattedRemaining)])
        } else if isFeatureEnabled(.keepAwake), isKeepAwakeActive {
            leftText = L10n.text("island.keepingAwake", "防休眠中")
        } else if isFeatureEnabled(.fileShelf), !droppedFiles.isEmpty {
            leftText = L10n.text("island.staged", "{count} 项暂存", ["count": String(describing: droppedFiles.count)])
        } else if showCollapsedCustomTitle {
            let trimmed = collapsedCustomTitle.trimmingCharacters(in: .whitespacesAndNewlines)
            leftText = trimmed.isEmpty ? nil : trimmed
        } else {
            leftText = nil
        }

        return leftText
    }

    // MARK: - Lifecycle

    public func startIfEnabled() {
        if isEnabled {
            startLoopAndWindow()
        }
    }

    public func ensureOverlayVisible() {
        if isEnabled {
            windowController?.ensureVisible()
        }
    }

    public func setEnabled(_ enabled: Bool) {
        isEnabled = enabled
    }

    func reloadLocalizedInterface() {
        guard let previous = windowController else { return }
        pendingLanguageRefresh = previous.hasOpenEditor
        guard !pendingLanguageRefresh else { return }
        previous.hideIsland()
        windowController = DynamicIslandWindowController(manager: self)
        if isEnabled { windowController?.showIsland() }
        windowController?.refreshContents()
    }

    public func shutdown() {
        layoutEditor?.close()
        layoutEditor = nil
        focusTimer.pause()
        syncFocusTicker()
        _ = keepAwakeController.setActive(false)
        stopLoopAndWindow()
    }

    func startLoopAndWindow() {
        if windowController == nil {
            windowController = DynamicIslandWindowController(manager: self)
        }
        windowController?.showIsland()

        installDragMonitors()

        if tickTimer == nil {
            let timer = Timer(timeInterval: 1.0, repeats: true) { [weak self] _ in
                self?.handleTick()
            }
            RunLoop.main.add(timer, forMode: .common)
            tickTimer = timer
        }

        if screenObserver == nil {
            screenObserver = NotificationCenter.default.addObserver(
                forName: NSApplication.didChangeScreenParametersNotification,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                self?.windowController?.syncState(animated: false)
            }
        }

        latestSnapshot = metricsReader.sample()
        hasSampledBaseline = false
        windowController?.refreshContents()
    }

    func stopLoopAndWindow() {
        removeDragMonitors()
        fileDragGesture.mouseUp()
        dragAutoCollapseWorkItem?.cancel()
        dragAutoCollapseWorkItem = nil
        hudDismissWorkItem?.cancel()
        hudDismissWorkItem = nil
        expandedNotice = nil
        tickTimer?.invalidate()
        tickTimer = nil
        if let screenObserver {
            NotificationCenter.default.removeObserver(screenObserver)
            self.screenObserver = nil
        }
        isExternalFileDragActive = false
        expandedByExternalDrag = false
        isPinned = false
        state = .collapsed
        windowController?.setExternalDropHighlight(false)
        windowController?.hideIsland()
    }

    // MARK: - Global File-Drag Auto-Expand

    func installDragMonitors() {
        let events: NSEvent.EventTypeMask = [.leftMouseDown, .leftMouseDragged, .leftMouseUp]
        if globalDragMonitor == nil {
            globalDragMonitor = NSEvent.addGlobalMonitorForEvents(matching: events) { [weak self] event in
                self?.handleDragEvent(event)
            }
        }
        if localDragMonitor == nil {
            localDragMonitor = NSEvent.addLocalMonitorForEvents(matching: events) { [weak self] event in
                self?.handleDragEvent(event)
                return event
            }
        }
    }

    func removeDragMonitors() {
        if let globalDragMonitor {
            NSEvent.removeMonitor(globalDragMonitor)
            self.globalDragMonitor = nil
        }
        if let localDragMonitor {
            NSEvent.removeMonitor(localDragMonitor)
            self.localDragMonitor = nil
        }
    }

    func handleDragEvent(_ event: NSEvent) {
        switch event.type {
        case .leftMouseDown:
            windowController?.cancelPendingHoverExpansion()
            // A previous Finder drag can leave its file URLs on this pasteboard.
            fileDragGesture.mouseDown(pasteboardChangeCount: NSPasteboard(name: .drag).changeCount)
        case .leftMouseDragged:
            guard isEnabled, dragToExpand, isFeatureEnabled(.fileShelf),
                  !isInternalDragInProgress, !isExternalFileDragActive,
                  windowController?.isPointerOverPill == true else { return }

            let dragPasteboard = NSPasteboard(name: .drag)
            if fileDragGesture.detectsFileDrag(
                pasteboardChangeCount: dragPasteboard.changeCount,
                leftButtonPressed: (NSEvent.pressedMouseButtons & 1) != 0,
                hasFileURLs: dragPasteboard.canReadObject(
                    forClasses: [NSURL.self],
                    options: [.urlReadingFileURLsOnly: true]
                )
            ) {
                beginExternalFileDrag()
            }
        case .leftMouseUp:
            finishMouseDrag()
        default:
            break
        }
    }

    func finishMouseDrag() {
        fileDragGesture.mouseUp()
        if isExternalFileDragActive {
            endExternalFileDrag(shouldCollapseIfNeeded: true)
        }
    }

    func beginExternalFileDrag() {
        dragAutoCollapseWorkItem?.cancel()
        dragAutoCollapseWorkItem = nil
        isExternalFileDragActive = true
        if state != .expanded {
            expandedByExternalDrag = true
            expand()
        }
        windowController?.setExternalDropHighlight(true)
    }

    func endExternalFileDrag(shouldCollapseIfNeeded: Bool) {
        isExternalFileDragActive = false
        windowController?.setExternalDropHighlight(false)

        guard shouldCollapseIfNeeded, expandedByExternalDrag else {
            expandedByExternalDrag = false
            return
        }
        expandedByExternalDrag = false

        dragAutoCollapseWorkItem?.cancel()
        let item = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.collapse(force: false)
        }
        dragAutoCollapseWorkItem = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.45, execute: item)
    }

    // MARK: - State Transitions

    public func toggleExpanded() {
        if case .expanded = state {
            collapse(force: true)
        } else {
            expand()
        }
    }

    public func expand() {
        if !isEnabled {
            isEnabled = true
        }
        dragAutoCollapseWorkItem?.cancel()
        dragAutoCollapseWorkItem = nil
        hudDismissWorkItem?.cancel()
        hudDismissWorkItem = nil
        expandedNotice = nil
        state = .expanded
        windowController?.syncState(animated: true)
        notifyUpdated()
    }

    public func collapse(force: Bool = false) {
        if !force {
            guard state == .expanded, !isPinned, !isExternalFileDragActive, !isInternalDragInProgress,
                  windowController?.blocksAutomaticCollapse != true else { return }
        }
        if force {
            isPinned = false
        }
        expandedByExternalDrag = false
        dragAutoCollapseWorkItem?.cancel()
        dragAutoCollapseWorkItem = nil
        hudDismissWorkItem?.cancel()
        hudDismissWorkItem = nil
        expandedNotice = nil
        state = .collapsed
        windowController?.syncState(animated: true)
        notifyUpdated()
    }

    public func togglePin() {
        isPinned.toggle()
        if isPinned && state != .expanded {
            state = .expanded
            windowController?.syncState(animated: true)
        } else {
            windowController?.refreshContents()
        }
        notifyUpdated()
    }

    public func showHUD(
        title: String,
        detail: String,
        symbolName: String = "sparkles",
        progress: Double? = nil,
        duration: TimeInterval = 2.4
    ) {
        if !isEnabled {
            isEnabled = true
        }
        hudDismissWorkItem?.cancel()
        if state == .expanded {
            expandedNotice = (title, detail)
            windowController?.refreshContents()
        } else {
            state = .hud(title: title, detail: detail, symbolName: symbolName, progress: progress)
            windowController?.syncState(animated: true)
        }
        notifyUpdated()

        let workItem = DispatchWorkItem { [weak self] in
            guard let self else { return }
            hudDismissWorkItem = nil
            if case .hud = state {
                state = .collapsed
                windowController?.syncState(animated: true)
            } else if expandedNotice != nil {
                expandedNotice = nil
                windowController?.refreshContents()
            }
            notifyUpdated()
        }
        hudDismissWorkItem = workItem
        DispatchQueue.main.asyncAfter(deadline: .now() + duration, execute: workItem)
    }

}
