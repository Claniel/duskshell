import XCTest

/// What all tests share. A finger on the glass, nothing else: no test reaches into the app.
class PhoneTest: XCTestCase {
    var app: XCUIApplication!
    let environment = ProcessInfo.processInfo.environment

    var user: String { environment["DUSK_USER"] ?? "dusktest" }
    var password: String { environment["DUSK_PASSWORD"] ?? "" }

    override func setUp() {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
    }

    func start(empty: Bool = true, language: String = "en", more: [String] = []) {
        app = XCUIApplication()
        app.launchArguments = ["-ui-test", "-AppleLanguages", "(\(language))", "-AppleLocale", language == "bg" ? "bg_BG" : "en_US"] + (empty ? ["-empty"] : []) + more
        app.launch()
    }

    /// Any element with this identifier.
    func find(_ identifier: String) -> XCUIElement { app.descendants(matching: .any)[identifier].firstMatch }

    func tap(_ identifier: String, wait: TimeInterval = 8, file: StaticString = #filePath, line: UInt = #line) {
        let element = find(identifier)
        XCTAssertTrue(element.waitForExistence(timeout: wait), "\(identifier) is not there", file: file, line: line)
        element.tap()
    }

    var terminal: XCUIElement { find("terminal") }
    private var told: [String] { (terminal.value as? String ?? "").components(separatedBy: "\u{1F}") }
    var screen: String { told[0] }
    /// How many rows the terminal has.
    var height: Int { screen.components(separatedBy: "\n").count }
    /// One letter, in points.
    var cell: CGSize {
        let numbers = told.count > 1 ? told[1].split(separator: " ").compactMap { Double($0) } : []
        return numbers.count == 2 ? CGSize(width: numbers[0], height: numbers[1]) : CGSize(width: 7, height: 16)
    }
    var layoutNotes: String { told.count > 2 ? told[2] : "" }
    /// The rows with something in them.
    var rows: [String] { screen.split(separator: "\n").map(String.init).filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty } }

    @discardableResult
    func see(_ text: String, within seconds: TimeInterval = 8, file: StaticString = #filePath, line: UInt = #line) -> Bool {
        let end = Date().addingTimeInterval(seconds)
        while Date() < end {
            if screen.contains(text) { return true }
            usleep(150_000)
        }
        XCTFail("“\(text)” does not appear. The screen shows:\n\(screen)", file: file, line: line)
        return false
    }

    func wait(_ what: String, within seconds: TimeInterval = 8, file: StaticString = #filePath, line: UInt = #line, until: () -> Bool) {
        let end = Date().addingTimeInterval(seconds)
        while Date() < end {
            if until() { return }
            usleep(150_000)
        }
        XCTFail("\(what). The screen shows:\n\(screen)", file: file, line: line)
    }

    func picture(_ name: String) {
        usleep(350_000)
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    func type(_ text: String) { app.typeText(text) }

    /// `stty size` as two numbers, asked in a way that the answer differs from the question.
    func size(file: StaticString = #filePath, line: UInt = #line) -> (rows: Int, columns: Int) {
        type("clear\n")
        usleep(400_000)
        type("stty size\n")
        var found: (Int, Int)?
        wait("No size", file: file, line: line) {
            for row in rows {
                let numbers = row.split(separator: " ").compactMap { Int($0) }
                if numbers.count == 2, row.allSatisfy({ $0.isNumber || $0 == " " }) { found = (numbers[0], numbers[1]) }
            }
            return found != nil
        }
        return found ?? (0, 0)
    }

    /// The place of a word on the glass.
    func place(of word: String, file: StaticString = #filePath, line: UInt = #line) -> XCUICoordinate {
        let all = screen.components(separatedBy: "\n")
        guard let row = all.lastIndex(where: { $0.contains(word) }), let range = all[row].range(of: word) else {
            XCTFail("“\(word)” is not on the screen:\n\(screen)", file: file, line: line)
            return terminal.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        }
        let column = Double(all[row].distance(from: all[row].startIndex, to: range.lowerBound)) + Double(word.count) / 2
        return terminal.coordinate(withNormalizedOffset: .zero)
            .withOffset(CGVector(dx: min(column * cell.width, terminal.frame.width - 4), dy: (Double(row) + 0.5) * cell.height))
    }

    /// Asks the Mac on which the phone runs.
    @discardableResult
    func control(_ path: String) -> String {
        let done = expectation(description: path)
        var answer = ""
        URLSession.shared.dataTask(with: URL(string: "http://127.0.0.1:2300/\(path)")!) { data, _, _ in
            answer = data.map { String(decoding: $0, as: UTF8.self) } ?? ""
            done.fulfill()
        }.resume()
        wait(for: [done], timeout: 45)
        return answer
    }

    var clipboard: String { control("clipboard?\(environment["DUSK_PHONE"] ?? "booted")") }
}
