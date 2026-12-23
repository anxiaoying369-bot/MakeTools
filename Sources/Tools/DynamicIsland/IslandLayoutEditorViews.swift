import AppKit


final class LayoutDropArea: NSView {
    var updateDrop: ((NSDraggingInfo) -> Bool)?
    var performDrop: ((NSDraggingInfo) -> Bool)?
    var clearDrop: (() -> Void)?
    var highlighted = false {
        didSet { if oldValue != highlighted { needsDisplay = true } }
    }

    override var wantsUpdateLayer: Bool { true }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        needsDisplay = true
    }

    override func updateLayer() {
        effectiveAppearance.performAsCurrentDrawingAppearance {
            layer?.borderColor = ToolAppearance.accent.cgColor
            layer?.cornerRadius = 16
            layer?.borderWidth = highlighted ? 2 : 0
        }
    }

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation { draggingUpdated(sender) }

    override func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation {
        updateDrop?(sender) == true ? .move : []
    }

    override func draggingExited(_ sender: NSDraggingInfo?) { clearDrop?() }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        defer { clearDrop?() }
        return performDrop?(sender) ?? false
    }
}


final class LayoutTile: NSView, NSDraggingSource {
    static let dragType = NSPasteboard.PasteboardType("com.make.MakeTools.layout-editor-card")
    let card: IslandExpandedCard
    let inPreview: Bool
    weak var owner: IslandLayoutEditor?
    private var pressedAt: NSPoint?
    var highlighted = false {
        didSet { if oldValue != highlighted { needsDisplay = true } }
    }

    init(card: IslandExpandedCard, inPreview: Bool, owner: IslandLayoutEditor, height: CGFloat) {
        self.card = card
        self.inPreview = inPreview
        self.owner = owner
        super.init(frame: .zero)
        wantsLayer = true
        toolTip = L10n.text("island.dragToReorder", "拖动{arg1}以调整位置", ["arg1": card.title])
        heightAnchor.constraint(equalToConstant: height).isActive = true

        let symbol: String
        switch card {
        case .performance: symbol = "chart.bar.xaxis"
        case .audio: symbol = "speaker.wave.2"
        case .focus: symbol = "timer"
        case .shelf: symbol = "tray.and.arrow.down"
        case .calendar: symbol = "calendar"
        case .bookmarks: symbol = "bookmark"
        case .lanTransfer: symbol = "wifi"
        case .shortcutCommands: symbol = "terminal"
        case .serverConnections: symbol = "server.rack"
        }
        let glyph = ToolAppearance.icon(symbol, size: 14, tint: ToolAppearance.accent)
        glyph.widthAnchor.constraint(equalToConstant: 18).isActive = true
        let name = NSTextField(labelWithString: card.title)
        name.lineBreakMode = .byTruncatingTail
        name.font = .systemFont(ofSize: 12, weight: .semibold)
        name.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        let spacer = NSView()
        spacer.setContentHuggingPriority(.defaultLow - 1, for: .horizontal)
        let primary = action(inPreview ? "minus.circle" : "plus.circle",
                             title: inPreview ? L10n.text("island.remove", "移除{arg1}", ["arg1": card.title])
                                              : L10n.text("island.layout.addCard", "添加{card}", ["card": card.title]),
                             selector: #selector(toggle))
        let row = NSStackView(views: [glyph, name, spacer, primary])
        row.orientation = .horizontal
        row.alignment = .centerY
        row.spacing = 6
        row.translatesAutoresizingMaskIntoConstraints = false
        addSubview(row)
        NSLayoutConstraint.activate([
            row.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 9),
            row.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -8),
            row.topAnchor.constraint(equalTo: topAnchor, constant: 13)
        ])

        if inPreview && card == .shelf {
            let slots = NSStackView(views: (0..<3).map { _ in
                let row = NSStackView(views: (0..<3).map { _ in
                    ToolSurfaceView(fill: ToolAppearance.rail, radius: 5, border: nil)
                })
                row.orientation = .horizontal
                row.distribution = .fillEqually
                row.spacing = 5
                for slot in row.arrangedSubviews {
                    slot.heightAnchor.constraint(equalTo: row.heightAnchor).isActive = true
                }
                return row
            })
            slots.orientation = .vertical
            slots.distribution = .fillEqually
            slots.spacing = 5
            for row in slots.arrangedSubviews {
                row.widthAnchor.constraint(equalTo: slots.widthAnchor).isActive = true
            }
            slots.setAccessibilityElement(false)
            slots.translatesAutoresizingMaskIntoConstraints = false
            addSubview(slots)
            NSLayoutConstraint.activate([
                slots.topAnchor.constraint(equalTo: row.bottomAnchor, constant: 11),
                slots.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 10),
                slots.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -10),
                slots.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -10)
            ])
        }

        if inPreview {
            let menu = NSMenu()
            for (title, selector, offset) in [
                (L10n.text("island.moveUp", "前移"), #selector(moveEarlier), -1),
                (L10n.text("island.moveDown", "后移"), #selector(moveLater), 1)
            ] {
                let item = NSMenuItem(title: title, action: selector, keyEquivalent: "")
                item.target = self
                item.isEnabled = owner.canMove(card, by: offset)
                menu.addItem(item)
            }
            menu.autoenablesItems = false
            self.menu = menu
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override var wantsUpdateLayer: Bool { true }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        needsDisplay = true
    }

    override func updateLayer() {
        effectiveAppearance.performAsCurrentDrawingAppearance {
            layer?.backgroundColor = (highlighted ? ToolAppearance.tint : ToolAppearance.surface).cgColor
            layer?.borderColor = (highlighted ? ToolAppearance.accent : ToolAppearance.line).cgColor
            layer?.borderWidth = highlighted ? 2 : 1
            layer?.cornerRadius = 10
        }
    }

    private func action(_ symbol: String, title: String, selector: Selector) -> NSButton {
        let button = NSButton(title: "", target: self, action: selector)
        button.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
        button.imagePosition = .imageOnly
        button.isBordered = false
        button.contentTintColor = ToolAppearance.accent
        button.toolTip = title
        button.setAccessibilityLabel(title)
        button.widthAnchor.constraint(equalToConstant: 22).isActive = true
        button.heightAnchor.constraint(equalToConstant: 22).isActive = true
        return button
    }

    @objc private func toggle() { owner?.toggle(card, remove: inPreview) }
    @objc private func moveEarlier() { owner?.move(card, by: -1) }
    @objc private func moveLater() { owner?.move(card, by: 1) }

    override func hitTest(_ point: NSPoint) -> NSView? {
        guard let hit = super.hitTest(point) else { return nil }
        return hit is NSControl && !(hit is NSTextField) ? hit : self
    }

    override func mouseDown(with event: NSEvent) {
        pressedAt = convert(event.locationInWindow, from: nil)
    }

    override func mouseUp(with event: NSEvent) { pressedAt = nil }

    override func mouseDragged(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        guard let pressedAt, hypot(point.x - pressedAt.x, point.y - pressedAt.y) >= 4 else { return }
        self.pressedAt = nil
        let pasteboard = NSPasteboardItem()
        pasteboard.setString(card.rawValue, forType: Self.dragType)
        let item = NSDraggingItem(pasteboardWriter: pasteboard)
        let rep = bitmapImageRepForCachingDisplay(in: bounds)
        let image = rep.map {
            cacheDisplay(in: bounds, to: $0)
            let image = NSImage(size: bounds.size)
            image.addRepresentation($0)
            return image
        }
        item.setDraggingFrame(bounds, contents: image)
        beginDraggingSession(with: [item], event: event, source: self)
    }

    func draggingSession(_ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation {
        context == .withinApplication ? .move : []
    }

    func draggingSession(_ session: NSDraggingSession, endedAt screenPoint: NSPoint, operation: NSDragOperation) {
        owner?.clearHighlight()
    }
}

