import AppKit
import Foundation

extension DynamicIslandManager {
    // MARK: - Modular Feature Actions

    public func setVolume(_ value: Float) {
        guard audioController.setVolume(value) else { return }
        if value > 0.01 && latestSnapshot.isMuted {
            _ = audioController.setMuted(false)
        }
        latestSnapshot = metricsReader.sample()
        windowController?.refreshContents()
        notifyUpdated()
    }

    public func toggleMute() {
        let nextMuted = !(audioController.getMuted() ?? latestSnapshot.isMuted)
        guard audioController.setMuted(nextMuted) else { return }
        latestSnapshot = metricsReader.sample()
        windowController?.refreshContents()
        notifyUpdated()
    }

    public func toggleKeepAwake() {
        guard isFeatureEnabled(.keepAwake) else { return }
        let target = !keepAwakeController.isActive
        if keepAwakeController.setActive(target) {
            if state != .expanded {
                showHUD(
                    title: target ? L10n.text("island.keepAwakeOn", "防休眠已开启") : L10n.text("island.keepAwakeOff", "防休眠已关闭"),
                    detail: target ? L10n.text("island.theDisplayWillStayOn", "屏幕将保持常亮") : L10n.text("island.normalDisplaySleepRestored", "恢复系统息屏策略"),
                    symbolName: "cup.and.saucer.fill",
                    duration: 2.0
                )
            } else {
                windowController?.refreshContents()
                notifyUpdated()
            }
        }
    }

    public func setFocusDuration(minutes: Int) {
        focusTimer.setDuration(minutes: minutes)
        syncFocusTicker()
        windowController?.refreshContents()
        notifyUpdated()
    }

    public func toggleFocusTimer() {
        guard isFeatureEnabled(.focusTimer) else { return }
        if focusTimer.isRunning {
            updateFocusTimer()
            if !focusTimer.isRunning { return }
        }
        focusTimer.toggle()
        syncFocusTicker()
        windowController?.refreshContents()
        notifyUpdated()
    }

    public func resetFocusTimer() {
        focusTimer.reset()
        syncFocusTicker()
        windowController?.refreshContents()
        notifyUpdated()
    }

    func syncFocusTicker() {
        if !focusTimer.isRunning {
            focusDeadline = nil
            focusTickTimer?.invalidate()
            focusTickTimer = nil
        } else if focusTickTimer == nil {
            focusDeadline = ContinuousClock.now.advanced(by: .seconds(focusTimer.remainingSeconds))
            let timer = Timer(timeInterval: 0.25, repeats: true) { [weak self] _ in self?.updateFocusTimer() }
            timer.tolerance = 0.04
            RunLoop.main.add(timer, forMode: .common)
            focusTickTimer = timer
        }
    }

    func updateFocusTimer() {
        guard let focusDeadline, focusTimer.isRunning else { return }
        let timeLeft = ContinuousClock.now.duration(to: focusDeadline).components
        let remaining = max(0, Int(timeLeft.seconds) + (timeLeft.attoseconds > 0 ? 1 : 0))
        let elapsed = focusTimer.remainingSeconds - remaining
        guard elapsed > 0 else { return }
        if focusTimer.tick(elapsedSeconds: elapsed) {
            syncFocusTicker()
            NSSound(named: "Glass")?.play()
            if isEnabled {
                showHUD(title: L10n.text("island.focusSessionComplete", "专注完成"),
                        detail: L10n.text("island.takeABreak", "休息一下吧"),
                        symbolName: "checkmark.circle.fill", duration: 3.5)
            }
        }
        if isEnabled { windowController?.refreshContents() }
        notifyUpdated()
    }

    // MARK: - 9-Slot File Shelf

    public func addDroppedFiles(_ urls: [URL]) {
        var addedCount = 0
        for url in urls.reversed() {
            if let existingIdx = droppedFiles.firstIndex(of: url) {
                droppedFiles.remove(at: existingIdx)
            } else {
                addedCount += 1
            }
            droppedFiles.insert(url, at: 0)
        }
        if droppedFiles.count > Self.maxShelfFiles {
            droppedFiles = Array(droppedFiles.prefix(Self.maxShelfFiles))
        }
        selectedFileIndex = 0
        isExternalFileDragActive = false
        expandedByExternalDrag = false
        windowController?.setExternalDropHighlight(false)
        windowController?.refreshContents()

        if addedCount > 0 && state != .expanded {
            let name = urls.first?.lastPathComponent ?? L10n.text("menu.file", "文件")
            showHUD(title: L10n.text("island.filesJustStaged", "已暂存 {count} 项", ["count": String(describing: addedCount)]), detail: name, symbolName: "tray.and.arrow.down.fill", duration: 2.4)
        }
        notifyUpdated()
    }

    public func selectDroppedFile(at index: Int) {
        guard index >= 0 && index < droppedFiles.count else { return }
        selectedFileIndex = index
        windowController?.refreshContents()
        notifyUpdated()
    }

    public func openDroppedFile(at index: Int) {
        guard index >= 0 && index < droppedFiles.count else { return }
        NSWorkspace.shared.open(droppedFiles[index])
    }

    public func openSelectedDroppedFile() {
        if let file = selectedDroppedFile {
            NSWorkspace.shared.open(file)
        }
    }

    public func openFirstDroppedFile() {
        openSelectedDroppedFile()
    }

    public func removeDroppedFile(at index: Int) {
        guard index >= 0 && index < droppedFiles.count else { return }
        droppedFiles.remove(at: index)
        if droppedFiles.isEmpty {
            selectedFileIndex = 0
        } else {
            // Keep the same selected file when an earlier slot shifts left.
            if index < selectedFileIndex { selectedFileIndex -= 1 }
            selectedFileIndex = min(selectedFileIndex, droppedFiles.count - 1)
        }
        windowController?.refreshContents()
        notifyUpdated()
    }

    public func removeSelectedDroppedFile() {
        removeDroppedFile(at: selectedFileIndex)
    }

    public func clearDroppedFiles() {
        droppedFiles.removeAll()
        selectedFileIndex = 0
        windowController?.refreshContents()
        notifyUpdated()
    }

    public func shareDroppedFiles(from anchorView: NSView) {
        let items: [URL]
        if let selected = selectedDroppedFile {
            items = [selected]
        } else {
            items = droppedFiles
        }
        guard !items.isEmpty else { return }
        let picker = NSSharingServicePicker(items: items)
        picker.show(relativeTo: anchorView.bounds, of: anchorView, preferredEdge: .minY)
    }

    // MARK: - Clipboard History

    public func selectPreviousClipboard() {
        guard clipboardEntries.count > 1 else { return }
        selectClipboardItem(at: (clipboardHistoryIndex + 1) % clipboardEntries.count)
    }

    public func selectNextClipboard() {
        guard clipboardEntries.count > 1 else { return }
        selectClipboardItem(at: (clipboardHistoryIndex - 1 + clipboardEntries.count) % clipboardEntries.count)
    }

    func selectClipboardItem(at index: Int) {
        guard clipboardHistoryIndex != index else { return }
        clipboardHistoryIndex = index
        windowController?.refreshContents()
        notifyUpdated()
    }

    func copyClipboardItem(id: UUID) {
        guard isFeatureEnabled(.clipboardHistory),
              let index = clipboardEntries.firstIndex(where: { $0.id == id }) else { return }
        writeClipboardEntry(clipboardEntries[index])
        selectClipboardItem(at: index)
    }

    public func copyCurrentClipboardItem() {
        guard clipboardEntries.indices.contains(clipboardHistoryIndex) else { return }
        writeClipboardEntry(clipboardEntries[clipboardHistoryIndex])
    }

    func writeClipboardEntry(_ entry: IslandClipboardEntry) {
        ClipboardHelper.copyText(entry.text)
        lastPasteboardChangeCount = NSPasteboard.general.changeCount
    }

    public func copyLatestClipboard() {
        copyCurrentClipboardItem()
    }

    public func clearClipboardHistory() {
        clipboardEntries.removeAll()
        clipboardHistoryIndex = 0
        windowController?.refreshContents()
        notifyUpdated()
    }

    func openMainWindow(toolID: String? = nil) {
        onOpenMainWindow?(toolID)
    }

    // MARK: - 1s Ticker & Smart Alerts

    func handleTick() {
        if pendingLanguageRefresh, windowController?.hasOpenEditor == false {
            reloadLocalizedInterface()
        }
        if (NSEvent.pressedMouseButtons & 1) == 0 {
            finishMouseDrag()
        }

        let prev = latestSnapshot
        let next = metricsReader.sample()
        latestSnapshot = next

        if hasSampledBaseline && state != .expanded {
            if isFeatureEnabled(.audioControl) {
                if next.isMuted != prev.isMuted {
                    let pct = next.volumePercentInt ?? 0
                    showHUD(
                        title: next.isMuted ? L10n.text("island.muted", "已静音") : L10n.text("island.volume.199", "音量 {arg1}%", ["arg1": String(describing: pct)]),
                        detail: next.isMuted ? L10n.text("island.systemAudioOutputIsMuted", "系统音频输出已静音") : "",
                        symbolName: next.isMuted ? "speaker.slash.fill" : "speaker.wave.2.fill",
                        progress: next.isMuted ? 0 : Double(next.volume ?? 0),
                        duration: 1.8
                    )
                } else if let newVol = next.volume, let oldVol = prev.volume, abs(newVol - oldVol) >= 0.02 {
                    let pct = Int((newVol * 100).rounded())
                    showHUD(
                        title: L10n.text("island.volume.199", "音量 {arg1}%", ["arg1": String(describing: pct)]),
                        detail: next.isMuted ? L10n.text("island.muted", "已静音") : "",
                        symbolName: pct == 0 ? "speaker.fill" : (pct < 50 ? "speaker.wave.1.fill" : "speaker.wave.2.fill"),
                        progress: Double(newVol),
                        duration: 1.8
                    )
                }
            }

            if isFeatureEnabled(.batteryAlerts), let pct = next.batteryPercent {
                if next.isCharging != prev.isCharging {
                    showHUD(
                        title: next.isCharging
                            ? L10n.text("island.chargingStarted", "开始充电") + " \(pct)%"
                            : L10n.text("island.runningOnBattery", "使用电池供电") + " \(pct)%",
                        detail: L10n.text("island.currentBattery", "当前电量 {arg1}%", ["arg1": String(describing: pct)]),
                        symbolName: next.isCharging ? "battery.100.bolt" : "battery.75",
                        progress: Double(pct) / 100.0,
                        duration: 2.6
                    )
                } else if !next.isCharging && pct <= 20 && (prev.batteryPercent ?? 100) > 20 {
                    showHUD(
                        title: L10n.text("island.lowBattery", "电量不足 {arg1}%", ["arg1": String(describing: pct)]),
                        detail: L10n.text("island.connectThePowerAdapter", "请及时连接电源适配器"),
                        symbolName: "battery.25",
                        progress: Double(pct) / 100.0,
                        duration: 3.2
                    )
                }
            }
        }
        hasSampledBaseline = true

        let currentChange = NSPasteboard.general.changeCount
        if currentChange != lastPasteboardChangeCount {
            lastPasteboardChangeCount = currentChange
            if isFeatureEnabled(.clipboardHistory),
               let text = ClipboardHelper.historyText(from: .general),
               let entry = IslandClipboardEntry(text: text) {
                clipboardEntries.removeAll { $0.text == text }
                clipboardEntries.insert(entry, at: 0)
                if clipboardEntries.count > 8 { clipboardEntries.removeLast() }
                clipboardHistoryIndex = 0
                if state != .expanded {
                    showHUD(title: L10n.text("island.copied", "已复制"), detail: entry.preview, symbolName: "doc.on.clipboard.fill", duration: 2.2)
                }
            }
        }

        windowController?.refreshContents()
        notifyUpdated()
    }

    func notifyUpdated() {
        NotificationCenter.default.post(name: Self.didUpdateNotification, object: self)
    }
}
