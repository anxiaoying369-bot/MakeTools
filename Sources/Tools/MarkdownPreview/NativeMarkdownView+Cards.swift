import AppKit

extension NativeMarkdownView {
    // MARK: - Cards (Code Block, Table, Callout, Frontmatter)

    func makeCodeBlockView(language: String, code: String, tokens: [CodeToken]) -> NSView {
        let card = CardContainerView(fillColor: Self.cardBackground)

        let header = NSStackView()
        header.orientation = .horizontal
        header.alignment = .centerY
        header.edgeInsets = NSEdgeInsets(top: 8, left: 14, bottom: 8, right: 12)
        header.translatesAutoresizingMaskIntoConstraints = false

        let langText = language.isEmpty ? "CODE" : language.uppercased()
        let langLabel = NSTextField(labelWithString: langText)
        langLabel.font = .monospacedSystemFont(ofSize: 11, weight: .semibold)
        langLabel.textColor = .secondaryLabelColor

        let spacer = NSView()
        spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)

        let copyButton = CodeCopyButton(code: code, target: self, action: #selector(handleCopyCodeButton(_:)))

        header.addArrangedSubview(langLabel)
        header.addArrangedSubview(spacer)
        header.addArrangedSubview(copyButton)

        let divider = NSBox()
        divider.boxType = .separator
        divider.translatesAutoresizingMaskIntoConstraints = false

        let codeAttr = NSMutableAttributedString()
        let monoFont = NSFont.monospacedSystemFont(ofSize: 13, weight: .regular)
        let para = NSMutableParagraphStyle()
        para.lineSpacing = 3.5

        for token in tokens {
            let color: NSColor
            switch token.kind {
            case .plain: color = .labelColor
            case .keyword: color = Self.keywordColor
            case .string: color = Self.stringColor
            case .comment: color = Self.commentColor
            case .number: color = Self.numberColor
            case .type: color = Self.typeColor
            }
            codeAttr.append(NSAttributedString(
                string: token.text,
                attributes: [
                    .font: monoFont,
                    .foregroundColor: color,
                    .paragraphStyle: para
                ]
            ))
        }

        let codeTextView = SelectableTextView()
        codeTextView.isEditable = false
        codeTextView.isSelectable = true
        codeTextView.drawsBackground = false
        codeTextView.isHorizontallyResizable = true
        codeTextView.isVerticallyResizable = false
        codeTextView.textContainerInset = NSSize(width: 14, height: 12)
        codeTextView.textContainer?.lineFragmentPadding = 0
        codeTextView.textContainer?.widthTracksTextView = false
        codeTextView.textContainer?.heightTracksTextView = false
        codeTextView.textContainer?.containerSize = NSSize(
            width: CGFloat.greatestFiniteMagnitude,
            height: CGFloat.greatestFiniteMagnitude
        )
        codeTextView.onNonEmptySelection = { [weak self] active in
            self?.clearOtherSelections(except: active)
        }
        selectableTextViews.append(codeTextView)
        codeTextView.textStorage?.setAttributedString(codeAttr)

        var measuredWidth: CGFloat = 200
        var measuredHeight: CGFloat = 24
        if let layoutManager = codeTextView.layoutManager, let textContainer = codeTextView.textContainer {
            layoutManager.ensureLayout(for: textContainer)
            let usedRect = layoutManager.usedRect(for: textContainer)
            measuredWidth = max(200, ceil(usedRect.width) + 28)
            measuredHeight = max(20, ceil(usedRect.height))
        }
        let totalCodeHeight = measuredHeight + 22
        codeTextView.frame = NSRect(x: 0, y: 0, width: measuredWidth, height: totalCodeHeight)
        codeTextView.minSize = NSSize(width: 0, height: totalCodeHeight)
        codeTextView.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: totalCodeHeight)

        let codeScroll = CodeBlockScrollView(minimumContentWidth: measuredWidth, fixedContentHeight: totalCodeHeight)
        codeScroll.hasHorizontalScroller = true
        codeScroll.hasVerticalScroller = false
        codeScroll.autohidesScrollers = true
        codeScroll.drawsBackground = false
        codeScroll.documentView = codeTextView
        codeScroll.translatesAutoresizingMaskIntoConstraints = false

        card.addSubview(header)
        card.addSubview(divider)
        card.addSubview(codeScroll)

        NSLayoutConstraint.activate([
            header.topAnchor.constraint(equalTo: card.topAnchor),
            header.leadingAnchor.constraint(equalTo: card.leadingAnchor),
            header.trailingAnchor.constraint(equalTo: card.trailingAnchor),

            divider.topAnchor.constraint(equalTo: header.bottomAnchor),
            divider.leadingAnchor.constraint(equalTo: card.leadingAnchor),
            divider.trailingAnchor.constraint(equalTo: card.trailingAnchor),

            codeScroll.topAnchor.constraint(equalTo: divider.bottomAnchor),
            codeScroll.leadingAnchor.constraint(equalTo: card.leadingAnchor),
            codeScroll.trailingAnchor.constraint(equalTo: card.trailingAnchor),
            codeScroll.bottomAnchor.constraint(equalTo: card.bottomAnchor),
            codeScroll.heightAnchor.constraint(equalToConstant: totalCodeHeight)
        ])

        return card
    }

    @objc func handleCopyCodeButton(_ sender: CodeCopyButton) {
        ClipboardHelper.copyText(sender.rawCode)
        ClipboardHelper.flashButton(sender, restoreTitle: L10n.text("island.copy", "复制"))
    }

    func makeCalloutView(kind: CalloutKind, title: String, lines: [String]) -> NSView {
        let accent: NSColor
        switch kind {
        case .note: accent = .systemBlue
        case .tip: accent = .systemGreen
        case .important: accent = .systemPurple
        case .warning: accent = .systemOrange
        case .caution: accent = .systemRed
        }

        let card = CardContainerView(fillColor: Self.cardBackground)

        let accentBar = DynamicColorView(fillColor: accent)
        accentBar.translatesAutoresizingMaskIntoConstraints = false

        let stack = NSStackView()
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 6
        stack.edgeInsets = NSEdgeInsets(top: 13, left: 16, bottom: 13, right: 16)
        stack.translatesAutoresizingMaskIntoConstraints = false

        let titleLabel = NSTextField(labelWithString: title)
        titleLabel.font = .systemFont(ofSize: 13, weight: .semibold)
        titleLabel.textColor = accent
        titleLabel.isSelectable = true
        stack.addArrangedSubview(titleLabel)
        titleLabel.widthAnchor.constraint(lessThanOrEqualTo: stack.widthAnchor, constant: -28).isActive = true

        let bodyBlocks = MarkdownRenderer.parseBlocks(lines.joined(separator: "\n"))
        if !bodyBlocks.isEmpty {
            let bodyView = makeProseTextView(for: bodyBlocks)
            bodyView.translatesAutoresizingMaskIntoConstraints = false
            stack.addArrangedSubview(bodyView)
            bodyView.widthAnchor.constraint(equalTo: stack.widthAnchor, constant: -28).isActive = true
        }

        card.addSubview(accentBar)
        card.addSubview(stack)

        NSLayoutConstraint.activate([
            accentBar.topAnchor.constraint(equalTo: card.topAnchor),
            accentBar.bottomAnchor.constraint(equalTo: card.bottomAnchor),
            accentBar.leadingAnchor.constraint(equalTo: card.leadingAnchor),
            accentBar.widthAnchor.constraint(equalToConstant: 4),

            stack.topAnchor.constraint(equalTo: card.topAnchor),
            stack.bottomAnchor.constraint(equalTo: card.bottomAnchor),
            stack.leadingAnchor.constraint(equalTo: accentBar.trailingAnchor),
            stack.trailingAnchor.constraint(equalTo: card.trailingAnchor)
        ])

        return card
    }

    func makeFrontmatterView(_ pairs: [(String, String)]) -> NSView {
        let card = CardContainerView(fillColor: Self.cardBackground)

        let outer = NSStackView()
        outer.orientation = .vertical
        outer.alignment = .leading
        outer.spacing = 6
        outer.translatesAutoresizingMaskIntoConstraints = false

        let header = NSTextField(labelWithString: L10n.text("markdown.metadata", "Metadata").uppercased(with: L10n.locale))
        header.font = .systemFont(ofSize: 11, weight: .semibold)
        header.textColor = .secondaryLabelColor
        outer.addArrangedSubview(header)

        let gridRows: [[NSView]] = pairs.map { key, value in
            let k = NSTextField(labelWithString: key)
            k.font = .systemFont(ofSize: 12.5, weight: .semibold)
            k.textColor = .secondaryLabelColor
            k.isSelectable = true
            k.setContentHuggingPriority(.required, for: .horizontal)

            let v = NSTextField(wrappingLabelWithString: value)
            v.font = .systemFont(ofSize: 12.5)
            v.isSelectable = true
            v.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
            return [k, v]
        }

        let grid = NSGridView(views: gridRows)
        grid.rowSpacing = 4
        grid.columnSpacing = 14
        grid.yPlacement = .top
        grid.translatesAutoresizingMaskIntoConstraints = false
        outer.addArrangedSubview(grid)
        grid.widthAnchor.constraint(equalTo: outer.widthAnchor).isActive = true

        card.addSubview(outer)
        NSLayoutConstraint.activate([
            outer.topAnchor.constraint(equalTo: card.topAnchor, constant: 10),
            outer.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 14),
            outer.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -14),
            outer.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -10)
        ])

        return card
    }

    func makeTableView(
        headers: [[InlineNode]],
        alignments: [MarkdownAlignment],
        rows: [[[InlineNode]]]
    ) -> NSView {
        let card = CardContainerView(fillColor: .separatorColor)

        let colCount = headers.count
        var gridRows: [[NSView]] = []

        func makeCell(inlines: [InlineNode], alignment: MarkdownAlignment, isHeader: Bool, isStriped: Bool) -> NSView {
            let cellBackground: NSColor = isHeader
                ? Self.cardBackground
                : (isStriped ? Self.tableStripeBackground : .textBackgroundColor)
            let wrapper = DynamicColorView(fillColor: cellBackground)

            let font = isHeader ? NSFont.systemFont(ofSize: 13.5, weight: .semibold) : NSFont.systemFont(ofSize: 13.5)
            let attr = NSMutableAttributedString(attributedString: renderAttributedInlines(inlines, baseFont: font, color: .labelColor))
            let para = NSMutableParagraphStyle()
            switch alignment {
            case .left, .none: para.alignment = .left
            case .center: para.alignment = .center
            case .right: para.alignment = .right
            }
            attr.addAttribute(.paragraphStyle, value: para, range: NSRange(location: 0, length: attr.length))

            let field = NSTextField(wrappingLabelWithString: "")
            field.attributedStringValue = attr
            field.isSelectable = true
            field.allowsEditingTextAttributes = true
            field.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
            field.translatesAutoresizingMaskIntoConstraints = false

            wrapper.addSubview(field)
            NSLayoutConstraint.activate([
                field.topAnchor.constraint(equalTo: wrapper.topAnchor, constant: 8),
                field.bottomAnchor.constraint(equalTo: wrapper.bottomAnchor, constant: -8),
                field.leadingAnchor.constraint(equalTo: wrapper.leadingAnchor, constant: 12),
                field.trailingAnchor.constraint(equalTo: wrapper.trailingAnchor, constant: -12)
            ])
            return wrapper
        }

        let headerCells = (0..<colCount).map { idx in
            let align = idx < alignments.count ? alignments[idx] : .none
            return makeCell(inlines: headers[idx], alignment: align, isHeader: true, isStriped: false)
        }
        gridRows.append(headerCells)

        for (rIdx, row) in rows.enumerated() {
            let cells = (0..<colCount).map { cIdx in
                let align = cIdx < alignments.count ? alignments[cIdx] : .none
                let cellInlines = cIdx < row.count ? row[cIdx] : []
                return makeCell(inlines: cellInlines, alignment: align, isHeader: false, isStriped: rIdx % 2 == 1)
            }
            gridRows.append(cells)
        }

        let grid = NSGridView(views: gridRows)
        grid.xPlacement = .fill
        grid.yPlacement = .fill
        grid.rowSpacing = 1
        grid.columnSpacing = 1
        grid.translatesAutoresizingMaskIntoConstraints = false

        card.addSubview(grid)
        NSLayoutConstraint.activate([
            grid.topAnchor.constraint(equalTo: card.topAnchor),
            grid.leadingAnchor.constraint(equalTo: card.leadingAnchor),
            grid.trailingAnchor.constraint(equalTo: card.trailingAnchor),
            grid.bottomAnchor.constraint(equalTo: card.bottomAnchor)
        ])

        return card
    }
}
