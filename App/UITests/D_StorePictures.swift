import XCTest

/// The pictures for the App Store, in both languages. Run on the phones middle and pad.
final class D_StorePictures: PhoneTest {
    func test1_English() { take("en", keyWord: "completes") }
    func test2_Bulgarian() { take("bg", keyWord: "довършва") }

    private func take(_ language: String, keyWord: String) {
        start(language: language, more: ["-sample"])
        XCTAssertTrue(find("server.Web").waitForExistence(timeout: 8))
        picture("store-\(language)-5-list")
        tap("bar.settings")
        XCTAssertTrue(find("settings.row").waitForExistence(timeout: 5))
        picture("store-\(language)-7-settings")
        tap("bar.servers")
        tap("list.add")
        tap("form.address")
        type("203.0.113.5")
        tap("form.user")
        type("root\n")
        // Return leads to the password, and there it closes the keyboard, so that the name is free.
        usleep(800_000)
        type("only-for-the-picture\n")
        usleep(800_000)
        tap("form.name")
        type("Backup\n")
        picture("store-\(language)-6-login")
        tap("form.cancel")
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
        panel("keys")
        picture("store-\(language)-2-keys")
        panel("history")
        usleep(900_000)
        picture("store-\(language)-8-history")
        panel("themes")
        usleep(500_000)
        picture("store-\(language)-9-themes")
        tap("keys.panel")
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5))
        usleep(900_000)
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

    /// A server that does not answer: the light runs around its tile. Nobody has this address, it is reserved for examples.
    func test3_Connecting() {
        start(more: ["-sample"])
        tap("more.Web")
        app.buttons["Change"].firstMatch.tap()
        tap("form.password")
        type("only-for-the-picture\n")
        tap("form.connect")
        let card = find("server.Web")
        wait("the card says nothing") { card.exists && card.label.contains("Connecting") }
        usleep(700_000)
        picture("store-en-4-connecting")
    }
}
