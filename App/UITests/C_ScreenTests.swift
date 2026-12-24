import XCTest

/// Walks through all other screens, in Bulgarian, and takes pictures.
final class C_ScreenTests: PhoneTest {
    func test1_Bulgarian() {
        start(language: "bg")
        XCTAssertTrue(app.staticTexts["Сървъри"].waitForExistence(timeout: 8))
        picture("40-bg-first-start")
        tap("list.settings")
        XCTAssertTrue(app.navigationBars["Настройки"].waitForExistence(timeout: 5))
        picture("41-bg-settings")
        tap("settings.row")
        picture("42-bg-key-row")
        app.navigationBars["Ред с клавиши"].buttons.firstMatch.tap()
        XCTAssertTrue(app.navigationBars["Настройки"].waitForExistence(timeout: 5))
        for _ in 0..<4 where !find("settings.thanks").isHittable { app.swipeUp() }
        picture("43-bg-settings-end")
        tap("settings.help")
        picture("44-bg-help")
        app.navigationBars["Помощ"].buttons.firstMatch.tap()
        tap("settings.privacy")
        picture("45-bg-privacy")
        app.navigationBars["Поверителност"].buttons.firstMatch.tap()
        tap("settings.thanks")
        picture("46-bg-thanks")
        app.staticTexts["SwiftTerm"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS 'Miguel de Icaza'")).firstMatch.waitForExistence(timeout: 4))
        app.navigationBars["SwiftTerm"].buttons.firstMatch.tap()
        usleep(700_000)
        app.navigationBars["Благодарности и лицензи"].buttons.firstMatch.tap()
        tap("settings.done")

        tap("list.practice")
        XCTAssertTrue(terminal.waitForExistence(timeout: 8))
        see("$")
        tap("keys.panel")
        picture("47-bg-panel")
        tap("title.back")
        tap("empty.add")
        XCTAssertTrue(find("form.address").waitForExistence(timeout: 5))
        picture("48-bg-form")
    }

    /// The biggest letters of the phone must not break the screens.
    func test2_BigLetters() {
        start(more: ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXL"])
        picture("50-big-letters-list")
        tap("empty.add")
        XCTAssertTrue(find("form.address").waitForExistence(timeout: 5))
        picture("51-big-letters-form")
    }
}
