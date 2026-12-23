import AppKit
import Foundation

struct IslandClipboardEntry {
    let id = UUID()
    let text: String
    let preview: String

    init?(text: String) {
        let singleLine = text
            .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !singleLine.isEmpty else { return nil }

        self.text = text
        preview = singleLine.count > 120 ? String(singleLine.prefix(120)) + "…" : singleLine
    }
}

/// Central coordinator for Dynamic Island settings, modular features, live telemetry, and overlay lifecycle.
public final class DynamicIslandManager {
    public static let shared = DynamicIslandManager()
    public static let didUpdateNotification = Notification.Name("MakeTools.DynamicIslandDidUpdate")
    public static let maxShelfFiles = 9

    enum DefaultsKey {
        static let isEnabled = "MakeTools.DynamicIsland.isEnabled"
        static let material = "MakeTools.DynamicIsland.material"
        static let style = "MakeTools.DynamicIsland.style"
        static let expandedLayout = "MakeTools.DynamicIsland.expandedLayout"
        static let bentoLayoutMigrated = "MakeTools.DynamicIsland.bentoLayoutMigrated"
        static let expandedCardOrder = "MakeTools.DynamicIsland.expandedCardOrder"
        static let hiddenExpandedCards = "MakeTools.DynamicIsland.hiddenExpandedCards"
        static let hoverToExpand = "MakeTools.DynamicIsland.hoverToExpand"
        static let dragToExpand = "MakeTools.DynamicIsland.dragToExpand"
        static let showCollapsedCustomTitle = "MakeTools.DynamicIsland.showCollapsedCustomTitle"
        static let collapsedCustomTitle = "MakeTools.DynamicIsland.collapsedCustomTitle"
        static let collapsedMetrics = "MakeTools.DynamicIsland.collapsedMetrics"
        static let collapsedCustomWidth = "MakeTools.DynamicIsland.collapsedCustomWidth"
        static let featurePrefix = "MakeTools.DynamicIsland.feature."
    }

    public var isEnabled: Bool {
        didSet {
            UserDefaults.standard.set(isEnabled, forKey: DefaultsKey.isEnabled)
            if isEnabled {
                startLoopAndWindow()
            } else {
                stopLoopAndWindow()
            }
            notifyUpdated()
        }
    }

    var material: DynamicIslandMaterial {
        didSet {
            guard material != oldValue else { return }
            UserDefaults.standard.set(material.rawValue, forKey: DefaultsKey.material)
            windowController?.applyMaterial(material)
            notifyUpdated()
        }
    }

    public var style: DynamicIslandStyle {
        didSet {
            guard style != oldValue else { return }
            UserDefaults.standard.set(style.rawValue, forKey: DefaultsKey.style)
            windowController?.syncState(animated: false)
            notifyUpdated()
        }
    }

    var expandedLayout: IslandExpandedLayout
    var expandedCardOrder: [IslandExpandedCard]
    var hiddenExpandedCards: Set<IslandExpandedCard>
    var calendarEvents: [CalendarCountdownEvent]
    let calendarStore = CalendarCountdownStore()
    let countdownDismissalStore = CountdownDismissalStore()
    var expandedNotice: (title: String, detail: String)?

    var layoutEditor: IslandLayoutEditor?

    var layoutDraft: IslandLayoutDraft {
        IslandLayoutDraft(layout: expandedLayout, order: expandedCardOrder, hidden: hiddenExpandedCards)
    }

    func openLayoutEditor(from anchor: NSView?) {
        if let layoutEditor, layoutEditor.window?.isVisible == true {
            layoutEditor.window?.makeKeyAndOrderFront(nil)
            return
        }
        let editor = IslandLayoutEditor(manager: self)
        layoutEditor = editor
        editor.show(from: anchor)
    }

    func applyLayoutDraft(_ draft: IslandLayoutDraft) {
        if draft.hidden.contains(.shelf) && !hiddenExpandedCards.contains(.shelf) {
            endExternalFileDrag(shouldCollapseIfNeeded: false)
        }
        updateExpandedLayout(draft.layout, order: draft.order, hidden: draft.hidden)
    }

    func updateExpandedLayout(
        _ layout: IslandExpandedLayout, order: [IslandExpandedCard], hidden: Set<IslandExpandedCard>? = nil
    ) {
        let hidden = hidden ?? hiddenExpandedCards
        guard layout != expandedLayout || order != expandedCardOrder || hidden != hiddenExpandedCards else { return }
        expandedLayout = layout
        expandedCardOrder = order
        hiddenExpandedCards = hidden
        UserDefaults.standard.set(layout.rawValue, forKey: DefaultsKey.expandedLayout)
        UserDefaults.standard.set(order.map(\.rawValue), forKey: DefaultsKey.expandedCardOrder)
        UserDefaults.standard.set(IslandExpandedCard.allCases.filter { hidden.contains($0) }.map(\.rawValue),
                                  forKey: DefaultsKey.hiddenExpandedCards)
        windowController?.syncState(animated: state == .expanded)
        notifyUpdated()
    }

    public var hoverToExpand: Bool {
        didSet {
            UserDefaults.standard.set(hoverToExpand, forKey: DefaultsKey.hoverToExpand)
            notifyUpdated()
        }
    }

    public var dragToExpand: Bool {
        didSet {
            UserDefaults.standard.set(dragToExpand, forKey: DefaultsKey.dragToExpand)
            if !dragToExpand {
                endExternalFileDrag(shouldCollapseIfNeeded: false)
            }
            notifyUpdated()
        }
    }

    public var showCollapsedCustomTitle: Bool {
        didSet {
            UserDefaults.standard.set(showCollapsedCustomTitle, forKey: DefaultsKey.showCollapsedCustomTitle)
            windowController?.syncState(animated: state == .collapsed)
            notifyUpdated()
        }
    }

    public var collapsedCustomTitle: String {
        didSet {
            UserDefaults.standard.set(collapsedCustomTitle, forKey: DefaultsKey.collapsedCustomTitle)
            windowController?.syncState(animated: state == .collapsed)
            notifyUpdated()
        }
    }

    /// 0 means automatic adaptation; > 0 fixes the collapsed pill width within 160...680 pt.
    public var collapsedCustomWidth: CGFloat {
        didSet {
            if collapsedCustomWidth > 0 {
                let clamped = min(680, max(160, collapsedCustomWidth))
                if clamped != collapsedCustomWidth {
                    collapsedCustomWidth = clamped
                    return
                }
            } else if collapsedCustomWidth < 0 {
                collapsedCustomWidth = 0
                return
            }
            UserDefaults.standard.set(Double(collapsedCustomWidth), forKey: DefaultsKey.collapsedCustomWidth)
            if state == .collapsed {
                windowController?.syncState(animated: false)
            }
            notifyUpdated()
        }
    }

    public var currentCollapsedPillWidth: CGFloat {
        windowController?.currentCollapsedPillWidth ?? (collapsedCustomWidth > 0 ? collapsedCustomWidth : 196)
    }

    public var orderedEnabledCollapsedMetrics: [CollapsedMetricItem] {
        CollapsedMetricItem.allCases.filter { collapsedMetrics.contains($0) }
    }

    public var hoverDelay: TimeInterval = 0.18

    public var clipboardToastEnabled: Bool {
        get { isFeatureEnabled(.clipboardHistory) }
        set { setFeature(.clipboardHistory, enabled: newValue) }
    }

    public internal(set) var isPinned: Bool = false
    public internal(set) var state: DynamicIslandState = .collapsed
    public internal(set) var latestSnapshot: SystemSnapshot = .empty
    public let focusTimer = FocusTimerModel(minutes: 25)
    public let audioController = SystemAudioController()
    public let keepAwakeController = KeepAwakeController()

    public internal(set) var droppedFiles: [URL] = []
    public internal(set) var selectedFileIndex: Int = 0

    public var selectedDroppedFile: URL? {
        guard !droppedFiles.isEmpty,
              selectedFileIndex >= 0,
              selectedFileIndex < droppedFiles.count else {
            return droppedFiles.first
        }
        return droppedFiles[selectedFileIndex]
    }

    var clipboardEntries: [IslandClipboardEntry] = []
    public var clipboardHistory: [String] { clipboardEntries.map(\.preview) }
    public internal(set) var clipboardHistoryIndex: Int = 0

    public var isInternalDragInProgress: Bool = false
    public internal(set) var isExternalFileDragActive: Bool = false

    public var latestClipboardText: String {
        currentClipboardItem
    }

    public var currentClipboardItem: String {
        guard clipboardEntries.indices.contains(clipboardHistoryIndex) else { return "" }
        return clipboardEntries[clipboardHistoryIndex].preview
    }

    public var isKeepAwakeActive: Bool {
        keepAwakeController.isActive
    }

    public var activeExpandedCardCount: Int { activeExpandedCards.count }

    var activeExpandedCards: [IslandExpandedCard] {
        expandedCardOrder.filter { !hiddenExpandedCards.contains($0) && isExpandedCardEnabled($0) }
    }

    var isFileShelfVisible: Bool { isExpandedCardEnabled(.shelf) && !hiddenExpandedCards.contains(.shelf) }

    func isExpandedCardEnabled(_ card: IslandExpandedCard) -> Bool {
        switch card {
        case .performance:
            return isFeatureEnabled(.systemMonitor) || isFeatureEnabled(.downloadSpeed) || isFeatureEnabled(.uploadSpeed)
        case .audio: return isFeatureEnabled(.audioControl) || isFeatureEnabled(.keepAwake)
        case .focus: return isFeatureEnabled(.focusTimer)
        case .shelf: return isFeatureEnabled(.fileShelf)
        case .calendar: return isFeatureEnabled(.calendarCountdown)
        case .bookmarks: return isFeatureEnabled(.webBookmarks)
        case .lanTransfer: return isFeatureEnabled(.lanTransfer)
        case .shortcutCommands: return isFeatureEnabled(.shortcutCommands)
        case .serverConnections: return isFeatureEnabled(.serverConnections)
        }
    }

    var onOpenMainWindow: ((String?) -> Void)?

    let metricsReader = SystemMetricsReader()
    var featureStates: [DynamicIslandFeature: Bool] = [:]
    var collapsedMetrics: Set<CollapsedMetricItem> = []
    var collapsedMetricRotation = CollapsedMetricRotation()
    var windowController: DynamicIslandWindowController?
    var tickTimer: Timer?
    var focusTickTimer: Timer?
    var focusDeadline: ContinuousClock.Instant?
    var pendingLanguageRefresh = false
    var hudDismissWorkItem: DispatchWorkItem?
    var dragAutoCollapseWorkItem: DispatchWorkItem?
    var lastPasteboardChangeCount: Int
    var fileDragGesture = IslandFileDragGesture()
    var hasSampledBaseline = false
    var expandedByExternalDrag = false
    var screenObserver: NSObjectProtocol?
    var globalDragMonitor: Any?
    var localDragMonitor: Any?

    private init() {
        let defaults = UserDefaults.standard
        self.calendarEvents = CalendarCountdownStore(defaults: defaults).load()
        if defaults.object(forKey: DefaultsKey.isEnabled) == nil {
            defaults.set(true, forKey: DefaultsKey.isEnabled)
        }
        self.isEnabled = defaults.bool(forKey: DefaultsKey.isEnabled)

        material = DynamicIslandMaterial.restored(defaults.string(forKey: DefaultsKey.material))
        let rawStyle = defaults.integer(forKey: DefaultsKey.style)
        self.style = DynamicIslandStyle(rawValue: rawStyle) ?? .auto
        let savedLayout = defaults.string(forKey: DefaultsKey.expandedLayout) ?? ""
        if !defaults.bool(forKey: DefaultsKey.bentoLayoutMigrated) {
            defaults.set(true, forKey: DefaultsKey.bentoLayoutMigrated)
            if savedLayout.isEmpty || savedLayout == IslandExpandedLayout.shelfRight.rawValue {
                defaults.set(IslandExpandedLayout.bento.rawValue, forKey: DefaultsKey.expandedLayout)
                self.expandedLayout = .bento
            } else {
                self.expandedLayout = IslandExpandedLayout(rawValue: savedLayout) ?? .bento
            }
        } else {
            self.expandedLayout = IslandExpandedLayout(rawValue: savedLayout) ?? .bento
        }
        self.expandedCardOrder = IslandExpandedCard.restoredOrder(
            from: defaults.stringArray(forKey: DefaultsKey.expandedCardOrder) ?? []
        )
        self.hiddenExpandedCards = Set(
            (defaults.stringArray(forKey: DefaultsKey.hiddenExpandedCards) ?? []).compactMap(IslandExpandedCard.init(rawValue:))
        )

        if defaults.object(forKey: DefaultsKey.hoverToExpand) == nil {
            defaults.set(true, forKey: DefaultsKey.hoverToExpand)
        }
        self.hoverToExpand = defaults.bool(forKey: DefaultsKey.hoverToExpand)

        if defaults.object(forKey: DefaultsKey.dragToExpand) == nil {
            defaults.set(true, forKey: DefaultsKey.dragToExpand)
        }
        self.dragToExpand = defaults.bool(forKey: DefaultsKey.dragToExpand)

        if defaults.object(forKey: DefaultsKey.showCollapsedCustomTitle) == nil {
            defaults.set(true, forKey: DefaultsKey.showCollapsedCustomTitle)
        }
        self.showCollapsedCustomTitle = defaults.bool(forKey: DefaultsKey.showCollapsedCustomTitle)
        self.collapsedCustomTitle = defaults.string(forKey: DefaultsKey.collapsedCustomTitle) ?? "MakeTools"
        let storedCustomWidth = CGFloat(defaults.double(forKey: DefaultsKey.collapsedCustomWidth))
        self.collapsedCustomWidth = storedCustomWidth > 0 ? min(680, max(160, storedCustomWidth)) : 0

        let storedMetrics = defaults.stringArray(forKey: DefaultsKey.collapsedMetrics)
        let selection = CollapsedMetricItem.restoredSelection(from: storedMetrics)
        self.collapsedMetrics = selection
        if storedMetrics == nil || storedMetrics?.contains("networkSpeed") == true {
            defaults.set(CollapsedMetricItem.allCases.filter { selection.contains($0) }.map(\.rawValue),
                         forKey: DefaultsKey.collapsedMetrics)
        }

        for feature in DynamicIslandFeature.allCases {
            featureStates[feature] = feature.initialEnabled(in: defaults, keyPrefix: DefaultsKey.featurePrefix)
        }

        self.lastPasteboardChangeCount = NSPasteboard.general.changeCount
        if isFeatureEnabled(.clipboardHistory),
           let text = ClipboardHelper.historyText(from: .general),
           let entry = IslandClipboardEntry(text: text) {
            self.clipboardEntries = [entry]
        }
        self.latestSnapshot = metricsReader.sample()
    }

    func saveCalendarEvent(_ event: CalendarCountdownEvent) throws {
        var updated = calendarEvents
        if let index = updated.firstIndex(where: { $0.id == event.id }) {
            updated[index] = event
        } else {
            updated.append(event)
        }
        try updateCalendarEvents(updated)
    }

    func removeCalendarEvent(id: UUID) throws {
        try updateCalendarEvents(calendarEvents.filter { $0.id != id })
    }

    func updateCalendarEvents(_ events: [CalendarCountdownEvent]) throws {
        try calendarStore.save(events)
        calendarEvents = events
        windowController?.refreshContents()
        notifyUpdated()
    }

    func visibleTodayCountdownEvents(now: Date = Date()) -> [CalendarCountdownEvent] {
        guard isFeatureEnabled(.calendarCountdown) else { return [] }
        let calendar = CalendarCountdown.localCalendar
        let today = CountdownDay(date: now, calendar: calendar)
        let dismissed = countdownDismissalStore.dismissedIDs(for: today)
        return CalendarCountdown.todayEvents(calendarEvents, now: now, calendar: calendar)
            .filter { !dismissed.contains($0.id) }
    }

    func hasDismissedTodayCountdowns(now: Date = Date()) -> Bool {
        guard isFeatureEnabled(.calendarCountdown) else { return false }
        let calendar = CalendarCountdown.localCalendar
        let today = CountdownDay(date: now, calendar: calendar)
        let dismissed = countdownDismissalStore.dismissedIDs(for: today)
        guard !dismissed.isEmpty else { return false }
        return CalendarCountdown.todayEvents(calendarEvents, now: now, calendar: calendar)
            .contains { dismissed.contains($0.id) }
    }

    func dismissTodayCountdown(id: UUID, now: Date = Date()) {
        let today = CountdownDay(date: now, calendar: CalendarCountdown.localCalendar)
        countdownDismissalStore.dismiss(id, on: today)
        windowController?.refreshContents()
        notifyUpdated()
    }

    func restoreDismissedTodayCountdowns(now: Date = Date()) {
        let today = CountdownDay(date: now, calendar: CalendarCountdown.localCalendar)
        countdownDismissalStore.restoreAll(on: today)
        windowController?.refreshContents()
        notifyUpdated()
    }

}
