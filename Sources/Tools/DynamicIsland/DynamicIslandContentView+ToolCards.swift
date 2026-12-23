import AppKit

extension DynamicIslandContentView {
    func buildShortcutCommandsCard() -> IslandCardView {
        let manage = IslandChipButton(title: L10n.text("shortcutCommands.manage", "管理"), fontSize: 10,
                                     horizontalPadding: 9, height: 17, target: self, action: #selector(manageShortcutCommands))
        manage.setAccessibilityLabel(L10n.text("shortcutCommands.manageNamed", "管理快捷命令"))

        let run = IslandChipButton(title: "", fontSize: 10, horizontalPadding: 9, height: 17,
                                  target: self, action: #selector(runNewestShortcut))
        run.cell?.lineBreakMode = .byTruncatingTail
        run.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        let all = IslandChipButton(title: L10n.text("island.all", "全部"), fontSize: 10,
                                  horizontalPadding: 9, height: 17, target: self, action: #selector(showShortcutMenu(_:)))
        all.setAccessibilityLabel(L10n.text("shortcutCommands.all", "全部快捷命令"))
        let settings = IslandChipButton(title: L10n.text("shortcutCommands.openSettings", "打开系统设置"), fontSize: 10,
                                       horizontalPadding: 9, height: 17, target: self, action: #selector(openTerminalAutomationSettings))
        shortcutRun = run
        shortcutMenuButton = all
        shortcutSettings = settings
        return makeTerminalCard(
            heading: makeCardHeader(symbolName: "terminal", title: L10n.text("shortcutCommands.title", "快捷命令")),
            manage: manage, buttons: [run, all, settings], status: shortcutStatus
        )
    }

    func makeTerminalCard(heading: NSView, manage: NSButton, buttons: [NSButton], status: NSTextField) -> IslandCardView {
        let card = IslandCardView()
        let spacer = NSView()
        spacer.setContentHuggingPriority(.fittingSizeCompression, for: .horizontal)
        let header = NSStackView(views: [heading, spacer, manage])
        header.alignment = .centerY
        header.spacing = 5
        let actions = NSStackView(views: buttons)
        actions.alignment = .centerY
        actions.spacing = 5

        status.font = .systemFont(ofSize: 10.5, weight: .medium)
        status.lineBreakMode = .byTruncatingTail
        status.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        let stack = NSStackView(views: [header, actions, status])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 4
        stack.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: card.topAnchor, constant: 7),
            stack.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 10),
            stack.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -10),
            stack.bottomAnchor.constraint(lessThanOrEqualTo: card.bottomAnchor, constant: -6),
            header.widthAnchor.constraint(equalTo: stack.widthAnchor),
            actions.widthAnchor.constraint(lessThanOrEqualTo: stack.widthAnchor),
            status.widthAnchor.constraint(equalTo: stack.widthAnchor)
        ])
        return card
    }

    func reloadShortcutCommands() {
        do {
            shortcuts = try shortcutStore.load()
            shortcutReadFailed = false
        } catch {
            shortcuts = []
            shortcutReadFailed = true
        }
        refreshShortcutCommandsCard()
    }

    func refreshShortcutCommandsCard() {
        let name = shortcuts.first?.name ?? ""
        shortcutRun?.title = name
        shortcutRun?.setAccessibilityLabel(L10n.text("shortcutCommands.runNamed", "运行 {name}", ["name": name]))
        shortcutRun?.toolTip = name
        shortcutRun?.isHidden = shortcuts.isEmpty
        shortcutRun?.isEnabled = !shortcutIsSending
        shortcutMenuButton?.isHidden = shortcuts.count < 2
        shortcutMenuButton?.isEnabled = !shortcutIsSending
        shortcutSettings?.isHidden = shortcutFailure != .automationDenied

        let message: String
        if shortcutIsSending {
            message = L10n.text("shortcutCommands.sending", "正在将命令发送到终端")
        } else if let shortcutFailure {
            message = shortcutFailure.message
        } else if shortcutReadFailed {
            message = L10n.text("shortcutCommands.loadFailed", "无法读取已保存的命令。")
        } else if shortcuts.isEmpty {
            message = L10n.text("shortcutCommands.islandEmpty", "点击「管理」添加命令")
        } else {
            message = ""
        }
        shortcutStatus.stringValue = message
        shortcutStatus.toolTip = message
        shortcutStatus.textColor = shortcutFailure != nil || shortcutReadFailed ? .systemOrange : .lightGray
        shortcutStatus.isHidden = message.isEmpty
        refreshQuickToolsCard()
    }

    @objc func manageShortcutCommands() {
        manager?.openMainWindow(toolID: ShortcutCommandsTool.toolID)
    }

    @objc func openTerminalAutomationSettings() {
        TerminalCommandRunner.openAutomationSettings()
    }

    @objc func runNewestShortcut() {
        if let shortcut = shortcuts.first { runShortcut(shortcut) }
    }

    @objc func showShortcutMenu(_ sender: NSButton) {
        guard !shortcutIsSending, trackedMenu == nil, sender.window != nil else { return }
        let menu = NSMenu()
        for shortcut in shortcuts {
            let item = NSMenuItem(title: shortcut.name, action: #selector(runSelectedShortcut(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = shortcut.id
            menu.addItem(item)
        }
        trackMenu(menu, from: sender)
    }

    @objc func runSelectedShortcut(_ sender: NSMenuItem) {
        guard let id = sender.representedObject as? UUID, let shortcut = shortcuts.first(where: { $0.id == id }) else { return }
        runShortcut(shortcut)
    }

    func runShortcut(_ shortcut: ShortcutCommand) {
        guard !shortcutIsSending else { return }
        shortcutIsSending = true
        shortcutFailure = nil
        refreshShortcutCommandsCard()
        Task { @MainActor [weak self] in
            defer {
                self?.shortcutIsSending = false
                self?.refreshShortcutCommandsCard()
            }
            do {
                try await TerminalCommandRunner.run(shortcut.command)
            } catch {
                self?.shortcutFailure = error as? TerminalCommandRunner.Failure ?? .deliveryFailed
            }
        }
    }

    func buildServerConnectionsCard() -> IslandCardView {
        let manage = IslandChipButton(title: L10n.text("serverConnections.manage", "管理"), fontSize: 10,
                                      horizontalPadding: 9, height: 17, target: self, action: #selector(manageServerConnections))
        manage.setAccessibilityLabel(L10n.text("serverConnections.manageNamed", "管理 SSH 主机记录"))

        let connect = IslandChipButton(title: "", fontSize: 11, horizontalPadding: 11, height: 23,
                                       target: self, action: #selector(connectToFirstServer))
        connect.textColor = IslandColors.accent
        connect.normalBackground = IslandColors.accent.withAlphaComponent(0.18)
        connect.cell?.lineBreakMode = .byTruncatingMiddle
        connect.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        let all = IslandChipButton(title: L10n.text("serverConnections.hostMenu", "全部 ▾"), fontSize: 10,
                                   horizontalPadding: 9, height: 17, target: self, action: #selector(showServerMenu(_:)))
        all.setAccessibilityLabel(L10n.text("serverConnections.all", "全部 SSH 主机"))
        let settings = IslandChipButton(title: L10n.text("shortcutCommands.openSettings", "打开系统设置"), fontSize: 10,
                                        horizontalPadding: 9, height: 17, target: self,
                                        action: #selector(openTerminalAutomationSettings))
        sshConnect = connect
        sshMenu = all
        sshSettings = settings
        let card = makeTerminalCard(
            heading: makeCardHeader(symbolName: "server.rack", title: L10n.text("serverConnections.title", "连接服务器")),
            manage: manage, buttons: [connect, all, settings], status: sshStatus
        )
        refreshServerConnectionsCard()
        return card
    }

    func reloadServerConnections() {
        sshNotes = sshNoteStore.load()
        do {
            let destinations = try knownHosts.load().destinations
            sshDestinations = destinations.filter { sshNotes[$0.title] != nil }
                + destinations.filter { sshNotes[$0.title] == nil }
            knownHostsReadFailed = false
        } catch {
            sshDestinations = []
            knownHostsReadFailed = true
        }
        refreshServerConnectionsCard()
    }

    func refreshServerConnectionsCard() {
        let address = sshDestinations.first?.title ?? ""
        let name = sshNotes[address] ?? address
        sshConnect?.title = name
        sshConnect?.toolTip = name == address ? address : "\(name) (\(address))"
        sshConnect?.setAccessibilityLabel(L10n.text("serverConnections.connectNamed", "通过 SSH 连接 {host}", ["host": name]))
        sshConnect?.isHidden = sshDestinations.isEmpty
        sshConnect?.isEnabled = !sshIsSending
        sshMenu?.isHidden = sshDestinations.count < 2
        sshMenu?.isEnabled = !sshIsSending
        sshSettings?.isHidden = sshFailure != .automationDenied

        let message: String
        if sshIsSending {
            message = L10n.text("serverConnections.opening", "正在打开终端…")
        } else if let sshFailure {
            message = sshFailure.message
        } else if knownHostsReadFailed {
            message = L10n.text("serverConnections.loadFailed", "无法读取 ~/.ssh/known_hosts。")
        } else if sshDestinations.isEmpty {
            message = L10n.text("serverConnections.noDestinations", "暂无可直接连接的 SSH 主机")
        } else {
            message = ""
        }
        sshStatus.stringValue = message
        sshStatus.toolTip = message
        sshStatus.textColor = sshFailure != nil || knownHostsReadFailed ? .systemOrange : .lightGray
        sshStatus.isHidden = message.isEmpty
        refreshQuickToolsCard()
    }

    @objc func manageServerConnections() {
        manager?.openMainWindow(toolID: ServerConnectionsTool.toolID)
    }

    @objc func connectToFirstServer() {
        if let destination = sshDestinations.first { connectToServer(destination) }
    }

    @objc func showServerMenu(_ sender: NSButton) {
        guard !sshIsSending, trackedMenu == nil, sender.window != nil else { return }
        let menu = NSMenu()
        for destination in sshDestinations {
            let note = sshNotes[destination.title]
            let item = NSMenuItem(title: note ?? destination.title, action: #selector(connectToSelectedServer(_:)), keyEquivalent: "")
            if #available(macOS 14.4, *), note != nil { item.subtitle = destination.title }
            item.toolTip = destination.title
            item.target = self
            item.representedObject = destination
            menu.addItem(item)
        }
        trackMenu(menu, from: sender)
    }

    @objc func connectToSelectedServer(_ sender: NSMenuItem) {
        guard let destination = sender.representedObject as? KnownHostsStore.Destination else { return }
        connectToServer(destination)
    }

    func connectToServer(_ destination: KnownHostsStore.Destination) {
        guard !sshIsSending else { return }
        sshIsSending = true
        sshFailure = nil
        refreshServerConnectionsCard()
        Task { @MainActor [weak self] in
            defer {
                self?.sshIsSending = false
                self?.refreshServerConnectionsCard()
            }
            do {
                try await TerminalCommandRunner.run(destination.command)
            } catch {
                self?.sshFailure = error as? TerminalCommandRunner.Failure ?? .deliveryFailed
            }
        }
    }

    func buildBookmarkCard() -> IslandCardView {
        let card = IslandCardView()
        let spacer = NSView()
        spacer.setContentHuggingPriority(.fittingSizeCompression, for: .horizontal)
        let manage = IslandChipButton(
            title: L10n.text("island.all", "全部"), fontSize: 10, horizontalPadding: 9, height: 16,
            target: self, action: #selector(handleManageBookmarks(_:))
        )
        bookmarkManageButton = manage
        let header = NSStackView(views: [makeCardHeader(symbolName: "bookmark", title: L10n.text("island.webBookmarks", "网络书签")), spacer, manage])
        header.orientation = .horizontal
        header.alignment = .centerY
        header.spacing = 5

        bookmarkEmptyLabel.font = .systemFont(ofSize: 10.5)
        bookmarkEmptyLabel.textColor = NSColor(white: 0.68, alpha: 1)
        bookmarkEmptyLabel.lineBreakMode = .byTruncatingTail
        bookmarkEmptyLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        bookmarkLinks = (0..<2).map { index in
            let link = IslandChipButton(
                title: "", fontSize: 10, horizontalPadding: 10, height: 16,
                target: self, action: #selector(handleOpenBookmark(_:))
            )
            link.tag = index
            link.alignment = .left
            link.cell?.lineBreakMode = .byTruncatingTail
            link.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
            return link
        }

        let stack = NSStackView(views: [header, bookmarkEmptyLabel] + bookmarkLinks)
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 3
        stack.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: card.topAnchor, constant: 7),
            stack.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 10),
            stack.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -10),
            stack.bottomAnchor.constraint(lessThanOrEqualTo: card.bottomAnchor, constant: -6),
            header.widthAnchor.constraint(equalTo: stack.widthAnchor),
            bookmarkEmptyLabel.widthAnchor.constraint(equalTo: stack.widthAnchor)
        ])
        for link in bookmarkLinks {
            link.widthAnchor.constraint(lessThanOrEqualTo: stack.widthAnchor).isActive = true
        }
        return card
    }

    func refreshBookmarkCard() {
        bookmarkEmptyLabel.isHidden = !webBookmarks.isEmpty
        for (index, link) in bookmarkLinks.enumerated() {
            let bookmark = webBookmarks.indices.contains(index) ? webBookmarks[index] : nil
            link.isHidden = bookmark == nil
            link.title = bookmark?.title ?? ""
            link.toolTip = bookmark?.url.absoluteString
            link.setAccessibilityLabel(bookmark.map { L10n.text("island.openBookmark", "打开书签 {arg1}", ["arg1": String(describing: $0.title)]) })
        }
        let manage = bookmarkManageButton
        manage?.title = webBookmarks.isEmpty ? L10n.text("island.add", "添加") : L10n.text("island.all", "全部")
        manage?.setAccessibilityLabel(webBookmarks.isEmpty ? L10n.text("island.addWebBookmark", "添加网络书签") : L10n.text("island.showAllWebBookmarks", "查看全部网络书签"))
    }

    func buildQuickToolsCard() -> IslandCardView {
        let card = IslandCardView()
        let spacer = NSView()
        spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)
        let bookmarkBtn = IslandChipButton(
            title: L10n.text("island.bookmarksShort", "书签"),
            symbolName: "bookmark",
            fontSize: 9.5,
            horizontalPadding: 8,
            height: 18,
            target: self,
            action: #selector(handleManageBookmarks(_:))
        )
        let header = NSStackView(views: [
            makeCardHeader(symbolName: "wrench.and.screwdriver", title: L10n.text("island.quickTools", "快捷工具")),
            spacer,
            bookmarkBtn
        ])
        header.orientation = .horizontal
        header.alignment = .centerY
        header.spacing = 4

        let lanRow = IslandQuickToolRowButton(usesStatusDot: true, target: self, action: #selector(handleQuickLANRow(_:)))
        let shortcutRow = IslandQuickToolRowButton(symbolName: "bolt.fill", target: self, action: #selector(handleQuickShortcutRow(_:)))
        let sshRow = IslandQuickToolRowButton(symbolName: "terminal.fill", target: self, action: #selector(handleQuickSSHRow(_:)))
        quickLANRow = lanRow
        quickShortcutRow = shortcutRow
        quickSSHRow = sshRow

        let stack = NSStackView(views: [header, lanRow, shortcutRow, sshRow])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 6
        stack.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: card.topAnchor, constant: 10),
            stack.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 12),
            stack.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -12),
            stack.bottomAnchor.constraint(lessThanOrEqualTo: card.bottomAnchor, constant: -8),
            header.widthAnchor.constraint(equalTo: stack.widthAnchor),
            lanRow.widthAnchor.constraint(equalTo: stack.widthAnchor),
            shortcutRow.widthAnchor.constraint(equalTo: stack.widthAnchor),
            sshRow.widthAnchor.constraint(equalTo: stack.widthAnchor)
        ])
        refreshQuickToolsCard()
        return card
    }

    func refreshQuickToolsCard() {
        let state = lanTransfer.state
        let lanStatusText: String
        let lanDotColor: NSColor
        switch state {
        case .off:
            lanStatusText = L10n.text("lanTransfer.title", "局域网传输") + " · " + L10n.text("island.off.296", "已关闭")
            lanDotColor = NSColor(white: 0.56, alpha: 1.0)
        case .starting:
            lanStatusText = L10n.text("lanTransfer.title", "局域网传输") + " · " + L10n.text("island.starting", "启动中")
            lanDotColor = .systemOrange
        case .listening:
            lanStatusText = L10n.text("lanTransfer.title", "局域网传输") + " · " + L10n.text("island.enable", "开启")
            lanDotColor = IslandColors.accent
        case .failed:
            lanStatusText = L10n.text("lanTransfer.title", "局域网传输") + " · " + L10n.text("island.error", "异常")
            lanDotColor = .systemOrange
        }
        quickLANRow?.configure(text: lanStatusText, dotColor: lanDotColor, active: state.isEnabled)
        quickLANRow?.isHidden = manager?.isFeatureEnabled(.lanTransfer) == false

        let shortcutText: String
        if let first = shortcuts.first {
            shortcutText = L10n.text("shortcutCommands.title", "快捷命令") + " · " + first.name
        } else {
            shortcutText = L10n.text("shortcutCommands.title", "快捷命令")
        }
        quickShortcutRow?.configure(text: shortcutText, active: shortcutIsSending)
        quickShortcutRow?.isHidden = manager?.isFeatureEnabled(.shortcutCommands) == false

        let sshText: String
        if let first = sshDestinations.first {
            let label = sshNotes[first.title] ?? first.title
            sshText = L10n.text("island.sshConnect", "SSH 连接") + " · " + label
        } else {
            sshText = L10n.text("island.sshConnect", "SSH 连接")
        }
        quickSSHRow?.configure(text: sshText, active: sshIsSending)
        quickSSHRow?.isHidden = manager?.isFeatureEnabled(.serverConnections) == false
    }

    @objc func handleQuickLANRow(_ sender: NSButton) {
        if let url = lanTransfer.state.url {
            if lanTransferLinkWindow == nil { lanTransferLinkWindow = LANTransferLinkWindowController() }
            lanTransferLinkWindow?.show(url: url, from: sender)
        } else {
            handleToggleLANTransfer()
        }
    }

    @objc func handleQuickShortcutRow(_ sender: NSButton) {
        if shortcuts.isEmpty {
            manageShortcutCommands()
        } else if shortcuts.count == 1 {
            runNewestShortcut()
        } else {
            showShortcutMenu(sender)
        }
    }

    @objc func handleQuickSSHRow(_ sender: NSButton) {
        if sshDestinations.isEmpty {
            reloadServerConnections()
        }
        if sshDestinations.isEmpty {
            manageServerConnections()
        } else if sshDestinations.count == 1 {
            connectToFirstServer()
        } else {
            showServerMenu(sender)
        }
    }

    func buildShelfCard() -> IslandCardView {
        let card = IslandCardView()
        let stack = NSStackView()
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 6
        stack.translatesAutoresizingMaskIntoConstraints = false

        // Header row
        shelfHeaderLabel.font = .systemFont(ofSize: 11.5, weight: .medium)
        shelfHeaderLabel.textColor = IslandColors.mutedText

        let headerSpacer = NSView()
        headerSpacer.setContentHuggingPriority(.defaultLow, for: .horizontal)

        let openBtn = IslandIconButton(symbolName: "arrow.up.right.square", accessibilityLabel: L10n.text("island.open", "打开"),
                                       diameter: 18, pointSize: 8.5, target: self, action: #selector(handleOpenShelfFile(_:)))
        let shareBtn = IslandIconButton(symbolName: "square.and.arrow.up", accessibilityLabel: L10n.text("island.share", "分享"),
                                        diameter: 18, pointSize: 8.5, target: self, action: #selector(handleShareShelfFiles(_:)))
        let removeBtn = IslandIconButton(symbolName: "minus", accessibilityLabel: L10n.text("island.remove.311", "移除"),
                                         diameter: 18, pointSize: 8.5, target: self, action: #selector(handleRemoveSelectedShelfFile(_:)))
        let clearBtn = IslandIconButton(symbolName: "trash", accessibilityLabel: L10n.text("island.clear", "清空"),
                                        diameter: 18, pointSize: 8.5, target: self, action: #selector(handleClearShelf(_:)))
        shelfActionButtons = [openBtn, shareBtn, removeBtn, clearBtn]
        shelfHeaderLabel.lineBreakMode = .byTruncatingTail
        shelfHeaderLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        shelfActionsGroup.orientation = .horizontal
        shelfActionsGroup.alignment = .centerY
        shelfActionsGroup.spacing = 3
        shelfActionsGroup.addArrangedSubview(openBtn)
        shelfActionsGroup.addArrangedSubview(shareBtn)
        shelfActionsGroup.addArrangedSubview(removeBtn)
        shelfActionsGroup.addArrangedSubview(clearBtn)

        let headerRow = NSStackView(views: [shelfHeaderLabel, headerSpacer, shelfActionsGroup])
        headerRow.orientation = .horizontal
        headerRow.alignment = .centerY
        headerRow.spacing = 4

        // 3x3 Grid (rows 1-2 hidden in compact Bento mode so row 0 shows 3 generous tiles)
        shelfCells.removeAll()
        shelfRowStacks.removeAll()
        let gridColumn = NSStackView()
        gridColumn.orientation = .vertical
        gridColumn.alignment = .leading
        gridColumn.distribution = .fillEqually
        gridColumn.spacing = 5
        gridColumn.translatesAutoresizingMaskIntoConstraints = false

        var rowStacks: [NSStackView] = []
        for r in 0..<3 {
            let rowStack = NSStackView()
            rowStack.orientation = .horizontal
            rowStack.alignment = .top
            rowStack.distribution = .fillEqually
            rowStack.spacing = 5
            rowStack.translatesAutoresizingMaskIntoConstraints = false

            for c in 0..<3 {
                let idx = r * 3 + c
                let cell = ShelfGridCellView()
                cell.translatesAutoresizingMaskIntoConstraints = false
                cell.onSelect = { [weak self] in
                    self?.manager?.selectDroppedFile(at: idx)
                }
                cell.onOpen = { [weak self] in
                    self?.manager?.openDroppedFile(at: idx)
                }
                cell.onDragStarted = { [weak self] in
                    self?.manager?.isInternalDragInProgress = true
                }
                cell.onDragEnded = { [weak self] in
                    self?.manager?.isInternalDragInProgress = false
                }
                shelfCells.append(cell)
                rowStack.addArrangedSubview(cell)
                cell.heightAnchor.constraint(equalTo: rowStack.heightAnchor).isActive = true
            }

            gridColumn.addArrangedSubview(rowStack)
            rowStacks.append(rowStack)
        }
        shelfRowStacks = rowStacks

        let folderPlaceholder = L10n.text("island.quickOpenFolder", "快速打开文件夹 · 输入路径后按回车")
        shelfFolderPath.placeholderString = "~/Desktop"
        shelfFolderPath.toolTip = folderPlaceholder
        shelfFolderPath.setAccessibilityLabel(folderPlaceholder)
        shelfFolderPath.appearance = NSAppearance(named: .darkAqua)
        shelfFolderPath.font = .monospacedSystemFont(ofSize: 10.5, weight: .regular)
        shelfFolderPath.textColor = IslandColors.text
        shelfFolderPath.isEditable = true
        shelfFolderPath.isSelectable = true
        shelfFolderPath.isBordered = false
        shelfFolderPath.isBezeled = false
        shelfFolderPath.drawsBackground = false
        shelfFolderPath.focusRingType = .none
        shelfFolderPath.usesSingleLineMode = true
        shelfFolderPath.target = self
        shelfFolderPath.action = #selector(openShelfFolder(_:))
        shelfFolderPath.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        shelfFolderPath.translatesAutoresizingMaskIntoConstraints = false

        let folderInputWrap = NSView()
        folderInputWrap.wantsLayer = true
        folderInputWrap.layer?.cornerCurve = .continuous
        folderInputWrap.layer?.cornerRadius = 7
        folderInputWrap.layer?.backgroundColor = NSColor(white: 1.0, alpha: 0.055).cgColor
        folderInputWrap.layer?.borderWidth = 0.75
        folderInputWrap.layer?.borderColor = NSColor(white: 1.0, alpha: 0.13).cgColor
        folderInputWrap.translatesAutoresizingMaskIntoConstraints = false
        folderInputWrap.addSubview(shelfFolderPath)
        NSLayoutConstraint.activate([
            folderInputWrap.heightAnchor.constraint(equalToConstant: 23),
            shelfFolderPath.leadingAnchor.constraint(equalTo: folderInputWrap.leadingAnchor, constant: 8),
            shelfFolderPath.trailingAnchor.constraint(equalTo: folderInputWrap.trailingAnchor, constant: -8),
            shelfFolderPath.centerYAnchor.constraint(equalTo: folderInputWrap.centerYAnchor)
        ])

        let dropZone = IslandDashedZoneView()
        dropZone.translatesAutoresizingMaskIntoConstraints = false
        dropZone.addSubview(gridColumn)
        NSLayoutConstraint.activate([
            gridColumn.topAnchor.constraint(equalTo: dropZone.topAnchor, constant: 6),
            gridColumn.leadingAnchor.constraint(equalTo: dropZone.leadingAnchor, constant: 6),
            gridColumn.trailingAnchor.constraint(equalTo: dropZone.trailingAnchor, constant: -6),
            gridColumn.bottomAnchor.constraint(equalTo: dropZone.bottomAnchor, constant: -6)
        ])

        stack.addArrangedSubview(headerRow)
        stack.addArrangedSubview(dropZone)
        stack.addArrangedSubview(folderInputWrap)

        card.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: card.topAnchor, constant: 10),
            stack.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 12),
            stack.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -12),
            stack.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -9),
            headerRow.widthAnchor.constraint(equalTo: stack.widthAnchor),
            headerRow.heightAnchor.constraint(equalToConstant: 18),
            dropZone.widthAnchor.constraint(equalTo: stack.widthAnchor),
            folderInputWrap.widthAnchor.constraint(equalTo: stack.widthAnchor)
        ])
        for rowStack in rowStacks {
            rowStack.widthAnchor.constraint(equalTo: gridColumn.widthAnchor).isActive = true
        }
        return card
    }

}
