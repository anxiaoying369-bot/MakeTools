import AppKit

extension DynamicIslandContentView {
    func updateCountdownCardFrame() {
        if let rect = currentGeometry.collapsedCountdownCardRect, !collapsedTodayEvents.isEmpty, displayedState == .collapsed {
            let frame = centeredRect(rect)
            collapsedCountdownCard.frame = frame
            collapsedCountdownCard.isHidden = frame.height < rect.height - 1
        } else {
            collapsedCountdownCard.isHidden = true
        }
    }

    func todayCountdownSubtitle(now: Date) -> String {
        let calendar = CalendarCountdown.localCalendar
        let dateText = now.formatted(
            Date.FormatStyle(date: .omitted, time: .omitted, calendar: calendar, timeZone: calendar.timeZone)
                .month(.abbreviated).day().locale(L10n.locale)
        )
        let showLunar = UserDefaults.standard.object(forKey: "MakeTools.DynamicIsland.calendarShowsLunar") as? Bool
            ?? (HolidayCalendar.shared.region == "CN")
        let lunarText = showLunar
            ? CalendarCountdown.lunarLabel(for: now, calendar: CalendarCountdown.lunarCalendar(timeZone: calendar.timeZone), includingMonth: true)
            : ""
        return [L10n.text("calendar.today", "就是今天"), dateText, lunarText]
            .filter { !$0.isEmpty }.joined(separator: " · ")
    }

    func preferredCollapsedCountdownWidth(now: Date = Date()) -> CGFloat? {
        guard let manager else { return nil }
        let events = manager.visibleTodayCountdownEvents(now: now)
        guard !events.isEmpty else { return nil }
        let index = min(collapsedTodayIndex, events.count - 1)
        let subtitle = todayCountdownSubtitle(now: now)
        return collapsedCountdownCard.preferredWidth(for: events[index].title, subtitle: subtitle, total: events.count)
    }

    func updateCollapsedCountdownCard(now: Date) {
        guard let manager else { return }
        let events = manager.visibleTodayCountdownEvents(now: now)
        let uptime = ProcessInfo.processInfo.systemUptime
        if events != collapsedTodayEvents {
            let previousID = collapsedTodayEvents.indices.contains(collapsedTodayIndex)
                ? collapsedTodayEvents[collapsedTodayIndex].id : nil
            collapsedTodayEvents = events
            if let previousID, let keptIndex = events.firstIndex(where: { $0.id == previousID }) {
                collapsedTodayIndex = keptIndex
            } else {
                collapsedTodayIndex = 0
                collapsedTodayLastSwitchUptime = uptime
            }
        } else if events.count > 1, !collapsedCountdownCard.isPointerHovered, uptime - collapsedTodayLastSwitchUptime >= 6.0 {
            collapsedTodayIndex = (collapsedTodayIndex + 1) % events.count
            collapsedTodayLastSwitchUptime = uptime
        }

        if !events.isEmpty {
            let safeIndex = min(collapsedTodayIndex, events.count - 1)
            collapsedTodayIndex = safeIndex
            collapsedCountdownCard.configure(
                event: events[safeIndex],
                subtitle: todayCountdownSubtitle(now: now),
                index: safeIndex,
                total: events.count
            )
        }
        updateCountdownCardFrame()
    }

    func handleOpenTodayCountdown() {
        guard let manager, collapsedTodayEvents.indices.contains(collapsedTodayIndex) else { return }
        let event = collapsedTodayEvents[collapsedTodayIndex]
        if calendarCountdown == nil {
            calendarCountdown = CalendarCountdownWindowController(manager: manager)
        }
        calendarCountdown?.show(from: collapsedCountdownCard, selecting: event.id)
    }

    func advanceTodayCountdown() {
        guard collapsedTodayEvents.count > 1 else { return }
        collapsedTodayIndex = (collapsedTodayIndex + 1) % collapsedTodayEvents.count
        collapsedTodayLastSwitchUptime = ProcessInfo.processInfo.systemUptime
        refreshTelemetry()
    }

    func dismissCurrentTodayCountdown() {
        guard let manager, collapsedTodayEvents.indices.contains(collapsedTodayIndex) else { return }
        manager.dismissTodayCountdown(id: collapsedTodayEvents[collapsedTodayIndex].id)
    }

    func updateShelfFrame() {
        if let rect = currentGeometry.collapsedShelfRect, !collapsedShelfFiles.isEmpty, displayedState == .collapsed {
            let frame = centeredRect(rect)
            collapsedShelf.frame = frame
            collapsedShelf.isHidden = frame.height < rect.height - 1
        } else {
            collapsedShelf.isHidden = true
        }
    }

    func updateCollapsedShelf(_ files: [URL]) {
        if collapsedShelfFiles != files {
            collapsedShelfFiles = files
            for tile in collapsedShelf.arrangedSubviews {
                collapsedShelf.removeArrangedSubview(tile)
                tile.removeFromSuperview()
            }
            for (index, file) in files.enumerated() {
                let tile = CollapsedShelfTile(frame: .zero)
                tile.configure(file)
                tile.onSelect = { [weak self] in self?.manager?.selectDroppedFile(at: index) }
                tile.onOpen = { [weak self] in self?.manager?.openDroppedFile(at: index) }
                tile.onDragStarted = { [weak self] in self?.manager?.isInternalDragInProgress = true }
                tile.onDragEnded = { [weak self] in self?.manager?.isInternalDragInProgress = false }
                collapsedShelf.addArrangedSubview(tile)
                tile.heightAnchor.constraint(equalToConstant: 28).isActive = true
            }
        }
        updateShelfFrame()
    }


    func updateCollapsedBarContent(now: Date = Date()) {
        guard let manager else { return }

        let focusRunning = manager.isFeatureEnabled(.focusTimer) && manager.focusTimer.isRunning
        let dotColor: NSColor
        if focusRunning {
            dotColor = NSColor(srgbRed: 1.0, green: 0.64, blue: 0.22, alpha: 1.0)
        } else if manager.isFeatureEnabled(.keepAwake), manager.isKeepAwakeActive {
            dotColor = .systemYellow
        } else if manager.isFeatureEnabled(.fileShelf), !manager.droppedFiles.isEmpty {
            dotColor = .systemTeal
        } else {
            dotColor = IslandColors.accent
        }
        collapsedDot.layer?.backgroundColor = dotColor.cgColor
        collapsedDot.layer?.shadowColor = dotColor.cgColor

        let hasNotchGap = currentGeometry.notchReservedWidth > 0
        let leftText = manager.collapsedStatusText
        let metric = manager.currentCollapsedMetric
        let rightText: String?
        if hasNotchGap && focusRunning {
            rightText = manager.focusTimer.formattedRemaining
        } else {
            rightText = metric.map { manager.latestSnapshot.formatCollapsedMetric($0, now: now) }
        }

        if metric != displayedCollapsedMetric {
            if displayedCollapsedMetric != nil, metric != nil, manager.state == .collapsed,
               collapsedMetricLabel.window?.isVisible == true {
                ToolAppearance.reveal(collapsedMetricLabel, from: 0.35, duration: 0.18)
            }
            displayedCollapsedMetric = metric
        }

        // In notch-attached mode, show the compact brand icon badge on the left wing (and orange dot + time on the right when focusing)
        let showNotchBrand = hasNotchGap && !focusRunning && leftText == nil
        collapsedNotchBrandBadge.isHidden = !(hasNotchGap && (focusRunning || showNotchBrand))
        collapsedDot.isHidden = !collapsedNotchBrandBadge.isHidden

        if hasNotchGap && focusRunning {
            collapsedTitleLabel.stringValue = ""
            collapsedTitleLabel.isHidden = true
            collapsedRightDot.isHidden = false
            collapsedMetricLabel.textColor = NSColor(srgbRed: 1.0, green: 0.68, blue: 0.28, alpha: 1.0)
        } else {
            collapsedRightDot.isHidden = true
            collapsedMetricLabel.textColor = NSColor(srgbRed: 0.78, green: 0.84, blue: 0.94, alpha: 0.95)
            if let leftText {
                collapsedTitleLabel.stringValue = leftText
                collapsedTitleLabel.isHidden = false
            } else {
                collapsedTitleLabel.stringValue = ""
                collapsedTitleLabel.isHidden = true
            }
        }

        if let rightText {
            collapsedMetricLabel.stringValue = rightText
            collapsedMetricLabel.isHidden = false
        } else {
            collapsedMetricLabel.stringValue = ""
            collapsedMetricLabel.isHidden = true
        }

        if hasNotchGap {
            rightWingContainer.isHidden = false
            collapsedLeftSpacer.isHidden = false
            collapsedRightSpacer.isHidden = false
        } else {
            rightWingContainer.isHidden = (rightText == nil)
            collapsedLeftSpacer.isHidden = true
            collapsedRightSpacer.isHidden = (leftText == nil || rightText == nil)
        }
    }

    public func refreshTelemetry() {
        guard let manager else { return }
        rebuildExpandedLayoutIfNeeded()

        let snap = manager.latestSnapshot
        let now = Date()
        updateCollapsedBarContent(now: now)
        updateCollapsedCountdownCard(now: now)
        updateCalendarCard(events: manager.calendarEvents, now: now)

        // Expanded header (show notice pill only when an expanded notice is active)
        if let notice = manager.expandedNotice {
            expandedClockLabel.stringValue = notice.title
            expandedClockLabel.toolTip = notice.detail
            expandedClockLabel.isHidden = false
        } else {
            expandedClockLabel.isHidden = true
        }

        pinButton.setSymbol(manager.isPinned ? "pin.fill" : "pin")
        pinButton.normalBackground = manager.isPinned
            ? IslandColors.accent.withAlphaComponent(0.75)
            : IslandColors.control

        // System & Network card
        let showSys = manager.isFeatureEnabled(.systemMonitor)
        cpuGroup.isHidden = !showSys
        memGroup.isHidden = !showSys
        batteryGroup.isHidden = !showSys
        downloadSpeedLabel.isHidden = !manager.isFeatureEnabled(.downloadSpeed)
        uploadSpeedLabel.isHidden = !manager.isFeatureEnabled(.uploadSpeed)

        cpuValueLabel.stringValue = "\(snap.cpuPercentInt)%"
        cpuBar.progress = snap.cpuUsage
        if snap.cpuUsage >= 0.80 {
            cpuBar.gradientColors = [.systemOrange, .systemRed]
        } else if snap.cpuUsage >= 0.50 {
            cpuBar.gradientColors = [NSColor(srgbRed: 1.0, green: 0.72, blue: 0.25, alpha: 1), .systemOrange]
        } else {
            cpuBar.gradientColors = [NSColor(srgbRed: 0.22, green: 0.74, blue: 0.97, alpha: 1), NSColor(srgbRed: 0.23, green: 0.51, blue: 0.96, alpha: 1)]
        }

        memValueLabel.stringValue = "\(snap.memoryPercentInt)%"
        memBar.progress = snap.memoryUsage

        if let battery = snap.batteryPercent {
            batteryBar.progress = Double(battery) / 100.0
            batteryBar.gradientColors = battery <= 20
                ? [.systemOrange, .systemRed]
                : [NSColor(srgbRed: 0.20, green: 0.83, blue: 0.60, alpha: 1), NSColor(srgbRed: 0.13, green: 0.77, blue: 0.37, alpha: 1)]
            batteryValueLabel.stringValue = snap.isCharging ? "\(battery)%⚡" : "\(battery)%"
        } else {
            batteryBar.progress = 1.0
            batteryBar.gradientColors = [NSColor(srgbRed: 0.20, green: 0.83, blue: 0.60, alpha: 1), NSColor(srgbRed: 0.13, green: 0.77, blue: 0.37, alpha: 1)]
            batteryValueLabel.stringValue = "AC"
        }

        uploadSpeedLabel.stringValue = "↑\(SystemSnapshot.formatCompactSpeed(snap.uploadBytesPerSec))"
        downloadSpeedLabel.stringValue = "↓\(SystemSnapshot.formatCompactSpeed(snap.downloadBytesPerSec))"

        // Audio & Keep-Awake card
        let showAudio = manager.isFeatureEnabled(.audioControl)
        let showAwake = manager.isFeatureEnabled(.keepAwake)
        audioSection.isHidden = !showAudio
        keepAwakeButton.isHidden = !showAwake

        let sliderCell = volumeSlider.cell as? IslandPillSliderCell
        if let vol = snap.volume {
            volumeSlider.isEnabled = true
            volumeSlider.doubleValue = snap.isMuted ? 0 : Double(vol)
            let pct = Int((vol * 100).rounded())
            sliderCell?.symbolName = snap.isMuted ? "speaker.slash.fill" : (pct < 50 ? "speaker.wave.1.fill" : "speaker.wave.2.fill")
            volumeSlider.needsDisplay = true
        } else {
            volumeSlider.isEnabled = false
            volumeSlider.doubleValue = 0
            sliderCell?.symbolName = "speaker.slash"
            volumeSlider.needsDisplay = true
        }

        keepAwakeButton.title = manager.isKeepAwakeActive
            ? L10n.text("island.keepAwakeOn.316", "☕ 防休眠 · 已开启")
            : L10n.text("island.keepAwakeOff.263", "☕ 防休眠 · 已关闭")
        keepAwakeButton.normalBackground = manager.isKeepAwakeActive
            ? NSColor(srgbRed: 0.85, green: 0.48, blue: 0.10, alpha: 0.26)
            : IslandColors.control
        keepAwakeButton.textColor = manager.isKeepAwakeActive
            ? NSColor(srgbRed: 1.0, green: 0.76, blue: 0.38, alpha: 1.0)
            : NSColor(white: 0.88, alpha: 1.0)
        keepAwakeButton.layer?.borderColor = (manager.isKeepAwakeActive
            ? NSColor(srgbRed: 0.95, green: 0.60, blue: 0.18, alpha: 0.58)
            : IslandColors.controlBorder).cgColor

        // Focus timer
        timerCountdownLabel.stringValue = manager.focusTimer.formattedRemaining
        let totalFocus = max(1, manager.focusTimer.totalSeconds)
        let remainingFraction = Double(manager.focusTimer.remainingSeconds) / Double(totalFocus)
        timerArcGauge.progress = manager.focusTimer.isRunning ? remainingFraction : max(0.75, remainingFraction)
        timerToggleButton.setSymbol(manager.focusTimer.isRunning ? "pause.fill" : "play.fill", pointSize: 10)
        let activeMinutes = manager.focusTimer.totalSeconds / 60
        for (minutes, button) in timerPresetButtons {
            button.isSelectedStyle = (minutes == activeMinutes)
        }

        // Quick Tools Bento card
        refreshQuickToolsCard()

        // File shelf
        let files = manager.droppedFiles
        updateCollapsedShelf(manager.isFeatureEnabled(.fileShelf) ? files : [])
        shelfHeaderLabel.stringValue = files.isEmpty
            ? L10n.text("island.fileShelfTitle", "文件暂存架")
            : L10n.text("island.shelf.318", "文件暂存架 ({arg1}/{arg2})", ["arg1": String(describing: files.count), "arg2": String(describing: DynamicIslandManager.maxShelfFiles)])
        for button in shelfActionButtons { button.isEnabled = !files.isEmpty }
        shelfCard.isDropHighlighted = isDragHighlighted || manager.isExternalFileDragActive

        for idx in 0..<shelfCells.count {
            let url = idx < files.count ? files[idx] : nil
            let isSelected = (url != nil) && (idx == manager.selectedFileIndex)
            shelfCells[idx].configure(with: url, isSelected: isSelected)
        }

        // Clipboard history footer
        if manager.clipboardEntries.isEmpty {
            clipboardIndexLabel.stringValue = "0/0"
            clipboardLabel.stringValue = L10n.text("island.noHistory", "暂无历史")
        } else {
            clipboardIndexLabel.stringValue = "\(manager.clipboardHistoryIndex + 1)/\(manager.clipboardEntries.count)"
            clipboardLabel.stringValue = manager.currentClipboardItem
        }
    }


    func updateCalendarCard(events: [CalendarCountdownEvent], now: Date) {
        let calendar = CalendarCountdown.localCalendar
        calendarCountdown?.refresh(now: now, calendar: calendar)
        guard manager?.activeExpandedCards.contains(.calendar) == true else { return }
        let today = CountdownDay(date: now, calendar: calendar)
        let holidays = HolidayCalendar.shared
        holidays.refresh(around: today.year, now: now)
        let revision = holidays.revision
        guard calendarDisplayDay != today || displayedCalendarEvents != events || calendarHolidayRevision != revision else { return }
        calendarDisplayDay = today
        displayedCalendarEvents = events
        calendarHolidayRevision = revision
        calendarDateLabel.stringValue = now.formatted(
            Date.FormatStyle(date: .omitted, time: .omitted, calendar: calendar, timeZone: calendar.timeZone)
                .month().day().weekday(.abbreviated).locale(L10n.locale)
        )
        if let nextHoliday = HolidayCountdown.upcoming(in: Array(holidays.daysByDate.values), now: now, calendar: calendar).first {
            calendarHolidayLabel.stringValue = "\(nextHoliday.holiday.name) · \(CalendarCountdown.status(for: nextHoliday.days))"
            calendarHolidayLabel.toolTip = calendarHolidayLabel.stringValue
        } else {
            calendarHolidayLabel.stringValue = L10n.text("calendar.noUpcomingHolidaysSynced", "暂无已同步的近期节假日")
            calendarHolidayLabel.toolTip = nil
        }

        let ordered = CalendarCountdown.orderedEvents(events, now: now, calendar: calendar)
        if let first = ordered.first {
            calendarEventLabel.stringValue = "\(first.event.title) · \(CalendarCountdown.status(for: first.days))"
            calendarEventLabel.textColor = first.days == 0 ? first.event.effectiveTheme.visualStyle.accent : IslandColors.text
            calendarEventLabel.toolTip = calendarEventLabel.stringValue
            calendarEventDot1.layer?.backgroundColor = (first.days == 0 ? first.event.effectiveTheme.visualStyle.accent : IslandColors.accent).cgColor
        } else {
            calendarEventLabel.stringValue = L10n.text("island.selectADateOrAddAnEvent", "点击添加倒计时事件")
            calendarEventLabel.textColor = IslandColors.mutedText
            calendarEventLabel.toolTip = nil
            calendarEventDot1.layer?.backgroundColor = IslandColors.accent.cgColor
        }

        if ordered.count > 1 {
            let second = ordered[1]
            calendarEventLabel2.stringValue = "\(second.event.title) · \(CalendarCountdown.status(for: second.days))"
            calendarEventLabel2.textColor = IslandColors.mutedText
            calendarEventLabel2.toolTip = calendarEventLabel2.stringValue
            calendarEventDot2.isHidden = false
            calendarEventLabel2.isHidden = false
        } else {
            calendarEventLabel2.stringValue = ""
            calendarEventLabel2.toolTip = nil
            calendarEventDot2.isHidden = true
            calendarEventLabel2.isHidden = true
        }
    }

}
