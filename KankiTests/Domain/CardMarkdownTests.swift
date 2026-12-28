import Foundation
import XCTest
@testable import Kanki

final class CardMarkdownTests: XCTestCase {
    func testHeadingsParagraphsAndNestedEmphasis() throws {
        let markdown = CardMarkdown(source: "## Заголовок\n\nТекст с ***выделением***.\n\nКонец.")
        XCTAssertEqual(markdown.blocks.count, 3)
        XCTAssertEqual(markdown.blocks.first, .heading(level: 2, text: AttributedString("Заголовок")))
        let text = try paragraph(in: markdown, at: 1)
        XCTAssertEqual(String(text.characters), "Текст с выделением.")
        let word = try XCTUnwrap(text.range(of: "выделением"))
        XCTAssertEqual(text[word].inlinePresentationIntent, [.stronglyEmphasized, .emphasized])
        XCTAssertEqual(markdown.blocks.last, .paragraph(AttributedString("Конец.")))
        XCTAssertEqual(markdown.preview, "Заголовок Текст с выделением. Конец.")
    }

    func testLineBreaksAndLiteralEscapes() throws {
        let markdown = CardMarkdown(source: "один\r\nдва  \r\nтри\\nчетыре")
        let text = try paragraph(in: markdown)
        XCTAssertEqual(String(text.characters), "один\nдва\nтри\\nчетыре")
        XCTAssertEqual(markdown.preview, "один два три\\nчетыре")
    }

    func testOrderedAndNestedListsPreserveNumbersAndOrder() {
        let markdown = CardMarkdown(source: "4. Четыре\n   - Внутри\n5. Пять")
        XCTAssertEqual(markdown.blocks, [
            .list(start: 4, items: [
                [.paragraph(AttributedString("Четыре")), .list(start: nil, items: [[.paragraph(AttributedString("Внутри"))]])],
                [.paragraph(AttributedString("Пять"))]
            ])
        ])
        XCTAssertEqual(markdown.preview, "Четыре Внутри Пять")
    }

    func testInlineAndFencedCodeAreLiteral() throws {
        let literal = #"**жирный?**\n"#
        let markdown = CardMarkdown(source: "Код `\(literal)`\n\n```text\n  \(literal)\n```")
        let text = try paragraph(in: markdown)
        let code = try XCTUnwrap(text.range(of: literal))
        XCTAssertEqual(text[code].inlinePresentationIntent, .code)
        XCTAssertEqual(markdown.blocks.last, .code("  \(literal)\n"))
        XCTAssertEqual(markdown.preview, "Код \(literal) \(literal)")
    }

    func testUnclosedFenceDoesNotDiscardRemainder() {
        let markdown = CardMarkdown(source: "До\n\n```\n# всё ещё видно\n\nостаток")
        XCTAssertEqual(markdown.blocks.last, .code("# всё ещё видно\n\nостаток\n"))
    }

    func testOnlyAbsoluteWebLinksHaveLinkAttributes() throws {
        let source = "[**веб**](https://example.org/a) [http](http://example.org) "
            + "[письмо](mailto:a@example.org) [путь](../p) [хост](https:/p)"
        let markdown = CardMarkdown(source: source)
        let text = try paragraph(in: markdown)
        let web = try XCTUnwrap(text.range(of: "веб"))
        XCTAssertEqual(text[web].link?.absoluteString, "https://example.org/a")
        XCTAssertEqual(text[web].inlinePresentationIntent, .stronglyEmphasized)
        let http = try XCTUnwrap(text.range(of: "http"))
        XCTAssertEqual(text[http].link?.scheme, "http")
        for label in ["письмо", "путь", "хост"] {
            let word = try XCTUnwrap(text.range(of: label))
            XCTAssertNil(text[word].link)
        }
        XCTAssertEqual(markdown.preview, "веб http письмо путь хост")
    }

    func testImagesAndHTMLAreTextNotResources() throws {
        let source = "Фото ![Подпись](https://example.org/image.png) и ![](q.png) <i>видно</i>"
        let text = try paragraph(in: CardMarkdown(source: source))
        XCTAssertEqual(String(text.characters), "Фото Подпись и ![](q.png) <i>видно</i>")
        XCTAssertTrue(text.runs.allSatisfy { $0.link == nil })
        let html = "<div data-value='a'>**буквально**</div>"
        XCTAssertEqual(CardMarkdown(source: html).blocks, [.paragraph(AttributedString(html))])
    }

    func testUnsupportedBlocksAndInlinesPreserveSource() throws {
        let quote = "> одна\r\n>   **две**"
        let table = "| x | y |\n|---|---|\n| 1 | 2 |"
        for source in [quote, table, "- [x] задача", "[ref]: https://example.org"] {
            XCTAssertEqual(CardMarkdown(source: source).blocks, [.paragraph(AttributedString(source))])
        }
        let inline = "До 📝 ~~зачёркнуто~~ и $x+y$"
        XCTAssertEqual(String(try paragraph(in: CardMarkdown(source: inline)).characters), inline)
        XCTAssertTrue(CardMarkdown(source: "").blocks.isEmpty)
    }

    func testInlineMathKeepsExactTeXAndSurroundingMarkdown() throws {
        let formula = #"\left\{ x_{i} + \_ + \$ + ** + &amp; \right\}"#
        let source = "До 📝 **$\(formula)$** и [$y$](https://example.org/a)."
        let text = try paragraph(in: CardMarkdown(source: source))
        XCTAssertEqual(String(text.characters), "До 📝 $\(formula)$ и $y$.")
        XCTAssertEqual(mathValues(in: text), [formula, "y"])
        let styled = try XCTUnwrap(text.range(of: "$\(formula)$"))
        XCTAssertEqual(text[styled].inlinePresentationIntent, .stronglyEmphasized)
        let linked = try XCTUnwrap(text.range(of: "$y$"))
        XCTAssertEqual(text[linked].link?.absoluteString, "https://example.org/a")
    }

    func testDisplayMathInterruptsParagraphsAndPreservesCRLFAndBlankLines() {
        let oneLine = #"$$\frac{a}{b}$$"#
        let multiline = "$$\r\n\\begin{aligned}\r\n  a &= b \\\\\r\n\r\n  c &= d\r\n\\end{aligned}\r\n$$"
        let source = "До\r\n\(oneLine)\r\nМежду\r\n\(multiline)\r\nПосле"
        let markdown = CardMarkdown(source: source)
        XCTAssertEqual(markdown.blocks, [
            .paragraph(AttributedString("До")), .displayMath(oneLine),
            .paragraph(AttributedString("Между")), .displayMath(multiline), .paragraph(AttributedString("После"))
        ])
        XCTAssertTrue(markdown.preview.contains(oneLine))
        XCTAssertTrue(markdown.preview.hasSuffix("$$ После"))
    }

    func testDisplayMathCanStartAndEndWithContent() {
        let literal = "$$a+b\n+c$$"
        XCTAssertEqual(CardMarkdown(source: literal).blocks, [.displayMath(literal)])
    }

    func testDollarSyntaxDoesNotTreatCurrencyEscapesOrMalformedDelimitersAsMath() throws {
        for (source, rendered) in [
            ("$5 or $10", "$5 or $10"),
            ("$5-$10", "$5-$10"),
            (#"\$x\$ and &#36;y&#36;"#, "$x$ and $y$"),
            ("$$$x$$$", "$$$x$$$"),
            ("text $$x$$ text", "text $$x$$ text"),
            ("$ x$ and $y without a close", "$ x$ and $y without a close"),
            ("$a\nb$", "$a\nb$"),
            ("$$\na", "$$\na"),
            ("$$  $$", "$$  $$")
        ] {
            let text = try paragraph(in: CardMarkdown(source: source))
            XCTAssertEqual(String(text.characters), rendered, source)
            XCTAssertTrue(mathValues(in: text).isEmpty, source)
        }
        let invalid = #"$\frac{a}{_bad$ **after**"#
        let text = try paragraph(in: CardMarkdown(source: invalid))
        XCTAssertEqual(mathValues(in: text), [#"\frac{a}{_bad"#])
        XCTAssertEqual(String(text.characters), #"$\frac{a}{_bad$ after"#)
    }

    func testMathIgnoresCodeAndLinkDestinations() throws {
        let source = "`$x$` $y$ [link](https://example.org/$z$)\n\n```tex\n$$\nq\n$$\n```\n\n    $i$"
        let markdown = CardMarkdown(source: source)
        let text = try paragraph(in: markdown)
        XCTAssertEqual(mathValues(in: text), ["y"])
        let code = try XCTUnwrap(text.range(of: "$x$"))
        XCTAssertEqual(text[code].inlinePresentationIntent, .code)
        let link = try XCTUnwrap(text.range(of: "link"))
        XCTAssertEqual(text[link].link?.absoluteString, "https://example.org/$z$")
        XCTAssertEqual(Array(markdown.blocks.dropFirst()), [.code("$$\nq\n$$\n"), .code("$i$\n")])
    }

    func testAnUnclosedDisplayDoesNotConsumeTheNextStandaloneFormula() throws {
        let formula = "$$z^2$$"
        let markdown = CardMarkdown(source: "$$\n**still visible**\n\n\(formula)\n\nAfter $x$.")
        let first = try paragraph(in: markdown)
        XCTAssertEqual(String(first.characters), "$$\nstill visible")
        XCTAssertEqual(markdown.blocks.dropFirst().first, .displayMath(formula))
        XCTAssertEqual(mathValues(in: try paragraph(in: markdown, at: 2)), ["x"])
    }

    func testManyCurrencyMarksDoNotInterfereWithFollowingMath() throws {
        let prefix = String(repeating: "$5 ", count: 512)
        let text = try paragraph(in: CardMarkdown(source: "\(prefix)$x$"))
        XCTAssertEqual(mathValues(in: text), ["x"])
        XCTAssertEqual(String(text.characters), "\(prefix)$x$")
    }

    func testLiteralUnsupportedMarkdownDoesNotExposeMathPlaceholders() {
        let literal = "> $a_b$ and **markup**"
        let markdown = CardMarkdown(source: "\(literal)\n\n$x$")
        XCTAssertEqual(markdown.blocks.first, .paragraph(AttributedString(literal)))
        XCTAssertTrue(markdown.preview.hasSuffix("$x$"))
    }

    private func mathValues(in text: AttributedString) -> [String] {
        text.runs.compactMap { $0[CardMathAttribute.self] }
    }

    private func paragraph(in markdown: CardMarkdown, at index: Int = 0) throws -> AttributedString {
        let content = markdown.blocks.dropFirst(index).first.flatMap { block -> AttributedString? in
            guard case .paragraph(let text) = block else { return nil }
            return text
        }
        return try XCTUnwrap(content, "Expected a paragraph at index \(index)")
    }
}
