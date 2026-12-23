import AppKit

extension CalendarCountdownWindowController {
    // MARK: - Actions & Navigation

    func selectDate(_ date: Date) {
        if activeTab == .system && !isEditing {
            systemDate = date
            month = date
            render()
            scrollListToTop()
            return
        }
        datePicker.dateValue = date
        if dateMode.indexOfSelectedItem == 1 { showLunarDate(date) }
        month = date
        render()
    }

    func openEditor(for event: CalendarCountdownEvent) {
        let calendar = CalendarCountdown.localCalendar
        selectedID = event.id
        isEditing = true
        titleField.stringValue = event.title
        dateMode.selectItem(at: event.usesLunarCalendar == true ? 1 : 0)
        if let date = event.day.date(in: calendar) {
            datePicker.dateValue = date
            month = date
        }
        handleDateModeChanged()
        if let repeatIdx = CountdownRepeatRule.allCases.firstIndex(of: event.effectiveRepeatRule) {
            repeatPicker.selectItem(at: repeatIdx)
        }
        editingTheme = event.effectiveTheme
        feedback.stringValue = ""
        render()
        window?.makeFirstResponder(titleField)
    }

    @objc func startNewEvent() {
        selectedID = nil
        isEditing = true
        titleField.stringValue = ""
        dateMode.selectItem(at: 0)
        handleDateModeChanged()
        repeatPicker.selectItem(at: 0)
        editingTheme = .celebration
        feedback.stringValue = ""
        render()
        window?.makeFirstResponder(titleField)
    }

    @objc func cancelEditing() {
        isEditing = false
        feedback.stringValue = ""
        render()
    }

    @objc func handleThemeSwatch(_ sender: ThemeSwatchButton) {
        editingTheme = sender.cardTheme
        syncEditorVisibility()
        updateLivePreview()
    }

    @objc func handleRepeatChanged() {
        updateLivePreview()
    }

    @objc func handleRestoreDismissedCards() {
        manager?.restoreDismissedTodayCountdowns()
        render()
    }

    @objc func changeMonth(_ sender: NSButton) {
        let calendar = CalendarCountdown.localCalendar
        guard let start = calendar.dateInterval(of: .month, for: month)?.start,
              let result = calendar.date(byAdding: .month, value: sender.tag, to: start) else { return }
        month = result
        if activeTab == .system && !isEditing { systemDate = result }
        render()
        if activeTab == .system && !isEditing { scrollListToTop() }
    }

    @objc func handleToday() { selectDate(Date()) }

    @objc func toggleLunar() {
        UserDefaults.standard.set(lunarToggleButton.state == .on, forKey: Self.showLunarKey)
        render()
    }

    @objc func handleTab() {
        feedback.stringValue = ""
        if activeTab == .system {
            let calendar = CalendarCountdown.localCalendar
            if !calendar.isDate(selectedDate, equalTo: month, toGranularity: .month) {
                systemDate = calendar.dateInterval(of: .month, for: month)?.start
            }
        }
        render()
        scrollListToTop()
    }

    @objc func handleHolidayRegion() {
        holidays.setRegion(holidayRegionPicker.selectedItem?.representedObject as? String)
        render()
    }

    func scrollListToTop() {
        guard let scroll = eventList.enclosingScrollView else { return }
        scroll.contentView.scroll(to: .zero)
        scroll.reflectScrolledClipView(scroll.contentView)
    }

    @objc func reloadSystemCalendar() { render(refreshSystem: true) }

    @objc func handleSystemAccess(_ sender: NSButton) {
        guard !isRequestingAccess, SystemCalendarStore.Source.allCases.indices.contains(sender.tag) else { return }
        let source = SystemCalendarStore.Source.allCases[sender.tag]
        guard source.access == .notDetermined else {
            if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?\(source.settingsAnchor)") {
                NSWorkspace.shared.open(url)
            }
            return
        }
        isRequestingAccess = true
        accessError = nil
        render()
        systemCalendar.requestAccess(to: source) { [weak self] error in
            guard let self else { return }
            isRequestingAccess = false
            accessError = error == nil ? nil : source
            renderIfVisible(refreshSystem: true)
        }
    }

    func controlTextDidChange(_ obj: Notification) {
        guard obj.object as? NSTextField === titleField else { return }
        feedback.stringValue = ""
        updateLivePreview()
    }

    @objc func handleDateChanged() {
        month = datePicker.dateValue
        feedback.stringValue = ""
        render()
    }

    @objc func handleDateModeChanged() {
        let isLunar = dateMode.indexOfSelectedItem == 1
        datePicker.isHidden = isLunar
        lunarInputs.isHidden = !isLunar
        if isLunar { showLunarDate(datePicker.dateValue) }
        updateLivePreview()
    }

    func showLunarDate(_ date: Date) {
        let gregorian = CalendarCountdown.localCalendar
        let lunar = CalendarCountdown.lunarCalendar(timeZone: gregorian.timeZone)
        guard let yearStart = lunar.dateInterval(of: .year, for: date)?.start else { return }
        let year = gregorian.component(.year, from: yearStart)
        if lunarYear.numberOfItems == 0 || !lunarYears.contains(year) {
            lunarYears = min(lunarYears.lowerBound, year)...max(lunarYears.upperBound, year)
            lunarYear.removeAllItems()
            lunarYear.addItems(withTitles: lunarYears.map { L10n.text("calendar.format.105", "{arg1}年", ["arg1": String(describing: $0)]) })
        }
        lunarYear.selectItem(at: year - lunarYears.lowerBound)
        loadLunarMonths(year: year, gregorian: gregorian)
        let monthIndex = lunarMonths.lastIndex { $0 <= date } ?? 0
        lunarMonth.selectItem(at: monthIndex)
        loadLunarDays(preferredDay: lunar.component(.day, from: date), lunar: lunar)
    }

    func loadLunarMonths(year: Int, gregorian: Calendar) {
        lunarMonths = CalendarCountdown.lunarYearStartingIn(year, gregorian: gregorian)
        let lunar = CalendarCountdown.lunarCalendar(timeZone: gregorian.timeZone)
        lunarMonth.removeAllItems()
        lunarMonth.addItems(withTitles: lunarMonths.map { CalendarCountdown.lunarLabel(for: $0, calendar: lunar) })
    }

    func loadLunarDays(preferredDay: Int, lunar: Calendar) {
        let monthIndex = lunarMonth.indexOfSelectedItem
        guard lunarMonths.indices.contains(monthIndex) else { return }
        let start = lunarMonths[monthIndex]
        guard let range = lunar.range(of: .day, in: .month, for: start) else { return }
        lunarDay.removeAllItems()
        lunarDay.addItems(withTitles: range.map { L10n.text("calendar.format.106", "{arg1}日", ["arg1": String(describing: $0)]) })
        lunarDay.selectItem(at: min(max(0, preferredDay - 1), range.count - 1))
    }

    @objc func handleLunarDateChanged(_ sender: NSPopUpButton) {
        let gregorian = CalendarCountdown.localCalendar
        let lunar = CalendarCountdown.lunarCalendar(timeZone: gregorian.timeZone)
        let previous = lunar.dateComponents([.month, .day], from: datePicker.dateValue)
        if sender === lunarYear {
            loadLunarMonths(year: lunarYears.lowerBound + lunarYear.indexOfSelectedItem, gregorian: gregorian)
            let index = lunarMonths.firstIndex {
                let parts = lunar.dateComponents([.month, .day], from: $0)
                return parts.month == previous.month && parts.isLeapMonth == previous.isLeapMonth
            } ?? lunarMonths.firstIndex { lunar.component(.month, from: $0) == previous.month } ?? 0
            lunarMonth.selectItem(at: index)
        }
        if sender !== lunarDay { loadLunarDays(preferredDay: previous.day ?? 1, lunar: lunar) }
        let monthIndex = lunarMonth.indexOfSelectedItem
        guard lunarMonths.indices.contains(monthIndex), lunarDay.indexOfSelectedItem >= 0,
              let date = gregorian.date(byAdding: .day, value: lunarDay.indexOfSelectedItem, to: lunarMonths[monthIndex])
        else { return }
        datePicker.dateValue = date
        handleDateChanged()
    }

    @objc func handleSave() {
        guard let manager else { return }
        let title = titleField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else {
            feedback.stringValue = L10n.text("calendar.enterAnEventName", "请输入事件名称。")
            return
        }
        let day = CountdownDay(date: datePicker.dateValue, calendar: CalendarCountdown.localCalendar)
        let repeatRule = CountdownRepeatRule.allCases.indices.contains(repeatPicker.indexOfSelectedItem)
            ? CountdownRepeatRule.allCases[repeatPicker.indexOfSelectedItem]
            : .oneTime
        let event = CalendarCountdownEvent(
            id: selectedID ?? UUID(),
            title: title,
            day: day,
            usesLunarCalendar: dateMode.indexOfSelectedItem == 1,
            theme: editingTheme,
            repeatRule: repeatRule
        )
        do {
            try manager.saveCalendarEvent(event)
            selectedID = event.id
            isEditing = false
            mode.selectedSegment = Tab.countdown.rawValue
            feedback.stringValue = ""
            render()
        } catch {
            feedback.stringValue = L10n.text("calendar.couldNotSaveTheEventTryAgain", "保存失败，请重试。")
        }
    }

    @objc func handleDelete() {
        guard let manager, let selectedID else { return }
        do {
            try manager.removeCalendarEvent(id: selectedID)
            self.selectedID = nil
            isEditing = false
            feedback.stringValue = ""
            render()
        } catch {
            feedback.stringValue = L10n.text("calendar.couldNotDeleteTheEventTryAgain", "删除失败，请重试。")
        }
    }
}
