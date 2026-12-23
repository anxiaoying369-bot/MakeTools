import AppKit

extension CalendarCountdownWindowController {
    // MARK: - View Construction

    func configureView() {
        guard let window, let root = window.contentView else { return }

        // Left Column: Month Header + Grid + Legend
        monthHeading.font = .systemFont(ofSize: 20, weight: .bold)
        monthHeading.setContentCompressionResistancePriority(.required, for: .horizontal)

        let previous = iconButton(symbol: "chevron.left", label: L10n.text("calendar.previousMonth", "上个月"), action: #selector(changeMonth(_:)))
        previous.tag = -1
        let today = button(L10n.text("calendar.today.71", "今天"), symbol: "calendar", action: #selector(handleToday))
        let next = iconButton(symbol: "chevron.right", label: L10n.text("calendar.nextMonth", "下个月"), action: #selector(changeMonth(_:)))
        next.tag = 1

        lunarToggleButton.bezelStyle = .rounded
        lunarToggleButton.setButtonType(.pushOnPushOff)
        lunarToggleButton.font = .systemFont(ofSize: 12, weight: .medium)
        lunarToggleButton.target = self
        lunarToggleButton.action = #selector(toggleLunar)

        let spacer = NSView()
        spacer.setContentHuggingPriority(.fittingSizeCompression, for: .horizontal)
        let monthHeader = horizontal([monthHeading, spacer, previous, today, next, lunarToggleButton], spacing: 6)

        monthGrid.onSelectDate = { [weak self] date in self?.selectDate(date) }

        let dotLegend = horizontal([
            legendDot(ToolAppearance.amber, title: L10n.text("calendar.legendCountdown", "倒计时")),
            legendDot(.systemBlue, title: L10n.text("calendar.events", "日程")),
            legendDot(.systemOrange, title: L10n.text("calendar.reminders", "提醒事项"))
        ], spacing: 10)
        holidayLegend.font = .systemFont(ofSize: 11)
        holidayLegend.textColor = .secondaryLabelColor
        let legendSpacer = NSView()
        legendSpacer.setContentHuggingPriority(.fittingSizeCompression, for: .horizontal)
        let calendarFooter = horizontal([dotLegend, legendSpacer, holidayLegend], spacing: 8)

        let monthColumn = vertical([monthHeader, monthGrid, calendarFooter], spacing: 14)
        for item in [monthHeader, monthGrid, calendarFooter] {
            item.widthAnchor.constraint(equalTo: monthColumn.widthAnchor).isActive = true
        }

        // Right Column: Hero Date Header
        let heroCard = buildHeroDateCard()
        configureDismissedBanner()
        buildListMode()
        buildEditorMode()

        let rightColumn = vertical([heroCard, dismissedBanner, listModeContainer, editorModeContainer], spacing: 12)
        for item in [heroCard, dismissedBanner, listModeContainer, editorModeContainer] {
            item.widthAnchor.constraint(equalTo: rightColumn.widthAnchor).isActive = true
        }

        let monthCard = ToolAppearance.section(monthColumn, inset: 16)
        let detailCard = ToolAppearance.section(rightColumn, fill: ToolAppearance.elevatedSurface, inset: 16)
        for view in [monthCard, detailCard] {
            view.translatesAutoresizingMaskIntoConstraints = false
            root.addSubview(view)
        }
        NSLayoutConstraint.activate([
            monthCard.topAnchor.constraint(equalTo: root.topAnchor, constant: 16),
            monthCard.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 16),
            monthCard.widthAnchor.constraint(equalToConstant: 500),
            monthCard.bottomAnchor.constraint(equalTo: root.bottomAnchor, constant: -16),

            detailCard.leadingAnchor.constraint(equalTo: monthCard.trailingAnchor, constant: 14),
            detailCard.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -16),
            detailCard.topAnchor.constraint(equalTo: monthCard.topAnchor),
            detailCard.bottomAnchor.constraint(equalTo: monthCard.bottomAnchor)
        ])

        syncEditorVisibility()
    }

    func buildHeroDateCard() -> NSView {
        heroDateLabel.font = .systemFont(ofSize: 14.5, weight: .semibold)
        heroDateLabel.lineBreakMode = .byTruncatingTail
        heroDateLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        heroMetaLabel.font = .systemFont(ofSize: 11.5)
        heroMetaLabel.textColor = .secondaryLabelColor
        heroMetaLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        let textStack = vertical([heroDateLabel, heroMetaLabel], spacing: 3)
        heroDateLabel.widthAnchor.constraint(equalTo: textStack.widthAnchor).isActive = true
        heroMetaLabel.widthAnchor.constraint(equalTo: textStack.widthAnchor).isActive = true

        heroDeltaBadge.setContentHuggingPriority(.required, for: .horizontal)
        heroDeltaBadge.setContentCompressionResistancePriority(.required, for: .horizontal)

        let row = horizontal([textStack, heroDeltaBadge], spacing: 10)
        return ToolAppearance.section(row, fill: ToolAppearance.surface, inset: 12)
    }

    func configureDismissedBanner() {
        dismissedBannerLabel.font = .systemFont(ofSize: 11.5)
        dismissedBannerLabel.textColor = .secondaryLabelColor
        dismissedBannerLabel.lineBreakMode = .byTruncatingTail
        dismissedBannerLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        let restoreButton = NSButton(title: L10n.text("calendar.restoreTodayCard", "恢复显示"), target: self, action: #selector(handleRestoreDismissedCards))
        restoreButton.bezelStyle = .rounded
        restoreButton.controlSize = .small
        restoreButton.setContentHuggingPriority(.required, for: .horizontal)

        let row = horizontal([dismissedBannerLabel, restoreButton], spacing: 8)
        row.translatesAutoresizingMaskIntoConstraints = false
        dismissedBanner.addSubview(row)
        NSLayoutConstraint.activate([
            row.topAnchor.constraint(equalTo: dismissedBanner.topAnchor, constant: 7),
            row.bottomAnchor.constraint(equalTo: dismissedBanner.bottomAnchor, constant: -7),
            row.leadingAnchor.constraint(equalTo: dismissedBanner.leadingAnchor, constant: 10),
            row.trailingAnchor.constraint(equalTo: dismissedBanner.trailingAnchor, constant: -10)
        ])
        dismissedBanner.isHidden = true
    }

    func buildListMode() {
        mode.selectedSegment = Tab.countdown.rawValue
        mode.target = self
        mode.action = #selector(handleTab)
        mode.segmentDistribution = .fillEqually

        ToolAppearance.configurePrimary(newEventButton, symbol: "plus")
        newEventButton.target = self
        newEventButton.action = #selector(startNewEvent)
        newEventButton.setContentHuggingPriority(.required, for: .horizontal)

        let topRow = horizontal([mode, newEventButton], spacing: 8)

        let regionTitle = L10n.text("calendar.holidayRegion", "节假日地区")
        holidayRegionPicker.target = self
        holidayRegionPicker.action = #selector(handleHolidayRegion)
        holidayRegionPicker.setAccessibilityLabel(regionTitle)
        holidayRegionPicker.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        let regionLabel = NSTextField(labelWithString: regionTitle)
        regionLabel.font = .systemFont(ofSize: 12)
        regionLabel.textColor = .secondaryLabelColor
        let regionRow = horizontal([regionLabel, holidayRegionPicker], spacing: 8)
        holidayRegionRow = regionRow

        let scroll = configureListScrollView()
        scroll.setContentHuggingPriority(.defaultLow, for: .vertical)

        listModeContainer.orientation = .vertical
        listModeContainer.alignment = .leading
        listModeContainer.spacing = 10
        for item in [topRow, regionRow, scroll] {
            listModeContainer.addArrangedSubview(item)
            item.widthAnchor.constraint(equalTo: listModeContainer.widthAnchor).isActive = true
        }
    }

    func buildEditorMode() {
        let backButton = NSButton(title: L10n.text("calendar.backToList", "返回列表"), target: self, action: #selector(cancelEditing))
        ToolAppearance.configure(backButton, symbol: "chevron.left")
        backButton.controlSize = .small

        editorHeading.font = .systemFont(ofSize: 13, weight: .semibold)
        editorHeading.alignment = .center
        let spacerL = NSView()
        let spacerR = NSView()
        spacerL.setContentHuggingPriority(.defaultLow, for: .horizontal)
        spacerR.setContentHuggingPriority(.defaultLow, for: .horizontal)
        let editorTop = horizontal([backButton, spacerL, editorHeading, spacerR], spacing: 6)

        // Live preview card container
        let previewCaption = NSTextField(labelWithString: L10n.text("calendar.themePreviewTitle", "灵动岛归零主题卡片预览（倒计时 = 0）"))
        previewCaption.font = .systemFont(ofSize: 11)
        previewCaption.textColor = .secondaryLabelColor
        let previewBox = vertical([previewCaption, livePreview], spacing: 6)
        livePreview.widthAnchor.constraint(equalTo: previewBox.widthAnchor).isActive = true
        let previewSection = ToolAppearance.section(previewBox, fill: ToolAppearance.surface, inset: 10)

        // Form fields
        let nameCaption = fieldLabel(L10n.text("calendar.eventName", "事件名称"))
        titleField.placeholderString = L10n.text("calendar.eventNamePlaceholder", "例如：妈妈的生日、项目上线日")
        titleField.setAccessibilityLabel(L10n.text("calendar.eventName", "事件名称"))
        titleField.delegate = self

        let dateCaption = fieldLabel(L10n.text("calendar.eventDateHint", "事件日期（可直接点击左侧月历）"))
        dateMode.addItems(withTitles: [L10n.text("calendar.gregorian", "公历"), L10n.text("calendar.lunar", "农历")])
        dateMode.target = self
        dateMode.action = #selector(handleDateModeChanged)
        dateMode.setAccessibilityLabel(L10n.text("calendar.eventCalendar", "事件日期历法"))

        datePicker.datePickerStyle = .textFieldAndStepper
        datePicker.datePickerElements = [.yearMonthDay]
        datePicker.calendar = CalendarCountdown.localCalendar
        datePicker.dateValue = Date()
        datePicker.target = self
        datePicker.action = #selector(handleDateChanged)
        datePicker.setAccessibilityLabel(L10n.text("calendar.eventDate", "事件日期"))

        lunarInputs.orientation = .horizontal
        lunarInputs.alignment = .centerY
        lunarInputs.spacing = 4
        for (picker, label) in [
            (lunarYear, L10n.text("calendar.lunarYear", "农历年份")),
            (lunarMonth, L10n.text("calendar.lunarMonth", "农历月份")),
            (lunarDay, L10n.text("calendar.lunarDay", "农历日期"))
        ] {
            picker.controlSize = .small
            picker.target = self
            picker.action = #selector(handleLunarDateChanged(_:))
            picker.setAccessibilityLabel(label)
            lunarInputs.addArrangedSubview(picker)
        }
        lunarInputs.isHidden = true
        let dateRow = horizontal([dateMode, datePicker, lunarInputs], spacing: 6)

        let repeatCaption = fieldLabel(L10n.text("calendar.repeatRule", "重复规则"))
        repeatPicker.addItems(withTitles: CountdownRepeatRule.allCases.map(\.title))
        repeatPicker.target = self
        repeatPicker.action = #selector(handleRepeatChanged)

        let themeCaption = fieldLabel(L10n.text("calendar.themeCardStyle", "主题卡片样式"))
        themeSwatches = CountdownCardTheme.allCases.map {
            ThemeSwatchButton(theme: $0, target: self, action: #selector(handleThemeSwatch(_:)))
        }
        let swatchRow = NSStackView(views: themeSwatches)
        swatchRow.orientation = .horizontal
        swatchRow.distribution = .fillEqually
        swatchRow.spacing = 6

        feedback.font = .systemFont(ofSize: 11)
        feedback.textColor = ToolAppearance.coral

        // Bottom actions
        ToolAppearance.configure(deleteButton, symbol: "trash")
        deleteButton.contentTintColor = ToolAppearance.coral
        deleteButton.target = self
        deleteButton.action = #selector(handleDelete)

        let cancelButton = NSButton(title: L10n.text("calendar.cancel", "取消"), target: self, action: #selector(cancelEditing))
        cancelButton.bezelStyle = .rounded

        ToolAppearance.configurePrimary(saveButton, symbol: "checkmark")
        saveButton.keyEquivalent = "\r"
        saveButton.target = self
        saveButton.action = #selector(handleSave)

        let actionSpacer = NSView()
        actionSpacer.setContentHuggingPriority(.defaultLow, for: .horizontal)
        let actionRow = horizontal([deleteButton, actionSpacer, cancelButton, saveButton], spacing: 8)

        let pushSpacer = NSView()
        pushSpacer.setContentHuggingPriority(.defaultLow, for: .vertical)

        editorModeContainer.orientation = .vertical
        editorModeContainer.alignment = .leading
        editorModeContainer.spacing = 9
        let items: [NSView] = [
            editorTop, previewSection,
            nameCaption, titleField,
            dateCaption, dateRow,
            repeatCaption, repeatPicker,
            themeCaption, swatchRow,
            feedback, pushSpacer, actionRow
        ]
        for item in items {
            editorModeContainer.addArrangedSubview(item)
            if item !== pushSpacer && item !== dateRow && item !== repeatPicker {
                item.widthAnchor.constraint(equalTo: editorModeContainer.widthAnchor).isActive = true
            }
        }
        repeatPicker.widthAnchor.constraint(equalTo: editorModeContainer.widthAnchor).isActive = true
        editorModeContainer.setCustomSpacing(4, after: nameCaption)
        editorModeContainer.setCustomSpacing(4, after: dateCaption)
        editorModeContainer.setCustomSpacing(4, after: repeatCaption)
        editorModeContainer.setCustomSpacing(5, after: themeCaption)
    }

    func configureListScrollView() -> NSScrollView {
        eventList.orientation = .vertical
        eventList.alignment = .leading
        eventList.spacing = 8
        return ToolAppearance.scrollableContainer(
            eventList,
            insets: NSEdgeInsets(top: 0, left: 0, bottom: 4, right: 0)
        )
    }

}
