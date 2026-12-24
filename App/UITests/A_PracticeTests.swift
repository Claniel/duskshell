import XCTest

/// Everything that fingers do, on the practice server.
final class A_PracticeTests: PhoneTest {
    private func openPractice(language: String = "en") {
        start(language: language)
        tap("list.practice")
        XCTAssertTrue(terminal.waitForExistence(timeout: 8))
        see("$")
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 6), "the keyboard is not there")
    }

    /// The keyboard of the phone must not cover the key row.
    private func keysAreFree(file: StaticString = #filePath, line: UInt = #line) {
        let row = find("key.esc").frame
        let keyboard = app.keyboards.firstMatch.frame
        print("rows: the key row ends at \(row.maxY), the keyboard begins at \(keyboard.minY) \(layoutNotes)")
        // On the iPad the frame of the keyboard begins below its rim, which is 17 points high. The key itself ends 6 points before its frame.
        let limit = environment["DUSK_SIZE"] == "pad" ? keyboard.minY - 11 : keyboard.minY + 6
        XCTAssertLessThanOrEqual(row.maxY, limit, "the keyboard covers the keys", file: file, line: line)
    }

    func test1_DoubleTapAndKeys() {
        start()
        picture("01-first-start")
        tap("list.practice")
        XCTAssertTrue(terminal.waitForExistence(timeout: 8))
        see("$")
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 6))
        picture("02-terminal-typing")
        keysAreFree()

        // Two taps are the Tab key.
        type("cat a")
        terminal.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.7)).doubleTap()
        see("a-very-long-file-name")
        type("\n")
        see("Well done")

        // ctrl once, then c. With both alphabets.
        type("ping\n")
        usleep(1_200_000)
        tap("key.ctrl")
        XCTAssertEqual(find("key.ctrl").value as? String, "on for the next key")
        picture("03-ctrl-once")
        type("c")
        see("^C")
        XCTAssertEqual(find("key.ctrl").value as? String, "off")
        type("clear\n")
        type("sleep 100\n")
        usleep(500_000)
        tap("key.ctrl")
        type("с")
        see("^C")
        type("echo back\n")
        wait("Ctrl with a Cyrillic letter did not stop it") { rows.contains("back") }

        // Twice: stays on. A third time: off.
        tap("key.ctrl")
        tap("key.ctrl")
        XCTAssertEqual(find("key.ctrl").value as? String, "stays on")
        tap("key.alt")
        picture("04-ctrl-locked-alt-once")
        tap("key.ctrl")
        tap("key.alt")
        tap("key.alt")
        XCTAssertEqual(find("key.ctrl").value as? String, "off")
        XCTAssertEqual(find("key.alt").value as? String, "off")

        // The arrow brings back the last command, and the row can be swiped.
        type("clear\n")
        tap("key.up")
        tap("key.up")
        see("echo back")
        find("key.down").swipeLeft()
        picture("05-row-swiped")
        tap("key.controlC")
        see("^C")
    }

    func test2_HidingGivesMoreRows() {
        openPractice()
        let typing = size()
        XCTAssertEqual(typing.rows, height, "the server knows another size than the terminal has")
        tap("keys.hide")
        XCTAssertTrue(find("keys.show").waitForExistence(timeout: 4))
        wait("the keyboard is still there") { !app.keyboards.firstMatch.exists }
        picture("06-reading")
        tap("keys.show")
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5))

        tap("keys.panel")
        XCTAssertTrue(find("key.f1").waitForExistence(timeout: 4))
        wait("the keyboard is still there") { !app.keyboards.firstMatch.exists }
        picture("07-panel")
        // The size is asked for with the mini keyboard: up, Return.
        tap("key.up")
        tap("key.enter")
        usleep(600_000)
        let withPanel = lastSize()
        XCTAssertEqual(withPanel, height)
        XCTAssertGreaterThan(withPanel, typing.rows, "the mini keyboard is not lower than the iPhone keyboard")
        tap("keys.hide")
        usleep(800_000)
        let reading = height
        XCTAssertGreaterThan(reading, withPanel + 5, "hiding the keyboard gives no more rows")
        print("rows: typing \(typing.rows), mini keyboard \(withPanel), reading \(reading), columns \(typing.columns)")
    }

    private func lastSize() -> Int {
        for row in rows.reversed() {
            let numbers = row.split(separator: " ").compactMap { Int($0) }
            if numbers.count == 2, row.allSatisfy({ $0.isNumber || $0 == " " }) { return numbers[0] }
        }
        return 0
    }

    func test3_MarkAndCopy() {
        openPractice()
        type("clear\n")
        type("echo first sunset last\n")
        wait("no answer") { rows.contains("first sunset last") }
        place(of: "sunset").press(forDuration: 0.8)
        let copy = app.menuItems["Copy"].firstMatch
        XCTAssertTrue(copy.waitForExistence(timeout: 4), "no menu")
        picture("08-marked")
        copy.tap()
        XCTAssertEqual(clipboard, "sunset")

        // Pull the end to the right: one more word.
        place(of: "sunset").press(forDuration: 0.8)
        XCTAssertTrue(copy.waitForExistence(timeout: 4))
        let end = place(of: "sunset").withOffset(CGVector(dx: 3 * cell.width, dy: cell.height * 0.9))
        end.press(forDuration: 0.1, thenDragTo: place(of: "last").withOffset(CGVector(dx: 2 * cell.width, dy: cell.height * 0.9)), withVelocity: .slow, thenHoldForDuration: 0.4)
        XCTAssertTrue(copy.waitForExistence(timeout: 4))
        picture("09-marked-more")
        copy.tap()
        XCTAssertEqual(clipboard, "sunset last")

        // Holding without letting go marks more too, and paste puts it back.
        place(of: "first").press(forDuration: 0.8, thenDragTo: place(of: "sunset"), withVelocity: .slow, thenHoldForDuration: 0.3)
        XCTAssertTrue(copy.waitForExistence(timeout: 4))
        copy.tap()
        XCTAssertTrue(clipboard.hasPrefix("first sun"), clipboard)
        type("echo ")
        terminal.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.85)).press(forDuration: 0.8)
        let paste = app.menuItems["Paste"].firstMatch
        XCTAssertTrue(paste.waitForExistence(timeout: 4))
        paste.tap()
        see("echo first sun")
    }

    func test6_Links() {
        openPractice()
        type("clear\n")
        type("cat notes.txt\n")
        see("https://www.openssh.com")
        place(of: "https://www.openssh.com").press(forDuration: 0.8)
        XCTAssertTrue(app.menuItems["Open link"].firstMatch.waitForExistence(timeout: 4), "the link cannot be opened")
        picture("15-link")
        app.menuItems["Copy"].firstMatch.tap()
        XCTAssertEqual(clipboard, "https://www.openssh.com")
    }

    /// A program that fills the screen gets the wheel from one finger.
    func test7_FullScreenProgram() {
        openPractice()
        type("top\n")
        usleep(900_000)
        picture("16-full-screen-program")
        // The marked row moves, the words stay the same, so the pictures are compared.
        let before = terminal.screenshot().pngRepresentation
        terminal.swipeUp(velocity: .slow)
        usleep(500_000)
        XCTAssertNotEqual(terminal.screenshot().pngRepresentation, before, "a finger does not scroll in top")
        tap("key.ctrl")
        type("c")
        see("$")
    }

    func test4_ScrollingAndLetters() {
        openPractice()
        type("seq 200\n")
        see("200")
        terminal.swipeDown()
        wait("the text did not move") { !rows.contains("200") }
        let button = find("scroll.end")
        XCTAssertTrue(button.waitForExistence(timeout: 3))
        picture("10-scrolled-up")
        button.tap()
        see("200")

        let before = size()
        terminal.pinch(withScale: 1.6, velocity: 1.2)
        usleep(700_000)
        picture("11-bigger-letters")
        let after = size()
        XCTAssertLessThan(after.columns, before.columns, "two fingers did not make the letters bigger")
    }

    func test5_LyingDown() {
        openPractice()
        type("cat notes.txt\n")
        see("openssh", within: 4)
        XCUIDevice.shared.orientation = .landscapeLeft
        usleep(1_200_000)
        picture("12-lying-typing")
        keysAreFree()
        type("echo lying\n")
        see("lying")
        tap("keys.panel")
        picture("13-lying-panel")
        tap("keys.hide")
        picture("14-lying-reading")
        XCUIDevice.shared.orientation = .portrait
    }
}
