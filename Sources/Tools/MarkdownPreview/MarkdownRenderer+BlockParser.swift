import Foundation

extension MarkdownRenderer {
    // MARK: - Block AST Parsing

    static func parseFrontmatterPairs(_ lines: [String]) -> (pairs: [(String, String)], consumedLines: Int)? {
        guard lines.count >= 3, lines[0].trimmingCharacters(in: .whitespaces) == "---" else {
            return nil
        }

        var closingIndex: Int?
        for idx in 1..<min(lines.count, 60) {
            let trimmed = lines[idx].trimmingCharacters(in: .whitespaces)
            if trimmed == "---" || trimmed == "..." {
                closingIndex = idx
                break
            }
        }

        guard let end = closingIndex, end > 1 else {
            return nil
        }

        var pairs: [(String, String)] = []
        for idx in 1..<end {
            let line = lines[idx]
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.isEmpty || trimmed.hasPrefix("#") {
                continue
            }
            if let colon = line.firstIndex(of: ":") {
                let key = line[..<colon].trimmingCharacters(in: .whitespaces)
                let val = line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)
                if !key.isEmpty {
                    pairs.append((key, val))
                }
            } else {
                return nil
            }
        }

        guard !pairs.isEmpty else {
            return nil
        }

        return (pairs, end + 1)
    }

    static func parseBlockLines(_ lines: [String], depth: Int) -> [MarkdownBlock] {
        guard depth < maxBlockRecursionDepth else {
            let joined = lines.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
            return joined.isEmpty ? [] : [.paragraph([.text(joined)])]
        }

        var blocks: [MarkdownBlock] = []
        var i = 0

        while i < lines.count {
            let line = lines[i]
            let trimmed = line.trimmingCharacters(in: .whitespaces)

            if trimmed.isEmpty {
                i += 1
                continue
            }

            if let fence = parseFenceStart(line) {
                var codeLines: [String] = []
                i += 1
                while i < lines.count {
                    if isFenceEnd(lines[i], marker: fence.marker, minLength: fence.length) {
                        i += 1
                        break
                    }
                    codeLines.append(lines[i])
                    i += 1
                }
                let code = codeLines.joined(separator: "\n")
                let tokens = tokenizeCode(code, language: fence.language)
                blocks.append(.codeBlock(language: fence.language, code: code, tokens: tokens))
                continue
            }

            if let heading = parseATXHeading(line) {
                blocks.append(.heading(level: heading.level, inlines: parseInlineNodes(heading.text, depth: 0)))
                i += 1
                continue
            }

            if isHorizontalRule(trimmed) {
                blocks.append(.horizontalRule)
                i += 1
                continue
            }

            if isBlockquoteLine(line) {
                var quoteLines: [String] = []
                while i < lines.count && isBlockquoteLine(lines[i]) {
                    quoteLines.append(stripBlockquotePrefix(lines[i]))
                    i += 1
                }
                blocks.append(parseBlockquoteOrCallout(quoteLines))
                continue
            }

            if i + 1 < lines.count,
               line.contains("|"),
               let alignments = parseTableSeparator(lines[i + 1]) {
                let headerCells = splitTableRow(line)
                if headerCells.count == alignments.count {
                    var bodyRows: [[String]] = []
                    i += 2
                    while i < lines.count {
                        let rowLine = lines[i]
                        let rowTrimmed = rowLine.trimmingCharacters(in: .whitespaces)
                        if rowTrimmed.isEmpty || !rowLine.contains("|") || parseFenceStart(rowLine) != nil || parseATXHeading(rowLine) != nil {
                            break
                        }
                        bodyRows.append(splitTableRow(rowLine))
                        i += 1
                    }
                    let parsedHeaders = headerCells.map { parseInlineNodes($0, depth: 0) }
                    let parsedRows = bodyRows.map { row in
                        (0..<headerCells.count).map { idx in
                            parseInlineNodes(idx < row.count ? row[idx] : "", depth: 0)
                        }
                    }
                    blocks.append(.table(headers: parsedHeaders, alignments: alignments, rows: parsedRows))
                    continue
                }
            }

            if parseListItemStart(line) != nil {
                var listItems: [NativeListItem] = []
                while i < lines.count {
                    let current = lines[i]
                    if current.trimmingCharacters(in: .whitespaces).isEmpty {
                        if i + 1 < lines.count, parseListItemStart(lines[i + 1]) != nil {
                            i += 1
                            continue
                        }
                        break
                    }
                    if let parsed = parseListItemStart(current) {
                        listItems.append(parsed)
                        i += 1
                    } else if !listItems.isEmpty,
                              parseFenceStart(current) == nil,
                              parseATXHeading(current) == nil,
                              !isHorizontalRule(current.trimmingCharacters(in: .whitespaces)),
                              !isBlockquoteLine(current) {
                        let trimmedCont = current.trimmingCharacters(in: .whitespaces)
                        let last = listItems[listItems.count - 1]
                        let combined = last.inlines + [.text(" ")] + parseInlineNodes(trimmedCont, depth: 0)
                        listItems[listItems.count - 1] = NativeListItem(
                            indent: last.indent,
                            ordered: last.ordered,
                            number: last.number,
                            taskState: last.taskState,
                            inlines: combined
                        )
                        i += 1
                    } else {
                        break
                    }
                }
                blocks.append(.list(listItems))
                continue
            }

            var paragraphLines: [String] = [line]
            i += 1
            while i < lines.count {
                let next = lines[i]
                let nextTrimmed = next.trimmingCharacters(in: .whitespaces)
                if nextTrimmed.isEmpty ||
                    parseFenceStart(next) != nil ||
                    parseATXHeading(next) != nil ||
                    isHorizontalRule(nextTrimmed) ||
                    isBlockquoteLine(next) ||
                    parseListItemStart(next) != nil {
                    break
                }
                if i + 1 < lines.count,
                   next.contains("|"),
                   parseTableSeparator(lines[i + 1]) != nil {
                    break
                }
                paragraphLines.append(next)
                i += 1
            }
            blocks.append(.paragraph(parseParagraphInlines(paragraphLines)))
        }

        return blocks
    }

    static func parseParagraphInlines(_ lines: [String]) -> [InlineNode] {
        var nodes: [InlineNode] = []
        for (idx, line) in lines.enumerated() {
            let trimmedLeading = line.drop(while: { $0 == " " || $0 == "\t" })
            let hasHardBreak = line.hasSuffix("  ") || (line.hasSuffix("\\") && idx < lines.count - 1)
            let cleaned: String
            if idx < lines.count - 1 && line.hasSuffix("\\") {
                cleaned = String(trimmedLeading.dropLast())
            } else {
                cleaned = String(trimmedLeading).replacingOccurrences(of: "\\s+$", with: "", options: .regularExpression)
            }
            nodes.append(contentsOf: parseInlineNodes(cleaned, depth: 0))
            if idx < lines.count - 1 {
                nodes.append(hasHardBreak ? .hardBreak : .softBreak)
            }
        }
        return nodes
    }

    static func parseBlockquoteOrCallout(_ quoteLines: [String]) -> MarkdownBlock {
        if let first = quoteLines.first?.trimmingCharacters(in: .whitespaces) {
            let callouts: [(tag: String, kind: CalloutKind)] = [
                ("[!NOTE]", .note),
                ("[!TIP]", .tip),
                ("[!IMPORTANT]", .important),
                ("[!WARNING]", .warning),
                ("[!CAUTION]", .caution)
            ]
            for callout in callouts where first.uppercased().hasPrefix(callout.tag) {
                var inner = quoteLines
                let remainder = String(first.dropFirst(callout.tag.count)).trimmingCharacters(in: .whitespaces)
                if remainder.isEmpty {
                    inner.removeFirst()
                } else {
                    inner[0] = remainder
                }
                return .callout(kind: callout.kind, title: callout.kind.displayTitle, lines: inner)
            }
        }
        return .blockquote(lines: quoteLines)
    }

}
