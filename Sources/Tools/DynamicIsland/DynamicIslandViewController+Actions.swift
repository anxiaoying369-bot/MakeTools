import AppKit

extension DynamicIslandViewController {
    // MARK: - Sync & Actions

    func syncFromManager() {
        let manager = DynamicIslandManager.shared
        enabledSwitch.state = manager.isEnabled ? .on : .off
        statusBadge.update(
            text: manager.isEnabled ? L10n.text("island.running", "运行中") : L10n.text("island.paused", "已关闭"),
            color: manager.isEnabled ? ToolAppearance.emerald : .secondaryLabelColor
        )
        hoverSwitch.state = manager.hoverToExpand ? .on : .off
        dragExpandSwitch.state = manager.dragToExpand ? .on : .off
        customTitleSwitch.state = manager.showCollapsedCustomTitle ? .on : .off
        if customTitleField.currentEditor() == nil {
            customTitleField.stringValue = manager.collapsedCustomTitle
        }
        customTitleField.isEnabled = manager.showCollapsedCustomTitle
        if styleSegmented.selectedSegment != manager.style.rawValue {
            styleSegmented.selectedSegment = manager.style.rawValue
        }
        syncMaterialSelection()
        expandedOrderLabel.stringValue = manager.expandedLayout.title

        for (item, checkbox) in collapsedMetricCheckboxes {
            checkbox.state = manager.isCollapsedMetricEnabled(item) ? .on : .off
        }

        if manager.collapsedCustomWidth > 0 {
            collapsedWidthSlider.doubleValue = Double(manager.collapsedCustomWidth)
            collapsedWidthValueLabel.stringValue = "\(Int(manager.collapsedCustomWidth.rounded())) pt"
            collapsedWidthAutoButton.isEnabled = true
        } else {
            let actualWidth = manager.currentCollapsedPillWidth
            collapsedWidthSlider.doubleValue = Double(min(680, max(160, actualWidth)))
            collapsedWidthValueLabel.stringValue = L10n.text("island.automaticPt", "自动 ({arg1} pt)", ["arg1": String(describing: Int(actualWidth.rounded()))])
            collapsedWidthAutoButton.isEnabled = false
        }

        let (previewLeft, previewRight) = manager.collapsedDisplayContent()
        previewStage.update(left: previewLeft, right: previewRight, active: manager.isEnabled)
        let previewParts = [previewLeft, previewRight].compactMap { $0 }
        collapsedPreviewLabel.stringValue = previewParts.isEmpty
            ? L10n.text("island.topBarPreviewStatusDotOnly", "当前顶部预览：●（仅状态指示点）")
            : L10n.text("island.topBarPreview", "当前顶部预览：● ") + previewParts.joined(separator: "   ")

        for (feature, toggle) in featureSwitches {
            toggle.state = manager.isFeatureEnabled(feature) ? .on : .off
        }

        let snap = manager.latestSnapshot
        cpuBar.progress = snap.cpuUsage
        cpuValueLabel.stringValue = "\(snap.cpuPercentInt)%"
        memBar.progress = snap.memoryUsage
        memValueLabel.stringValue = snap.formattedMemory
        if let battery = snap.batteryPercent {
            batteryBar.progress = Double(battery) / 100.0
            batteryValueLabel.stringValue = snap.isCharging ? "\(battery)% ⚡" : "\(battery)%"
        } else {
            batteryBar.progress = 1.0
            batteryValueLabel.stringValue = L10n.text("island.externalPower", "外接电源")
        }
        let down = SystemSnapshot.formatSpeed(snap.downloadBytesPerSec)
        let up = SystemSnapshot.formatSpeed(snap.uploadBytesPerSec)
        networkValueLabel.stringValue = "↑ \(up)   ↓ \(down)"

        for button in focusControls { button.isEnabled = manager.isFeatureEnabled(.focusTimer) }
        timerDisplayLabel.stringValue = manager.focusTimer.formattedRemaining
        timerToggleButton.title = manager.focusTimer.isRunning ? L10n.text("island.pauseFocus", "暂停专注") : L10n.text("island.startFocus", "开始专注")
        keepAwakeQuickButton.title = manager.isKeepAwakeActive ? L10n.text("island.allowSleep", "关闭防休眠") : L10n.text("island.keepAwake.208", "开启防休眠")
        keepAwakeQuickButton.bezelColor = manager.isKeepAwakeActive ? ToolAppearance.amber : nil
        keepAwakeQuickButton.isEnabled = manager.isFeatureEnabled(.keepAwake)
    }

    @objc func handleEnabledChanged(_ sender: NSSwitch) {
        DynamicIslandManager.shared.setEnabled(sender.state == .on)
    }

    @objc func handleHoverChanged(_ sender: NSSwitch) {
        DynamicIslandManager.shared.hoverToExpand = (sender.state == .on)
    }

    @objc func handleDragExpandChanged(_ sender: NSSwitch) {
        DynamicIslandManager.shared.dragToExpand = (sender.state == .on)
    }

    @objc func handleCustomTitleSwitchChanged(_ sender: NSSwitch) {
        DynamicIslandManager.shared.showCollapsedCustomTitle = (sender.state == .on)
    }

    @objc func handleCollapsedMetricToggled(_ sender: NSButton) {
        let items = CollapsedMetricItem.allCases
        guard sender.tag >= 0 && sender.tag < items.count else { return }
        DynamicIslandManager.shared.setCollapsedMetric(items[sender.tag], enabled: sender.state == .on)
    }

    @objc func handleCollapsedWidthSliderChanged(_ sender: NSSlider) {
        DynamicIslandManager.shared.collapsedCustomWidth = CGFloat(sender.doubleValue.rounded())
    }

    @objc func handleCollapsedWidthAutoReset(_ sender: Any?) {
        DynamicIslandManager.shared.collapsedCustomWidth = 0
    }

    public func controlTextDidChange(_ obj: Notification) {
        guard let field = obj.object as? NSTextField, field === customTitleField else { return }
        DynamicIslandManager.shared.collapsedCustomTitle = field.stringValue
    }

    @objc func handleFeatureSwitchChanged(_ sender: NSSwitch) {
        let features = DynamicIslandFeature.allCases
        guard sender.tag >= 0 && sender.tag < features.count else { return }
        DynamicIslandManager.shared.setFeature(features[sender.tag], enabled: sender.state == .on)
    }

    func syncMaterialSelection() {
        let current = DynamicIslandManager.shared.material
        for (material, swatch) in materialSwatchButtons {
            swatch.isSelectedSwatch = (material == current)
        }
        guard !materialMenuTracking else { return }
        let index = DynamicIslandMaterial.allCases.firstIndex(of: current) ?? 0
        if materialPicker.indexOfSelectedItem != index { materialPicker.selectItem(at: index) }
        for (itemIndex, item) in materialPicker.itemArray.enumerated() {
            let state: NSControl.StateValue = index == itemIndex ? .on : .off
            if item.state != state { item.state = state }
        }
    }

    @objc func handleMaterialSwatchClicked(_ sender: IslandMaterialSwatchButton) {
        DynamicIslandManager.shared.material = sender.material
        syncMaterialSelection()
    }

    public func menuWillOpen(_ menu: NSMenu) {
        guard menu === materialPicker.menu else { return }
        syncMaterialSelection()
        materialMenuTracking = true
    }

    public func menuDidClose(_ menu: NSMenu) {
        guard menu === materialPicker.menu else { return }
        materialMenuTracking = false
        DispatchQueue.main.async { [weak self] in self?.syncMaterialSelection() }
    }

    @objc func handleMaterialChanged(_ sender: NSPopUpButton) {
        let choices = DynamicIslandMaterial.allCases
        guard choices.indices.contains(sender.indexOfSelectedItem) else { return }
        DynamicIslandManager.shared.material = choices[sender.indexOfSelectedItem]
        syncMaterialSelection()
    }

    @objc func handleStyleChanged(_ sender: NSSegmentedControl) {
        if let style = DynamicIslandStyle(rawValue: sender.selectedSegment) {
            DynamicIslandManager.shared.style = style
        }
    }

    @objc func openLayoutEditor(_ sender: NSButton) {
        DynamicIslandManager.shared.openLayoutEditor(from: sender)
    }

    @objc func handleToggleExpand(_ sender: Any?) {
        DynamicIslandManager.shared.toggleExpanded()
    }

    @objc func handleDemoHUD(_ sender: Any?) {
        let vol = DynamicIslandManager.shared.latestSnapshot.volume ?? 0.72
        let pct = Int((vol * 100).rounded())
        DynamicIslandManager.shared.showHUD(
            title: L10n.text("island.volume.199", "音量 {arg1}%", ["arg1": String(describing: pct)]),
            detail: "",
            symbolName: "speaker.wave.2.fill",
            progress: Double(vol),
            duration: 2.6
        )
    }

    @objc func handleTimerToggle(_ sender: Any?) {
        DynamicIslandManager.shared.toggleFocusTimer()
    }

    @objc func handleTimerReset(_ sender: Any?) {
        DynamicIslandManager.shared.resetFocusTimer()
    }

    @objc func handlePreset5(_ sender: Any?) {
        DynamicIslandManager.shared.setFocusDuration(minutes: 5)
    }

    @objc func handlePreset15(_ sender: Any?) {
        DynamicIslandManager.shared.setFocusDuration(minutes: 15)
    }

    @objc func handlePreset25(_ sender: Any?) {
        DynamicIslandManager.shared.setFocusDuration(minutes: 25)
    }

    @objc func handleKeepAwakeQuick(_ sender: Any?) {
        DynamicIslandManager.shared.toggleKeepAwake()
    }
}
