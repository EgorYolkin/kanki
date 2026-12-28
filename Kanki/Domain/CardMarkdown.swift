import Foundation
import Markdown

/// The exact source between the dollar delimiters of an inline formula.
enum CardMathAttribute: AttributedStringKey {
    typealias Value = String
    static let name = "kanki.cardMath"
}

/// Read-only presentation of one card field. Never used to rebuild the stored Markdown.
struct CardMarkdown {
    enum Block: Equatable {
        case paragraph(AttributedString)
        case heading(level: Int, text: AttributedString)
        case code(String)
        case displayMath(String)
        case list(start: UInt?, items: [[Block]])
    }

    let blocks: [Block]

    init(source: String) {
        let document = Document(parsing: source, options: .disableSmartOpts)
        if document.isEmpty, !source.isEmpty {
            // CommonMark can consume an entire field as invisible reference definitions.
            blocks = [.paragraph(AttributedString(source))]
        } else {
            let renderer = Renderer(source: source)
            if source.contains("$"), let math = CardMathSource(source: source, protected: renderer.mathExclusions(in: document)) {
                blocks = Renderer(source: math.markdown, math: math).blocks(in: Document(parsing: math.markdown, options: .disableSmartOpts))
            } else {
                blocks = renderer.blocks(in: document)
            }
        }
    }

    var preview: String {
        var result = ""
        for block in blocks { block.appendPreview(to: &result) }
        return result
    }
}

private extension CardMarkdown.Block {
    func appendPreview(to result: inout String) {
        switch self {
        case .paragraph(let text), .heading(_, let text):
            Self.appendWords(text.characters, to: &result)
        case .code(let literal), .displayMath(let literal):
            Self.appendWords(literal, to: &result)
        case .list(_, let items):
            for item in items {
                for block in item { block.appendPreview(to: &result) }
            }
        }
    }

    static func appendWords(_ characters: some Sequence<Character>, to result: inout String) {
        var needsSpace = !result.isEmpty
        for character in characters {
            if character.isWhitespace {
                needsSpace = !result.isEmpty
            } else {
                if needsSpace { result.append(" ") }
                result.append(character)
                needsSpace = false
            }
        }
    }
}

private final class Renderer {
    private let source: String
    private let math: CardMathSource?
    // cmark addresses original text by line and UTF-8 byte column.
    private lazy var lines = source.split(omittingEmptySubsequences: false) {
        $0 == "\n" || $0 == "\r" || $0 == "\r\n"
    }

    init(source: String, math: CardMathSource? = nil) {
        self.source = source
        self.math = math
    }

    func mathExclusions(in node: Markup) -> [Range<String.Index>] {
        var ranges: [Range<String.Index>] = []
        appendMathExclusions(in: node, to: &ranges)
        return ranges.sorted { $0.lowerBound < $1.lowerBound }
    }

    private func appendMathExclusions(in node: Markup, to ranges: inout [Range<String.Index>]) {
        if excludesMath(node) {
            if let range = sourceRange(of: node) { ranges.append(range) }
            return
        }
        if node is Link || node is Image, let range = sourceRange(of: node) {
            // An autolink or empty label has no separately renderable text.
            guard source.utf8[range.lowerBound] != 60, !node.isEmpty,
                  let last = node.child(at: node.childCount - 1), let end = sourceRange(of: last)?.upperBound else {
                ranges.append(range)
                return
            }
            if end < range.upperBound { ranges.append(end..<range.upperBound) }
        }
        for child in node.children { appendMathExclusions(in: child, to: &ranges) }
    }

    private func excludesMath(_ node: Markup) -> Bool {
        switch node {
        case is CodeBlock, is InlineCode, is HTMLBlock, is InlineHTML, is BlockQuote, is Table:
            return true
        case let list as any ListItemContainer:
            return list.listItems.contains { $0.checkbox != nil }
        default:
            return false
        }
    }

    func blocks(in node: Markup) -> [CardMarkdown.Block] {
        node.children.map(block)
    }

    private func block(_ node: Markup) -> CardMarkdown.Block {
        switch node {
        case let heading as Heading:
            return .heading(level: heading.level, text: inlineContent(of: heading))
        case is Paragraph:
            return .paragraph(inlineContent(of: node))
        case let code as CodeBlock:
            return .code(math?.restoreLiteral(code.code) ?? code.code)
        case let html as HTMLBlock:
            if let literal = math?.displayLiteral(in: html.rawHTML) { return .displayMath(literal) }
            return .paragraph(AttributedString(literalSource(of: html)))
        case let list as OrderedList:
            return listBlock(list, start: list.startIndex)
        case let list as UnorderedList:
            return listBlock(list, start: nil)
        default:
            return .paragraph(AttributedString(literalSource(of: node)))
        }
    }

    private func listBlock(_ list: any ListItemContainer, start: UInt?) -> CardMarkdown.Block {
        // A task list isn't an interactive checklist here; retain its literal markers.
        if list.listItems.contains(where: { $0.checkbox != nil }) {
            return .paragraph(AttributedString(literalSource(of: list)))
        }
        return .list(start: start, items: list.listItems.map { blocks(in: $0) })
    }

    private func inlineContent(of node: Markup) -> AttributedString {
        var text = AttributedString()
        appendChildren(of: node, attributes: AttributeContainer(), to: &text)
        return text
    }

    private func appendChildren(of node: Markup, attributes: AttributeContainer, to result: inout AttributedString) {
        for child in node.children {
            append(child, attributes: attributes, to: &result)
        }
    }

    private func append(_ node: Markup, attributes: AttributeContainer, to result: inout AttributedString) {
        var attributes = attributes
        switch node {
        case is Strong:
            attributes.inlinePresentationIntent = (attributes.inlinePresentationIntent ?? []).union(.stronglyEmphasized)
        case is Emphasis:
            attributes.inlinePresentationIntent = (attributes.inlinePresentationIntent ?? []).union(.emphasized)
        case let link as Link:
            let destination = link.destination.map { math?.restoreLiteral($0) ?? $0 }
            attributes.link = Self.webURL(destination)
            if link.isEmpty {
                result.append(AttributedString(destination ?? literalSource(of: node), attributes: attributes))
                return
            }
        case is Image where !node.isEmpty:
            // Visit only the caption's inline children, never the remote resource.
            break
        default:
            appendLeaf(node, attributes: attributes, to: &result)
            return
        }
        appendChildren(of: node, attributes: attributes, to: &result)
    }

    private func appendLeaf(_ node: Markup, attributes: AttributeContainer, to result: inout AttributedString) {
        var attributes = attributes
        let value: String
        switch node {
        case let text as Markdown.Text:
            if let math {
                math.appendText(text.string, attributes: attributes, to: &result)
                return
            }
            value = text.string
        case let code as InlineCode:
            attributes.inlinePresentationIntent = (attributes.inlinePresentationIntent ?? []).union(.code)
            value = math?.restoreLiteral(code.code) ?? code.code
        case is LineBreak, is SoftBreak:
            value = "\n"
        case let html as InlineHTML:
            value = math?.restoreLiteral(html.rawHTML) ?? html.rawHTML
        default:
            value = literalSource(of: node)
        }
        result.append(AttributedString(value, attributes: attributes))
    }

    private static func webURL(_ destination: String?) -> URL? {
        guard let destination, let url = URL(string: destination, encodingInvalidCharacters: false),
              let scheme = url.scheme?.lowercased(), scheme == "https" || scheme == "http",
              let host = url.host, !host.isEmpty else { return nil }
        return url
    }

    private func literalSource(of node: Markup) -> String {
        let literal = sourceRange(of: node).flatMap { String(bytes: source.utf8[$0], encoding: .utf8) } ?? node.format()
        return math?.restoreLiteral(literal) ?? literal
    }

    private func sourceRange(of node: Markup) -> Range<String.Index>? {
        guard let range = node.range,
              let lower = index(at: range.lowerBound), let upper = index(at: range.upperBound), lower < upper else { return nil }
        return lower..<upper
    }

    private func index(at location: SourceLocation) -> String.Index? {
        guard lines.indices.contains(location.line - 1), location.column > 0 else { return nil }
        let line = lines[location.line - 1].utf8
        return line.index(line.startIndex, offsetBy: location.column - 1, limitedBy: line.endIndex)
    }
}
