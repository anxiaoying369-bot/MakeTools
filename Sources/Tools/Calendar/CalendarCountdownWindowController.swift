import AppKit

final class CalendarCountdownWindowController: NSWindowController, NSTextFieldDelegate {
    weak var manager: DynamicIslandManager?
    let holidays = HolidayCalendar.shared
    let systemCalendar = SystemCalendarStore()
    var observers: [NSObjectProtocol] = []
    var isRequestingAccess = false
    var accessError: SystemCalendarStore.Source?
    var systemDate: Date?

    // Left column (Month Calendar)
    let monthGrid = CalendarMonthGrid()
    let monthHeading = NSTextField(labelWithString: "")
    let lunarToggleButton = NSButton(title: L10n.text("calendar.lunar", "农历"), target: nil, action: nil)
    let holidayLegend = NSTextField(labelWithString: "")

    // Right column: Hero Date Header + Dismissed Banner
    let heroDateLabel = NSTextField(labelWithString: "")
    let heroMetaLabel = NSTextField(wrappingLabelWithString: "")
    let heroDeltaBadge = ToolStatusBadge(text: "", color: ToolAppearance.accent)
    let dismissedBanner = ToolSurfaceView(fill: ToolAppearance.elevatedSurface, radius: 10, border: ToolAppearance.line)
    let dismissedBannerLabel = NSTextField(labelWithString: L10n.text("calendar.todayCardDismissed", "今日灵动岛主题卡片已暂隐"))

    // Right column: List Mode
    let listModeContainer = NSStackView()
    let mode = NSSegmentedControl(
        labels: [
            L10n.text("calendar.myCountdowns", "倒计时"),
            L10n.text("calendar.holidays", "节假日"),
            L10n.text("calendar.systemCalendar", "系统日程")
        ],
        trackingMode: .selectOne,
        target: nil,
        action: nil
    )
    let newEventButton = NSButton(title: L10n.text("calendar.newButton", "新建"), target: nil, action: nil)
    let holidayRegionPicker = NSPopUpButton()
    var holidayRegionRow: NSStackView?
    let eventList = NSStackView()

    // Right column: Inline Editor Mode
    let editorModeContainer = NSStackView()
    let editorHeading = NSTextField(labelWithString: "")
    let livePreview = CalendarThemeCardPreview()
    let titleField = NSTextField(string: "")
    let dateMode = NSPopUpButton()
    let datePicker = NSDatePicker()
    let lunarYear = NSPopUpButton()
    let lunarMonth = NSPopUpButton()
    let lunarDay = NSPopUpButton()
    let lunarInputs = NSStackView()
    let repeatPicker = NSPopUpButton()
    var themeSwatches: [ThemeSwatchButton] = []
    let feedback = NSTextField(wrappingLabelWithString: "")
    let saveButton = NSButton(title: L10n.text("calendar.save", "保存"), target: nil, action: nil)
    let deleteButton = NSButton(title: L10n.text("calendar.deleteEvent", "删除事件"), target: nil, action: nil)

    enum Tab: Int {
        case countdown, holidays, system
    }

    var isEditing = false
    var editingTheme: CountdownCardTheme = .celebration
    var lunarMonths: [Date] = []
    var lunarYears: ClosedRange<Int> = 1900...2100
    var eventRows: [(CalendarCountdownEvent, Int)] = []
    var holidayRows: [HolidayCountdown] = []
    var month = Date()
    var selectedID: UUID?
    var lastRefreshDay: CountdownDay?

    var activeTab: Tab { Tab(rawValue: mode.selectedSegment) ?? .countdown }
    var selectedDate: Date { activeTab == .system && !isEditing ? (systemDate ?? datePicker.dateValue) : datePicker.dateValue }

    static let showLunarKey = "MakeTools.DynamicIsland.calendarShowsLunar"

    init(manager: DynamicIslandManager) {
        self.manager = manager
        let size = NSSize(width: 920, height: 580)
        let panel = FloatingToolPanel(
            title: L10n.text("calendar.calendarAndCountdowns", "日历与日期倒计时"),
            size: size,
            minSize: size
        )
        super.init(window: panel)
        configureView()
        panel.setContentSize(panel.contentMinSize)
        let center = NotificationCenter.default
        observers = [
            center.addObserver(forName: HolidayCalendar.didUpdate, object: holidays, queue: .main) { [weak self] _ in
                self?.renderIfVisible()
            },
            center.addObserver(forName: DynamicIslandManager.didUpdateNotification, object: manager, queue: .main) { [weak self] _ in
                self?.renderIfVisible()
            },
            center.addObserver(forName: NSWindow.didBecomeKeyNotification, object: panel, queue: .main) { [weak self] _ in
                self?.renderIfVisible()
            },
            center.addObserver(forName: .NSSystemTimeZoneDidChange, object: nil, queue: .main) { [weak self] _ in
                self?.renderIfVisible(refreshSystem: true)
            }
        ]
        systemCalendar.onStoreChanged = { [weak self] in self?.renderIfVisible(refreshSystem: true) }
        systemCalendar.onRemindersLoaded = { [weak self] in self?.renderIfVisible() }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    deinit {
        for observer in observers { NotificationCenter.default.removeObserver(observer) }
    }

    func renderIfVisible(refreshSystem: Bool = false) {
        guard window?.isVisible == true else { return }
        render(refreshSystem: refreshSystem)
    }

    func show(from anchor: NSView, selecting eventID: UUID? = nil) {
        guard let window, let parent = anchor.window else { return }
        if !window.isVisible {
            window.positionBelow(parent, inset: 12)
        }
        if let eventID, let manager,
           let event = manager.calendarEvents.first(where: { $0.id == eventID }),
           let date = CalendarCountdown.effectiveDay(for: event, now: Date(), calendar: CalendarCountdown.localCalendar)?.date(in: CalendarCountdown.localCalendar) {
            isEditing = false
            mode.selectedSegment = Tab.countdown.rawValue
            selectedID = eventID
            datePicker.dateValue = date
            month = date
        }
        window.makeKeyAndOrderFront(nil)
        render(refreshSystem: true)
    }

    func refresh(now: Date, calendar: Calendar) {
        guard window?.isVisible == true else { return }
        let day = CountdownDay(date: now, calendar: calendar)
        if day != lastRefreshDay { render(now: now) }
    }


    // MARK: - Helpers

    func fieldLabel(_ text: String) -> NSTextField {
        let label = NSTextField(labelWithString: text)
        label.font = .systemFont(ofSize: 11.5, weight: .medium)
        label.textColor = .secondaryLabelColor
        return label
    }

    func legendDot(_ color: NSColor, title: String) -> NSView {
        let dot = NSView()
        dot.wantsLayer = true
        dot.layer?.cornerRadius = 3
        dot.layer?.backgroundColor = color.cgColor
        dot.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            dot.widthAnchor.constraint(equalToConstant: 6),
            dot.heightAnchor.constraint(equalToConstant: 6)
        ])
        let label = NSTextField(labelWithString: title)
        label.font = .systemFont(ofSize: 11)
        label.textColor = .secondaryLabelColor
        return horizontal([dot, label], spacing: 4)
    }

    func horizontal(_ views: [NSView], spacing: CGFloat) -> NSStackView {
        ToolAppearance.stack(views, orientation: .horizontal, spacing: spacing)
    }

    func vertical(_ views: [NSView], spacing: CGFloat) -> NSStackView {
        ToolAppearance.stack(views, orientation: .vertical, spacing: spacing)
    }

    func button(_ title: String, symbol: String, action: Selector) -> NSButton {
        ToolAppearance.button(title, symbol: symbol, target: self, action: action)
    }

    func iconButton(symbol: String, label: String, action: Selector) -> NSButton {
        let button = NSButton(title: "", target: self, action: action)
        button.bezelStyle = .rounded
        button.image = NSImage(systemSymbolName: symbol, accessibilityDescription: label)?
            .withSymbolConfiguration(.init(pointSize: 11.5, weight: .semibold))
        button.imagePosition = .imageOnly
        button.toolTip = label
        button.setAccessibilityLabel(label)
        return button
    }

}
