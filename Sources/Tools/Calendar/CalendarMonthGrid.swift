import AppKit

private final class CalendarDayButton: NSButton {
    private var isSelectedDay = false
    private var isToday = false
    private var isCurrentMonthDay = true
    private var isHovered = false
    private var tracking: NSTrackingArea?

    private let dayBadge = NSView()
    private let dayLabel = NSTextField(labelWithString: "")
    private let holidayLabel = NSTextField(labelWithString: "")
    private let captionLabel = NSTextField(labelWithString: "")
    private let dotsStack = NSStackView()

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        isBordered = false
        title = ""
        wantsLayer = true
        layerContentsRedrawPolicy = .onSetNeedsDisplay

        dayBadge.wantsLayer = true
        dayBadge.layer?.cornerRadius = 11
        dayBadge.translatesAutoresizingMaskIntoConstraints = false

        dayLabel.alignment = .center
        dayLabel.font = .monospacedDigitSystemFont(ofSize: 13.5, weight: .semibold)
        dayLabel.translatesAutoresizingMaskIntoConstraints = false
        dayBadge.addSubview(dayLabel)

        holidayLabel.alignment = .right
        holidayLabel.font = .systemFont(ofSize: 9, weight: .bold)
        holidayLabel.translatesAutoresizingMaskIntoConstraints = false

        captionLabel.alignment = .center
        captionLabel.font = .systemFont(ofSize: 9.5, weight: .regular)
        captionLabel.lineBreakMode = .byTruncatingTail
        captionLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        captionLabel.translatesAutoresizingMaskIntoConstraints = false

        dotsStack.orientation = .horizontal
        dotsStack.alignment = .centerY
        dotsStack.spacing = 3
        dotsStack.translatesAutoresizingMaskIntoConstraints = false

        for view in [dayBadge, holidayLabel, captionLabel, dotsStack] {
            addSubview(view)
        }

        NSLayoutConstraint.activate([
            dayBadge.topAnchor.constraint(equalTo: topAnchor, constant: 4),
            dayBadge.centerXAnchor.constraint(equalTo: centerXAnchor),
            dayBadge.widthAnchor.constraint(equalToConstant: 22),
            dayBadge.heightAnchor.constraint(equalToConstant: 22),

            dayLabel.centerXAnchor.constraint(equalTo: dayBadge.centerXAnchor),
            dayLabel.centerYAnchor.constraint(equalTo: dayBadge.centerYAnchor),

            holidayLabel.topAnchor.constraint(equalTo: topAnchor, constant: 3),
            holidayLabel.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -4),

            captionLabel.topAnchor.constraint(equalTo: dayBadge.bottomAnchor, constant: 1),
            captionLabel.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 2),
            captionLabel.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -2),

            dotsStack.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -4),
            dotsStack.centerXAnchor.constraint(equalTo: centerXAnchor),
            dotsStack.heightAnchor.constraint(equalToConstant: 5)
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func hitTest(_ point: NSPoint) -> NSView? {
        bounds.contains(point) ? self : nil
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        installHoverTrackingArea(&tracking)
    }

    override func mouseEntered(with event: NSEvent) {
        super.mouseEntered(with: event)
        isHovered = true
        needsDisplay = true
    }

    override func mouseExited(with event: NSEvent) {
        super.mouseExited(with: event)
        isHovered = false
        needsDisplay = true
    }

    func update(
        date: Date,
        isCurrentMonth: Bool,
        isSelected: Bool,
        isToday: Bool,
        lunar: String,
        holiday: CalendarHoliday?,
        countdownColors: [NSColor],
        countdownTitles: [String],
        hasEvents: Bool,
        hasReminders: Bool
    ) {
        self.isSelectedDay = isSelected
        self.isToday = isToday
        self.isCurrentMonthDay = isCurrentMonth

        let calendar = CalendarCountdown.localCalendar
        dayLabel.stringValue = String(calendar.component(.day, from: date))
        dayLabel.font = .monospacedDigitSystemFont(ofSize: isToday ? 12.5 : 13.5, weight: isToday || isSelected ? .bold : .semibold)

        if isToday {
            dayLabel.textColor = .white
        } else if isSelected {
            dayLabel.textColor = ToolAppearance.accent
        } else {
            dayLabel.textColor = isCurrentMonth ? .labelColor : .tertiaryLabelColor
        }

        if let holiday {
            holidayLabel.isHidden = false
            holidayLabel.stringValue = holiday.isOffDay
                ? L10n.text("calendar.off", " 休").trimmingCharacters(in: .whitespaces)
                : L10n.text("calendar.work", " 班").trimmingCharacters(in: .whitespaces)
            holidayLabel.textColor = holiday.isOffDay ? ToolAppearance.emerald : ToolAppearance.amber
        } else {
            holidayLabel.isHidden = true
            holidayLabel.stringValue = ""
        }

        let caption = holiday?.name ?? lunar
        captionLabel.stringValue = caption
        captionLabel.isHidden = caption.isEmpty
        captionLabel.textColor = isCurrentMonth ? .secondaryLabelColor : .tertiaryLabelColor

        dotsStack.removeAllArrangedSubviews()
        var colors: [NSColor] = Array(countdownColors.prefix(2))
        if hasEvents { colors.append(.systemBlue) }
        if hasReminders { colors.append(.systemOrange) }
        for color in colors.prefix(4) {
            let dot = NSView()
            dot.wantsLayer = true
            dot.layer?.cornerRadius = 2.5
            dot.layer?.backgroundColor = color.withAlphaComponent(isCurrentMonth ? 0.95 : 0.4).cgColor
            dot.translatesAutoresizingMaskIntoConstraints = false
            NSLayoutConstraint.activate([
                dot.widthAnchor.constraint(equalToConstant: 5),
                dot.heightAnchor.constraint(equalToConstant: 5)
            ])
            dotsStack.addArrangedSubview(dot)
        }

        let dateName = date.formatted(.dateTime.year().month(.wide).day().locale(L10n.locale))
        let details = [
            dateName,
            lunar,
            holiday.map { "\($0.name) · \($0.isOffDay ? L10n.text("calendar.dayOff", "休息") : L10n.text("calendar.makeupDay", "补班"))" } ?? "",
            countdownTitles.isEmpty ? "" : countdownTitles.joined(separator: "、"),
            hasEvents ? L10n.text("calendar.hasEvents", "有日程") : "",
            hasReminders ? L10n.text("calendar.hasIncompleteReminders", "有未完成待办") : ""
        ].filter { !$0.isEmpty }.joined(separator: "，")
        toolTip = details
        setAccessibilityLabel(details)
        setAccessibilityValue(isSelected ? L10n.text("calendar.selected", "已选中") : nil)
        needsDisplay = true
    }

    override var wantsUpdateLayer: Bool { true }

    override func updateLayer() {
        super.updateLayer()
        layer?.cornerCurve = .continuous
        layer?.cornerRadius = 11
        effectiveAppearance.performAsCurrentDrawingAppearance {
            dayBadge.layer?.backgroundColor = isToday ? ToolAppearance.accent.cgColor : NSColor.clear.cgColor
            if isSelectedDay {
                layer?.backgroundColor = ToolAppearance.tint.cgColor
                layer?.borderWidth = 1.2
                layer?.borderColor = ToolAppearance.accent.withAlphaComponent(0.72).cgColor
            } else if isHovered {
                layer?.backgroundColor = ToolAppearance.tint.withAlphaComponent(0.08).cgColor
                layer?.borderWidth = 0.75
                layer?.borderColor = ToolAppearance.line.cgColor
            } else {
                let isDark = effectiveAppearance.isDark
                layer?.backgroundColor = (isCurrentMonthDay
                    ? NSColor(white: isDark ? 1 : 0, alpha: isDark ? 0.028 : 0.018)
                    : NSColor.clear).cgColor
                layer?.borderWidth = 0
                layer?.borderColor = NSColor.clear.cgColor
            }
        }
    }
}

final class CalendarMonthGrid: NSView {
    var onSelectDate: ((Date) -> Void)?
    private var dates: [Date] = []
    private var buttons: [CalendarDayButton] = []
    private var weekdayLabels: [NSTextField] = []

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        weekdayLabels = (0..<7).map { _ in
            let label = NSTextField(labelWithString: "")
            label.alignment = .center
            label.font = .systemFont(ofSize: 11.5, weight: .semibold)
            label.textColor = .secondaryLabelColor
            return label
        }

        let headings = NSStackView(views: weekdayLabels)
        headings.orientation = .horizontal
        headings.distribution = .fillEqually
        headings.spacing = 6
        let stack = NSStackView(views: [headings])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 6
        headings.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true

        for week in 0..<6 {
            let row = NSStackView()
            row.orientation = .horizontal
            row.alignment = .centerY
            row.distribution = .fillEqually
            row.spacing = 6
            for weekday in 0..<7 {
                let button = CalendarDayButton(frame: .zero)
                button.target = self
                button.action = #selector(handleDay(_:))
                button.tag = week * 7 + weekday
                button.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
                row.addArrangedSubview(button)
                button.heightAnchor.constraint(equalToConstant: 54).isActive = true
                buttons.append(button)
            }
            stack.addArrangedSubview(row)
            row.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
        }

        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: topAnchor),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor),
            stack.leadingAnchor.constraint(equalTo: leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor)
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func update(
        dates: [Date],
        month: Date,
        selected: Date,
        now: Date,
        calendar: Calendar,
        showLunar: Bool,
        holidays: [CountdownDay: CalendarHoliday],
        countdownEvents: [CalendarCountdownEvent],
        eventDays: Set<CountdownDay>,
        reminderDays: Set<CountdownDay>
    ) {
        self.dates = dates
        let names = [
            L10n.text("calendar.sun", "日"), L10n.text("calendar.mon", "一"),
            L10n.text("calendar.tue", "二"), L10n.text("calendar.wed", "三"),
            L10n.text("calendar.thu", "四"), L10n.text("calendar.fri", "五"),
            L10n.text("calendar.sat", "六")
        ]
        for (date, label) in zip(dates, weekdayLabels) {
            let weekday = calendar.component(.weekday, from: date)
            label.stringValue = names[weekday - 1]
            let isWeekend = weekday == 1 || weekday == 7
            label.textColor = isWeekend ? ToolAppearance.amber.withAlphaComponent(0.9) : .secondaryLabelColor
        }
        let lunarCalendar = CalendarCountdown.lunarCalendar(timeZone: calendar.timeZone)
        for (date, button) in zip(dates, buttons) {
            let day = CountdownDay(date: date, calendar: calendar)
            let matching = countdownEvents.filter { CalendarCountdown.occurs($0, on: day, calendar: calendar) }
            button.update(
                date: date,
                isCurrentMonth: calendar.isDate(date, equalTo: month, toGranularity: .month),
                isSelected: calendar.isDate(date, inSameDayAs: selected),
                isToday: calendar.isDate(date, inSameDayAs: now),
                lunar: showLunar ? CalendarCountdown.lunarLabel(for: date, calendar: lunarCalendar) : "",
                holiday: holidays[day],
                countdownColors: matching.map { $0.effectiveTheme.visualStyle.accent },
                countdownTitles: matching.map(\.title),
                hasEvents: eventDays.contains(day),
                hasReminders: reminderDays.contains(day)
            )
        }
    }

    @objc private func handleDay(_ sender: NSButton) {
        guard dates.indices.contains(sender.tag) else { return }
        onSelectDate?(dates[sender.tag])
    }
}
