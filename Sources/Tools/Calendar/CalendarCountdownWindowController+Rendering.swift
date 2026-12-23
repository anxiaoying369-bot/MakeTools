import AppKit

extension CalendarCountdownWindowController {
    // MARK: - Rendering

    func render(now: Date = Date(), refreshSystem: Bool = false) {
        let calendar = CalendarCountdown.localCalendar
        let today = CountdownDay(date: now, calendar: calendar)
        lastRefreshDay = today
        holidays.refresh(around: today.year, now: now)
        let displayedYear = calendar.component(.year, from: month)
        if displayedYear != today.year { holidays.refresh(around: displayedYear, now: now) }

        let parts = calendar.dateComponents([.year, .month], from: month)
        monthHeading.stringValue = L10n.text("calendar.format", "{arg1} 年 {arg2} 月", [
            "arg1": String(describing: parts.year ?? today.year),
            "arg2": String(describing: parts.month ?? today.month)
        ])
        let chineseHolidays = holidays.region == "CN"
        let showLunar = UserDefaults.standard.object(forKey: Self.showLunarKey) as? Bool ?? chineseHolidays
        lunarToggleButton.state = showLunar ? .on : .off
        holidayLegend.stringValue = chineseHolidays
            ? L10n.text("calendar.offPublicHolidayWorkMakeupWorkday", "休 节假日   班 补班")
            : L10n.text("calendar.publicHolidayLegend", "休 公共假日")

        let date = selectedDate
        let weekStart = holidays.selectedRegion.map { Locale(identifier: "en_\($0)").calendar.firstWeekday }
            ?? Locale.autoupdatingCurrent.calendar.firstWeekday
        let visibleDays = CalendarCountdown.monthGrid(containing: month, calendar: calendar, firstWeekday: weekStart)
        systemCalendar.refresh(visibleDays: visibleDays, calendar: calendar, force: refreshSystem)
        let allEvents = manager?.calendarEvents ?? []
        monthGrid.update(
            dates: visibleDays,
            month: month,
            selected: date,
            now: now,
            calendar: calendar,
            showLunar: showLunar,
            holidays: holidays.daysByDate,
            countdownEvents: allEvents,
            eventDays: Set(systemCalendar.eventsByDay.keys),
            reminderDays: Set(systemCalendar.remindersByDay.keys)
        )

        // Hero Date Header
        let day = CountdownDay(date: date, calendar: calendar)
        heroDateLabel.stringValue = date.formatted(
            .dateTime.year().month(.abbreviated).day().weekday(.abbreviated).locale(L10n.locale)
        )
        let lunarText = showLunar ? CalendarCountdown.lunarLabel(
            for: date, calendar: CalendarCountdown.lunarCalendar(timeZone: calendar.timeZone), includingMonth: true
        ) : ""
        let holidayText = holidays.daysByDate[day].map {
            "\($0.name) · \($0.isOffDay ? L10n.text("calendar.dayOff", "休息") : L10n.text("calendar.makeupDay", "补班"))"
        } ?? ""
        let matchingCount = allEvents.filter { CalendarCountdown.occurs($0, on: day, calendar: calendar) }.count
        let countdownMeta = matchingCount > 0
            ? L10n.text("calendar.countdownCountOnDay", "{count} 项倒计时", ["count": String(matchingCount)])
            : ""
        heroMetaLabel.stringValue = [lunarText, holidayText, countdownMeta].filter { !$0.isEmpty }.joined(separator: "  ·  ")

        if let diff = day.days(from: now, calendar: calendar) {
            let color: NSColor = diff == 0 ? ToolAppearance.amber : (diff > 0 ? ToolAppearance.accent : .secondaryLabelColor)
            heroDeltaBadge.update(text: CalendarCountdown.status(for: diff), color: color)
            heroDeltaBadge.isHidden = false
        } else {
            heroDeltaBadge.isHidden = true
        }

        // Dismissed today theme card banner
        let hasDismissedToday = manager?.hasDismissedTodayCountdowns(now: now) == true
        dismissedBanner.isHidden = !hasDismissedToday || isEditing

        syncEditorVisibility()
        if isEditing {
            updateLivePreview()
        } else {
            renderList(now: now, calendar: calendar)
        }
    }

    func syncEditorVisibility() {
        listModeContainer.isHidden = isEditing
        editorModeContainer.isHidden = !isEditing
        for swatch in themeSwatches {
            swatch.isChosen = (swatch.cardTheme == editingTheme)
        }
        saveButton.title = selectedID == nil ? L10n.text("calendar.save", "保存") : L10n.text("calendar.updateEvent", "更新事件")
        editorHeading.stringValue = selectedID == nil
            ? L10n.text("calendar.newCountdownTitle", "新建倒计时")
            : L10n.text("calendar.editCountdownTitle", "编辑倒计时")
        deleteButton.isHidden = selectedID == nil
    }

    func updateLivePreview() {
        let calendar = CalendarCountdown.localCalendar
        let showLunar = lunarToggleButton.state == .on
        let date = datePicker.dateValue
        let dateText = date.formatted(.dateTime.month(.abbreviated).day().locale(L10n.locale))
        let lunarText = showLunar ? CalendarCountdown.lunarLabel(
            for: date, calendar: CalendarCountdown.lunarCalendar(timeZone: calendar.timeZone), includingMonth: true
        ) : ""
        let subtitle = [L10n.text("calendar.today", "就是今天"), dateText, lunarText]
            .filter { !$0.isEmpty }.joined(separator: " · ")
        livePreview.update(
            title: titleField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines),
            subtitle: subtitle,
            theme: editingTheme
        )
    }

    func renderList(now: Date, calendar: Calendar) {
        eventList.removeAllArrangedSubviews()
        holidayRegionRow?.isHidden = activeTab != .holidays

        switch activeTab {
        case .system:
            renderSystemList(calendar: calendar)
        case .holidays:
            refreshHolidayRegionPicker()
            holidayRows = HolidayCountdown.upcoming(in: Array(holidays.daysByDate.values), now: now, calendar: calendar)
            if holidayRows.isEmpty {
                let syncing = holidays.isSyncing(around: calendar.component(.year, from: now))
                appendEmptyRow(syncing
                    ? L10n.text("calendar.syncingMainlandCalendarHolidays", "正在同步节假日…")
                    : L10n.text("calendar.noUpcomingHolidaysSynced", "暂无已同步的近期节假日"))
            }
            for (index, item) in holidayRows.enumerated() {
                appendHolidayCard(item, index: index, calendar: calendar)
            }
        case .countdown:
            eventRows = CalendarCountdown.orderedEvents(manager?.calendarEvents ?? [], now: now, calendar: calendar)
            if eventRows.isEmpty {
                appendEmptyRow(L10n.text("calendar.selectADateAndAddAnEvent", "点击右上角「新建」添加你的第一个倒计时"))
                return
            }
            let todayRows = eventRows.filter { $0.1 == 0 }
            let upcomingRows = eventRows.filter { $0.1 > 0 }
            let pastRows = eventRows.filter { $0.1 < 0 }

            if !todayRows.isEmpty {
                appendSectionHeading(L10n.text("calendar.sectionTodayLive", "今日到期 · 灵动岛常驻中"), tint: ToolAppearance.amber)
                for (event, days) in todayRows {
                    appendCountdownCard(event: event, days: days, now: now, calendar: calendar, isTodayCard: true)
                }
            }
            if !upcomingRows.isEmpty {
                appendSectionHeading(L10n.text("calendar.sectionUpcoming", "即将到来"))
                for (event, days) in upcomingRows {
                    appendCountdownCard(event: event, days: days, now: now, calendar: calendar, isTodayCard: false)
                }
            }
            if !pastRows.isEmpty {
                appendSectionHeading(L10n.text("calendar.sectionPast", "已过去"))
                for (event, days) in pastRows {
                    appendCountdownCard(event: event, days: days, now: now, calendar: calendar, isTodayCard: false)
                }
            }
        }
    }

    func appendCountdownCard(
        event: CalendarCountdownEvent, days: Int, now: Date, calendar: Calendar, isTodayCard: Bool
    ) {
        let effective = CalendarCountdown.effectiveDay(for: event, now: now, calendar: calendar) ?? event.day
        let dateText = effective.date(in: calendar)?.formatted(.dateTime.month(.abbreviated).day().locale(L10n.locale))
            ?? "\(effective.month)/\(effective.day)"
        let repeatBadge = event.effectiveRepeatRule.shortBadge ?? ""
        let detail = [dateText, repeatBadge].filter { !$0.isEmpty }.joined(separator: " · ")

        let card = CalendarEventRowCard(
            event: event,
            days: days,
            dateDetail: detail,
            isSelected: event.id == selectedID,
            isTodayCard: isTodayCard
        )
        card.onSelect = { [weak self] in
            guard let self, let date = effective.date(in: calendar) else { return }
            self.selectedID = event.id
            self.datePicker.dateValue = date
            self.month = date
            self.render()
        }
        card.onEdit = { [weak self] in
            self?.openEditor(for: event)
        }
        eventList.addArrangedSubview(card)
        card.widthAnchor.constraint(equalTo: eventList.widthAnchor).isActive = true
    }

    func appendHolidayCard(_ item: HolidayCountdown, index: Int, calendar: Calendar) {
        let titleLabel = NSTextField(labelWithString: item.holiday.name)
        titleLabel.font = .systemFont(ofSize: 12.5, weight: .semibold)
        titleLabel.lineBreakMode = .byTruncatingTail
        titleLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        let dateText = item.holiday.day.date(in: calendar)?
            .formatted(.dateTime.year().month(.abbreviated).day().locale(L10n.locale))
            ?? "\(item.holiday.day.month)/\(item.holiday.day.day)"
        let subLabel = NSTextField(labelWithString: "\(dateText) · \(L10n.text("calendar.dayOff", "休息"))")
        subLabel.font = .systemFont(ofSize: 11)
        subLabel.textColor = .secondaryLabelColor

        let texts = vertical([titleLabel, subLabel], spacing: 2)
        let badge = ToolStatusBadge(text: CalendarCountdown.status(for: item.days), color: ToolAppearance.emerald)
        badge.setContentHuggingPriority(.required, for: .horizontal)

        let row = horizontal([texts, badge], spacing: 8)
        let card = ToolAppearance.section(row, fill: ToolAppearance.surface, inset: 10)
        let click = NSClickGestureRecognizer(target: self, action: #selector(handleHolidayCardClick(_:)))
        card.addGestureRecognizer(click)
        card.identifier = NSUserInterfaceItemIdentifier("holiday-\(index)")
        eventList.addArrangedSubview(card)
        card.widthAnchor.constraint(equalTo: eventList.widthAnchor).isActive = true
    }

    @objc func handleHolidayCardClick(_ sender: NSClickGestureRecognizer) {
        guard let id = sender.view?.identifier?.rawValue,
              id.hasPrefix("holiday-"),
              let index = Int(id.dropFirst("holiday-".count)),
              holidayRows.indices.contains(index),
              let date = holidayRows[index].holiday.day.date(in: CalendarCountdown.localCalendar) else { return }
        selectDate(date)
    }

    func refreshHolidayRegionPicker() {
        let locale = L10n.locale
        if holidayRegionPicker.numberOfItems == 0 {
            holidayRegionPicker.addItem(withTitle: L10n.text("language.system", "跟随系统"))
            let entries = HolidayCalendar.regions.map { code in
                (code, locale.localizedString(forRegionCode: code) ?? code)
            }.sorted { $0.1.localizedStandardCompare($1.1) == .orderedAscending }
            for (code, name) in entries {
                let item = NSMenuItem(title: name, action: nil, keyEquivalent: "")
                item.representedObject = code
                holidayRegionPicker.menu?.addItem(item)
            }
        }
        let system = Locale.autoupdatingCurrent.region?.identifier
        holidayRegionPicker.item(at: 0)?.title = system.map {
            L10n.text("calendar.followSystemRegion", "跟随系统（{region}）",
                      ["region": locale.localizedString(forRegionCode: $0) ?? $0])
        } ?? L10n.text("language.system", "跟随系统")
        holidayRegionPicker.select(holidayRegionPicker.itemArray.first {
            $0.representedObject as? String == holidays.selectedRegion
        })
    }

    func renderSystemList(calendar: Calendar) {
        let day = CountdownDay(date: selectedDate, calendar: calendar)

        appendSectionHeading(L10n.text("calendar.events", "日程"))
        if SystemCalendarStore.Source.events.access == .fullAccess {
            let events = systemCalendar.eventsByDay[day] ?? []
            if events.isEmpty { appendEmptyRow(L10n.text("calendar.noEventsOnThisDay", "当天没有日程")) }
            let formatter = DateIntervalFormatter()
            formatter.locale = L10n.locale
            formatter.calendar = calendar
            formatter.timeZone = calendar.timeZone
            formatter.timeStyle = .short
            for event in events {
                formatter.dateStyle = calendar.isDate(event.start, inSameDayAs: event.end) ? .none : .short
                let time = event.isAllDay ? L10n.text("calendar.allDay", "全天") : formatter.string(from: event.start, to: max(event.end, event.start))
                appendSystemCard(event.title, detail: "\(time) · \(event.calendarName)", accent: .systemBlue)
            }
        } else {
            appendAccessControl(for: .events)
        }

        appendSectionHeading(L10n.text("calendar.incompleteReminders", "未完成待办"))
        if SystemCalendarStore.Source.reminders.access != .fullAccess {
            appendAccessControl(for: .reminders)
        } else if systemCalendar.reminderLoadFailed {
            appendEmptyRow(L10n.text("calendar.cannotReadReminders", "无法读取提醒事项"))
            eventList.addArrangedSubview(button(L10n.text("calendar.syncAgain", "重新同步"), symbol: "arrow.clockwise", action: #selector(reloadSystemCalendar)))
        } else {
            let reminders = systemCalendar.remindersByDay[day] ?? []
            if reminders.isEmpty {
                appendEmptyRow(systemCalendar.isLoadingReminders
                    ? L10n.text("calendar.readingReminders", "正在读取提醒事项…")
                    : L10n.text("calendar.noRemindersOnThisDay", "当天没有待办"))
            }
            for reminder in reminders {
                let time = reminder.due.flatMap { due in
                    reminder.hasDueTime ? due.formatted(.dateTime.hour().minute().locale(L10n.locale)) : nil
                } ?? L10n.text("calendar.allDay", "全天")
                appendSystemCard(reminder.title, detail: "\(time) · \(reminder.listName)", accent: .systemOrange)
            }

            if !systemCalendar.undatedReminders.isEmpty {
                appendSectionHeading(L10n.text("calendar.remindersWithoutADate", "没有日期的待办"))
                for reminder in systemCalendar.undatedReminders {
                    appendSystemCard(reminder.title, detail: reminder.listName, accent: .systemOrange)
                }
            }
        }
    }

    func appendAccessControl(for source: SystemCalendarStore.Source) {
        if source.access == .restricted {
            appendEmptyRow(L10n.text("calendar.theSystemRestrictsAccessTo", "系统限制了「{arg1}」的访问权限", ["arg1": source.title]))
            return
        }
        if accessError == source && source.access == .notDetermined {
            appendEmptyRow(L10n.text("calendar.couldNotRequestAccessToTryAgain", "无法申请「{arg1}」访问权限，请重试", ["arg1": source.title]))
        }
        let label = source.access == .notDetermined
            ? L10n.text("calendar.allowAccessTo", "允许访问{arg1}", ["arg1": source.title])
            : L10n.text("calendar.allowAccessToInSystemSettings", "在系统设置中允许访问{arg1}", ["arg1": source.title])
        let control = button(label, symbol: "lock", action: #selector(handleSystemAccess(_:)))
        control.tag = SystemCalendarStore.Source.allCases.firstIndex(of: source) ?? 0
        control.isEnabled = !isRequestingAccess
        eventList.addArrangedSubview(control)
    }

    func appendSectionHeading(_ title: String, tint: NSColor = .secondaryLabelColor) {
        let label = NSTextField(labelWithString: title)
        label.font = .systemFont(ofSize: 11.5, weight: .semibold)
        label.textColor = tint
        if let previous = eventList.arrangedSubviews.last {
            eventList.setCustomSpacing(12, after: previous)
        }
        eventList.addArrangedSubview(label)
    }

    func appendSystemCard(_ title: String, detail: String, accent: NSColor) {
        let bar = NSView()
        bar.wantsLayer = true
        bar.layer?.cornerRadius = 2
        bar.layer?.backgroundColor = accent.cgColor
        bar.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            bar.widthAnchor.constraint(equalToConstant: 3.5),
            bar.heightAnchor.constraint(equalToConstant: 28)
        ])

        let label = NSTextField(labelWithString: title)
        label.lineBreakMode = .byTruncatingTail
        label.font = .systemFont(ofSize: 12.5, weight: .medium)
        label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        let subtitle = NSTextField(labelWithString: detail)
        subtitle.lineBreakMode = .byTruncatingTail
        subtitle.textColor = .secondaryLabelColor
        subtitle.font = .systemFont(ofSize: 11)
        subtitle.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        let texts = vertical([label, subtitle], spacing: 2)
        label.widthAnchor.constraint(equalTo: texts.widthAnchor).isActive = true
        subtitle.widthAnchor.constraint(equalTo: texts.widthAnchor).isActive = true

        let row = horizontal([bar, texts], spacing: 9)
        let card = ToolAppearance.section(row, fill: ToolAppearance.surface, inset: 10)
        card.toolTip = "\(title) · \(detail)"
        eventList.addArrangedSubview(card)
        card.widthAnchor.constraint(equalTo: eventList.widthAnchor).isActive = true
    }

    func appendEmptyRow(_ title: String) {
        let label = NSTextField(wrappingLabelWithString: title)
        label.font = .systemFont(ofSize: 12)
        label.textColor = .secondaryLabelColor
        eventList.addArrangedSubview(label)
        label.widthAnchor.constraint(equalTo: eventList.widthAnchor).isActive = true
    }

}
