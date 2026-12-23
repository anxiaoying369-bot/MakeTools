import AppKit

final class IslandLayoutEditor: NSWindowController {
    private weak var manager: DynamicIslandManager?
    private var draft: IslandLayoutDraft
    private var enabled: Set<IslandExpandedCard>
    private var observer: NSObjectProtocol?
    private let picker = NSPopUpButton()
    private let preview = LayoutDropArea()
    private let library = LayoutDropArea()
    private let previewItems = NSStackView()
    private let libraryItems = NSStackView()
    private var tiles: [LayoutTile] = []
    private var currentZone: LayoutDropArea?

    init(manager: DynamicIslandManager) {
        self.manager = manager
        draft = manager.layoutDraft
        enabled = Set(IslandExpandedCard.allCases.filter(manager.isExpandedCardEnabled))
        let panel = FloatingToolPanel(
            title: L10n.text("island.layout.title", "灵动岛布局"),
            size: NSSize(width: 800, height: 558)
        )
        super.init(window: panel)
        configure()
        render()
        observer = NotificationCenter.default.addObserver(forName: DynamicIslandManager.didUpdateNotification,
                                                           object: nil, queue: .main) { [weak self] _ in
            guard let self, let manager = self.manager else { return }
            let enabled = Set(IslandExpandedCard.allCases.filter(manager.isExpandedCardEnabled))
            guard enabled != self.enabled else { return }
            self.enabled = enabled
            self.render()
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    deinit {
        if let observer { NotificationCenter.default.removeObserver(observer) }
    }

    func show(from anchor: NSView?) {
        guard let window else { return }
        if let parent = anchor?.window, let screen = parent.screen {
            let visible = screen.visibleFrame.insetBy(dx: 12, dy: 12)
            let x = max(visible.minX, min(parent.frame.midX - window.frame.width / 2, visible.maxX - window.frame.width))
            let y = max(visible.minY + window.frame.height, min(parent.frame.maxY - 32, visible.maxY))
            window.setFrameTopLeftPoint(NSPoint(x: x, y: y))
        } else {
            window.center()
        }
        window.makeKeyAndOrderFront(nil)
    }

    private func configure() {
        guard let root = window?.contentView else { return }
        let header = ToolAppearance.header(
            title: L10n.text("island.layout.title", "灵动岛布局"),
            subtitle: L10n.text("island.layout.help", "在预览中拖动组件排序，也可在预览与组件库之间拖动。"),
            symbol: "square.grid.2x2"
        )
        picker.addItems(withTitles: IslandExpandedLayout.allCases.map(\.title))
        picker.setAccessibilityLabel(L10n.text("island.expandedPanelLayout", "展开面板的布局"))
        picker.target = self
        picker.action = #selector(pickLayout)
        let previewHeading = L10n.text("island.layout.preview", "布局预览")
        let libraryHeading = L10n.text("island.layout.library", "组件库")
        configureZone(preview, items: previewItems, title: previewHeading, accessory: picker)
        configureZone(library, items: libraryItems, title: libraryHeading, accessory: nil)
        let columns = stack([preview, library], orientation: .horizontal, spacing: 12)
        columns.alignment = .top
        NSLayoutConstraint.activate([
            library.widthAnchor.constraint(equalToConstant: 240),
            preview.heightAnchor.constraint(equalTo: columns.heightAnchor),
            library.heightAnchor.constraint(equalTo: columns.heightAnchor)
        ])

        let reset = button(L10n.text("island.restoreDefaults", "恢复默认"), symbol: "arrow.counterclockwise", action: #selector(resetDraft))
        let cancel = button(L10n.text("passwords.cancel", "取消"), symbol: nil, action: #selector(cancelEditing))
        cancel.keyEquivalent = "\u{1b}"
        let done = button(L10n.text("island.layout.done", "完成"), symbol: nil, action: #selector(apply))
        done.keyEquivalent = "\r"
        let footer = stack([reset, spacer(), cancel, done], orientation: .horizontal, spacing: 8)

        let content = stack([header, columns, footer], orientation: .vertical, spacing: 12)
        content.translatesAutoresizingMaskIntoConstraints = false
        root.addSubview(content)
        for view in [header, columns, footer] {
            view.widthAnchor.constraint(equalTo: content.widthAnchor).isActive = true
        }
        NSLayoutConstraint.activate([
            content.topAnchor.constraint(equalTo: root.topAnchor, constant: 16),
            content.bottomAnchor.constraint(equalTo: root.bottomAnchor, constant: -16),
            content.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 18),
            content.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -18)
        ])
    }

    private func configureZone(_ zone: LayoutDropArea, items: NSStackView, title: String, accessory: NSView?) {
        let heading = NSTextField(labelWithString: title)
        heading.font = .systemFont(ofSize: 14, weight: .semibold)
        let controls = stack([heading, spacer()] + (accessory.map { [$0] } ?? []), orientation: .horizontal, spacing: 8)
        items.orientation = .vertical
        items.alignment = .leading
        items.spacing = 7
        let scroll = ToolAppearance.scrollableContainer(items, insets: NSEdgeInsets())
        let body = stack([controls, scroll], orientation: .vertical, spacing: 10)
        let card = ToolAppearance.section(body, fill: ToolAppearance.rail, inset: 12)
        card.translatesAutoresizingMaskIntoConstraints = false
        zone.wantsLayer = true
        zone.addSubview(card)
        NSLayoutConstraint.activate([
            card.leadingAnchor.constraint(equalTo: zone.leadingAnchor),
            card.trailingAnchor.constraint(equalTo: zone.trailingAnchor),
            card.topAnchor.constraint(equalTo: zone.topAnchor),
            card.bottomAnchor.constraint(equalTo: zone.bottomAnchor),
            controls.widthAnchor.constraint(equalTo: body.widthAnchor),
            scroll.widthAnchor.constraint(equalTo: body.widthAnchor)
        ])
        zone.registerForDraggedTypes([LayoutTile.dragType])
        zone.updateDrop = { [weak self, weak zone] sender in
            guard let self, let zone else { return false }
            return self.handleDrop(sender, in: zone, commit: false)
        }
        zone.performDrop = { [weak self, weak zone] sender in
            guard let self, let zone else { return false }
            return self.handleDrop(sender, in: zone, commit: true)
        }
        zone.clearDrop = { [weak self, weak zone] in
            guard let self, self.currentZone === zone else { return }
            self.clearHighlight()
        }
    }

    private func render() {
        clearHighlight()
        picker.selectItem(at: IslandExpandedLayout.allCases.firstIndex(of: draft.layout) ?? 0)
        for stack in [previewItems, libraryItems] {
            stack.removeAllArrangedSubviews()
        }
        tiles.removeAll()
        let cards = draft.visible(in: enabled)
        let hasShelf = cards.contains(.shelf)
        let compact = cards.filter { $0 != .shelf }
        if cards.isEmpty {
            append(hint(L10n.text("island.layout.emptyPreview", "把组件拖到这里，或在右侧点击添加。")), to: previewItems)
        } else if draft.layout.usesGrid(cardCount: cards.count, hasShelf: hasShelf) {
            for group in draft.layout.gridRows(for: cards) {
                append(row(group.map { tile($0, inPreview: true, height: $0 == .shelf ? 106 : 48) }), to: previewItems)
            }
        } else if hasShelf && !compact.isEmpty {
            let strip = stack(compact.map { tile($0, inPreview: true, height: 48) }, orientation: .vertical, spacing: 7)
            for item in strip.arrangedSubviews { item.widthAnchor.constraint(equalTo: strip.widthAnchor).isActive = true }
            let shelf = tile(.shelf, inPreview: true, height: max(106, CGFloat(compact.count) * 55 - 7))
            let columns = draft.layout == .shelfLeft ? [shelf, strip] : [strip, shelf]
            append(row(columns), to: previewItems)
        } else {
            append(row(cards.map { tile($0, inPreview: true, height: $0 == .shelf ? 106 : 48) }), to: previewItems)
        }

        let available = draft.order.filter { enabled.contains($0) && draft.hidden.contains($0) }
        if available.isEmpty {
            append(hint(L10n.text("island.layout.emptyLibrary", "没有可添加的组件。可把组件拖到这里移出布局。")), to: libraryItems)
        }
        for card in available { append(tile(card, inPreview: false, height: 49), to: libraryItems) }
    }

    private func handleDrop(_ sender: NSDraggingInfo, in zone: LayoutDropArea, commit: Bool) -> Bool {
        guard let source = sender.draggingSource as? LayoutTile, source.owner === self,
              enabled.contains(source.card), zone === preview || source.inPreview else { return false }
        let point = zone.convert(sender.draggingLocation, from: nil)
        guard zone.bounds.contains(point) else { return false }
        let hover = tiles.first {
            $0.inPreview == (zone === preview) && $0.convert($0.bounds, to: zone).contains(point)
        }
        if !commit {
            currentZone = zone
            preview.highlighted = zone === preview
            library.highlighted = zone === library
            for tile in tiles { tile.highlighted = tile === hover }
            return true
        }
        if zone === library {
            toggle(source.card, remove: true)
        } else if source.card == .shelf && draft.layout != .grid && draft.layout != .bento {
            draft.layout = point.x < zone.bounds.midX ? .shelfLeft : .shelfRight
            draft.hidden.remove(source.card)
            render()
        } else if hover?.card != source.card {
            let isGridMode = draft.layout == .grid || draft.layout == .bento
            let target = hover.flatMap { !isGridMode && $0.card == .shelf ? nil : $0 }
            let after = target.map {
                let bounds = $0.convert($0.bounds, to: zone)
                let visible = draft.visible(in: enabled)
                let verticalStrip = !isGridMode && visible.contains(.shelf) && visible.count > 1
                return verticalStrip ? point.y < bounds.midY : point.x > bounds.midX
            } ?? true
            draft.place(source.card, nextTo: target?.card, after: after)
            render()
        }
        return true
    }

    func clearHighlight() {
        currentZone = nil
        preview.highlighted = false
        library.highlighted = false
        for tile in tiles { tile.highlighted = false }
    }

    func toggle(_ card: IslandExpandedCard, remove: Bool) {
        if remove { draft.hidden.insert(card) } else { draft.place(card) }
        render()
    }

    func canMove(_ card: IslandExpandedCard, by offset: Int) -> Bool {
        let order = draft.movable(in: enabled)
        return order.firstIndex(of: card).map { order.indices.contains($0 + offset) } ?? false
    }

    func move(_ card: IslandExpandedCard, by offset: Int) {
        draft.move(card, by: offset, enabled: enabled)
        render()
    }

    @objc private func pickLayout() {
        let layouts = IslandExpandedLayout.allCases
        guard layouts.indices.contains(picker.indexOfSelectedItem) else { return }
        draft.layout = layouts[picker.indexOfSelectedItem]
        render()
    }

    @objc private func resetDraft() {
        draft = .defaults
        render()
    }

    @objc private func cancelEditing() { close() }

    @objc private func apply() {
        manager?.applyLayoutDraft(draft)
        close()
    }

    private func tile(_ card: IslandExpandedCard, inPreview: Bool, height: CGFloat) -> LayoutTile {
        let tile = LayoutTile(card: card, inPreview: inPreview, owner: self, height: height)
        tiles.append(tile)
        return tile
    }

    private func append(_ view: NSView, to stack: NSStackView) {
        stack.addArrangedSubview(view)
        view.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
    }

    private func row(_ views: [NSView]) -> NSStackView {
        let row = stack(views, orientation: .horizontal, spacing: 7)
        row.distribution = .fillEqually
        row.alignment = .top
        return row
    }

    private func stack(_ views: [NSView], orientation: NSUserInterfaceLayoutOrientation, spacing: CGFloat) -> NSStackView {
        ToolAppearance.stack(views, orientation: orientation, spacing: spacing)
    }

    private func spacer() -> NSView {
        ToolAppearance.spacer()
    }

    private func hint(_ text: String) -> NSTextField {
        let label = NSTextField(wrappingLabelWithString: text)
        label.textColor = .secondaryLabelColor
        label.font = .systemFont(ofSize: 12)
        label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        return label
    }

    private func button(_ title: String, symbol: String?, action: Selector) -> NSButton {
        ToolAppearance.button(title, symbol: symbol, target: self, action: action)
    }
}
