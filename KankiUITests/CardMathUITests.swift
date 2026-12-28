import XCTest

@MainActor
final class CardMathUITests: UITestCase {
    func testMathCardRendersInDetailAndReview() {
        let app = XCUIApplication()
        app.launchArguments = ["--reset-store", "--reset-server"]
        app.launch()

        let inlineMath = "x^2"
        let displayMath = #"\frac{1}{2}"#
        let invalidMath = #"$\notARealCommand$"#
        let question = "$\(inlineMath)$"
        let answer = "$$\(displayMath)$$\n\n\(invalidMath)"
        addCard(in: app, question: question, answer: answer)

        openAllCards(in: app)
        let card = app.buttons[question]
        XCTAssertTrue(card.waitForExistence(timeout: 5))
        card.tap()
        assertMathCard(in: app, inline: inlineMath, display: displayMath, fallback: invalidMath)
        app.buttons["editSessionCard"].tap()
        XCTAssertTrue(app.textViews["cardQuestion"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.textViews["cardQuestion"].value as? String, question)
        XCTAssertEqual(app.textViews["cardAnswer"].value as? String, answer)
        app.buttons["Отмена"].tap()
        app.navigationBars["Карточка"].buttons["Закрыть"].tap()
        backToLearning(in: app)

        app.buttons["startReviewSession"].tap()
        XCTAssertTrue(app.staticTexts["reviewProgress"].waitForExistence(timeout: 5))
        assertMathCard(in: app, inline: inlineMath, display: displayMath, fallback: invalidMath)

        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = "Math card in review"
        screenshot.lifetime = .keepAlways
        add(screenshot)

        let rating = app.buttons["Хорошо"]
        scrollTo(rating, in: app)
        rating.tap()
        XCTAssertTrue(app.staticTexts["Сеанс завершён"].waitForExistence(timeout: 5))
        app.buttons["reviewFinish"].tap()
        XCTAssertTrue(app.staticTexts["Оценок: 1"].waitForExistence(timeout: 5))
    }

    private func assertMathCard(in app: XCUIApplication, inline: String, display: String, fallback: String) {
        let inlineFormula = app.descendants(matching: .any)[inline].firstMatch
        let displayFormula = app.descendants(matching: .any)[display].firstMatch
        let literalFallback = app.staticTexts[fallback]
        XCTAssertTrue(inlineFormula.waitForExistence(timeout: 5))
        XCTAssertFalse(displayFormula.exists)
        XCTAssertFalse(literalFallback.exists)

        app.buttons["Показать ответ"].tap()
        XCTAssertTrue(displayFormula.waitForExistence(timeout: 5))
        XCTAssertTrue(literalFallback.exists)
    }
}
