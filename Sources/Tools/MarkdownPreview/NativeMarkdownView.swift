import AppKit

/// Pure-AppKit Markdown renderer view — zero WebKit/WebContent processes, 100% Quick Look sandbox safe.
public final class NativeMarkdownView: NSView, NSUserInterfaceValidations {
    public var onOpenLink: ((URL) -> Void)?

    private let scrollView = NSScrollView()
    private let documentContainer = FlippedView()
    private let stackView = NSStackView()
    var selectableTextViews: [NSTextView] = []

    // MARK: - Dynamic Theme Palette

    static let cardBackground = ToolAppearance.canvas

    static let inlineCodeBackground = ToolAppearance.adaptiveRGBA(
        light: (0.0, 0.0, 0.0, 0.07),
        dark: (1.0, 1.0, 1.0, 0.12)
    )

    static let tableStripeBackground = ToolAppearance.adaptiveRGBA(
        light: (0.0, 0.0, 0.0, 0.025),
        dark: (1.0, 1.0, 1.0, 0.03)
    )

    static let keywordColor = ToolAppearance.adaptiveRGBA(
        light: (0.81, 0.13, 0.18, 1.0),
        dark: (1.0, 0.48, 0.45, 1.0)
    )

    static let stringColor = ToolAppearance.adaptiveRGBA(
        light: (0.04, 0.19, 0.41, 1.0),
        dark: (0.65, 0.84, 1.0, 1.0)
    )

    static let commentColor = ToolAppearance.adaptiveRGBA(
        light: (0.43, 0.47, 0.51, 1.0),
        dark: (0.55, 0.58, 0.62, 1.0)
    )

    static let numberColor = ToolAppearance.adaptiveRGBA(
        light: (0.02, 0.31, 0.68, 1.0),
        dark: (0.47, 0.75, 1.0, 1.0)
    )

    static let typeColor = ToolAppearance.adaptiveRGBA(
        light: (0.58, 0.22, 0.0, 1.0),
        dark: (1.0, 0.65, 0.34, 1.0)
    )

    public override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        setupLayout()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func setupLayout() {
        wantsLayer = true

        scrollView.hasVerticalScroller = true
        scrollView.hasHorizontalScroller = false
        scrollView.autohidesScrollers = true
        scrollView.drawsBackground = true
        scrollView.backgroundColor = .textBackgroundColor
        scrollView.translatesAutoresizingMaskIntoConstraints = false

        documentContainer.translatesAutoresizingMaskIntoConstraints = false

        stackView.orientation = .vertical
        stackView.alignment = .leading
        stackView.spacing = 18
        stackView.edgeInsets = NSEdgeInsets(top: 34, left: 34, bottom: 42, right: 34)
        stackView.translatesAutoresizingMaskIntoConstraints = false

        documentContainer.addSubview(stackView)
        scrollView.documentView = documentContainer
        addSubview(scrollView)

        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: topAnchor),
            scrollView.leadingAnchor.constraint(equalTo: leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: bottomAnchor),

            documentContainer.topAnchor.constraint(equalTo: scrollView.contentView.topAnchor),
            documentContainer.leadingAnchor.constraint(equalTo: scrollView.contentView.leadingAnchor),
            documentContainer.trailingAnchor.constraint(equalTo: scrollView.contentView.trailingAnchor),

            stackView.topAnchor.constraint(equalTo: documentContainer.topAnchor),
            stackView.centerXAnchor.constraint(equalTo: documentContainer.centerXAnchor),
            stackView.widthAnchor.constraint(lessThanOrEqualToConstant: 850),
            stackView.leadingAnchor.constraint(greaterThanOrEqualTo: documentContainer.leadingAnchor),
            stackView.trailingAnchor.constraint(lessThanOrEqualTo: documentContainer.trailingAnchor),
            stackView.bottomAnchor.constraint(equalTo: documentContainer.bottomAnchor)
        ])

        let fullWidth = stackView.widthAnchor.constraint(equalTo: documentContainer.widthAnchor)
        fullWidth.priority = .defaultHigh
        fullWidth.isActive = true
    }

    public func render(markdown: String) {
        selectableTextViews.removeAll()
        stackView.removeAllArrangedSubviews()

        let blocks = MarkdownRenderer.parseBlocks(markdown)
        var proseBuffer: [MarkdownBlock] = []

        func flushProse() {
            guard !proseBuffer.isEmpty else { return }
            let textView = makeProseTextView(for: proseBuffer)
            addFullWidthView(textView)
            proseBuffer.removeAll()
        }

        for block in blocks {
            switch block {
            case .heading, .paragraph, .list, .blockquote, .horizontalRule:
                proseBuffer.append(block)
            case .frontmatter(let pairs):
                flushProse()
                addFullWidthView(makeFrontmatterView(pairs))
            case .codeBlock(let language, let code, let tokens):
                flushProse()
                addFullWidthView(makeCodeBlockView(language: language, code: code, tokens: tokens))
            case .callout(let kind, let title, let lines):
                flushProse()
                addFullWidthView(makeCalloutView(kind: kind, title: title, lines: lines))
            case .table(let headers, let alignments, let rows):
                flushProse()
                addFullWidthView(makeTableView(headers: headers, alignments: alignments, rows: rows))
            }
        }

        flushProse()
        needsLayout = true
        layoutSubtreeIfNeeded()
        scrollView.contentView.scroll(to: .zero)
        scrollView.reflectScrolledClipView(scrollView.contentView)
    }

    private func addFullWidthView(_ view: NSView) {
        view.translatesAutoresizingMaskIntoConstraints = false
        stackView.addArrangedSubview(view)
        view.widthAnchor.constraint(equalTo: stackView.widthAnchor, constant: -56).isActive = true
    }

    func clearOtherSelections(except active: NSTextView) {
        for tv in selectableTextViews where tv !== active && tv.selectedRange().length > 0 {
            tv.setSelectedRange(NSRange(location: 0, length: 0))
        }
    }

    public func currentSelectedText() -> String {
        if let activeTV = window?.firstResponder as? NSTextView {
            let text = selectedPlainText(from: activeTV)
            if !text.isEmpty {
                return text
            }
        }
        for tv in selectableTextViews {
            let text = selectedPlainText(from: tv)
            if !text.isEmpty {
                return text
            }
        }
        return ""
    }

    public var hasSelection: Bool { !currentSelectedText().isEmpty }

    @discardableResult
    public func copyCurrentSelection() -> Bool {
        let text = currentSelectedText()
        guard !text.isEmpty else {
            return false
        }
        ClipboardHelper.copyText(text)
        return true
    }

    @discardableResult
    public func selectAllInActiveBlock() -> Bool {
        if let activeTV = window?.firstResponder as? NSTextView {
            activeTV.selectAll(nil)
            return true
        }
        if let firstTV = selectableTextViews.first {
            window?.makeFirstResponder(firstTV)
            firstTV.selectAll(nil)
            return true
        }
        return false
    }

    public func handleShortcutEvent(_ event: NSEvent) -> Bool {
        let flags = event.modifierFlags
            .intersection(.deviceIndependentFlagsMask)
            .subtracting(.capsLock)
        guard flags == .command else {
            return false
        }

        switch event.charactersIgnoringModifiers?.lowercased() {
        case "c":
            return copyCurrentSelection()
        case "a":
            return selectAllInActiveBlock()
        default:
            return false
        }
    }

    public override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if handleShortcutEvent(event) {
            return true
        }
        return super.performKeyEquivalent(with: event)
    }

    @objc public func copy(_ sender: Any?) {
        _ = copyCurrentSelection()
    }

    public override func selectAll(_ sender: Any?) {
        _ = selectAllInActiveBlock()
    }

    public func validateUserInterfaceItem(_ item: NSValidatedUserInterfaceItem) -> Bool {
        switch item.action {
        case #selector(NSText.copy(_:)):
            return hasSelection
        case #selector(NSText.selectAll(_:)):
            return !selectableTextViews.isEmpty || (window?.firstResponder is NSTextView)
        default:
            return false
        }
    }

}
