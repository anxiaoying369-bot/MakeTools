import Foundation

public enum MarkdownAlignment: String {
    case none = ""
    case left = "left"
    case center = "center"
    case right = "right"
}

public enum CalloutKind: String {
    case note
    case tip
    case important
    case warning
    case caution

    public var displayTitle: String {
        switch self {
        case .note: return L10n.text("markdown.alert.note", "Note")
        case .tip: return L10n.text("markdown.alert.tip", "Tip")
        case .important: return L10n.text("markdown.alert.important", "Important")
        case .warning: return L10n.text("markdown.alert.warning", "Warning")
        case .caution: return L10n.text("markdown.alert.caution", "Caution")
        }
    }

    public var cssClass: String {
        "callout-\(rawValue)"
    }
}

public enum CodeTokenKind {
    case plain
    case keyword
    case string
    case comment
    case number
    case type
}

public struct CodeToken {
    public let kind: CodeTokenKind
    public let text: String

    public init(kind: CodeTokenKind, text: String) {
        self.kind = kind
        self.text = text
    }
}

public indirect enum InlineNode {
    case text(String)
    case code(String)
    case strong([InlineNode])
    case emphasis([InlineNode])
    case strongEmphasis([InlineNode])
    case strikethrough([InlineNode])
    case link(label: [InlineNode], url: String)
    case image(alt: String, url: String)
    case softBreak
    case hardBreak
}

public struct NativeListItem {
    public let indent: Int
    public let ordered: Bool
    public let number: Int
    public let taskState: Bool?
    public let inlines: [InlineNode]

    public init(indent: Int, ordered: Bool, number: Int, taskState: Bool?, inlines: [InlineNode]) {
        self.indent = indent
        self.ordered = ordered
        self.number = number
        self.taskState = taskState
        self.inlines = inlines
    }
}

public enum MarkdownBlock {
    case frontmatter([(String, String)])
    case heading(level: Int, inlines: [InlineNode])
    case paragraph([InlineNode])
    case codeBlock(language: String, code: String, tokens: [CodeToken])
    case blockquote(lines: [String])
    case callout(kind: CalloutKind, title: String, lines: [String])
    case table(headers: [[InlineNode]], alignments: [MarkdownAlignment], rows: [[[InlineNode]]])
    case list([NativeListItem])
    case horizontalRule
}

/// Pure-Swift offline Markdown parser and renderer (supports HTML, native AppKit AST, and plain text).
public enum MarkdownRenderer {
    static let maxBlockRecursionDepth = 16

    // MARK: - Public API

    /// Renders a Markdown string into a complete, self-contained HTML5 document.
    public static func renderDocument(
        _ markdown: String,
        title: String = "Markdown Preview",
        interactive: Bool = true
    ) -> String {
        let body = renderBody(markdown, interactive: interactive)
        let safeTitle = escapeHTML(title)
        let previewClass = interactive ? "markdown-body is-interactive" : "markdown-body"
        let scriptBlock = interactive ? "\n\(interactiveScript)" : ""
        return """
        <!DOCTYPE html>
        <html lang="\(escapeHTML(L10n.locale.identifier.replacingOccurrences(of: "_", with: "-")))">
        <head>
            <meta charset="utf-8">
            <meta name="viewport" content="width=device-width, initial-scale=1">
            <title>\(safeTitle)</title>
            <style>
        \(ThemeCSS.stylesheet)
            </style>
        </head>
        <body>
            <article class="\(previewClass)">
        \(body)
            </article>\(scriptBlock)
        </body>
        </html>
        """
    }

    /// Renders a Markdown string into HTML fragment markup (without outer `<html>` wrapper).
    public static func renderBody(_ markdown: String, interactive: Bool = true) -> String {
        let blocks = parseBlocks(markdown)
        return renderBlocksHTML(blocks, depth: 0, interactive: interactive)
    }

    /// Parses a Markdown string into structured block AST nodes for native or HTML rendering.
    public static func parseBlocks(_ markdown: String) -> [MarkdownBlock] {
        let normalized = markdown
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
        var lines = normalized.components(separatedBy: "\n")
        var blocks: [MarkdownBlock] = []

        if let (pairs, consumed) = parseFrontmatterPairs(lines) {
            blocks.append(.frontmatter(pairs))
            lines.removeFirst(consumed)
        }

        blocks.append(contentsOf: parseBlockLines(lines, depth: 0))
        return blocks
    }

    /// Parses inline Markdown syntax into structured inline AST nodes.
    public static func parseInline(_ text: String) -> [InlineNode] {
        parseInlineNodes(text, depth: 0)
    }

    /// Tokenizes a code snippet for lightweight syntax highlighting.
    public static func tokenizeCode(_ code: String, language: String) -> [CodeToken] {
        let lowerLang = language.lowercased()
        let supported: Set<String> = [
            "swift", "python", "py", "js", "javascript", "ts", "typescript",
            "json", "bash", "sh", "zsh", "shell", "c", "cpp", "java", "go", "rust", "rs"
        ]
        guard supported.contains(lowerLang) else {
            return code.isEmpty ? [] : [CodeToken(kind: .plain, text: code)]
        }

        let keywords = keywordsForLanguage(lowerLang)
        let hashCommentLangs: Set<String> = ["python", "py", "bash", "sh", "zsh", "shell"]
        let slashCommentLangs: Set<String> = [
            "swift", "js", "javascript", "ts", "typescript", "c", "cpp", "java", "go", "rust", "rs"
        ]

        var tokens: [CodeToken] = []
        var plainBuffer = ""
        var i = code.startIndex

        func flushPlain() {
            if !plainBuffer.isEmpty {
                tokens.append(CodeToken(kind: .plain, text: plainBuffer))
                plainBuffer = ""
            }
        }

        while i < code.endIndex {
            let ch = code[i]

            if hashCommentLangs.contains(lowerLang) && ch == "#" {
                flushPlain()
                let end = code[i...].firstIndex(of: "\n") ?? code.endIndex
                tokens.append(CodeToken(kind: .comment, text: String(code[i..<end])))
                i = end
                continue
            }

            if slashCommentLangs.contains(lowerLang) && ch == "/" {
                let next = code.index(after: i)
                if next < code.endIndex && code[next] == "/" {
                    flushPlain()
                    let end = code[i...].firstIndex(of: "\n") ?? code.endIndex
                    tokens.append(CodeToken(kind: .comment, text: String(code[i..<end])))
                    i = end
                    continue
                }
                if next < code.endIndex && code[next] == "*" {
                    flushPlain()
                    let searchStart = code.index(after: next)
                    let end = code[searchStart...].range(of: "*/")?.upperBound ?? code.endIndex
                    tokens.append(CodeToken(kind: .comment, text: String(code[i..<end])))
                    i = end
                    continue
                }
            }

            if ch == "\"" || ch == "'" {
                flushPlain()
                let quote = ch
                var j = code.index(after: i)
                var escaped = false
                while j < code.endIndex {
                    let c = code[j]
                    j = code.index(after: j)
                    if escaped {
                        escaped = false
                    } else if c == "\\" {
                        escaped = true
                    } else if c == quote || c == "\n" {
                        break
                    }
                }
                tokens.append(CodeToken(kind: .string, text: String(code[i..<j])))
                i = j
                continue
            }

            if ch.isNumber {
                flushPlain()
                var j = code.index(after: i)
                while j < code.endIndex && (code[j].isNumber || code[j] == "." || code[j] == "_" || code[j] == "x" || code[j].isHexDigit) {
                    j = code.index(after: j)
                }
                tokens.append(CodeToken(kind: .number, text: String(code[i..<j])))
                i = j
                continue
            }

            if ch.isLetter || ch == "_" || ch == "@" {
                var j = code.index(after: i)
                while j < code.endIndex && (code[j].isLetter || code[j].isNumber || code[j] == "_") {
                    j = code.index(after: j)
                }
                let word = String(code[i..<j])
                if keywords.contains(word) {
                    flushPlain()
                    tokens.append(CodeToken(kind: .keyword, text: word))
                } else if let first = word.first, first.isUppercase, word.count > 1 {
                    flushPlain()
                    tokens.append(CodeToken(kind: .type, text: word))
                } else {
                    plainBuffer.append(contentsOf: word)
                }
                i = j
                continue
            }

            plainBuffer.append(ch)
            i = code.index(after: i)
        }

        flushPlain()
        return tokens
    }

    /// Extracts clean, readable plain text from Markdown (stripping markup syntax).
    public static func renderPlainText(_ markdown: String) -> String {
        let blocks = parseBlocks(markdown)
        return renderBlocksPlainText(blocks, depth: 0)
    }

    /// Reads a Markdown file as UTF-8, falling back to automatic encoding detection.
    public static func readMarkdownFile(at url: URL) throws -> String {
        if let utf8 = try? String(contentsOf: url, encoding: .utf8) {
            return utf8
        }
        var detectedEncoding: UInt = 0
        let nsString = try NSString(contentsOf: url, usedEncoding: &detectedEncoding)
        return nsString as String
    }

    /// Escapes HTML special characters to prevent markup injection.
    public static func escapeHTML(_ text: String) -> String {
        L10n.html(text)
    }

}
