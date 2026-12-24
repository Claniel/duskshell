import XCTest

/// The pictures for the App Store, in both languages. Run on the biggest iPhone and on an iPad.
final class D_StorePictures: PhoneTest {
    func test1_English() { take("en", keyWord: "completes") }
    func test2_Bulgarian() { take("bg", keyWord: "довършва") }

    private func take(_ language: String, keyWord: String) {
        start(language: language, more: ["-sample"])
        XCTAssertTrue(find("server.Web").waitForExistence(timeout: 8))
        picture("store-\(language)-5-list")
        tap("list.practice")
        see("$")
        if terminal.exists, !app.keyboards.firstMatch.waitForExistence(timeout: 5) { terminal.tap() }
        type("clear\n")
        type("cat pictures/sunset.txt\n")
        type("ls\n")
        type("cat a")
        terminal.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.9)).doubleTap()
        see("a-very-long")
        tap("key.ctrl")
        picture("store-\(language)-1-typing")
        tap("key.ctrl")
        tap("key.ctrl")
        tap("keys.panel")
        picture("store-\(language)-2-keys")
        tap("keys.panel")
        type("\n")
        type("clear\n")
        type("cat notes.txt\n")
        see(keyWord)
        place(of: keyWord).press(forDuration: 0.8)
        usleep(600_000)
        picture("store-\(language)-3-marking")
        terminal.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.95)).tap()
        type("clear\n")
        type("cat logs/server.log\n")
        see("done")
        tap("keys.hide")
        picture("store-\(language)-4-reading")
    }
}
