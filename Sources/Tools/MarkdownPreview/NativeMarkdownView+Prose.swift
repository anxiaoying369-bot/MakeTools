import AppKit

extension NativeMarkdownView {
    // MARK: - Prose Rendering (Headings, Paragraphs, Lists, Blockquotes, HR)

    func makeProseTextView(for blocks: [MarkdownBlock]) -> AutoSizingTextView {
        let textView = AutoSizingTextView()
        textView.setContentHuggingPriority(.required, for: .vertical)
        textView.setContentCompressionResistancePriority(.required, for: .vertical)
        textView.onLinkClicked = { [weak self] url in
            self?.onOpenLink?(url)
        }
        textView.onNonEmptySelection = { [weak self] active in
            self?.clearOtherSelections(except: active)
        }
        selectableTextViews.append(textView)

        let attributed = NSMutableAttributedString()
        for (idx, block) in blocks.enumerated() {
            let isLast = idx == blocks.count - 1
            switch block {
            case .heading(let level, let inlines):
                attributed.append(attributedHeading(level: level, inlines: inlines, addTrailingSpacing: !isLast))
            case .paragraph(let inlines):
                attributed.append(attributedParagraph(inlines: inlines, addTrailingSpacing: !isLast))
            case .list(let items):
                attributed.append(attributedList(items: items, addTrailingSpacing: !isLast))
            case .blockquote(let lines):
                let innerText = lines.joined(separator: " ")
                attributed.append(attributedBlockquote(text: innerText, addTrailingSpacing: !isLast))
            case .horizontalRule:
                let rulePara = NSMutableParagraphStyle()
                rulePara.paragraphSpacing = isLast ? 0 : 12
                let rule = NSAttributedString(
                    string: "────────────────────────────────────────",
                    attributes: [
                        .font: NSFont.systemFont(ofSize: 12),
                        .foregroundColor: NSColor.separatorColor,
                        .paragraphStyle: rulePara
                    ]
                )
                attributed.append(rule)
                if !isLast {
                    attributed.append(NSAttributedString(string: "\n"))
                }
            default:
                break
            }
        }

        textView.textStorage?.setAttributedString(attributed)
        return textView
    }

    func attributedHeading(level: Int, inlines: [InlineNode], addTrailingSpacing: Bool) -> NSAttributedString {
        let sizes: [Int: CGFloat] = [1: 32, 2: 23, 3: 18, 4: 15.5, 5: 14, 6: 13]
        let fontSize = sizes[level] ?? 15
        let baseFont = NSFont.systemFont(ofSize: fontSize, weight: level == 1 ? .bold : .semibold)
        let color: NSColor = level == 6 ? .secondaryLabelColor : .labelColor

        let para = NSMutableParagraphStyle()
        para.lineSpacing = 3
        para.paragraphSpacingBefore = level <= 2 ? 10 : 6
        para.paragraphSpacing = addTrailingSpacing ? 10 : 0

        let result = NSMutableAttributedString()
        result.append(renderAttributedInlines(inlines, baseFont: baseFont, color: color))
        result.addAttribute(.paragraphStyle, value: para, range: NSRange(location: 0, length: result.length))
        if addTrailingSpacing {
            result.append(NSAttributedString(string: "\n"))
        }
        return result
    }

    func attributedParagraph(inlines: [InlineNode], addTrailingSpacing: Bool) -> NSAttributedString {
        let baseFont = NSFont.systemFont(ofSize: 15)
        let para = NSMutableParagraphStyle()
        para.lineSpacing = 5
        para.paragraphSpacing = addTrailingSpacing ? 10 : 0

        let result = NSMutableAttributedString()
        result.append(renderAttributedInlines(inlines, baseFont: baseFont, color: .labelColor))
        result.addAttribute(.paragraphStyle, value: para, range: NSRange(location: 0, length: result.length))
        if addTrailingSpacing {
            result.append(NSAttributedString(string: "\n"))
        }
        return result
    }

    func attributedBlockquote(text: String, addTrailingSpacing: Bool) -> NSAttributedString {
        let baseFont = NSFont.systemFont(ofSize: 14)
        let para = NSMutableParagraphStyle()
        para.firstLineHeadIndent = 14
        para.headIndent = 14
        para.lineSpacing = 4
        para.paragraphSpacing = addTrailingSpacing ? 10 : 0

        let result = NSMutableAttributedString(string: "│ ", attributes: [
            .font: NSFont.boldSystemFont(ofSize: 14),
            .foregroundColor: NSColor.separatorColor
        ])
        let inlines = MarkdownRenderer.parseInline(text)
        result.append(renderAttributedInlines(inlines, baseFont: baseFont, color: .secondaryLabelColor))
        result.addAttribute(.paragraphStyle, value: para, range: NSRange(location: 0, length: result.length))
        if addTrailingSpacing {
            result.append(NSAttributedString(string: "\n"))
        }
        return result
    }

    func attributedList(items: [NativeListItem], addTrailingSpacing: Bool) -> NSAttributedString {
        let baseFont = NSFont.systemFont(ofSize: 14.5)
        let result = NSMutableAttributedString()

        for (idx, item) in items.enumerated() {
            let isLastItem = idx == items.count - 1
            let level = min(6, max(0, item.indent / 2))
            let indentPts = CGFloat(level) * 18 + 6

            let para = NSMutableParagraphStyle()
            para.firstLineHeadIndent = indentPts
            para.headIndent = indentPts + 18
            para.lineSpacing = 4
            para.paragraphSpacing = (isLastItem && addTrailingSpacing) ? 10 : 4

            let markerText: String
            let markerColor: NSColor
            if let checked = item.taskState {
                markerText = checked ? "☑ " : "☐ "
                markerColor = checked ? .controlAccentColor : .secondaryLabelColor
            } else if item.ordered {
                markerText = "\(item.number). "
                markerColor = .secondaryLabelColor
            } else {
                markerText = level % 2 == 0 ? "• " : "◦ "
                markerColor = .secondaryLabelColor
            }

            let line = NSMutableAttributedString(
                string: markerText,
                attributes: [
                    .font: NSFont.systemFont(ofSize: 14.5, weight: .medium),
                    .foregroundColor: markerColor
                ]
            )
            line.append(renderAttributedInlines(item.inlines, baseFont: baseFont, color: .labelColor))
            line.addAttribute(.paragraphStyle, value: para, range: NSRange(location: 0, length: line.length))

            result.append(line)
            if !isLastItem || addTrailingSpacing {
                result.append(NSAttributedString(string: "\n"))
            }
        }

        return result
    }

    func renderAttributedInlines(_ nodes: [InlineNode], baseFont: NSFont, color: NSColor) -> NSAttributedString {
        let result = NSMutableAttributedString()

        func appendNodes(_ items: [InlineNode], font: NSFont, textColor: NSColor, strike: Bool, linkURL: String?) {
            for node in items {
                switch node {
                case .text(let s):
                    var attrs: [NSAttributedString.Key: Any] = [
                        .font: font,
                        .foregroundColor: textColor
                    ]
                    if strike {
                        attrs[.strikethroughStyle] = NSUnderlineStyle.single.rawValue
                    }
                    if let linkURL, let url = URL(string: linkURL) {
                        attrs[.link] = url
                        attrs[.foregroundColor] = NSColor.linkColor
                    }
                    result.append(NSAttributedString(string: s, attributes: attrs))
                case .code(let s):
                    let monoFont = NSFont.monospacedSystemFont(ofSize: max(12, font.pointSize - 1.5), weight: .regular)
                    var attrs: [NSAttributedString.Key: Any] = [
                        .font: monoFont,
                        .foregroundColor: textColor,
                        .backgroundColor: Self.inlineCodeBackground
                    ]
                    if let linkURL, let url = URL(string: linkURL) {
                        attrs[.link] = url
                    }
                    result.append(NSAttributedString(string: "\u{00A0}\(s)\u{00A0}", attributes: attrs))
                case .strong(let inner):
                    let boldFont = NSFontManager.shared.convert(font, toHaveTrait: .boldFontMask)
                    appendNodes(inner, font: boldFont, textColor: textColor, strike: strike, linkURL: linkURL)
                case .emphasis(let inner):
                    let italicFont = NSFontManager.shared.convert(font, toHaveTrait: .italicFontMask)
                    appendNodes(inner, font: italicFont, textColor: textColor, strike: strike, linkURL: linkURL)
                case .strongEmphasis(let inner):
                    var boldItalic = NSFontManager.shared.convert(font, toHaveTrait: .boldFontMask)
                    boldItalic = NSFontManager.shared.convert(boldItalic, toHaveTrait: .italicFontMask)
                    appendNodes(inner, font: boldItalic, textColor: textColor, strike: strike, linkURL: linkURL)
                case .strikethrough(let inner):
                    appendNodes(inner, font: font, textColor: .secondaryLabelColor, strike: true, linkURL: linkURL)
                case .link(let label, let url):
                    appendNodes(label, font: font, textColor: .linkColor, strike: strike, linkURL: url)
                case .image(let alt, let url):
                    let display = alt.isEmpty ? url : "[\(alt)]"
                    var attrs: [NSAttributedString.Key: Any] = [
                        .font: font,
                        .foregroundColor: NSColor.linkColor
                    ]
                    if let parsed = URL(string: url) {
                        attrs[.link] = parsed
                    }
                    result.append(NSAttributedString(string: display, attributes: attrs))
                case .softBreak:
                    result.append(NSAttributedString(string: " ", attributes: [.font: font, .foregroundColor: textColor]))
                case .hardBreak:
                    result.append(NSAttributedString(string: "\n", attributes: [.font: font, .foregroundColor: textColor]))
                }
            }
        }

        appendNodes(nodes, font: baseFont, textColor: color, strike: false, linkURL: nil)
        return result
    }

}
