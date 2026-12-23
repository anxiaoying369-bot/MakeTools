import Foundation

extension MarkdownRenderer {
    // MARK: - Inline AST Parsing

    static func parseInlineNodes(_ text: String, depth: Int) -> [InlineNode] {
        guard depth < 8 else {
            return text.isEmpty ? [] : [.text(text)]
        }

        var nodes: [InlineNode] = []
        var plainBuffer = ""
        var i = text.startIndex

        func flushPlain() {
            if !plainBuffer.isEmpty {
                nodes.append(.text(plainBuffer))
                plainBuffer = ""
            }
        }

        while i < text.endIndex {
            let ch = text[i]

            if ch == "\\" {
                let next = text.index(after: i)
                if next < text.endIndex && isASCIIPunctuation(text[next]) {
                    plainBuffer.append(text[next])
                    i = text.index(after: next)
                    continue
                }
            }

            if ch == "`" {
                var tickCount = 0
                var scan = i
                while scan < text.endIndex && text[scan] == "`" {
                    tickCount += 1
                    scan = text.index(after: scan)
                }
                if let closeRange = findClosingBackticks(in: text, from: scan, count: tickCount) {
                    flushPlain()
                    var codeContent = String(text[scan..<closeRange.lowerBound])
                    if codeContent.count >= 2 && codeContent.hasPrefix(" ") && codeContent.hasSuffix(" ") && !codeContent.allSatisfy({ $0 == " " }) {
                        codeContent = String(codeContent.dropFirst().dropLast())
                    }
                    nodes.append(.code(codeContent))
                    i = closeRange.upperBound
                    continue
                } else {
                    plainBuffer.append(contentsOf: String(repeating: "`", count: tickCount))
                    i = scan
                    continue
                }
            }

            if ch == "<", let (url, endIdx) = parseAutolink(in: text, from: i) {
                flushPlain()
                let safeURL = sanitizeURL(url)
                if !safeURL.isEmpty {
                    nodes.append(.link(label: [.text(url)], url: safeURL))
                } else {
                    plainBuffer.append(contentsOf: text[i..<endIdx])
                }
                i = endIdx
                continue
            }

            if ch == "!",
               text.index(after: i) < text.endIndex,
               text[text.index(after: i)] == "[",
               let parsed = parseLink(in: text, fromBracket: text.index(after: i)) {
                flushPlain()
                let safeURL = sanitizeURL(parsed.url)
                if !safeURL.isEmpty {
                    nodes.append(.image(alt: parsed.label, url: safeURL))
                } else {
                    plainBuffer.append(contentsOf: parsed.label)
                }
                i = parsed.endIndex
                continue
            }

            if ch == "[", let parsed = parseLink(in: text, fromBracket: i) {
                flushPlain()
                let safeURL = sanitizeURL(parsed.url)
                let labelNodes = parseInlineNodes(parsed.label, depth: depth + 1)
                if !safeURL.isEmpty {
                    nodes.append(.link(label: labelNodes, url: safeURL))
                } else {
                    nodes.append(contentsOf: labelNodes)
                }
                i = parsed.endIndex
                continue
            }

            if (ch == "*" || ch == "_"),
               let (delim, content, endIdx) = parseEmphasis(in: text, from: i) {
                flushPlain()
                let inner = parseInlineNodes(content, depth: depth + 1)
                switch delim {
                case "***", "___":
                    nodes.append(.strongEmphasis(inner))
                case "**", "__":
                    nodes.append(.strong(inner))
                default:
                    nodes.append(.emphasis(inner))
                }
                i = endIdx
                continue
            }

            if ch == "~",
               text.index(after: i) < text.endIndex,
               text[text.index(after: i)] == "~",
               let close = text[text.index(i, offsetBy: 2)...].range(of: "~~") {
                let content = String(text[text.index(i, offsetBy: 2)..<close.lowerBound])
                if !content.isEmpty {
                    flushPlain()
                    nodes.append(.strikethrough(parseInlineNodes(content, depth: depth + 1)))
                    i = close.upperBound
                    continue
                }
            }

            plainBuffer.append(ch)
            i = text.index(after: i)
        }

        flushPlain()
        return nodes
    }

    static func findClosingBackticks(in text: String, from start: String.Index, count: Int) -> Range<String.Index>? {
        var idx = start
        while idx < text.endIndex {
            if text[idx] == "`" {
                var run = 0
                var end = idx
                while end < text.endIndex && text[end] == "`" {
                    run += 1
                    end = text.index(after: end)
                }
                if run == count {
                    return idx..<end
                }
                idx = end
            } else {
                idx = text.index(after: idx)
            }
        }
        return nil
    }

    static func parseAutolink(in text: String, from start: String.Index) -> (url: String, endIndex: String.Index)? {
        let afterOpen = text.index(after: start)
        guard let close = text[afterOpen...].firstIndex(of: ">") else {
            return nil
        }
        let candidate = String(text[afterOpen..<close])
        guard (candidate.hasPrefix("https://") || candidate.hasPrefix("http://")),
              !candidate.contains(where: { $0.isWhitespace }) else {
            return nil
        }
        return (candidate, text.index(after: close))
    }

    static func parseLink(in text: String, fromBracket openBracket: String.Index) -> (label: String, url: String, endIndex: String.Index)? {
        var idx = text.index(after: openBracket)
        var bracketDepth = 1
        var labelEnd: String.Index?

        while idx < text.endIndex {
            let ch = text[idx]
            if ch == "\\" {
                let next = text.index(after: idx)
                idx = next < text.endIndex ? text.index(after: next) : next
                continue
            }
            if ch == "[" {
                bracketDepth += 1
            } else if ch == "]" {
                bracketDepth -= 1
                if bracketDepth == 0 {
                    labelEnd = idx
                    break
                }
            }
            idx = text.index(after: idx)
        }

        guard let closeBracket = labelEnd else {
            return nil
        }
        let afterBracket = text.index(after: closeBracket)
        guard afterBracket < text.endIndex && text[afterBracket] == "(" else {
            return nil
        }

        var urlIdx = text.index(after: afterBracket)
        var parenDepth = 1
        var urlEnd: String.Index?

        while urlIdx < text.endIndex {
            let ch = text[urlIdx]
            if ch == "\\" {
                let next = text.index(after: urlIdx)
                urlIdx = next < text.endIndex ? text.index(after: next) : next
                continue
            }
            if ch == "(" {
                parenDepth += 1
            } else if ch == ")" {
                parenDepth -= 1
                if parenDepth == 0 {
                    urlEnd = urlIdx
                    break
                }
            }
            urlIdx = text.index(after: urlIdx)
        }

        guard let closeParen = urlEnd else {
            return nil
        }

        let label = String(text[text.index(after: openBracket)..<closeBracket])
        var rawURL = String(text[text.index(after: afterBracket)..<closeParen]).trimmingCharacters(in: .whitespaces)
        if rawURL.hasPrefix("<") && rawURL.hasSuffix(">") && rawURL.count >= 2 {
            rawURL = String(rawURL.dropFirst().dropLast())
        } else if let spaceIdx = rawURL.firstIndex(where: { $0 == " " || $0 == "\t" }) {
            rawURL = String(rawURL[..<spaceIdx])
        }

        return (label, rawURL, text.index(after: closeParen))
    }

    static func parseEmphasis(in text: String, from start: String.Index) -> (delim: String, content: String, endIndex: String.Index)? {
        let marker = text[start]
        var count = 0
        var idx = start
        while idx < text.endIndex && text[idx] == marker && count < 3 {
            count += 1
            idx = text.index(after: idx)
        }

        if marker == "_" && start > text.startIndex {
            let prev = text[text.index(before: start)]
            if prev.isLetter || prev.isNumber {
                return nil
            }
        }

        guard idx < text.endIndex && !text[idx].isWhitespace else {
            return nil
        }

        let delim = String(repeating: marker, count: count)
        var search = idx
        while search < text.endIndex {
            if let range = text[search...].range(of: delim) {
                let beforeClose = text[text.index(before: range.lowerBound)]
                if !beforeClose.isWhitespace {
                    if marker == "_" && range.upperBound < text.endIndex {
                        let afterClose = text[range.upperBound]
                        if afterClose.isLetter || afterClose.isNumber {
                            search = range.upperBound
                            continue
                        }
                    }
                    let content = String(text[idx..<range.lowerBound])
                    if !content.isEmpty {
                        return (delim, content, range.upperBound)
                    }
                }
                search = range.upperBound
            } else {
                break
            }
        }

        return nil
    }

    static func sanitizeURL(_ url: String) -> String {
        let trimmed = url.trimmingCharacters(in: .whitespacesAndNewlines)
        let lower = trimmed.lowercased()
        if lower.hasPrefix("javascript:") || lower.hasPrefix("vbscript:") || lower.hasPrefix("data:text/html") {
            return ""
        }
        return trimmed
    }

    static func isASCIIPunctuation(_ ch: Character) -> Bool {
        let punctuation = "!\"#$%&'()*+,-./:;<=>?@[\\]^_`{|}~"
        return punctuation.contains(ch)
    }

    static func dropLeadingSpaces(_ line: String, maxSpaces: Int) -> Substring {
        var count = 0
        var idx = line.startIndex
        while idx < line.endIndex && count < maxSpaces && line[idx] == " " {
            count += 1
            idx = line.index(after: idx)
        }
        return line[idx...]
    }
}
