import AppKit

private final class ToolNavigationRow: NSTableRowView {
    override var interiorBackgroundStyle: NSView.BackgroundStyle { .normal }

    override func drawSelection(in dirtyRect: NSRect) {
        let selection = bounds.insetBy(dx: 10, dy: 2)
        let isDark = effectiveAppearance.isDark
        let path = NSBezierPath(roundedRect: selection, xRadius: 10, yRadius: 10)
        if isDark {
            ToolAppearance.accent.withAlphaComponent(0.22).setFill()
            path.fill()
            ToolAppearance.accent.withAlphaComponent(0.32).setStroke()
            path.lineWidth = 0.75
            path.stroke()
        } else {
            NSColor.white.withAlphaComponent(0.88).setFill()
            path.fill()
            ToolAppearance.accent.withAlphaComponent(0.16).setStroke()
            path.lineWidth = 0.75
            path.stroke()
        }
    }
}

public final class MainWindowController: NSWindowController, NSTableViewDataSource, NSTableViewDelegate, NSWindowDelegate {
    private let tools: [ToolModule]
    private var cachedControllers: [String: NSViewController] = [:]
    private var activeController: NSViewController?

    private let tableView = NSTableView()
    private let detailContainer = ToolSurfaceView(fill: ToolAppearance.canvas, radius: 0, border: nil)

    var onOpenLanguageSettings: (() -> Void)?

    public var onWindowShouldClose: ((NSWindow) -> Bool)?

    public init(tools: [ToolModule], initialToolID: String? = nil) {
        self.tools = tools
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1080, height: 740),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        let root = NSViewController()
        root.view = NSView(frame: NSRect(x: 0, y: 0, width: 1080, height: 740))
        window.contentViewController = root
        window.backgroundColor = ToolAppearance.canvas
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.isMovableByWindowBackground = true
        window.title = "MakeTools"
        window.minSize = NSSize(width: 820, height: 540)
        window.center()
        super.init(window: window)
        window.delegate = self
        setupUI()
        if let initialToolID, tools.contains(where: { $0.id == initialToolID }) {
            selectTool(withID: initialToolID)
        } else {
            selectTool(at: 0)
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    public func windowShouldClose(_ sender: NSWindow) -> Bool {
        onWindowShouldClose?(sender) ?? true
    }

    // MARK: - Public Routing

    var selectedToolID: String? {
        tools.indices.contains(tableView.selectedRow) ? tools[tableView.selectedRow].id : nil
    }

    var markdownPreview: MarkdownToolViewController.Preview? {
        (cachedControllers["markdown-preview"] as? MarkdownToolViewController)?.preview
    }

    func restoreMarkdownPreview(_ preview: MarkdownToolViewController.Preview) {
        let controller = cachedControllers["markdown-preview"] as? MarkdownToolViewController ?? MarkdownToolViewController()
        cachedControllers["markdown-preview"] = controller
        controller.restorePreview(preview)
    }

    public func openMarkdownPicker() {
        selectTool(withID: "markdown-preview")
        if let vc = cachedControllers["markdown-preview"] as? MarkdownToolViewController {
            vc.openFilePicker()
        }
    }

    public func openMarkdownFile(at url: URL) {
        selectTool(withID: "markdown-preview")
        if let vc = cachedControllers["markdown-preview"] as? MarkdownToolViewController {
            vc.loadMarkdownFile(at: url)
        }
    }

    // MARK: - UI Setup

    private func setupUI() {
        guard let contentView = window?.contentView else { return }

        let sidebar = NSVisualEffectView()
        sidebar.material = .sidebar
        sidebar.blendingMode = .behindWindow
        sidebar.state = .followsWindowActiveState
        sidebar.translatesAutoresizingMaskIntoConstraints = false

        let headerStack = NSStackView()
        headerStack.orientation = .vertical
        headerStack.alignment = .leading
        headerStack.spacing = 2
        headerStack.edgeInsets = NSEdgeInsets(top: 46, left: 18, bottom: 20, right: 18)
        headerStack.translatesAutoresizingMaskIntoConstraints = false

        let brandLabel = NSTextField(labelWithString: "MakeTools")
        brandLabel.font = .systemFont(ofSize: 16, weight: .bold)

        let taglineLabel = NSTextField(labelWithString: L10n.text("window.productivityTools", "个人效率工具集"))
        taglineLabel.font = .systemFont(ofSize: 11)
        taglineLabel.textColor = .secondaryLabelColor

        let brandText = NSStackView(views: [brandLabel, taglineLabel])
        brandText.orientation = .vertical
        brandText.alignment = .leading
        brandText.spacing = 1

        let brandIcon: NSView
        if let appIcon = NSApp.applicationIconImage {
            let iconView = NSImageView(image: appIcon)
            iconView.imageScaling = .scaleProportionallyUpOrDown
            iconView.wantsLayer = true
            iconView.layer?.cornerCurve = .continuous
            iconView.layer?.cornerRadius = 9
            iconView.layer?.masksToBounds = true
            iconView.translatesAutoresizingMaskIntoConstraints = false
            NSLayoutConstraint.activate([
                iconView.widthAnchor.constraint(equalToConstant: 36),
                iconView.heightAnchor.constraint(equalToConstant: 36)
            ])
            brandIcon = iconView
        } else {
            brandIcon = ToolAppearance.tile("wrench.and.screwdriver.fill", side: 36, size: 17)
        }

        let brand = NSStackView(views: [brandIcon, brandText])
        brand.orientation = .horizontal
        brand.alignment = .centerY
        brand.spacing = 10
        headerStack.addArrangedSubview(brand)

        let column = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("ToolColumn"))
        column.resizingMask = .autoresizingMask
        tableView.addTableColumn(column)
        tableView.headerView = nil
        tableView.rowHeight = 42
        tableView.intercellSpacing = NSSize(width: 0, height: 3)
        tableView.allowsEmptySelection = false
        tableView.backgroundColor = .clear
        tableView.selectionHighlightStyle = .regular
        tableView.style = .plain
        tableView.setAccessibilityLabel(L10n.text("window.productivityTools", "个人效率工具集"))
        tableView.dataSource = self
        tableView.delegate = self

        let scrollView = NSScrollView()
        scrollView.documentView = tableView
        scrollView.hasVerticalScroller = true
        scrollView.drawsBackground = false
        scrollView.translatesAutoresizingMaskIntoConstraints = false

        let footerDivider = ToolSurfaceView(fill: ToolAppearance.line, radius: 0, border: nil)
        footerDivider.translatesAutoresizingMaskIntoConstraints = false

        let extButton = NSButton(title: L10n.text("language.menu", "语言设置…"), target: self, action: #selector(openLanguageSettings))
        ToolAppearance.configure(extButton, symbol: "globe")
        extButton.controlSize = .regular
        extButton.translatesAutoresizingMaskIntoConstraints = false

        sidebar.addSubview(headerStack)
        sidebar.addSubview(scrollView)
        sidebar.addSubview(footerDivider)
        sidebar.addSubview(extButton)

        let divider = ToolSurfaceView(fill: ToolAppearance.line, radius: 0, border: nil)
        divider.translatesAutoresizingMaskIntoConstraints = false

        detailContainer.translatesAutoresizingMaskIntoConstraints = false

        contentView.addSubview(sidebar)
        contentView.addSubview(divider)
        contentView.addSubview(detailContainer)

        NSLayoutConstraint.activate([
            sidebar.topAnchor.constraint(equalTo: contentView.topAnchor),
            sidebar.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            sidebar.bottomAnchor.constraint(equalTo: contentView.bottomAnchor),
            sidebar.widthAnchor.constraint(equalToConstant: 220),

            headerStack.topAnchor.constraint(equalTo: sidebar.topAnchor),
            headerStack.leadingAnchor.constraint(equalTo: sidebar.leadingAnchor),
            headerStack.trailingAnchor.constraint(equalTo: sidebar.trailingAnchor),

            scrollView.topAnchor.constraint(equalTo: headerStack.bottomAnchor),
            scrollView.leadingAnchor.constraint(equalTo: sidebar.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: sidebar.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: footerDivider.topAnchor, constant: -8),

            footerDivider.leadingAnchor.constraint(equalTo: sidebar.leadingAnchor, constant: 14),
            footerDivider.trailingAnchor.constraint(equalTo: sidebar.trailingAnchor, constant: -14),
            footerDivider.heightAnchor.constraint(equalToConstant: 1),
            footerDivider.bottomAnchor.constraint(equalTo: extButton.topAnchor, constant: -12),

            extButton.leadingAnchor.constraint(equalTo: sidebar.leadingAnchor, constant: 14),
            extButton.trailingAnchor.constraint(equalTo: sidebar.trailingAnchor, constant: -14),
            extButton.bottomAnchor.constraint(equalTo: sidebar.bottomAnchor, constant: -14),

            divider.topAnchor.constraint(equalTo: contentView.topAnchor),
            divider.bottomAnchor.constraint(equalTo: contentView.bottomAnchor),
            divider.leadingAnchor.constraint(equalTo: sidebar.trailingAnchor),
            divider.widthAnchor.constraint(equalToConstant: 1),

            detailContainer.topAnchor.constraint(equalTo: contentView.topAnchor),
            detailContainer.leadingAnchor.constraint(equalTo: divider.trailingAnchor),
            detailContainer.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
            detailContainer.bottomAnchor.constraint(equalTo: contentView.bottomAnchor)
        ])
    }

    // MARK: - Tool Selection

    public func selectTool(withID id: String) {
        if let index = tools.firstIndex(where: { $0.id == id }) {
            selectTool(at: index)
        }
    }

    private func selectTool(at index: Int) {
        guard index >= 0 && index < tools.count else { return }
        if tableView.selectedRow != index {
            tableView.selectRowIndexes(IndexSet(integer: index), byExtendingSelection: false)
        }

        let tool = tools[index]
        let nextVC: NSViewController
        if let cached = cachedControllers[tool.id] {
            nextVC = cached
        } else {
            let created = tool.makeViewController()
            cachedControllers[tool.id] = created
            nextVC = created
        }

        if activeController === nextVC {
            return
        }

        let shouldAnimate = activeController != nil && window?.isVisible == true
        if let current = activeController {
            current.view.removeFromSuperview()
            current.removeFromParent()
        }

        contentViewController?.addChild(nextVC)
        let childView = nextVC.view
        childView.translatesAutoresizingMaskIntoConstraints = false
        detailContainer.addSubview(childView)

        NSLayoutConstraint.activate([
            childView.topAnchor.constraint(equalTo: detailContainer.topAnchor),
            childView.leadingAnchor.constraint(equalTo: detailContainer.leadingAnchor),
            childView.trailingAnchor.constraint(equalTo: detailContainer.trailingAnchor),
            childView.bottomAnchor.constraint(equalTo: detailContainer.bottomAnchor)
        ])

        activeController = nextVC
        if shouldAnimate {
            ToolAppearance.reveal(childView, from: 0.65)
        }
        window?.title = "\(tool.title) — MakeTools"
    }

    @objc private func openLanguageSettings() {
        onOpenLanguageSettings?()
    }

    // MARK: - NSTableViewDataSource & Delegate

    public func numberOfRows(in tableView: NSTableView) -> Int {
        tools.count
    }

    public func tableView(_ tableView: NSTableView, rowViewForRow row: Int) -> NSTableRowView? {
        ToolNavigationRow()
    }

    public func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        guard tools.indices.contains(row) else { return nil }
        let tool = tools[row]
        let isSelected = tableView.selectedRow == row
        let cell = NSView()
        cell.toolTip = tool.subtitle

        let iconView = ToolAppearance.icon(
            tool.symbolName,
            size: 15,
            tint: isSelected ? ToolAppearance.accent : .secondaryLabelColor
        )
        iconView.translatesAutoresizingMaskIntoConstraints = false

        let titleField = NSTextField(labelWithString: tool.title)
        titleField.font = .systemFont(ofSize: 13.5, weight: isSelected ? .semibold : .medium)
        titleField.textColor = isSelected ? .labelColor : .secondaryLabelColor
        titleField.lineBreakMode = .byTruncatingTail
        titleField.translatesAutoresizingMaskIntoConstraints = false

        cell.addSubview(iconView)
        cell.addSubview(titleField)

        NSLayoutConstraint.activate([
            iconView.leadingAnchor.constraint(equalTo: cell.leadingAnchor, constant: 22),
            iconView.widthAnchor.constraint(equalToConstant: 20),
            iconView.centerYAnchor.constraint(equalTo: cell.centerYAnchor),

            titleField.leadingAnchor.constraint(equalTo: iconView.trailingAnchor, constant: 10),
            titleField.trailingAnchor.constraint(equalTo: cell.trailingAnchor, constant: -16),
            titleField.centerYAnchor.constraint(equalTo: cell.centerYAnchor)
        ])

        return cell
    }

    public func tableViewSelectionDidChange(_ notification: Notification) {
        let row = tableView.selectedRow
        if row >= 0 && row < tools.count {
            selectTool(at: row)
            tableView.reloadData(forRowIndexes: IndexSet(integersIn: 0..<tools.count), columnIndexes: IndexSet(integer: 0))
        }
    }
}
