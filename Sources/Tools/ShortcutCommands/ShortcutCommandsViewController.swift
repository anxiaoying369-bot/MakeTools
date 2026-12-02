import AppKit

final class ShortcutCommandsTool: ToolModule {
    static let toolID = "shortcut-commands"
    let id = ShortcutCommandsTool.toolID
    let title = L10n.text("shortcutCommands.title", "快捷命令")
    let subtitle = L10n.text("shortcutCommands.subtitle", "在终端运行已保存的命令")
    let symbolName = "terminal"

    func makeViewController() -> NSViewController {
        ShortcutCommandsViewController()
    }
}

private final class ShortcutCommandsDocument: NSView {
    override var isFlipped: Bool { true }
}

private final class ShortcutCommandsViewController: NSViewController {
    private let store = ShortcutCommandStore()
    private let list = NSStackView()
    private let status = NSTextField(wrappingLabelWithString: "")
    private let settingsButton = NSButton(title: L10n.text("shortcutCommands.openSettings", "打开系统设置"), target: nil, action: nil)
    private let progress = NSProgressIndicator()
    private var shortcuts: [ShortcutCommand] = []
    private var runButtons: [NSButton] = []
    private var isSending = false

    override func loadView() {
        let header = ToolAppearance.header(
            title: L10n.text("shortcutCommands.title", "快捷命令"),
            subtitle: L10n.text("shortcutCommands.description", "保存常用的 Shell 命令，点击「运行」即可打开终端执行。"),
            symbol: "terminal"
        )
        let savedTitle = ToolAppearance.sectionTitle(L10n.text("shortcutCommands.saved", "已保存的命令"), symbol: "list.bullet")
        let spacer = NSView()
        spacer.setContentHuggingPriority(.defaultLow - 1, for: .horizontal)
        progress.style = .spinning
        progress.controlSize = .small
        progress.isDisplayedWhenStopped = false
        progress.setAccessibilityLabel(L10n.text("shortcutCommands.sending", "正在将命令发送到终端"))
        let add = button(L10n.text("shortcutCommands.add", "新建命令"), "plus", #selector(addShortcut))
        let toolbar = NSStackView(views: [savedTitle, spacer, progress, add])
        toolbar.alignment = .centerY
        toolbar.spacing = 8

        status.font = .systemFont(ofSize: 12)
        status.textColor = .systemRed
        status.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        status.isHidden = true
        ToolAppearance.configure(settingsButton, symbol: "gearshape")
        settingsButton.target = self
        settingsButton.action = #selector(openAutomationSettings)
        settingsButton.isHidden = true

        list.orientation = .vertical
        list.alignment = .leading
        list.spacing = 9
        let content = NSStackView(views: [header, toolbar, status, settingsButton, list])
        content.orientation = .vertical
        content.alignment = .leading
        content.spacing = 14
        content.setCustomSpacing(20, after: header)
        for item in [header, toolbar, status, list] {
            item.widthAnchor.constraint(equalTo: content.widthAnchor).isActive = true
        }

        let scroll = NSScrollView()
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        let document = ShortcutCommandsDocument()
        document.translatesAutoresizingMaskIntoConstraints = false
        content.translatesAutoresizingMaskIntoConstraints = false
        document.addSubview(content)
        scroll.documentView = document
        NSLayoutConstraint.activate([
            document.leadingAnchor.constraint(equalTo: scroll.contentView.leadingAnchor),
            document.topAnchor.constraint(equalTo: scroll.contentView.topAnchor),
            document.widthAnchor.constraint(equalTo: scroll.contentView.widthAnchor),
            content.leadingAnchor.constraint(equalTo: document.leadingAnchor, constant: 32),
            content.trailingAnchor.constraint(equalTo: document.trailingAnchor, constant: -32),
            content.topAnchor.constraint(equalTo: document.topAnchor, constant: 28),
            content.bottomAnchor.constraint(equalTo: document.bottomAnchor, constant: -24)
        ])
        view = scroll
        do {
            shortcuts = try store.load()
            refreshList()
        } catch {
            add.isEnabled = false
            showError(L10n.text("shortcutCommands.loadFailed", "无法读取已保存的命令。"))
        }
    }

    private func refreshList() {
        for row in list.arrangedSubviews {
            list.removeArrangedSubview(row)
            row.removeFromSuperview()
        }
        runButtons.removeAll()
        if shortcuts.isEmpty {
            let label = NSTextField(wrappingLabelWithString: L10n.text("shortcutCommands.empty", "还没有快捷命令。点击「新建命令」添加第一条。"))
            label.textColor = .secondaryLabelColor
            appendRow(ToolAppearance.section(label))
        }
        for (index, shortcut) in shortcuts.enumerated() {
            let name = NSTextField(labelWithString: shortcut.name)
            name.font = .systemFont(ofSize: 14, weight: .semibold)
            name.toolTip = shortcut.name
            let firstLine = shortcut.command.split(whereSeparator: \.isNewline).first.map(String.init) ?? shortcut.command
            let preview = NSTextField(labelWithString: firstLine)
            preview.font = .monospacedSystemFont(ofSize: 12, weight: .regular)
            preview.textColor = .secondaryLabelColor
            let labels = NSStackView(views: [name, preview])
            labels.orientation = .vertical
            labels.alignment = .leading
            labels.spacing = 3
            labels.setContentHuggingPriority(.defaultLow - 1, for: .horizontal)
            for label in [name, preview] {
                label.lineBreakMode = .byTruncatingTail
                label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
                label.widthAnchor.constraint(equalTo: labels.widthAnchor).isActive = true
            }

            let run = button(L10n.text("shortcutCommands.run", "运行"), "play.fill", #selector(runShortcut(_:)), index: index)
            run.bezelColor = ToolAppearance.tint
            run.setAccessibilityLabel(L10n.text("shortcutCommands.runNamed", "运行 {name}", ["name": shortcut.name]))
            run.isEnabled = !isSending
            runButtons.append(run)
            let edit = button(L10n.text("shortcutCommands.edit", "编辑"), "pencil", #selector(editShortcut(_:)), index: index)
            let remove = button(L10n.text("shortcutCommands.delete", "删除"), "trash", #selector(deleteShortcut(_:)), index: index)
            let row = NSStackView(views: [labels, run, edit, remove])
            row.alignment = .centerY
            row.spacing = 8
            appendRow(ToolAppearance.section(row))
        }
    }

    private func appendRow(_ row: NSView) {
        list.addArrangedSubview(row)
        row.widthAnchor.constraint(equalTo: list.widthAnchor).isActive = true
    }

    private func button(_ title: String, _ symbol: String, _ action: Selector, index: Int = 0) -> NSButton {
        let button = NSButton(title: title, target: self, action: action)
        ToolAppearance.configure(button, symbol: symbol)
        button.tag = index
        button.setContentCompressionResistancePriority(.required, for: .horizontal)
        return button
    }

    @objc private func addShortcut() { presentEditor() }

    @objc private func editShortcut(_ sender: NSButton) {
        guard shortcuts.indices.contains(sender.tag) else { return }
        presentEditor(shortcuts[sender.tag])
    }

    private func presentEditor(_ shortcut: ShortcutCommand? = nil) {
        guard let window = view.window else { return }
        let fields = ShortcutCommandFields(shortcut: shortcut)
        let alert = NSAlert()
        alert.messageText = shortcut == nil ? L10n.text("shortcutCommands.add", "新建命令") : L10n.text("shortcutCommands.editTitle", "编辑命令")
        alert.accessoryView = fields
        let save = alert.addButton(withTitle: L10n.text("shortcutCommands.save", "保存"))
        alert.addButton(withTitle: L10n.text("shortcutCommands.cancel", "取消"))
        save.isEnabled = fields.shortcut != nil
        fields.onChange = { [weak fields, weak save] in save?.isEnabled = fields?.shortcut != nil }
        alert.window.initialFirstResponder = fields.name
        alert.beginSheetModal(for: window) { [weak self] response in
            guard let self, response == .alertFirstButtonReturn, let draft = fields.shortcut else { return }
            do {
                self.shortcuts = try self.store.save(draft)
                self.showError("")
                self.refreshList()
            } catch {
                self.showError(L10n.text("shortcutCommands.saveFailed", "无法保存快捷命令。"))
            }
        }
    }

    @objc private func deleteShortcut(_ sender: NSButton) {
        guard let window = view.window, shortcuts.indices.contains(sender.tag) else { return }
        let shortcut = shortcuts[sender.tag]
        let alert = NSAlert()
        alert.messageText = L10n.text("shortcutCommands.confirmDelete", "删除「{name}」？", ["name": shortcut.name])
        alert.addButton(withTitle: L10n.text("shortcutCommands.cancel", "取消"))
        alert.addButton(withTitle: L10n.text("shortcutCommands.delete", "删除")).hasDestructiveAction = true
        alert.beginSheetModal(for: window) { [weak self] response in
            guard let self, response == .alertSecondButtonReturn else { return }
            do {
                self.shortcuts = try self.store.remove(shortcut.id)
                self.showError("")
                self.refreshList()
            } catch {
                self.showError(L10n.text("shortcutCommands.deleteFailed", "无法删除快捷命令。"))
            }
        }
    }

    @objc private func runShortcut(_ sender: NSButton) {
        guard !isSending, shortcuts.indices.contains(sender.tag) else { return }
        let command = shortcuts[sender.tag].command
        showError("")
        setSending(true)
        Task { @MainActor [weak self] in
            defer { self?.setSending(false) }
            do {
                try await TerminalCommandRunner.run(command)
            } catch {
                let failure = error as? TerminalCommandRunner.Failure ?? .deliveryFailed
                self?.showError(failure.message, showSettings: failure == .automationDenied)
            }
        }
    }

    private func setSending(_ sending: Bool) {
        isSending = sending
        for button in runButtons { button.isEnabled = !sending }
        if sending { progress.startAnimation(nil) }
        else { progress.stopAnimation(nil) }
    }

    private func showError(_ message: String, showSettings: Bool = false) {
        status.stringValue = message
        status.isHidden = message.isEmpty
        settingsButton.isHidden = !showSettings
    }

    @objc private func openAutomationSettings() {
        TerminalCommandRunner.openAutomationSettings()
    }
}

private final class ShortcutCommandFields: NSView, NSTextFieldDelegate, NSTextViewDelegate {
    let name = NSTextField(string: "")
    private let command = NSTextView()
    private let id: UUID
    var onChange: (() -> Void)?

    var shortcut: ShortcutCommand? {
        ShortcutCommand(id: id, name: name.stringValue, command: command.string)
    }

    init(shortcut: ShortcutCommand?) {
        id = shortcut?.id ?? UUID()
        super.init(frame: NSRect(x: 0, y: 0, width: 430, height: 210))
        let nameTitle = L10n.text("shortcutCommands.name", "名称")
        let commandTitle = L10n.text("shortcutCommands.command", "Shell 命令")
        name.stringValue = shortcut?.name ?? ""
        name.delegate = self
        name.setAccessibilityLabel(nameTitle)

        let scroll = NSScrollView()
        scroll.borderType = .bezelBorder
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.documentView = command
        command.autoresizingMask = [.width]
        command.isVerticallyResizable = true
        command.textContainer?.widthTracksTextView = true
        command.textContainerInset = NSSize(width: 6, height: 7)
        command.isRichText = false
        command.isAutomaticQuoteSubstitutionEnabled = false
        command.isAutomaticDashSubstitutionEnabled = false
        command.isAutomaticTextReplacementEnabled = false
        command.isAutomaticSpellingCorrectionEnabled = false
        command.isContinuousSpellCheckingEnabled = false
        command.font = .monospacedSystemFont(ofSize: 13, weight: .regular)
        command.string = shortcut?.command ?? ""
        command.setAccessibilityLabel(commandTitle)
        command.delegate = self
        name.nextKeyView = command

        let fields = NSStackView(views: [NSTextField(labelWithString: nameTitle), name,
                                         NSTextField(labelWithString: commandTitle), scroll])
        fields.orientation = .vertical
        fields.alignment = .leading
        fields.spacing = 6
        fields.setCustomSpacing(12, after: name)
        fields.translatesAutoresizingMaskIntoConstraints = false
        addSubview(fields)
        NSLayoutConstraint.activate([
            fields.topAnchor.constraint(equalTo: topAnchor),
            fields.leadingAnchor.constraint(equalTo: leadingAnchor),
            fields.trailingAnchor.constraint(equalTo: trailingAnchor),
            fields.bottomAnchor.constraint(equalTo: bottomAnchor),
            name.widthAnchor.constraint(equalTo: fields.widthAnchor),
            scroll.widthAnchor.constraint(equalTo: fields.widthAnchor)
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func controlTextDidChange(_ notification: Notification) { onChange?() }
    func textDidChange(_ notification: Notification) { onChange?() }
}
