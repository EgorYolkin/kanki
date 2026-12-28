import SwiftMath
import SwiftUI

struct CardMarkdownView: View {
    let source: String

    var body: some View {
        ParsedCardText(source: source, isPreview: false).equatable()
    }
}

struct CardQuestionPreview: View {
    let source: String

    var body: some View {
        ParsedCardText(source: source, isPreview: true).equatable()
    }
}

/// The parser runs inside this boundary, not when a parent reconstructs a row
/// to update its due date, selection, or rating controls.
private struct ParsedCardText: View, Equatable {
    let source: String
    let isPreview: Bool

    var body: some View {
        let document = CardMarkdown(source: source)
        if isPreview {
            Text(verbatim: document.preview)
                .lineLimit(1)
        } else {
            MarkdownBlocks(blocks: document.blocks)
        }
    }
}

private struct MarkdownBlocks: View {
    let blocks: [CardMarkdown.Block]
    @ScaledMetric(relativeTo: .body) private var mathSize: CGFloat = 18

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(blocks.indices, id: \.self) { index in
                blockView(blocks[index])
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private func blockView(_ block: CardMarkdown.Block) -> some View {
        switch block {
        case .paragraph(let content):
            inlineText(content)
        case .displayMath(let source):
            let latex = source.dropFirst(2).dropLast(2).trimmingCharacters(in: .whitespacesAndNewlines)
            if let formula = equation(latex, display: true) {
                ScrollView(.horizontal) {
                    formula.fixedSize()
                }
                .defaultScrollAnchor(.center)
            } else {
                Text(verbatim: source)
            }
        case let .heading(level, text):
            inlineText(text)
                .font(headingFont(level))
                .accessibilityAddTraits(.isHeader)
        case .code(let code):
            ScrollView(.horizontal) {
                Text(verbatim: code)
                    .font(.system(.body, design: .monospaced))
                    .fixedSize(horizontal: true, vertical: false)
                    .padding(8)
            }
            .background(.quaternary, in: RoundedRectangle(cornerRadius: 6))
        case let .list(start, items):
            VStack(alignment: .leading, spacing: 5) {
                ForEach(items.indices, id: \.self) { index in
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(verbatim: start.map { "\($0 + UInt(index))." } ?? "•")
                        MarkdownBlocks(blocks: items[index])
                    }
                }
            }
        }
    }

    private func inlineText(_ content: AttributedString) -> Text {
        var start = content.startIndex
        var parts = LocalizedStringKey.StringInterpolation(literalCapacity: 0, interpolationCount: 3)
        for run in content.runs {
            guard let latex = run[CardMathAttribute.self], let formula = equation(latex, display: false) else { continue }
            if start < run.range.lowerBound {
                parts.appendInterpolation(Text(AttributedString(content[start..<run.range.lowerBound])))
            }
            parts.appendInterpolation(formula)
            start = run.range.upperBound
        }
        guard start != content.startIndex else { return Text(content) }
        if start < content.endIndex {
            parts.appendInterpolation(Text(AttributedString(content[start...])))
        }
        return Text(LocalizedStringKey(stringInterpolation: parts))
    }

    private func equation(_ latex: String, display: Bool) -> Text? {
        var math = MathImage(latex: latex, fontSize: mathSize, textColor: .black, labelMode: display ? .display : .text)
        // Leave room for glyph overhang and zero-height spacing commands.
        math.contentInsets = .init(top: 1, left: 1, bottom: 1, right: 1)
        guard case let (nil, bitmap?, metrics?) = math.asImage() else { return nil }
        // SwiftMath returns the native bitmap type on each platform.
        #if os(macOS)
        let image = Image(nsImage: bitmap)
        #else
        let image = Image(uiImage: bitmap)
        #endif
        return Text(image.renderingMode(.template))
            .baselineOffset(display ? 0 : -metrics.descent - 1)
            .accessibilityLabel(Text(verbatim: latex))
    }

    private func headingFont(_ level: Int) -> Font {
        switch level {
        case 1: .title
        case 2: .title2
        case 3: .title3
        default: .headline
        }
    }
}
