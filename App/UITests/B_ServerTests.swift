import XCTest

/// With a real OpenSSH server: name, password, address and port. The first answer of the server may take long, see NOTES.md.
final class B_ServerTests: PhoneTest {
    private func addServer(name: String, password: String, keep: Bool = false) {
        tap(find("empty.add").waitForExistence(timeout: 3) ? "empty.add" : "list.add")
        let address = find("form.address")
        XCTAssertTrue(address.waitForExistence(timeout: 5))
        address.tap()
        type("127.0.0.1")
        find("form.port").tap()
        type("2222")
        find("form.user").tap()
        type(user)
        typePassword(password)
        find("form.name").tap()
        type(name + "\n")
        guard keep else { return }
        // It can lie behind the button that stays at the bottom.
        let keepsRunning = find("form.keep").switches.firstMatch
        for _ in 0..<3 where keepsRunning.frame.maxY > find("form.connect").frame.minY { app.swipeUp() }
        keepsRunning.tap()
        XCTAssertEqual(keepsRunning.value as? String, "1")
    }

    /// What the card of a server says.
    private func card(_ name: String, says words: String, within seconds: TimeInterval = 40, file: StaticString = #filePath, line: UInt = #line) {
        let end = Date().addingTimeInterval(seconds)
        while Date() < end {
            if find("server.\(name)").exists, find("server.\(name)").label.contains(words) { return }
            usleep(150_000)
        }
        XCTFail("the card says “\(find("server.\(name)").label)” and not “\(words)”", file: file, line: line)
    }

    /// Return leads from the name to the password.
    private func typePassword(_ password: String) {
        type("\n")
        let field = find("form.password")
        wait("Return does not lead to the password") { field.value(forKey: "hasKeyboardFocus") as? Bool == true }
        type(password)
    }

    func test1_LoginAndWork() {
        start()
        addServer(name: "Web server", password: password)
        picture("20-form")
        tap("form.connect")

        // First visit: the fingerprint is the one of the server.
        XCTAssertTrue(find("hostkey.trust").waitForExistence(timeout: 40))
        let fingerprint = control("fingerprint")
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", fingerprint)).firstMatch.exists
            || app.descendants(matching: .any).containing(NSPredicate(format: "label CONTAINS %@", fingerprint)).firstMatch.exists,
            "another fingerprint than \(fingerprint)")
        picture("21-first-visit")
        tap("hostkey.trust")
        see("dusk:~$", within: 40)
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 6))

        type("cat a")
        terminal.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.6)).doubleTap()
        see("a-very-long-file-name-that-nobody")
        tap("key.ctrl")
        type("c")

        let typing = size()
        // Long enough for a slow Mac to hide the keyboard meanwhile.
        type("sleep 8; stty size\n")
        tap("keys.hide")
        wait("the server does not know the new size", within: 20) {
            rows.contains { row in
                let n = row.split(separator: " ").compactMap { Int($0) }
                return n.count == 2 && row.allSatisfy { $0.isNumber || $0 == " " } && n[0] > typing.rows + 8
            }
        }
        picture("22-reading-real-server")
        tap("keys.show")
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5))

        type("clear; sleep 100\n")
        usleep(700_000)
        tap("key.ctrl")
        type("c")
        type("echo $((40+2))\n")
        wait("Ctrl+C did not end sleep") { rows.contains("42") }

        // Two rows of Cyrillic, long enough to go on in the next row.
        let first = "Съешь още от тези меки кифли и пий чай, щъркелът чака жаба"
        type("clear; cat > note.txt\n")
        type(first + "\n")
        type("Втори ред: ЖЪЛЪД ч щ ю я 🌇\n")
        tap("key.ctrl")
        type("d")
        type("clear; wc -m < note.txt; tail -1 note.txt\n")
        see("Втори ред: ЖЪЛЪД ч щ ю я 🌇")
        XCTAssertTrue(rows.contains { $0.trimmingCharacters(in: .whitespaces) == String(first.count + 1 + 27) }, screen)

        // A program that wants the mouse gets the wheel.
        type("clear; printf '\\e[?1000h\\e[?1006h'; cat -v\n")
        usleep(500_000)
        terminal.swipeDown()
        see("[<64;")
        terminal.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.3)).tap()
        see("[<0;")
        tap("key.ctrl")
        type("c")
        type("printf '\\e[?1000l\\e[?1006l'; clear\n")

        // Back to the list: the server stays open, one tap leads back.
        backToTheList()
        card("Web server", says: "1 open")
        picture("23-list-open")
        tap("server.Web server")
        see("dusk:~$")
    }

    func test2_WrongPasswordAndChangedKey() {
        start()
        addServer(name: "Database", password: "not-the-password")
        tap("form.connect")
        tap("hostkey.trust", wait: 40)
        card("Database", says: "Wrong name or password")
        picture("24-card-failed")
        tap("server.Database")
        XCTAssertTrue(find("state.change").waitForExistence(timeout: 5))
        picture("24-wrong-password")
        tap("state.change")
        let field = find("form.password")
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        type(password + "\n")
        tap("form.connect")
        see("dusk:~$", within: 40)
        menu("Disconnect")

        control("newkey")
        tap("server.Database")
        XCTAssertTrue(find("hostkey.stop").waitForExistence(timeout: 40), "no warning about the changed key")
        picture("25-changed-key")
        tap("hostkey.stop")
        card("Database", says: "Stopped: this is not the same server")
        tap("server.Database")
        XCTAssertTrue(find("state.close").waitForExistence(timeout: 5))
        picture("26-stopped")
    }

    func test3_LeavingAndComingBack() {
        start()
        addServer(name: "Work", password: password, keep: true)
        tap("form.connect")
        tap("hostkey.trust", wait: 40)
        see("$", within: 40)
        type("clear; echo here-I-was\n")
        wait("no answer") { rows.contains("here-I-was") }

        // The connection breaks: the app comes back by itself, and tmux still shows the same.
        control("cut")
        usleep(1_500_000)
        wait("not connected again", within: 25) { !find("state").exists || !find("state").isHittable }
        see("here-I-was", within: 10)
        type("echo again\n")
        wait("no answer after the break", within: 10) { rows.contains("again") }

        // One finger scrolls inside of tmux. How far, is written down.
        type("clear; seq 300\n")
        see("300")
        let first = Int(rows[0].trimmingCharacters(in: .whitespaces)) ?? 0
        let middle = terminal.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.3))
        middle.press(forDuration: 0.05, thenDragTo: middle.withOffset(CGVector(dx: 0, dy: 10 * cell.height)), withVelocity: .slow, thenHoldForDuration: 0.3)
        usleep(500_000)
        let then = Int(rows[0].trimmingCharacters(in: .whitespaces).split(separator: " ").first ?? "") ?? 0
        print("rows: a finger that moves 10 rows scrolls \(first - then) rows in tmux")
        XCTAssertGreaterThan(first, then, "a finger does not scroll in tmux")
        picture("29-scrolled-in-tmux")
        type("q")
        type("clear; echo here-I-was\n")
        see("here-I-was")

        // Longer in the background than iOS allows.
        XCUIDevice.shared.press(.home)
        sleep(36)
        app.activate()
        see("here-I-was", within: 25)
        type("echo third\n")
        wait("no answer after coming back", within: 15) { rows.contains("third") }
        picture("27-back-again")
    }

    func test4_NobodyThere() {
        start()
        tap("empty.add")
        find("form.address").tap()
        type("127.0.0.1")
        find("form.port").tap()
        type("2999")
        find("form.user").tap()
        type("root")
        typePassword("x\n")
        tap("form.connect")
        card("127.0.0.1", says: "The server is there, but refuses this port")
        tap("server.127.0.0.1")
        XCTAssertTrue(find("state.again").waitForExistence(timeout: 5))
        wait("there is not enough room for the buttons", within: 3) {
            let button = find("state.again")
            return button.isHittable && button.frame.maxY <= app.frame.maxY
        }
        picture("28-refused")
    }

    func test5_PasteSignsAndTwoServers() {
        start()
        addServer(name: "Web server", password: password)
        tap("form.connect")
        tap("hostkey.trust", wait: 40)
        see("dusk:~$", within: 40)

        // Several lines: somebody has to say yes.
        control("copy?echo%20o-n-e%0Aecho%20t-w-o%0A")
        terminal.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.7)).press(forDuration: 0.8)
        let paste = app.menuItems["Paste"].firstMatch
        XCTAssertTrue(paste.waitForExistence(timeout: 4))
        paste.tap()
        XCTAssertTrue(app.alerts["Paste 2 lines?"].waitForExistence(timeout: 4), "nobody asked")
        picture("30-paste-question")
        app.alerts.buttons["Paste"].tap()
        wait("nothing was pasted") { rows.contains("o-n-e") && rows.contains("t-w-o") }

        type("clear; cat signs.txt\n")
        see("last row")
        picture("31-signs")

        // A second server, and a swipe on the name leads back to the first.
        backToTheList()
        tap("list.practice")
        see("practice", within: 8)
        picture("36-two-servers")
        find("pills").swipeRight()
        see("last row")
        tap("pills")
        picture("32-open-servers")
        app.buttons["Practice"].firstMatch.tap()
        see("practice")
    }

    func test6_LoginWithKey() {
        start()
        tap("empty.add")
        find("form.address").tap()
        // The whole line in one go, as from the clipboard.
        control("copy?ssh%20\(user)%40127.0.0.1%20-p%202222")
        find("form.address").press(forDuration: 1.0)
        let paste = app.menuItems["Paste"].firstMatch
        XCTAssertTrue(paste.waitForExistence(timeout: 4))
        paste.tap()
        wait("the line did not fill the fields") {
            find("form.address").value as? String == "127.0.0.1" && find("form.port").value as? String == "2222"
                && find("form.user").value as? String == user
        }
        picture("33-form-filled")
        app.buttons["Key"].firstMatch.tap()
        tap("form.keys")
        tap("keys.make")
        let copy = app.buttons["Copy the public line"].firstMatch
        XCTAssertTrue(copy.waitForExistence(timeout: 5))
        picture("34-key")
        copy.tap()
        XCTAssertTrue(clipboard.hasPrefix("ssh-ed25519 "), clipboard)
        control("authorize?\(environment["DUSK_PHONE"] ?? "booted")")
        app.navigationBars["Keys for logging in"].buttons.firstMatch.tap()
        tap("form.connect")
        tap("hostkey.trust", wait: 40)
        see("dusk:~$", within: 40)
    }

    /// The same login saved twice: each entry has its own work.
    func test8_TwoEntriesForOneLogin() {
        start()
        addServer(name: "One", password: password, keep: true)
        tap("form.connect")
        tap("hostkey.trust", wait: 40)
        see("$", within: 40)
        type("clear; echo work-of-one\n")
        see("work-of-one")
        backToTheList()
        addServer(name: "Two", password: password, keep: true)
        tap("form.connect")
        see("$", within: 40)
        XCTAssertFalse(screen.contains("work-of-one"), "both are in the same session")
        type("clear; tmux ls -F '#S'\n")
        see("phone-2")
        // One more terminal on the same server has its own work too.
        menu("One more terminal here")
        wait("no second terminal") { find("pills").label == "Two 2" }
        see("$", within: 40)
        type("clear; tmux ls -F '#S'\n")
        see("phone-2_2")
        backToTheList()
        card("Two", says: "2 open")
        tap("server.One")
        see("work-of-one")
        XCTAssertFalse(find("state").exists && find("state").isHittable, "the first one was thrown out")
    }

    /// The face opens the app, a wrong one does not.
    func test7_Lock() {
        let phone = environment["DUSK_PHONE"] ?? "booted"
        control("face?\(phone)&enroll")
        start()
        tap("bar.settings")
        for _ in 0..<5 where !find("settings.lock").isHittable { app.swipeUp() }
        find("settings.lock").switches.firstMatch.tap()
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        for name in ["OK", "Allow"] where springboard.buttons[name].waitForExistence(timeout: 2) { springboard.buttons[name].tap() }
        sleep(1)
        control("face?\(phone)&match")
        wait("the lock cannot be switched on") { find("settings.lock").switches.firstMatch.value as? String == "1" }
        tap("bar.servers")

        XCUIDevice.shared.press(.home)
        sleep(1)
        app.activate()
        sleep(1)
        control("face?\(phone)&nomatch")
        sleep(1)
        picture("35-locked")
        control("face?\(phone)&match")
        sleep(1)
        if find("cover.unlock").exists {
            tap("cover.unlock")
            sleep(1)
            control("face?\(phone)&match")
        }
        XCTAssertTrue(find("list.practice").waitForExistence(timeout: 6))
        wait("the app stays locked") { find("list.practice").isHittable }

        // Started anew it is locked too.
        app.terminate()
        start(empty: false)
        sleep(2)
        XCTAssertFalse(find("list.practice").isHittable, "open without a face after a new start")
        control("face?\(phone)&match")
        wait("the app stays locked after a new start") { find("list.practice").isHittable }
    }

    // MARK: Suggestions, a shared screen, protection

    private var chips: [XCUIElement] {
        app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'chip.'")).allElementsBoundByIndex
    }

    /// Somebody sits at a big window in a session of `screen`, and the phone joins.
    func testA_SharedScreen() {
        XCTAssertEqual(control("bigscreen"), "50 200", "the big window did not come up")
        start()
        addServer(name: "Shared", password: password)
        tap("form.connect")
        tap("hostkey.trust", wait: 40)
        see("dusk:~$", within: 40)

        // The name comes from the server.
        type("screen -x")
        let chip = find("chip.screen -x work")
        XCTAssertTrue(chip.waitForExistence(timeout: 15), "the running session is not suggested")
        picture("85-suggestion-real-screen")
        chip.tap()
        see("$ screen -x work")
        type("\n")
        // By itself, without a key.
        let typing = height
        wait("the session does not fit the phone: \(control("screensize"))", within: 25) { control("screensize").hasPrefix("\(typing) ") }
        see("big$")
        type("echo from-the-phone\n")
        wait("no answer inside of the shared screen") { rows.contains("from-the-phone") }
        picture("86-shared-screen-fits")

        // The keyboard goes away: more rows, and the session follows.
        tap("keys.hide")
        wait("the session does not follow", within: 25) { height > typing + 5 && control("screensize").hasPrefix("\(height) ") }
        picture("87-shared-screen-reading")
        tap("keys.show")
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5))
        wait("the session does not come back", within: 25) { height == typing && control("screensize").hasPrefix("\(typing) ") }

        // Somebody else changes it, and the menu brings it back.
        control("bigfits")
        wait("the big one could not take it back", within: 10) { control("screensize") == "50 200" }
        menu("Fit to this screen")
        wait("the menu does not fit it", within: 15) { control("screensize").hasPrefix("\(typing) ") }

        // Ctrl+A D: the others get their size back.
        tap("key.ctrl")
        type("a")
        type("d")
        see("dusk:~$", within: 15)
        wait("the others did not get their size back", within: 25) { control("screensize") == "50 200" }
        menu("Fit to this screen")
        XCTAssertTrue(app.alerts["Nothing is shared here"].waitForExistence(timeout: 10))
        picture("88-nothing-shared")
        app.alerts.buttons["OK"].tap()
        control("endscreen")
    }

    /// Nothing that the server does not show may ever become a suggestion.
    func testB_NoSuggestionsForPasswords() {
        start()
        addServer(name: "Web server", password: password)
        tap("form.connect")
        tap("hostkey.trust", wait: 40)
        see("dusk:~$", within: 40)
        type("clear; read -s -p 'Password: ' x; echo\n")
        see("Password: ")
        type("screen -hunter2")
        usleep(1_500_000)
        XCTAssertTrue(chips.isEmpty, "suggestions at a question for a password")
        type("\n")
        // Looks like a shell, but shows nothing.
        type("clear; read -s -p 'vault$ ' x; echo\n")
        see("vault$ ")
        type("screen -hunter3")
        sleep(3)
        XCTAssertTrue(chips.isEmpty, "suggestions for something that is not shown")
        type("\n")
        usleep(500_000)
        type("clear\n")
        type("screen -")
        wait("no suggestions at the prompt", within: 15) { !chips.isEmpty }
        XCTAssertFalse(chips.contains { $0.label.contains("hunter") }, "a password became a suggestion")
    }

    /// How the connection is protected, and a key instead of the password.
    func testC_ProtectionAndKey() {
        control("nokeys")
        start()
        addServer(name: "Web server", password: password)
        tap("form.connect")
        tap("hostkey.trust", wait: 40)
        see("dusk:~$", within: 40)
        menu("Encrypted connection", picture: "89-menu")
        let print = find("protection.fingerprint")
        XCTAssertTrue(print.waitForExistence(timeout: 8))
        XCTAssertTrue(print.label.contains(control("fingerprint")), print.label)
        XCTAssertTrue(find("protection.cipher").label.contains("AES-256-GCM"), find("protection.cipher").label)
        XCTAssertTrue(find("protection.login").label.contains("the password"))
        picture("89-protection")
        for _ in 0..<3 where !find("protection.key").isHittable { app.swipeUp() }
        tap("protection.key")
        let yes = app.buttons["Make the key"].firstMatch
        XCTAssertTrue(yes.waitForExistence(timeout: 5), "nobody asked")
        picture("90-key-question")
        yes.tap()
        XCTAssertTrue(find("protection.key.done").waitForExistence(timeout: 40), "the key was not taken: \(find("protection.key.failed").exists ? find("protection.key.failed").label : "no answer")")
        picture("91-key-done")
        tap("protection.done")
        XCTAssertTrue(control("keys").hasSuffix("1"), "not one key on the server: \(control("keys"))")

        // From now on with the key.
        menu("Disconnect")
        tap("server.Web server")
        see("dusk:~$", within: 40)
        menu("Encrypted connection")
        XCTAssertTrue(find("protection.login").waitForExistence(timeout: 8))
        XCTAssertTrue(find("protection.login").label.contains("a key"), find("protection.login").label)
        XCTAssertFalse(find("protection.key").exists, "it is offered once more")
        tap("protection.done")
        control("nokeys")
    }

    /// The history of the shell, read through a second channel, and the password for a question like the one of sudo.
    func test9_HistoryAndPassword() {
        let phone = environment["DUSK_PHONE"] ?? "booted"
        control("face?\(phone)&enroll")
        start()
        addServer(name: "Web server", password: password)
        tap("form.connect")
        tap("hostkey.trust", wait: 40)
        see("dusk:~$", within: 40)
        type("printf '%s\\n' 'cd /var/www' 'git pull' 'df -h' 'sudo apt update' > ~/.bash_history; clear\n")
        usleep(500_000)
        panel("history")
        let update = find("history.sudo apt update")
        XCTAssertTrue(update.waitForExistence(timeout: 12), "the history of the server does not come")
        picture("37-history-real-server")
        update.tap()
        see("$ sudo apt update")
        panel("keys")
        tap("panel.controlC")

        // Where nobody asks for a password the app asks once more.
        tap("panel.password")
        XCTAssertTrue(app.alerts["Nobody asks for a password here"].waitForExistence(timeout: 5))
        picture("38-password-question")
        app.alerts.buttons["Cancel"].tap()
        usleep(500_000)

        tap("keys.panel")
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5))
        type("clear; read -s -p 'Password: ' x; echo; echo \"${#x} letters\"\n")
        see("Password: ")
        panel("keys")
        tap("panel.password")
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        for name in ["OK", "Allow"] where springboard.buttons[name].waitForExistence(timeout: 2) { springboard.buttons[name].tap() }
        sleep(1)
        control("face?\(phone)&match")
        sleep(2)
        XCTAssertFalse(screen.contains("letters"), "Return was typed too")
        tap("panel.enter")
        see("\(password.count) letters")
        XCTAssertFalse(screen.contains(password), "the password stands on the screen")
        picture("39-password-typed")
    }
}
