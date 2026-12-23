import Foundation

extension MarkdownRenderer {
    // MARK: - HTML Rendering from AST

    static func renderBlocksHTML(_ blocks: [MarkdownBlock], depth: Int, interactive: Bool) -> String {
        var htmlBlocks: [String] = []
        for block in blocks {
            switch block {
            case .frontmatter(let pairs):
                var rows = ""
                for (key, val) in pairs {
                    rows += "<div class=\"frontmatter-key\">\(escapeHTML(key))</div>"
                    rows += "<div>\(escapeHTML(val))</div>"
                }
                htmlBlocks.append("""
                <div class="frontmatter">
                    <div class="frontmatter-title">\(escapeHTML(L10n.text("markdown.metadata", "Metadata")))</div>
                    <div class="frontmatter-grid">\(rows)</div>
                </div>
                """)
            case .heading(let level, let inlines):
                htmlBlocks.append("<h\(level)>\(renderInlinesHTML(inlines))</h\(level)>")
            case .paragraph(let inlines):
                htmlBlocks.append("<p>\(renderInlinesHTML(inlines))</p>")
            case .codeBlock(let language, _, let tokens):
                htmlBlocks.append(renderCodeBlockHTML(tokens: tokens, language: language, interactive: interactive))
            case .blockquote(let lines):
                let innerBlocks = parseBlockLines(lines, depth: depth + 1)
                let innerHTML = renderBlocksHTML(innerBlocks, depth: depth + 1, interactive: interactive)
                htmlBlocks.append("<blockquote>\n\(innerHTML)\n</blockquote>")
            case .callout(let kind, let title, let lines):
                let innerBlocks = parseBlockLines(lines, depth: depth + 1)
                let body = renderBlocksHTML(innerBlocks, depth: depth + 1, interactive: interactive)
                htmlBlocks.append("""
                <div class="callout \(kind.cssClass)">
                    <div class="callout-title">\(escapeHTML(title))</div>
                    \(body)
                </div>
                """)
            case .table(let headers, let alignments, let rows):
                htmlBlocks.append(renderTableHTML(headers: headers, alignments: alignments, rows: rows))
            case .list(let items):
                htmlBlocks.append(renderListTreeHTML(items))
            case .horizontalRule:
                htmlBlocks.append("<hr>")
            }
        }
        return htmlBlocks
            .filter { !$0.isEmpty }
            .joined(separator: "\n")
    }

    static func renderInlinesHTML(_ nodes: [InlineNode]) -> String {
        var out = ""
        for node in nodes {
            switch node {
            case .text(let s):
                out += escapeHTML(s)
            case .code(let s):
                out += "<code>\(escapeHTML(s))</code>"
            case .strong(let inner):
                out += "<strong>\(renderInlinesHTML(inner))</strong>"
            case .emphasis(let inner):
                out += "<em>\(renderInlinesHTML(inner))</em>"
            case .strongEmphasis(let inner):
                out += "<strong><em>\(renderInlinesHTML(inner))</em></strong>"
            case .strikethrough(let inner):
                out += "<del>\(renderInlinesHTML(inner))</del>"
            case .link(let label, let url):
                let labelHTML = renderInlinesHTML(label)
                let safeURL = sanitizeURL(url)
                if safeURL.isEmpty {
                    out += labelHTML
                } else {
                    out += "<a href=\"\(escapeHTML(safeURL))\">\(labelHTML)</a>"
                }
            case .image(let alt, let url):
                let safeURL = sanitizeURL(url)
                if safeURL.isEmpty {
                    out += escapeHTML(alt)
                } else {
                    out += "<img src=\"\(escapeHTML(safeURL))\" alt=\"\(escapeHTML(alt))\">"
                }
            case .softBreak:
                out += " "
            case .hardBreak:
                out += "<br>\n"
            }
        }
        return out
    }

    static func renderCodeBlockHTML(tokens: [CodeToken], language: String, interactive: Bool) -> String {
        var highlighted = ""
        for token in tokens {
            let escaped = escapeHTML(token.text)
            switch token.kind {
            case .plain: highlighted += escaped
            case .keyword: highlighted += "<span class=\"tok-kw\">\(escaped)</span>"
            case .string: highlighted += "<span class=\"tok-str\">\(escaped)</span>"
            case .comment: highlighted += "<span class=\"tok-cmt\">\(escaped)</span>"
            case .number: highlighted += "<span class=\"tok-num\">\(escaped)</span>"
            case .type: highlighted += "<span class=\"tok-type\">\(escaped)</span>"
            }
        }

        let headerHTML: String
        if interactive {
            let langLabel = language.isEmpty ? "code" : escapeHTML(language)
            headerHTML = "<div class=\"code-header\"><span class=\"code-lang\">\(langLabel)</span><button type=\"button\" class=\"copy-code-btn\" data-copy-code>\(escapeHTML(L10n.text("island.copy", "复制")))</button></div>"
        } else {
            headerHTML = language.isEmpty ? "" : "<span class=\"code-lang\">\(escapeHTML(language))</span>"
        }
        return "<div class=\"code-block\">\(headerHTML)<pre><code>\(highlighted)</code></pre></div>"
    }

    static func renderTableHTML(headers: [[InlineNode]], alignments: [MarkdownAlignment], rows: [[[InlineNode]]]) -> String {
        func styleAttr(_ align: MarkdownAlignment) -> String {
            align == .none ? "" : " style=\"text-align: \(align.rawValue);\""
        }

        var html = "<table>\n<thead>\n<tr>\n"
        for (idx, header) in headers.enumerated() {
            let align = idx < alignments.count ? alignments[idx] : .none
            html += "<th\(styleAttr(align))>\(renderInlinesHTML(header))</th>\n"
        }
        html += "</tr>\n</thead>\n"

        if !rows.isEmpty {
            html += "<tbody>\n"
            for row in rows {
                html += "<tr>\n"
                for idx in 0..<headers.count {
                    let cell = idx < row.count ? row[idx] : []
                    let align = idx < alignments.count ? alignments[idx] : .none
                    html += "<td\(styleAttr(align))>\(renderInlinesHTML(cell))</td>\n"
                }
                html += "</tr>\n"
            }
            html += "</tbody>\n"
        }

        html += "</table>"
        return html
    }

    static func renderListTreeHTML(_ items: [NativeListItem]) -> String {
        var index = 0

        func buildList(minIndent: Int) -> String {
            guard index < items.count else { return "" }
            let first = items[index]
            let isOrdered = first.ordered
            let tag = isOrdered ? "ol" : "ul"
            let startAttr = (isOrdered && first.number != 1) ? " start=\"\(first.number)\"" : ""
            var html = "<\(tag)\(startAttr)>\n"

            while index < items.count {
                let item = items[index]
                if item.indent < minIndent || item.indent > minIndent || item.ordered != isOrdered {
                    break
                }

                index += 1
                let inlineText = renderInlinesHTML(item.inlines)
                var liBody: String
                var liAttr = ""
                if let checked = item.taskState {
                    liAttr = " class=\"task-list-item\""
                    let checkedAttr = checked ? " checked" : ""
                    liBody = "<input type=\"checkbox\" disabled\(checkedAttr)> \(inlineText)"
                } else {
                    liBody = inlineText
                }

                if index < items.count && items[index].indent > item.indent {
                    liBody += "\n" + buildList(minIndent: items[index].indent)
                }

                html += "<li\(liAttr)>\(liBody)</li>\n"
            }

            html += "</\(tag)>"
            return html
        }

        var blocks: [String] = []
        while index < items.count {
            blocks.append(buildList(minIndent: items[index].indent))
        }
        return blocks.joined(separator: "\n")
    }

    // MARK: - Plain Text Extraction

    static func renderBlocksPlainText(_ blocks: [MarkdownBlock], depth: Int) -> String {
        guard depth < maxBlockRecursionDepth else { return "" }
        var sections: [String] = []

        for block in blocks {
            switch block {
            case .frontmatter(let pairs):
                let lines = pairs.map { "\($0.0): \($0.1)" }
                if !lines.isEmpty {
                    sections.append(lines.joined(separator: "\n"))
                }
            case .heading(_, let inlines), .paragraph(let inlines):
                sections.append(renderInlinesPlainText(inlines))
            case .codeBlock(_, let code, _):
                sections.append(code)
            case .blockquote(let lines):
                let inner = renderBlocksPlainText(parseBlockLines(lines, depth: depth + 1), depth: depth + 1)
                if !inner.isEmpty {
                    sections.append(inner)
                }
            case .callout(_, let title, let lines):
                let inner = renderBlocksPlainText(parseBlockLines(lines, depth: depth + 1), depth: depth + 1)
                sections.append(inner.isEmpty ? title : "\(title)\n\(inner)")
            case .table(let headers, _, let rows):
                var tableLines: [String] = []
                tableLines.append(headers.map { renderInlinesPlainText($0) }.joined(separator: "\t"))
                for row in rows {
                    tableLines.append(row.map { renderInlinesPlainText($0) }.joined(separator: "\t"))
                }
                sections.append(tableLines.joined(separator: "\n"))
            case .list(let items):
                let itemLines = items.map { item -> String in
                    let prefix: String
                    if let checked = item.taskState {
                        prefix = checked ? "[x] " : "[ ] "
                    } else if item.ordered {
                        prefix = "\(item.number). "
                    } else {
                        prefix = "• "
                    }
                    let indentStr = String(repeating: "  ", count: max(0, item.indent / 2))
                    return "\(indentStr)\(prefix)\(renderInlinesPlainText(item.inlines))"
                }
                sections.append(itemLines.joined(separator: "\n"))
            case .horizontalRule:
                sections.append("---")
            }
        }

        return sections.filter { !$0.isEmpty }.joined(separator: "\n\n")
    }

    public static func renderInlinesPlainText(_ nodes: [InlineNode]) -> String {
        var out = ""
        for node in nodes {
            switch node {
            case .text(let s), .code(let s):
                out += s
            case .strong(let inner), .emphasis(let inner), .strongEmphasis(let inner), .strikethrough(let inner):
                out += renderInlinesPlainText(inner)
            case .link(let label, _):
                out += renderInlinesPlainText(label)
            case .image(let alt, _):
                out += alt
            case .softBreak:
                out += " "
            case .hardBreak:
                out += "\n"
            }
        }
        return out
    }

    static var interactiveScript: String { """
        <script>
        (function () {
            function getSelectedText() {
                var sel = window.getSelection ? window.getSelection() : null;
                return sel ? (sel.toString() || '') : '';
            }

            function postBridge(payload) {
                if (window.webkit && window.webkit.messageHandlers && window.webkit.messageHandlers.clipboard) {
                    window.webkit.messageHandlers.clipboard.postMessage(payload);
                    return true;
                }
                return false;
            }

            function postCopy(text) {
                if (!text) return;
                if (!postBridge({ type: 'copy', text: text })) {
                    if (navigator.clipboard && navigator.clipboard.writeText) {
                        navigator.clipboard.writeText(text).catch(function () {});
                    }
                }
            }

            var selectionTimer = null;
            function syncSelection(immediate) {
                var emit = function () {
                    selectionTimer = null;
                    postBridge({ type: 'selection', text: getSelectedText() });
                };
                if (immediate) {
                    if (selectionTimer) {
                        clearTimeout(selectionTimer);
                        selectionTimer = null;
                    }
                    emit();
                    return;
                }
                if (selectionTimer) {
                    clearTimeout(selectionTimer);
                }
                selectionTimer = setTimeout(emit, 25);
            }

            window.__makeToolsSelectAll = function () {
                var target = document.querySelector('.markdown-body') || document.body;
                if (!target || !window.getSelection) return '';
                var range = document.createRange();
                range.selectNodeContents(target);
                var sel = window.getSelection();
                sel.removeAllRanges();
                sel.addRange(range);
                syncSelection(true);
                return sel.toString() || '';
            };

            document.addEventListener('click', function (event) {
                var btn = event.target.closest('[data-copy-code]');
                if (!btn) return;
                var block = btn.closest('.code-block');
                if (!block) return;
                var codeEl = block.querySelector('pre code');
                if (!codeEl) return;
                var text = codeEl.textContent || '';
                postCopy(text);
                if (btn._copyTimer) {
                    clearTimeout(btn._copyTimer);
                }
                btn.textContent = \(L10n.scriptString(L10n.text("common.copied", "已复制 ✓")));
                btn.classList.add('copied');
                btn._copyTimer = setTimeout(function () {
                    btn.textContent = \(L10n.scriptString(L10n.text("island.copy", "复制")));
                    btn.classList.remove('copied');
                    btn._copyTimer = null;
                }, 1500);
            });

            document.addEventListener('selectionchange', function () {
                syncSelection(false);
            });

            document.addEventListener('mouseup', function () {
                syncSelection(true);
            });

            document.addEventListener('keyup', function () {
                syncSelection(true);
            });

            document.addEventListener('keydown', function (event) {
                if (!event.metaKey || event.ctrlKey || event.altKey || event.shiftKey) return;
                var key = (event.key || '').toLowerCase();
                if (key === 'c' || event.code === 'KeyC') {
                    var text = getSelectedText();
                    if (text.length > 0) {
                        event.preventDefault();
                        postCopy(text);
                    }
                } else if (key === 'a' || event.code === 'KeyA') {
                    event.preventDefault();
                    window.__makeToolsSelectAll();
                }
            }, true);

            document.addEventListener('copy', function () {
                var text = getSelectedText();
                if (text.length > 0) {
                    postCopy(text);
                }
            });
        })();
        </script>
    """ }

}
