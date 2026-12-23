import AppKit

public final class DynamicIslandTool: ToolModule {
    public let id = "dynamic-island"
    public let title = L10n.text("island.dynamicIsland", "系统灵动岛")
    public let subtitle = L10n.text("island.floatingControlsAndLiveSystemStatus", "顶部悬浮中控与实时状态")
    public let symbolName = "rectangle.topthird.inset.filled"

    public init() {}

    public func makeViewController() -> NSViewController {
        DynamicIslandViewController()
    }
}


final class IslandPreviewStageView: NSView {
    let pill = NSView()
    let dot = NSView()
    let leftLabel = NSTextField(labelWithString: "MakeTools")
    let rightLabel = NSTextField(labelWithString: "CPU 0%")

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layerContentsRedrawPolicy = .onSetNeedsDisplay

        pill.wantsLayer = true
        pill.layer?.cornerCurve = .continuous
        pill.layer?.cornerRadius = 17
        pill.layer?.backgroundColor = NSColor(srgbRed: 0.03, green: 0.04, blue: 0.08, alpha: 0.96).cgColor
        pill.layer?.borderWidth = 1
        pill.layer?.borderColor = NSColor(white: 1, alpha: 0.16).cgColor
        pill.layer?.shadowColor = NSColor.black.cgColor
        pill.layer?.shadowOffset = CGSize(width: 0, height: -4)
        pill.layer?.shadowRadius = 10
        pill.layer?.shadowOpacity = 0.35
        pill.translatesAutoresizingMaskIntoConstraints = false

        dot.wantsLayer = true
        dot.layer?.cornerRadius = 3.5
        dot.layer?.backgroundColor = ToolAppearance.accent.cgColor
        dot.translatesAutoresizingMaskIntoConstraints = false

        leftLabel.font = .systemFont(ofSize: 12, weight: .semibold)
        leftLabel.textColor = .white
        leftLabel.lineBreakMode = .byTruncatingTail

        rightLabel.font = .monospacedDigitSystemFont(ofSize: 11.5, weight: .medium)
        rightLabel.textColor = NSColor(srgbRed: 0.65, green: 0.80, blue: 1.0, alpha: 0.92)
        rightLabel.lineBreakMode = .byTruncatingTail

        let spacer = NSView()
        spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)

        let row = NSStackView(views: [dot, leftLabel, spacer, rightLabel])
        row.orientation = .horizontal
        row.alignment = .centerY
        row.spacing = 8
        row.translatesAutoresizingMaskIntoConstraints = false
        pill.addSubview(row)
        addSubview(pill)

        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: 82),
            pill.centerXAnchor.constraint(equalTo: centerXAnchor),
            pill.topAnchor.constraint(equalTo: topAnchor, constant: 14),
            pill.heightAnchor.constraint(equalToConstant: 34),
            pill.widthAnchor.constraint(greaterThanOrEqualToConstant: 240),
            pill.widthAnchor.constraint(lessThanOrEqualTo: widthAnchor, constant: -32),
            dot.widthAnchor.constraint(equalToConstant: 7),
            dot.heightAnchor.constraint(equalToConstant: 7),
            row.leadingAnchor.constraint(equalTo: pill.leadingAnchor, constant: 14),
            row.trailingAnchor.constraint(equalTo: pill.trailingAnchor, constant: -14),
            row.centerYAnchor.constraint(equalTo: pill.centerYAnchor)
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override var wantsUpdateLayer: Bool { true }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        needsDisplay = true
    }

    override func updateLayer() {
        layer?.cornerCurve = .continuous
        layer?.cornerRadius = 12
        layer?.borderWidth = 1
        effectiveAppearance.performAsCurrentDrawingAppearance {
            let isDark = effectiveAppearance.isDark
            layer?.backgroundColor = (isDark
                ? NSColor(srgbRed: 0.08, green: 0.10, blue: 0.16, alpha: 1)
                : NSColor(srgbRed: 0.89, green: 0.92, blue: 0.97, alpha: 1)).cgColor
            layer?.borderColor = ToolAppearance.line.cgColor
        }
    }

    func update(left: String?, right: String?, active: Bool) {
        leftLabel.stringValue = left ?? "MakeTools"
        leftLabel.isHidden = left == nil && right != nil
        rightLabel.stringValue = right ?? ""
        rightLabel.isHidden = right == nil
        dot.layer?.backgroundColor = (active ? ToolAppearance.emerald : NSColor.systemGray).cgColor
        pill.alphaValue = active ? 1.0 : 0.55
    }
}

public final class DynamicIslandViewController: NSViewController, NSTextFieldDelegate, NSMenuDelegate {
    let pages = NSSegmentedControl(
        labels: [L10n.text("island.shortcuts", "快捷操作"),
                 L10n.text("island.appearanceAndInteraction", "外观与交互"),
                 L10n.text("island.features", "功能模块")],
        trackingMode: .selectOne, target: nil, action: nil
    )
    var pageSections: [[NSView]] = []
    var updateObserver: NSObjectProtocol?

    let statusBadge = ToolStatusBadge(text: L10n.text("island.enableDynamicIsland", "运行中"), color: ToolAppearance.emerald)
    let previewStage = IslandPreviewStageView()

    let enabledSwitch = NSSwitch()
    let hoverSwitch = NSSwitch()
    let dragExpandSwitch = NSSwitch()
    let customTitleSwitch = NSSwitch()
    let customTitleField = NSTextField(string: "")
    let collapsedWidthSlider = NSSlider(value: 340, minValue: 160, maxValue: 680, target: nil, action: nil)
    let collapsedWidthValueLabel = NSTextField(labelWithString: L10n.text("island.automatic.203", "自动"))
    let collapsedWidthAutoButton = NSButton(title: L10n.text("island.automatic", "自动适配"), target: nil, action: nil)
    let collapsedPreviewLabel = NSTextField(wrappingLabelWithString: "")
    var collapsedMetricCheckboxes: [CollapsedMetricItem: NSButton] = [:]
    var featureSwitches: [DynamicIslandFeature: NSSwitch] = [:]
    let materialPicker = NSPopUpButton()
    var materialSwatchButtons: [DynamicIslandMaterial: IslandMaterialSwatchButton] = [:]
    var materialMenuTracking = false
    let styleSegmented = NSSegmentedControl(
        labels: DynamicIslandStyle.allCases.map(\.displayTitle),
        trackingMode: .selectOne,
        target: nil,
        action: nil
    )

    let expandedOrderLabel = NSTextField(wrappingLabelWithString: "")

    let cpuBar = ToolProgressBar()
    let cpuValueLabel = NSTextField(labelWithString: "0%")
    let memBar = ToolProgressBar()
    let memValueLabel = NSTextField(labelWithString: "0%")
    let batteryBar = ToolProgressBar()
    let batteryValueLabel = NSTextField(labelWithString: "—")
    let networkValueLabel = NSTextField(labelWithString: "↑0 B/s  ↓0 B/s")

    var focusControls: [NSButton] = []
    let timerDisplayLabel = NSTextField(labelWithString: "25:00")
    let timerToggleButton = NSButton(title: L10n.text("island.startFocus", "开始专注"), target: nil, action: nil)
    let keepAwakeQuickButton = NSButton(title: L10n.text("island.keepAwake.208", "开启防休眠"), target: nil, action: nil)

    public override var nibName: NSNib.Name? { nil }

    deinit {
        if let updateObserver {
            NotificationCenter.default.removeObserver(updateObserver)
        }
    }

    public override func loadView() {
        let stack = NSStackView()
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 14

        let header = ToolAppearance.header(
            title: L10n.text("island.dynamicIsland", "系统灵动岛"),
            subtitle: L10n.text("island.customizeTheFloatingPanelAtTheTop", "自定义屏幕顶部的悬浮控制中心，管理实时指标、快捷操作和功能模块。"),
            symbol: "rectangle.topthird.inset.filled",
            badge: statusBadge
        )

        let heroControlCard = buildHeroControlCard()
        let bentoRow = buildTelemetryAndFocusBentoRow()
        let guideCard = buildGuideCard()
        let expandedLayoutCard = buildExpandedLayoutCard()
        let collapsedDisplayCard = buildCollapsedDisplayCard()
        let featuresCard = buildFeaturesCard()
        let appearanceCard = buildAppearanceCard()

        pageSections = [
            [heroControlCard, bentoRow, guideCard],
            [appearanceCard, expandedLayoutCard, collapsedDisplayCard],
            [featuresCard]
        ]
        pages.target = self
        pages.action = #selector(showSelectedPage)
        pages.selectedSegment = 0
        pages.segmentStyle = .rounded

        stack.addArrangedSubview(header)
        header.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
        stack.setCustomSpacing(16, after: header)

        stack.addArrangedSubview(pages)
        stack.setCustomSpacing(18, after: pages)

        for item in pageSections.flatMap({ $0 }) {
            stack.addArrangedSubview(item)
            item.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
        }
        showSelectedPage()

        self.view = ToolAppearance.scrollableContainer(
            stack,
            insets: NSEdgeInsets(top: 34, left: 32, bottom: 36, right: 32)
        )
    }

    public override func viewDidLoad() {
        super.viewDidLoad()
        syncFromManager()
        updateObserver = NotificationCenter.default.addObserver(
            forName: DynamicIslandManager.didUpdateNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.syncFromManager()
        }
    }

    @objc func showSelectedPage() {
        for (index, sections) in pageSections.enumerated() {
            for section in sections { section.isHidden = index != pages.selectedSegment }
        }
    }

}
