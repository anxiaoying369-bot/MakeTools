import AppKit
import Foundation
import QuartzCore

public final class DynamicIslandContentView: NSView {
    weak var manager: DynamicIslandManager?

    var trackingArea: NSTrackingArea?
    var hoverInWorkItem: DispatchWorkItem?
    var hoverOutWorkItem: DispatchWorkItem?
    var trackedMenu: NSMenu?
    lazy var passwordBook = PasswordBookWindowController()
    var calendarCountdown: CalendarCountdownWindowController?
    weak var presentedPasswordBook: NSWindow?
    weak var presentedBookmarks: NSWindow?

    var hasOpenEditor: Bool {
        calendarCountdown?.window?.isVisible == true ||
            presentedPasswordBook?.isVisible == true || presentedBookmarks?.isVisible == true
    }
    let webBookmarkStore = WebBookmarkStore()
    var webBookmarks: [WebBookmark] = []
    lazy var webBookmarksWindow: WebBookmarksWindowController = {
        let controller = WebBookmarksWindowController(store: webBookmarkStore)
        controller.onChange = { [weak self] bookmarks in
            self?.webBookmarks = bookmarks
            self?.refreshBookmarkCard()
        }
        return controller
    }()
    let editLayoutButton = IslandIconButton(
        symbolName: "pencil", accessibilityLabel: L10n.text("island.layout.edit", "编辑布局…"),
        diameter: 25, pointSize: 10.5, target: nil, action: nil
    )
    var isDragHighlighted = false

    static let outline = IslandColors.stroke.cgColor
    let pillShapeLayer = CAShapeLayer()
    let glass = IslandGlassBackdrop()
    struct GlassShape: Equatable {
        let size: NSSize
        let cornerRadius: CGFloat
        let earRadius: CGFloat
        let isTopAttached: Bool
    }

    var glassShape: GlassShape?
    var appearanceObserver: NSObjectProtocol?
    var usesGlass = false
    var palette = IslandMaterialPalette(material: .midnight, translucent: false)
    public let contentContainer = NSView()
    public internal(set) var currentGeometry: IslandGeometry = IslandGeometry.compute(
        screenFrame: NSRect(x: 0, y: 0, width: 1920, height: 1080),
        safeAreaTop: 0,
        notchWidth: nil,
        style: .auto,
        state: .collapsed
    )

    // Mutually exclusive state views (only the active one is mounted in contentContainer)
    let collapsedBar = NSStackView()
    let collapsedCountdownCard = CollapsedCountdownCardView()
    var collapsedTodayEvents: [CalendarCountdownEvent] = []
    var collapsedTodayIndex: Int = 0
    var collapsedTodayLastSwitchUptime: TimeInterval = ProcessInfo.processInfo.systemUptime
    let collapsedShelf = NSStackView()
    var collapsedShelfFiles: [URL] = []
    let hudContainer = NSView()
    let hudBar = NSStackView()
    var hudTopConstraint: NSLayoutConstraint?
    let expandedContainer = NSStackView()
    let expandedBody = NSStackView()
    let expandedScroll = NSScrollView()
    let expandedDocument = FlippedView()
    let bentoHost = NSStackView()
    let footerRow = NSStackView()
    let footerDivider = NSView()
    let toolNavigator = IslandChipButton(
        title: L10n.text("island.toolsMenu", "工具 ▾"), fontSize: 10, horizontalPadding: 9, height: 20,
        target: nil, action: nil
    )

    // Collapsed subviews
    let collapsedDot = NSView()
    let collapsedNotchBrandBadge = NSView()
    let collapsedTitleLabel = NSTextField(labelWithString: "MakeTools")
    let collapsedLeftSpacer = NSView()
    let leftWingContainer = NSStackView()
    let collapsedNotchGapView = NSView()
    var collapsedNotchGapWidthConstraint: NSLayoutConstraint?
    let rightWingContainer = NSStackView()
    let collapsedRightSpacer = NSView()
    let collapsedRightDot = NSView()
    let collapsedMetricLabel = NSTextField(labelWithString: "CPU 0%")
    var displayedCollapsedMetric: CollapsedMetricItem?
    var collapsedEqualWingsConstraint: NSLayoutConstraint?

    // HUD subviews
    let hudIconBadge = NSView()
    let hudIconView = NSImageView()
    let hudTitleLabel = NSTextField(labelWithString: "")
    let hudDetailLabel = NSTextField(labelWithString: "")
    let hudProgressBar = IslandProgressBar(height: 6)

    // Expanded header
    let expandedClockLabel = NSTextField(labelWithString: "00:00:00")
    let expandedBatteryIcon = NSImageView()
    let expandedBatteryLabel = NSTextField(labelWithString: "")
    var topClipboardPill: IslandChipButton?
    let pinButton = IslandIconButton(
        symbolName: "pin",
        accessibilityLabel: L10n.text("island.pinDynamicIsland", "固定灵动岛"),
        diameter: 25,
        pointSize: 10.5,
        target: nil,
        action: nil
    )

    // Bento Card A: Performance & Network (compact 72pt height)
    var systemCard = IslandCardView()
    let cpuGroup = NSStackView()
    let cpuValueLabel = NSTextField(labelWithString: "0%")
    let cpuBar = IslandProgressBar()
    let memGroup = NSStackView()
    let memValueLabel = NSTextField(labelWithString: "0%")
    let memBar = IslandProgressBar()
    let batteryGroup = NSStackView()
    let batteryValueLabel = NSTextField(labelWithString: "100%")
    let batteryBar = IslandProgressBar()
    let downloadSpeedLabel = NSTextField(labelWithString: "↓ 0 B/s")
    let uploadSpeedLabel = NSTextField(labelWithString: "↑ 0 B/s")

    // Bento Card B: Audio & Keep-Awake (compact 72pt height)
    var audioCard = IslandCardView()
    let audioSection = NSStackView()
    let muteButton = IslandIconButton(
        symbolName: "speaker.wave.2.fill",
        accessibilityLabel: L10n.text("island.muteOrUnmute", "静音/取消静音"),
        diameter: 22,
        pointSize: 10,
        target: nil,
        action: nil
    )
    let volumeSlider = NSSlider(value: 0.5, minValue: 0.0, maxValue: 1.0, target: nil, action: nil)
    let volumeValueLabel = NSTextField(labelWithString: "50%")
    let keepAwakeButton = IslandChipButton(
        title: L10n.text("island.keepAwakeOff.263", "☕ 防休眠: 关"),
        fontSize: 10.5,
        horizontalPadding: 14,
        height: 23,
        target: nil,
        action: nil
    )

    // Bento Card C: Focus Timer
    var timerCard = IslandCardView()
    let timerCountdownLabel = NSTextField(labelWithString: "25:00")
    let timerArcGauge = IslandArcGaugeView()
    var timerPresetButtons: [(minutes: Int, button: IslandChipButton)] = []
    let timerToggleButton = IslandIconButton(
        symbolName: "play.fill",
        accessibilityLabel: L10n.text("island.startOrPauseFocus", "开始/暂停专注"),
        diameter: 24,
        pointSize: 10,
        target: nil,
        action: nil
    )

    // Bento Quick Tools Card (combines LAN Transfer, Shortcut Commands, SSH in Bento 3-col mode)
    var quickToolsCard = IslandCardView()
    var quickLANRow: IslandQuickToolRowButton?
    var quickShortcutRow: IslandQuickToolRowButton?
    var quickSSHRow: IslandQuickToolRowButton?

    var bookmarkCard = IslandCardView()
    let bookmarkEmptyLabel = NSTextField(labelWithString: L10n.text("island.addWebsitesThenClickANameTo", "添加常用网页，点击名称即可打开"))
    var bookmarkLinks: [IslandChipButton] = []
    weak var bookmarkManageButton: IslandChipButton?

    var shortcutCard = IslandCardView()
    let shortcutStore = ShortcutCommandStore()
    var shortcuts: [ShortcutCommand] = []
    var shortcutObserver: NSObjectProtocol?
    var shortcutReadFailed = false
    var shortcutIsSending = false
    var shortcutFailure: TerminalCommandRunner.Failure?
    let shortcutStatus = NSTextField(labelWithString: "")
    weak var shortcutRun: IslandChipButton?
    weak var shortcutMenuButton: IslandChipButton?
    weak var shortcutSettings: IslandChipButton?

    var serverConnectionsCard = IslandCardView()
    let knownHosts = KnownHostsStore()
    let sshNoteStore = SSHHostNoteStore()
    var knownHostsObserver: NSObjectProtocol?
    var sshNotesObserver: NSObjectProtocol?
    var sshDestinations: [KnownHostsStore.Destination] = []
    var sshNotes: [String: String] = [:]
    var knownHostsReadFailed = false
    var sshIsSending = false
    var sshFailure: TerminalCommandRunner.Failure?
    let sshStatus = NSTextField(labelWithString: "")
    weak var sshConnect: IslandChipButton?
    weak var sshMenu: IslandChipButton?
    weak var sshSettings: IslandChipButton?

    var lanTransferCard = IslandCardView()
    let lanTransfer = LANTransferController.shared
    var lanTransferObserver: NSObjectProtocol?
    var lanTransferLinkWindow: LANTransferLinkWindowController?
    var revealLANTransferLinkWhenReady = false
    let lanTransferToggle = IslandChipButton(title: L10n.text("island.enable", "开启"), fontSize: 10, horizontalPadding: 9, height: 17,
                                                    target: nil, action: nil)
    let lanTransferQR = IslandChipButton(title: L10n.text("island.qrCode", "二维码"), fontSize: 10, horizontalPadding: 9, height: 17,
                                                target: nil, action: nil)
    let lanTransferCopy = IslandChipButton(title: L10n.text("lanTransfer.copyLink", "复制链接"), fontSize: 10, horizontalPadding: 9, height: 17,
                                                  target: nil, action: nil)
    let lanTransferStatus = NSTextField(labelWithString: "")

    var calendarCard = IslandCardView()
    let calendarDateLabel = NSTextField(labelWithString: "")
    let calendarHolidayPill = NSView()
    let calendarHolidayLabel = NSTextField(labelWithString: "")
    let calendarEventDot1 = NSView()
    let calendarEventLabel = NSTextField(labelWithString: "")
    let calendarEventDot2 = NSView()
    let calendarEventLabel2 = NSTextField(labelWithString: "")
    var calendarHolidayRevision = -1
    var calendarDisplayDay: CountdownDay?
    var displayedCalendarEvents: [CalendarCountdownEvent] = []

    // Bento Card D: File Shelf
    var shelfCard = IslandCardView()
    let shelfHeaderLabel = NSTextField(labelWithString: L10n.text("island.fileShelfTitle", "文件暂存架"))
    let shelfActionsGroup = NSStackView()
    var shelfActionButtons: [NSButton] = []
    let shelfFolderPath = IslandFolderPathField(frame: .zero)
    var shelfRowStacks: [NSStackView] = []
    var shelfCells: [ShelfGridCellView] = []

    // Expanded footer: Clipboard History
    let clipboardIndexLabel = NSTextField(labelWithString: "0/0")
    let clipboardLabel = NSTextField(labelWithString: L10n.text("island.clipboardNoText", "剪贴板: 暂无文本"))

    var lastExpandedLayout: IslandExpandedLayout?
    var lastExpandedCards: [IslandExpandedCard] = []
    var bentoStacks: [NSStackView] = []
    var bentoConstraints: [NSLayoutConstraint] = []
    var displayedState: DynamicIslandState?

    static let clockFormatter: DateFormatter = {
        let fmt = DateFormatter()
        fmt.dateFormat = "HH:mm"
        return fmt
    }()

    let fullTimeFormatter: DateFormatter = {
        let fmt = DateFormatter()
        fmt.locale = L10n.locale
        fmt.dateFormat = L10n.text("island.dateTimeFormat", "M月d日 HH:mm:ss")
        return fmt
    }()

    public init(manager: DynamicIslandManager) {
        self.manager = manager
        super.init(frame: .zero)
        setupView()
        lanTransferObserver = NotificationCenter.default.addObserver(
            forName: LANTransferController.didChange, object: lanTransfer, queue: .main
        ) { [weak self] _ in self?.refreshLANTransferCard() }
        refreshLANTransferCard()
        shortcutObserver = NotificationCenter.default.addObserver(
            forName: ShortcutCommandStore.didChange, object: shortcutStore.defaults, queue: .main
        ) { [weak self] _ in self?.reloadShortcutCommands() }
        reloadShortcutCommands()
        knownHostsObserver = NotificationCenter.default.addObserver(
            forName: KnownHostsStore.didChange, object: nil, queue: .main
        ) { [weak self] _ in
            guard let self, self.displayedState == .expanded,
                  self.lastExpandedCards.contains(.serverConnections) else { return }
            self.reloadServerConnections()
        }
        sshNotesObserver = NotificationCenter.default.addObserver(
            forName: SSHHostNoteStore.didChange, object: sshNoteStore.defaults, queue: .main
        ) { [weak self] _ in
            guard let self, self.displayedState == .expanded,
                  self.lastExpandedCards.contains(.serverConnections) else { return }
            self.reloadServerConnections()
        }
        appearanceObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            guard let self else { return }
            self.applyMaterial(self.manager?.material ?? .midnight)
        }
        registerForDraggedTypes([.fileURL])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        if let lanTransferObserver { NotificationCenter.default.removeObserver(lanTransferObserver) }
        if let shortcutObserver { NotificationCenter.default.removeObserver(shortcutObserver) }
        if let knownHostsObserver { NotificationCenter.default.removeObserver(knownHostsObserver) }
        if let sshNotesObserver { NotificationCenter.default.removeObserver(sshNotesObserver) }
        if let appearanceObserver { NSWorkspace.shared.notificationCenter.removeObserver(appearanceObserver) }
        lanTransferLinkWindow?.close()
    }

}
