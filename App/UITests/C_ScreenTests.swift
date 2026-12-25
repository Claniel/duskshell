import XCTest

/// Walks through all other screens, in Bulgarian, and takes pictures.
final class C_ScreenTests: PhoneTest {
    func test1_Bulgarian() {
        start(language: "bg")
        XCTAssertTrue(app.staticTexts["Сървъри"].firstMatch.waitForExistence(timeout: 8))
        picture("40-bg-first-start")
        tap("bar.settings")
        XCTAssertTrue(find("settings.themes").waitForExistence(timeout: 5))
        picture("41-bg-settings")
        tap("settings.themes")
        XCTAssertTrue(find("theme.dusk").waitForExistence(timeout: 5))
        picture("41-bg-themes")
        app.navigationBars["Тема"].buttons.firstMatch.tap()
        tap("settings.row")
        picture("42-bg-key-row")
        app.navigationBars["Ред с клавиши"].buttons.firstMatch.tap()
        XCTAssertTrue(find("settings.themes").waitForExistence(timeout: 5))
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
        tap("bar.servers")

        tap("list.practice")
        XCTAssertTrue(terminal.waitForExistence(timeout: 8))
        see("$")
        panel("keys")
        picture("47-bg-panel")
        panel("commands")
        picture("47-bg-commands")
        panel("history")
        usleep(700_000)
        picture("47-bg-history")
        panel("themes")
        picture("47-bg-themes")
        tap("pills")
        picture("47-bg-menu")
        app.buttons["Всички сървъри"].firstMatch.tap()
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
        tap("form.cancel")
        tap("bar.settings")
        XCTAssertTrue(find("settings.themes").waitForExistence(timeout: 5))
        picture("52-big-letters-settings")
        tap("bar.servers")
        tap("list.practice")
        see("$")
        panel("keys")
        picture("53-big-letters-panel")
        panel("history")
        usleep(700_000)
        picture("54-big-letters-history")
    }

    /// More servers than one sees at a glance get a search field.
    func test3_Search() {
        start(more: ["-many"])
        XCTAssertTrue(find("search").waitForExistence(timeout: 8))
        picture("55-many-servers")
        tap("search")
        type("EXAMPLE ina")
        wait("the search finds the wrong ones") {
            find("server.Home").exists && find("server.Mail").exists && !find("server.Web").exists && !find("server.Database").exists
        }
        picture("56-search")
        type(" nowhere")
        XCTAssertTrue(app.staticTexts["Nothing found"].waitForExistence(timeout: 4))
    }
}
