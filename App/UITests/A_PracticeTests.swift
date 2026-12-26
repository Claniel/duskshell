import XCTest

/// Everything that fingers do, on the practice server.
final class A_PracticeTests: PhoneTest {
    private func openPractice() {
        start()
        tap("list.practice")
        XCTAssertTrue(terminal.waitForExistence(timeout: 8))
        see("$")
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 6), "the keyboard is not there")
    }

    /// The keyboard of the phone must not cover the key row.
    private func keysAreFree(file: StaticString = #filePath, line: UInt = #line) {
        let row = find("key.esc").frame
        let keyboard = app.keyboards.firstMatch.frame
        print("rows: the key row ends at \(row.maxY), the keyboard begins at \(keyboard.minY)")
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
        tapKey("up")
        tapKey("up")
        see("echo back")
        picture("05-row-swiped")
        tapKey("controlC")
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

        // The panel takes the place of the keyboard, and the text stays where it is.
        let before = terminal.frame
        tap("keys.panel")
        XCTAssertTrue(find("panel.esc").waitForExistence(timeout: 4))
        wait("the keyboard is still there") { !app.keyboards.firstMatch.exists }
        picture("07-panel")
        XCTAssertEqual(terminal.frame.height, before.height, accuracy: 1, "the text jumps when the panel comes")
        // The size is asked for with the panel: up, Return.
        tap("panel.up")
        tap("panel.enter")
        usleep(600_000)
        let withPanel = lastSize()
        XCTAssertEqual(withPanel, height)
        XCTAssertEqual(withPanel, typing.rows, "the panel is not as high as the keyboard")
        find("panel.keys").swipeUp()
        XCTAssertTrue(find("panel.f1").isHittable, "the F keys cannot be reached")
        picture("07-panel-end")
        tap("keys.panel")
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5))
        usleep(1_200_000)
        XCTAssertEqual(terminal.frame.height, before.height, accuracy: 1, "the text jumps when the keyboard comes back")
        keysAreFree()
        tap("keys.hide")
        usleep(800_000)
        let reading = height
        XCTAssertGreaterThan(reading, withPanel + 5, "hiding the keyboard gives no more rows")
        print("rows: typing \(typing.rows), panel \(withPanel), reading \(reading), columns \(typing.columns)")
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
        terminal.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.7)).press(forDuration: 0.8)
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
        tap("keys.panel")
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5))
        usleep(1_000_000)
        tap("keys.hide")
        picture("14-lying-reading")
        XCUIDevice.shared.orientation = .portrait
    }

    // MARK: The panel

    func test8_Commands() {
        openPractice()
        type("clear\n")
        panel("commands")
        XCTAssertTrue(find("commands.new").waitForExistence(timeout: 4))
        picture("60-commands-empty")
        add("echo saved-$((1+1))", name: "")
        add("ls -l", name: "Everything here")
        let first = find("command.echo saved-$((1+1))")
        XCTAssertTrue(first.waitForExistence(timeout: 4), "the command was not saved")
        picture("61-commands")
        // One tap types it, and nothing runs.
        first.tap()
        see("$ echo saved-$((1+1))")
        usleep(500_000)
        XCTAssertEqual(rows.count, 1, "it ran by itself:\n\(screen)")
        panel("keys")
        tap("panel.controlC")

        // Holding it: run, edit, delete.
        panel("commands")
        hold("command.Everything here", until: "Run")
        picture("62-command-menu")
        app.buttons["Run"].firstMatch.tap()
        see("notes.txt")
        hold("command.Everything here", until: "Delete")
        app.buttons["Delete"].firstMatch.tap()
        wait("it was not deleted") { !find("command.Everything here").exists }

        // They are still there after a new start.
        app.terminate()
        start(empty: false)
        tap("list.practice")
        see("$")
        panel("commands")
        XCTAssertTrue(find("command.echo saved-$((1+1))").waitForExistence(timeout: 4), "the commands are gone after a new start")
    }

    /// If the Mac stands still for a moment, the finger is taken away too early. So it may try once more.
    private func hold(_ identifier: String, until button: String) {
        for _ in 0..<2 {
            find(identifier).press(forDuration: 0.9)
            if app.buttons[button].firstMatch.waitForExistence(timeout: 4) { return }
        }
        XCTFail("holding \(identifier) opens no menu")
    }

    private func add(_ text: String, name: String) {
        tap("commands.new")
        XCTAssertTrue(find("command.text").waitForExistence(timeout: 5))
        type(text)
        if !name.isEmpty {
            find("command.name").tap()
            type(name)
        }
        tap("command.save")
        wait("the form stays") { !find("command.text").exists }
        usleep(400_000)
    }

    func test9_History() {
        openPractice()
        type("clear\n")
        type("echo one-more\n")
        see("one-more")
        let before = terminal.frame
        panel("history")
        let newest = find("history.echo one-more")
        XCTAssertTrue(newest.waitForExistence(timeout: 5), "the history is empty")
        picture("63-history")
        find("history.cat notes.txt").tap()
        see("$ cat notes.txt")
        panel("keys")
        tap("panel.controlU")

        // The search field brings the keyboard, the panel stands above it, and the text keeps its place.
        panel("history")
        tap("search")
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5), "no keyboard for the search")
        type("sunset")
        wait("the search finds nothing") { find("history.cat pictures/sunset.txt").exists && !newest.exists }
        usleep(600_000)
        picture("64-history-search")
        XCTAssertLessThanOrEqual(find("search").frame.maxY, app.keyboards.firstMatch.frame.minY, "the keyboard covers the search field")
        XCTAssertEqual(terminal.frame.height, before.height, accuracy: 1, "the text jumps when one searches")
        find("history.cat pictures/sunset.txt").tap()
        see("$ cat pictures/sunset.txt")
        wait("the keyboard stays") { !app.keyboards.firstMatch.exists }
        panel("keys")
        tap("panel.enter")
        usleep(600_000)
        picture("65-after-history")
    }

    func testA_Themes() {
        openPractice()
        type("clear\n")
        type("cat pictures/sunset.txt\n")
        type("ls\n")
        type("colors\n")
        panel("themes")
        XCTAssertTrue(find("theme.dusk").waitForExistence(timeout: 4))
        picture("66-themes")
        let before = columns
        tap("letters.bigger")
        tap("letters.bigger")
        wait("the letters did not grow") { columns < before }
        tap("letters.smaller")
        tap("letters.smaller")
        for name in ["tokyoNight", "flexokiLight", "gruvboxDark", "green"] {
            choose(name)
            picture("67-theme-\(name)")
        }
        for name in ["solarizedLight"] {
            choose(name, above: true)
            picture("67-theme-\(name)")
        }
        tap("keys.panel")
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5))
        usleep(1_000_000)
        picture("68-light-keyboard")

        // Remembered, and the lists stay dark.
        app.terminate()
        start(empty: false)
        picture("69-list-after-light")
        tap("list.practice")
        see("$")
        panel("themes")
        XCTAssertTrue(find("theme.solarizedLight").waitForExistence(timeout: 4), "it does not show the chosen one")
        XCTAssertTrue(find("theme.solarizedLight").isSelected, "the theme was not remembered")
    }

    /// The number of columns that fit, without asking the server.
    private var columns: Int { Int(terminal.frame.width / cell.width) }

    /// What is far away does not exist, so the test has to know in which direction to look.
    private func choose(_ theme: String, above: Bool = false) {
        let one = find("theme.\(theme)")
        for _ in 0..<30 {
            // The list has to stand still before its places count.
            usleep(300_000)
            guard one.exists else {
                drag(above ? 90 : -90)
                continue
            }
            let place = one.frame
            if place.maxY > app.frame.maxY - 60 {
                drag(-55)
            } else if place.minY < find("tab.themes").frame.maxY + 4 {
                drag(55)
            } else {
                break
            }
        }
        one.tap()
        wait("\(theme) was not chosen") { one.isSelected }
        usleep(500_000)
    }

    /// Slowly and with a stop at the end, so that the list does not run on.
    private func drag(_ way: CGFloat) {
        let middle = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: way < 0 ? 0.88 : 0.72))
        middle.press(forDuration: 0.02, thenDragTo: middle.withOffset(CGVector(dx: 0, dy: way)), withVelocity: .slow, thenHoldForDuration: 0.25)
    }

    // MARK: Going from one place to another

    func testB_SmallBarsAndEdge() {
        start(hint: true)
        tap("list.practice")
        see("$")
        XCTAssertTrue(find("hint").waitForExistence(timeout: 5), "nobody explains the small bars")
        picture("70-hint")
        type("echo this-is-one\n")
        tap("pills")
        XCTAssertTrue(app.buttons["All servers"].firstMatch.waitForExistence(timeout: 5))
        wait("the note stays although it was understood", within: 2) { !find("hint").exists }
        picture("71-menu")
        app.buttons["One more terminal here"].firstMatch.tap()
        wait("no second terminal") { find("pills").label == "Practice 2" }
        see("$")
        type("echo this-is-two\n")
        see("this-is-two")
        picture("72-two-terminals")
        find("pills").swipeRight()
        see("this-is-one")
        find("pills").swipeLeft()
        see("this-is-two")

        // From the left edge back to the list, but only when the finger means it.
        let edge = app.coordinate(withNormalizedOffset: CGVector(dx: 0.002, dy: 0.3))
        for round in 1...4 {
            edge.press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.12, dy: 0.3)), withVelocity: .slow, thenHoldForDuration: 0.4)
            usleep(300_000)
            XCTAssertTrue(find("pills").exists, "a little pull already left the terminal")
            edge.press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.3)))
            wait("round \(round): the edge does not lead back") { !find("pills").exists }
            guard round < 4 else { break }
            tap("list.practice")
            see("this-is-two")
        }
        picture("73-list-two-open")
        tap("bar.open")
        XCTAssertTrue(find("open.Practice 2").waitForExistence(timeout: 4))
        picture("74-open")
        tap("close.Practice 2")
        wait("it is still open") { !find("open.Practice 2").exists }
        tap("open.Practice")
        see("this-is-one")
    }

    // MARK: Suggestions

    private var chips: [XCUIElement] {
        app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'chip.'")).allElementsBoundByIndex
    }

    /// The row with the cursor, on the glass. Everything that was typed stands in it.
    private func lineIsFree(_ text: String, file: StaticString = #filePath, line: UInt = #line) {
        let all = screen.components(separatedBy: "\n")
        guard let row = all.lastIndex(where: { $0.contains(text) }) else { return XCTFail("“\(text)” is not there:\n\(screen)", file: file, line: line) }
        let top = terminal.frame.minY + CGFloat(row) * cell.height, bottom = top + cell.height
        for chip in chips {
            XCTAssertGreaterThanOrEqual(chip.frame.minY, bottom - 1, "a suggestion covers the line", file: file, line: line)
            XCTAssertLessThanOrEqual(chip.frame.maxY, find("key.esc").frame.maxY, file: file, line: line)
        }
        XCTAssertGreaterThanOrEqual(top, find("pills").frame.minY, "the line has left at the top", file: file, line: line)
    }

    func testD_Suggestions() {
        openPractice()
        // At the top of an empty screen.
        type("clear\n")
        let place = terminal.frame
        type("screen -x")
        XCTAssertTrue(find("chip.screen -x work").waitForExistence(timeout: 5), "the running sessions are not suggested")
        XCTAssertTrue(find("chip.screen -x games").exists)
        usleep(400_000)
        picture("80-suggestions-top")
        lineIsFree("screen -x")
        XCTAssertEqual(terminal.frame.minY, place.minY, accuracy: 0.5, "the text moves although there is room")
        XCTAssertEqual(find("chip.screen -x work").label, "Suggestion: screen -x work")

        // One tap writes the rest, and nothing runs.
        tap("chip.screen -x work")
        see("$ screen -x work")
        wait("a suggestion for what stands there already") { chips.isEmpty }
        XCTAssertEqual(rows.count, 1, "it ran by itself:\n\(screen)")
        type("\n")
        see("On a real server")

        // At the lower edge: the text moves up once and then stays.
        let before = size()
        type("seq 1 80\n")
        see("80")
        type("se")
        wait("no suggestions at the lower edge") { !chips.isEmpty }
        usleep(500_000)
        picture("81-suggestions-bottom")
        XCTAssertLessThanOrEqual(chips.count, 3)
        lineIsFree("$ se")
        let lifted = terminal.frame
        XCTAssertLessThan(lifted.minY, place.minY, "the text did not make room")
        XCTAssertEqual(lifted.height, place.height, accuracy: 0.5, "the terminal has another size now")
        type("q 1 3\n")
        wait("they stay behind") { chips.isEmpty }
        type("ec")
        wait("no suggestions the second time") { !chips.isEmpty }
        lineIsFree("$ ec")
        XCTAssertEqual(terminal.frame.minY, lifted.minY, accuracy: 0.5, "the text jumps again")
        tap("key.ctrl")
        type("c")
        wait("they stay after Ctrl+C") { chips.isEmpty }

        // Where the server does not ask for a command there are none.
        type("sleep 100\n")
        usleep(400_000)
        type("screen -x")
        usleep(900_000)
        XCTAssertTrue(chips.isEmpty, "suggestions while a program runs")
        tap("key.ctrl")
        type("c")
        type("top\n")
        usleep(900_000)
        XCTAssertEqual(terminal.frame.minY, place.minY, accuracy: 0.5, "a program for the whole screen does not get all of it")
        type("se")
        usleep(700_000)
        XCTAssertTrue(chips.isEmpty, "suggestions in a program that has the whole screen")
        type("q")
        let after = size()
        XCTAssertEqual(after.rows, before.rows, "the server was told another size")
        XCTAssertEqual(after.columns, before.columns)

        // In the panel and while reading there are none, and the text has its whole place.
        type("ec")
        wait("none before the panel") { !chips.isEmpty }
        tap("keys.panel")
        wait("they stay above the panel") { chips.isEmpty }
        tap("keys.panel")
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5))
        wait("they do not come back") { !chips.isEmpty }
        tap("key.ctrl")
        type("c")
    }

    func testE_SuggestionsLyingAndLong() {
        openPractice()
        panel("commands")
        add("docker compose -f /srv/web/compose.yml logs -f --tail 100", name: "")
        tap("keys.panel")
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5))
        type("seq 1 60\n")
        type("docker")
        XCTAssertTrue(find("chip.docker compose -f /srv/web/compose.yml logs -f --tail 100").waitForExistence(timeout: 5), "the saved command is not suggested")
        XCTAssertEqual(chips.count, 3)
        usleep(400_000)
        picture("82-suggestions-long")
        let edge = app.frame.maxX
        for chip in chips { XCTAssertLessThanOrEqual(chip.frame.maxX, edge, "a suggestion leaves the glass") }
        // The rest goes on in the next rows, the line stays free.
        tap("chip.docker compose -f /srv/web/compose.yml logs -f --tail 100")
        see("--tail 100")
        tap("key.ctrl")
        type("c")

        XCUIDevice.shared.orientation = .landscapeLeft
        usleep(1_500_000)
        type("cat")
        usleep(900_000)
        picture("83-suggestions-lying")
        if !chips.isEmpty { lineIsFree("$ cat") }
        tap("key.ctrl")
        type("c")
        XCUIDevice.shared.orientation = .portrait
    }

    func testF_NoSuggestionsIfSwitchedOff() {
        start()
        tap("bar.settings")
        let toggle = find("settings.suggests")
        for _ in 0..<4 where !toggle.isHittable { app.swipeUp(velocity: .slow) }
        toggle.switches.firstMatch.tap()
        XCTAssertEqual(toggle.switches.firstMatch.value as? String, "0")
        picture("84-settings-suggestions")
        tap("bar.servers")
        tap("list.practice")
        see("$")
        type("screen -x")
        see("$ screen -x")
        usleep(1_200_000)
        XCTAssertTrue(chips.isEmpty, "suggestions although they are switched off")
    }

    /// The app ended by itself once on iOS 17.5 when the list led back to an open server.
    func testC_TwentyTimesThereAndBack() {
        openPractice()
        type("clear\n")
        type("echo still-here\n")
        see("still-here")
        for round in 1...20 {
            if round % 2 == 0 {
                let edge = app.coordinate(withNormalizedOffset: CGVector(dx: 0.002, dy: 0.3))
                edge.press(forDuration: 0.03, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.3)))
                wait("round \(round): the edge does not lead back") { !find("pills").exists }
            } else {
                backToTheList()
            }
            tap("list.practice")
            see("still-here")
        }
        type("echo and-it-types\n")
        see("and-it-types")
        print("rows: twenty times there and back, the app is alive")
    }
}
