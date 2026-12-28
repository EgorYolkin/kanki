import Foundation

/// Shields matched TeX from CommonMark without changing Markdown outside its delimiters.
struct CardMathSource {
    struct Match {
        let range: Range<String.Index>
        let display: Bool
    }

    let markdown: String
    private let prefix: String
    private static let suffix = "\u{E001}$"
    private var formulas: [(literal: String, display: Bool)] = []

    init?(source: String, protected: [Range<String.Index>]) {
        var scanner = MathScanner(protected: protected)
        let matches = scanner.matches(in: source)
        guard !matches.isEmpty else { return nil }

        // Reserve a token namespace not used by the source itself.
        let base = "$\u{E000}kanki"
        var namespaces: Set<Int> = []
        var remaining = source[...]
        while let marker = remaining.range(of: base) {
            remaining = remaining[marker.upperBound...]
            let digits = remaining.prefix { $0.isASCII && $0.isNumber }
            if let namespace = Int(digits) { namespaces.insert(namespace) }
        }
        var namespace = 0
        while namespaces.contains(namespace) { namespace += 1 }
        prefix = "\(base)\(namespace):"

        var markdown = ""
        var start = source.startIndex
        for match in matches {
            markdown += source[start..<match.range.lowerBound]
            let token = "\(prefix)\(formulas.count)\(Self.suffix)"
            formulas.append((String(source[match.range]), match.display))
            markdown += match.display ? "<!--\(token)-->" : token
            start = match.range.upperBound
        }
        markdown += source[start...]
        self.markdown = markdown
    }

    func displayLiteral(in html: String) -> String? {
        let trimmed = html.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.hasPrefix("<!--"), trimmed.hasSuffix("-->"),
              let formula = formula(for: trimmed.dropFirst(4).dropLast(3)), formula.display else { return nil }
        return formula.literal
    }

    func appendText(_ text: String, attributes: AttributeContainer, to result: inout AttributedString) {
        visit(text) { plain, formula, display in
            if !plain.isEmpty { result.append(AttributedString(String(plain), attributes: attributes)) }
            if let formula {
                var mathAttributes = attributes
                if !display { mathAttributes[CardMathAttribute.self] = String(formula.dropFirst().dropLast()) }
                result.append(AttributedString(formula, attributes: mathAttributes))
            }
        }
    }

    func restoreLiteral(_ text: String) -> String {
        guard text.contains(prefix) else { return text }

        var result = ""
        visit(text) { plain, formula, _ in
            result += plain
            if let formula { result += formula }
        }
        return result
    }

    private func formula(for token: Substring) -> (literal: String, display: Bool)? {
        guard token.hasPrefix(prefix), token.hasSuffix(Self.suffix),
              let index = Int(token.dropFirst(prefix.count).dropLast(Self.suffix.count)),
              formulas.indices.contains(index) else { return nil }
        return formulas[index]
    }

    private func visit(_ text: String, append: (Substring, String?, Bool) -> Void) {
        var head = text.startIndex
        var cursor = head
        while let start = text[cursor...].range(of: prefix) {
            let digits = text[start.upperBound...].prefix { $0.isASCII && $0.isNumber }
            let end = text[digits.endIndex...].prefix(Self.suffix.count).endIndex
            cursor = start.upperBound
            guard let formula = formula(for: text[start.lowerBound..<end]) else { continue }
            if formula.display {
                guard let commentStart = text.index(start.lowerBound, offsetBy: -4, limitedBy: head),
                      text[commentStart..<start.lowerBound] == "<!--", text[end...].hasPrefix("-->") else { continue }
                append(text[head..<commentStart], formula.literal, true)
                head = text.index(end, offsetBy: 3)
            } else {
                append(text[head..<start.lowerBound], formula.literal, false)
                head = end
            }
            cursor = head
        }
        append(text[head...], nil, false)
    }
}

private struct MathScanner {
    let protected: [Range<String.Index>]
    private var exclusion = 0

    init(protected: [Range<String.Index>]) {
        self.protected = protected
    }

    mutating func matches(in source: String) -> [CardMathSource.Match] {
        let lines = source.split(omittingEmptySubsequences: false) { $0 == "\n" || $0 == "\r" || $0 == "\r\n" }
        let displays = displayMatches(in: lines)
        exclusion = 0
        var matches: [CardMathSource.Match] = []
        var display = 0
        for line in lines {
            if display < displays.count {
                let match = displays[display]
                if line.endIndex >= match.range.lowerBound {
                    if line.startIndex <= match.range.lowerBound { matches.append(match) }
                    if line.endIndex >= match.range.upperBound { display += 1 }
                    continue
                }
            }
            appendInlineMatches(in: line, to: &matches)
        }
        return matches
    }

    private mutating func displayMatches(in lines: [Substring]) -> [CardMathSource.Match] {
        var matches: [CardMathSource.Match] = []
        var opening: String.Index?
        for line in lines {
            let start = line.drop { $0 == " " }.startIndex
            if line[start...].hasPrefix("```") || line[start...].hasPrefix("~~~"), isProtected(start) {
                opening = nil
            }
            let canOpen = line.distance(from: line.startIndex, to: start) <= 3
                && line[start...].hasPrefix("$$") && !line[start...].hasPrefix("$$$") && !isProtected(start)
            var end = line.endIndex
            while end > start, line[line.index(before: end)].isWhitespace { line.formIndex(before: &end) }
            let text = line[start..<end]
            if let previous = opening, let close = closingDisplayDelimiter(in: text) {
                let body = line.base[line.base.index(previous, offsetBy: 2)..<close]
                if body.contains(where: { !$0.isWhitespace }) {
                    matches.append(.init(range: previous..<end, display: true))
                }
                opening = nil
            } else if canOpen, let close = closingDisplayDelimiter(in: text.dropFirst(2)) {
                if text[text.index(start, offsetBy: 2)..<close].contains(where: { !$0.isWhitespace }) {
                    matches.append(.init(range: start..<end, display: true))
                }
                opening = nil
            } else if canOpen, !containsUnescapedDoubleDollar(text.dropFirst(2)) {
                opening = start
            }
        }
        return matches
    }

    private mutating func closingDisplayDelimiter(in text: Substring) -> String.Index? {
        guard text.hasSuffix("$$") else { return nil }
        let close = text.index(text.endIndex, offsetBy: -2)
        let body = text[..<close]
        guard !body.hasSuffix("$"), !containsUnescapedDoubleDollar(body), !isProtected(close) else { return nil }
        let backslashes = body.reversed().prefix { $0 == "\\" }.count
        return backslashes.isMultiple(of: 2) ? close : nil
    }

    private func containsUnescapedDoubleDollar(_ text: Substring) -> Bool {
        var escaped = false
        var dollar = false
        for character in text {
            let unescapedDollar = character == "$" && !escaped
            if dollar && unescapedDollar { return true }
            dollar = unescapedDollar
            escaped = character == "\\" && !escaped
        }
        return false
    }

    private mutating func appendInlineMatches(in line: Substring, to matches: inout [CardMathSource.Match]) {
        var opening: String.Index?
        var cursor = line.startIndex
        var escaped = false
        while cursor < line.endIndex {
            let start = cursor
            let character = line[cursor]
            line.formIndex(after: &cursor)
            let protected = isProtected(start)
            if protected { opening = nil }
            if character == "$", !escaped {
                while cursor < line.endIndex, line[cursor] == "$" { line.formIndex(after: &cursor) }
                if cursor == line.index(after: start), !protected {
                    let next = cursor < line.endIndex ? line[cursor] : nil
                    let previous = start > line.startIndex ? line[line.index(before: start)] : nil
                    if let opener = opening, previous?.isWhitespace == false, next?.isNumber != true {
                        matches.append(.init(range: opener..<cursor, display: false))
                        opening = nil
                    } else {
                        opening = next?.isWhitespace == false ? start : nil
                    }
                } else {
                    opening = nil
                }
            }
            escaped = character == "\\" && !escaped
        }
    }

    private mutating func isProtected(_ index: String.Index) -> Bool {
        while exclusion < protected.count, protected[exclusion].upperBound <= index { exclusion += 1 }
        return exclusion < protected.count && protected[exclusion].contains(index)
    }
}
