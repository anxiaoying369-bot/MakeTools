import Foundation

extension MarkdownRenderer {
    // MARK: - Block Line Helpers

    static func parseFenceStart(_ line: String) -> (marker: Character, length: Int, language: String)? {
        let stripped = dropLeadingSpaces(line, maxSpaces: 3)
        guard let first = stripped.first, first == "`" || first == "~" else {
            return nil
        }
        var count = 0
        var idx = stripped.startIndex
        while idx < stripped.endIndex && stripped[idx] == first {
            count += 1
            idx = stripped.index(after: idx)
        }
        guard count >= 3 else {
            return nil
        }
        let rest = String(stripped[idx...]).trimmingCharacters(in: .whitespaces)
        if first == "`" && rest.contains("`") {
            return nil
        }
        let language = rest.split(whereSeparator: { $0 == " " || $0 == "\t" }).first.map(String.init) ?? ""
        return (first, count, language)
    }

    static func isFenceEnd(_ line: String, marker: Character, minLength: Int) -> Bool {
        let stripped = dropLeadingSpaces(line, maxSpaces: 3)
        var count = 0
        var idx = stripped.startIndex
        while idx < stripped.endIndex && stripped[idx] == marker {
            count += 1
            idx = stripped.index(after: idx)
        }
        guard count >= minLength else {
            return false
        }
        return stripped[idx...].trimmingCharacters(in: .whitespaces).isEmpty
    }

    static func parseATXHeading(_ line: String) -> (level: Int, text: String)? {
        let stripped = dropLeadingSpaces(line, maxSpaces: 3)
        var level = 0
        var idx = stripped.startIndex
        while idx < stripped.endIndex && stripped[idx] == "#" {
            level += 1
            idx = stripped.index(after: idx)
        }
        guard (1...6).contains(level) else {
            return nil
        }
        if idx < stripped.endIndex && stripped[idx] != " " && stripped[idx] != "\t" {
            return nil
        }
        var content = String(stripped[idx...]).trimmingCharacters(in: .whitespaces)
        var hashStart = content.endIndex
        while hashStart > content.startIndex {
            let prev = content.index(before: hashStart)
            if content[prev] == "#" {
                hashStart = prev
            } else {
                break
            }
        }
        if hashStart < content.endIndex {
            if hashStart == content.startIndex ||
                content[content.index(before: hashStart)] == " " ||
                content[content.index(before: hashStart)] == "\t" {
                content = String(content[..<hashStart]).trimmingCharacters(in: .whitespaces)
            }
        }
        return (level, content)
    }

    static func isHorizontalRule(_ trimmed: String) -> Bool {
        let compact = trimmed.filter { $0 != " " && $0 != "\t" }
        guard compact.count >= 3, let first = compact.first else {
            return false
        }
        guard first == "-" || first == "*" || first == "_" else {
            return false
        }
        return compact.allSatisfy { $0 == first }
    }

    static func isBlockquoteLine(_ line: String) -> Bool {
        let stripped = dropLeadingSpaces(line, maxSpaces: 3)
        return stripped.first == ">"
    }

    static func stripBlockquotePrefix(_ line: String) -> String {
        let stripped = dropLeadingSpaces(line, maxSpaces: 3)
        guard stripped.first == ">" else {
            return line
        }
        let after = stripped.dropFirst()
        if after.first == " " {
            return String(after.dropFirst())
        }
        return String(after)
    }

    static func splitTableRow(_ line: String) -> [String] {
        var trimmed = line.trimmingCharacters(in: .whitespaces)
        if trimmed.hasPrefix("|") {
            trimmed.removeFirst()
        }
        if trimmed.hasSuffix("|") && !trimmed.hasSuffix("\\|") {
            trimmed.removeLast()
        }

        var cells: [String] = []
        var current = ""
        var escaped = false
        for ch in trimmed {
            if escaped {
                current.append(ch == "|" ? "|" : "\\\(ch)")
                escaped = false
            } else if ch == "\\" {
                escaped = true
            } else if ch == "|" {
                cells.append(current.trimmingCharacters(in: .whitespaces))
                current = ""
            } else {
                current.append(ch)
            }
        }
        if escaped {
            current.append("\\")
        }
        cells.append(current.trimmingCharacters(in: .whitespaces))
        return cells
    }

    static func parseTableSeparator(_ line: String) -> [MarkdownAlignment]? {
        guard line.contains("|") else {
            return nil
        }
        let cells = splitTableRow(line)
        guard !cells.isEmpty else {
            return nil
        }
        var alignments: [MarkdownAlignment] = []
        for cell in cells {
            guard !cell.isEmpty else {
                return nil
            }
            let startsColon = cell.hasPrefix(":")
            let endsColon = cell.hasSuffix(":")
            var core = cell
            if startsColon { core.removeFirst() }
            if endsColon && !core.isEmpty { core.removeLast() }
            guard core.count >= 1, core.allSatisfy({ $0 == "-" }) else {
                return nil
            }
            if startsColon && endsColon {
                alignments.append(.center)
            } else if startsColon {
                alignments.append(.left)
            } else if endsColon {
                alignments.append(.right)
            } else {
                alignments.append(.none)
            }
        }
        return alignments
    }

    static func parseListItemStart(_ line: String) -> NativeListItem? {
        var indent = 0
        var idx = line.startIndex
        while idx < line.endIndex {
            let ch = line[idx]
            if ch == " " {
                indent += 1
            } else if ch == "\t" {
                indent += 4
            } else {
                break
            }
            idx = line.index(after: idx)
        }

        let rest = line[idx...]
        guard let first = rest.first else {
            return nil
        }

        var ordered = false
        var startNum = 1
        var afterMarker: Substring

        if first == "-" || first == "*" || first == "+" {
            let nextIdx = rest.index(after: rest.startIndex)
            guard nextIdx < rest.endIndex, rest[nextIdx] == " " || rest[nextIdx] == "\t" else {
                return nil
            }
            afterMarker = rest[rest.index(after: nextIdx)...]
        } else if first.isNumber {
            var numEnd = rest.startIndex
            while numEnd < rest.endIndex && rest[numEnd].isNumber {
                numEnd = rest.index(after: numEnd)
            }
            guard numEnd < rest.endIndex, rest[numEnd] == "." || rest[numEnd] == ")" else {
                return nil
            }
            let afterDelim = rest.index(after: numEnd)
            guard afterDelim < rest.endIndex, rest[afterDelim] == " " || rest[afterDelim] == "\t" else {
                return nil
            }
            ordered = true
            startNum = Int(rest[..<numEnd]) ?? 1
            afterMarker = rest[rest.index(after: afterDelim)...]
        } else {
            return nil
        }

        var content = String(afterMarker).trimmingCharacters(in: .whitespaces)
        var taskState: Bool?
        if content.hasPrefix("[ ] ") || content == "[ ]" {
            taskState = false
            content = String(content.dropFirst(content.count >= 4 ? 4 : 3)).trimmingCharacters(in: .whitespaces)
        } else if content.hasPrefix("[x] ") || content.hasPrefix("[X] ") || content == "[x]" || content == "[X]" {
            taskState = true
            content = String(content.dropFirst(content.count >= 4 ? 4 : 3)).trimmingCharacters(in: .whitespaces)
        }

        return NativeListItem(
            indent: indent,
            ordered: ordered,
            number: startNum,
            taskState: taskState,
            inlines: parseInlineNodes(content, depth: 0)
        )
    }

    static func keywordsForLanguage(_ language: String) -> Set<String> {
        switch language {
        case "swift":
            return ["import", "struct", "class", "enum", "protocol", "extension", "func", "let", "var",
                    "if", "else", "guard", "switch", "case", "default", "for", "while", "in", "return",
                    "throw", "throws", "try", "catch", "async", "await", "public", "private", "internal",
                    "final", "static", "true", "false", "nil", "self", "Self", "override", "@objc", "@MainActor"]
        case "python", "py":
            return ["import", "from", "as", "def", "class", "if", "elif", "else", "for", "while",
                    "in", "return", "yield", "try", "except", "finally", "with", "async", "await",
                    "True", "False", "None", "and", "or", "not", "pass", "break", "continue", "lambda"]
        case "js", "javascript", "ts", "typescript":
            return ["import", "export", "from", "default", "const", "let", "var", "function", "class",
                    "interface", "type", "if", "else", "for", "while", "switch", "case", "return",
                    "try", "catch", "finally", "async", "await", "new", "true", "false", "null", "undefined"]
        case "bash", "sh", "zsh", "shell":
            return ["if", "then", "else", "elif", "fi", "for", "in", "do", "done", "while",
                    "case", "esac", "function", "export", "local", "return", "exit", "echo", "set"]
        case "json":
            return ["true", "false", "null"]
        default:
            return ["if", "else", "for", "while", "switch", "case", "return", "struct", "enum",
                    "func", "fn", "pub", "package", "import", "const", "var", "let", "true", "false", "nil", "null"]
        }
    }

}
