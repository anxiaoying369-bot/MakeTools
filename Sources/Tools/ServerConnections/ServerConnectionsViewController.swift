import AppKit

final class ServerConnectionsTool: ToolModule {
    static let toolID = "server-connections"
    let id = ServerConnectionsTool.toolID
    let title = L10n.text("serverConnections.title", "连接服务器")
    let subtitle = L10n.text("serverConnections.subtitle", "管理 SSH 主机记录")
    let symbolName = "server.rack"

    func makeViewController() -> NSViewController {
        ServerConnectionsViewController()
    }
}

private final class ServerConnectionsViewController: NSViewController, NSTableViewDataSource, NSTableViewDelegate, NSSearchFieldDelegate {
    private let store = KnownHostsStore()
    private let noteStore = SSHHostNoteStore()
    private let search = NSSearchField()
    private let table = NSTableView()
    private let status = NSTextField(wrappingLabelWithString: "")
    private let remove = NSButton(title: L10n.text("serverConnections.delete", "删除记录"), target: nil, action: nil)
    private let editNote = NSButton(title: L10n.text("serverConnections.editNote", "编辑备注…"), target: nil, action: nil)
    private let hostsColumn = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("hosts"))
    private let noteColumn = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("note"))
    private var snapshot: KnownHostsStore.Snapshot?
    private var visibleRecords: [KnownHostsStore.Record] = []
    private var notes: [String: String] = [:]

    override func loadView() {
        let header = ToolAppearance.header(
            title: L10n.text("serverConnections.title", "连接服务器"),
            subtitle: L10n.text("serverConnections.description", "查看和删除 ~/.ssh/known_hosts 中保存的 SSH 主机记录。"),
            symbol: "server.rack"
        )
        search.placeholderString = L10n.text("serverConnections.search", "搜索主机、端口或备注")
        search.setAccessibilityLabel(search.placeholderString)
        search.setContentHuggingPriority(.defaultLow - 1, for: .horizontal)
        search.delegate = self

        let refresh = NSButton(title: L10n.text("serverConnections.refresh", "刷新"), target: self, action: #selector(reload))
        ToolAppearance.configure(refresh, symbol: "arrow.clockwise")
        ToolAppearance.configure(remove, symbol: "trash")
        remove.target = self
        remove.action = #selector(confirmRemoval)
        remove.isEnabled = false
        ToolAppearance.configure(editNote, symbol: "pencil")
        editNote.target = self
        editNote.action = #selector(chooseNoteDestination(_:))
        editNote.isEnabled = false
        let toolbar = NSStackView(views: [search, refresh, editNote, remove])
        toolbar.alignment = .centerY
        toolbar.spacing = 8

        hostsColumn.title = L10n.text("serverConnections.hosts", "主机")
        hostsColumn.minWidth = 140
        hostsColumn.width = 290
        hostsColumn.resizingMask = .autoresizingMask
        noteColumn.title = L10n.text("serverConnections.note", "备注")
        noteColumn.width = 135
        noteColumn.resizingMask = .userResizingMask
        let keyColumn = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("key"))
        keyColumn.title = L10n.text("serverConnections.key", "密钥类型")
        keyColumn.width = 140
        keyColumn.resizingMask = .userResizingMask
        table.addTableColumn(hostsColumn)
        table.addTableColumn(noteColumn)
        table.addTableColumn(keyColumn)
        table.columnAutoresizingStyle = .firstColumnOnlyAutoresizingStyle
        table.usesAlternatingRowBackgroundColors = true
        table.allowsColumnReordering = false
        table.rowHeight = 27
        table.dataSource = self
        table.delegate = self

        let scroll = NSScrollView()
        scroll.borderType = .noBorder
        scroll.drawsBackground = false
        scroll.documentView = table
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.setContentHuggingPriority(.defaultLow, for: .vertical)
        scroll.heightAnchor.constraint(greaterThanOrEqualToConstant: 100).isActive = true

        let tableCard = ToolSurfaceView(fill: ToolAppearance.surface, radius: 16, border: ToolAppearance.line, elevated: true)
        tableCard.clipsToBounds = true
        scroll.translatesAutoresizingMaskIntoConstraints = false
        tableCard.addSubview(scroll)
        NSLayoutConstraint.activate([
            scroll.topAnchor.constraint(equalTo: tableCard.topAnchor, constant: 6),
            scroll.leadingAnchor.constraint(equalTo: tableCard.leadingAnchor, constant: 6),
            scroll.trailingAnchor.constraint(equalTo: tableCard.trailingAnchor, constant: -6),
            scroll.bottomAnchor.constraint(equalTo: tableCard.bottomAnchor, constant: -6)
        ])

        status.font = .systemFont(ofSize: 12)
        status.isHidden = true
        let content = NSStackView(views: [header, toolbar, status, tableCard])
        content.orientation = .vertical
        content.alignment = .leading
        content.spacing = 14
        content.translatesAutoresizingMaskIntoConstraints = false
        for item in [header, toolbar, status, tableCard] {
            item.widthAnchor.constraint(equalTo: content.widthAnchor).isActive = true
        }

        let root = NSView()
        root.addSubview(content)
        NSLayoutConstraint.activate([
            content.topAnchor.constraint(equalTo: root.topAnchor, constant: 34),
            content.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 32),
            content.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -32),
            content.bottomAnchor.constraint(equalTo: root.bottomAnchor, constant: -24)
        ])
        view = root
    }

    override func viewWillAppear() {
        super.viewWillAppear()
        reload()
    }

    @objc private func reload() {
        notes = noteStore.load()
        do {
            snapshot = try store.load()
            updateFilter()
        } catch {
            snapshot = nil
            updateFilter()
            showStatus(L10n.text("serverConnections.loadFailed", "无法读取 ~/.ssh/known_hosts。"), isError: true)
        }
    }

    private func updateFilter() {
        let query = search.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        let records = snapshot?.records ?? []
        visibleRecords = query.isEmpty ? records : records.filter { record in
            record.matches(query) || recordNotes(record).contains { $0.localizedCaseInsensitiveContains(query) }
        }
        table.deselectAll(nil)
        table.reloadData()
        remove.isEnabled = false
        editNote.isEnabled = false
        if snapshot == nil || !visibleRecords.isEmpty {
            showStatus("")
        } else if records.isEmpty {
            showStatus(L10n.text("serverConnections.empty", "暂无 SSH 主机记录。"))
        } else {
            showStatus(L10n.text("serverConnections.noMatches", "没有匹配的主机记录。"))
        }
    }

    private func showStatus(_ message: String, isError: Bool = false) {
        status.stringValue = message
        status.textColor = isError ? .systemRed : .secondaryLabelColor
        status.isHidden = message.isEmpty
    }

    func controlTextDidChange(_ notification: Notification) {
        guard snapshot != nil else { return }
        updateFilter()
    }

    func numberOfRows(in tableView: NSTableView) -> Int { visibleRecords.count }

    private func recordNotes(_ record: KnownHostsStore.Record) -> [String] {
        record.destinations.compactMap { notes[$0.title] }
    }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        let record = visibleRecords[row]
        let value: String
        if tableColumn == hostsColumn {
            value = record.hosts
        } else if tableColumn == noteColumn {
            value = recordNotes(record).joined(separator: " · ")
        } else {
            value = record.keyDescription
        }
        let label = NSTextField(labelWithString: value)
        if tableColumn == noteColumn {
            label.lineBreakMode = .byTruncatingTail
        } else {
            label.font = .monospacedSystemFont(ofSize: 12, weight: .regular)
            label.lineBreakMode = .byTruncatingMiddle
        }
        label.toolTip = value
        return label
    }

    func tableViewSelectionDidChange(_ notification: Notification) {
        let record = selectedRecord
        remove.isEnabled = record != nil
        editNote.isEnabled = record?.destinations.isEmpty == false
    }

    private var selectedRecord: KnownHostsStore.Record? {
        visibleRecords.indices.contains(table.selectedRow) ? visibleRecords[table.selectedRow] : nil
    }

    @objc private func chooseNoteDestination(_ sender: NSButton) {
        guard let destinations = selectedRecord?.destinations, let first = destinations.first else { return }
        if destinations.count == 1 {
            presentNoteEditor(for: first)
            return
        }
        let menu = NSMenu()
        for destination in destinations {
            let item = NSMenuItem(title: destination.title, action: #selector(editSelectedNote(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = destination
            menu.addItem(item)
        }
        menu.popUp(positioning: nil, at: NSPoint(x: sender.bounds.minX, y: sender.bounds.minY), in: sender)
    }

    @objc private func editSelectedNote(_ sender: NSMenuItem) {
        guard let destination = sender.representedObject as? KnownHostsStore.Destination else { return }
        presentNoteEditor(for: destination)
    }

    private func presentNoteEditor(for destination: KnownHostsStore.Destination) {
        guard let window = view.window else { return }
        let record = selectedRecord
        let title = L10n.text("serverConnections.note", "备注")
        let field = NSTextField(string: notes[destination.title] ?? "")
        field.frame.size = NSSize(width: 300, height: field.intrinsicContentSize.height)
        field.placeholderString = L10n.text("serverConnections.notePlaceholder", "例如：生产服务器")
        field.setAccessibilityLabel(title)

        let alert = NSAlert()
        alert.messageText = L10n.text("serverConnections.editNoteTitle", "编辑主机备注")
        alert.informativeText = destination.title
        alert.accessoryView = field
        alert.addButton(withTitle: L10n.text("serverConnections.saveNote", "保存"))
        alert.addButton(withTitle: L10n.text("serverConnections.cancel", "取消"))
        alert.window.initialFirstResponder = field
        alert.beginSheetModal(for: window) { [weak self] response in
            guard response == .alertFirstButtonReturn, let self else { return }
            self.notes = self.noteStore.save(field.stringValue, for: destination)
            self.updateFilter()
            if let record, let index = self.visibleRecords.firstIndex(of: record) {
                self.table.selectRowIndexes(IndexSet(integer: index), byExtendingSelection: false)
            }
        }
    }

    @objc private func confirmRemoval() {
        guard let window = view.window, let snapshot, let record = selectedRecord else { return }
        var details = [record.hosts, record.keyDescription]
        if let fingerprint = record.fingerprint { details.append(fingerprint) }
        ToolAppearance.confirmDestructive(
            in: window,
            title: L10n.text("serverConnections.confirmDelete", "删除这条 SSH 主机记录？"),
            message: details.joined(separator: "\n"),
            confirmTitle: L10n.text("serverConnections.delete", "删除记录"),
            cancelTitle: L10n.text("serverConnections.cancel", "取消")
        ) { [weak self] in
            guard let self else { return }
            do {
                self.snapshot = try self.store.remove(record, from: snapshot)
                self.updateFilter()
                self.showStatus(L10n.text("serverConnections.deleted", "已删除 SSH 主机记录。"))
            } catch KnownHostsStore.Failure.fileChanged {
                self.reload()
                if self.snapshot != nil {
                    self.showStatus(L10n.text("serverConnections.fileChanged", "known_hosts 已变更，请重新选择要删除的记录。"), isError: true)
                }
            } catch {
                self.showStatus(L10n.text("serverConnections.deleteFailed", "无法删除记录，请检查 ~/.ssh/known_hosts 的权限。"), isError: true)
            }
        }
    }
}
