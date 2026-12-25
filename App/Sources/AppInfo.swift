import Foundation

/// The name stands in `project.yml` (APP_NAME) and nowhere else.
enum AppInfo {
    static let name = Bundle.main.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String ?? ""
    static let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
    static let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? ""
    /// Where people can ask, and where the source code is.
    static let page = URL(string: "https://github.com/Claniel/duskshell")!
    /// Who made it.
    static let maker = URL(string: "https://github.com/Claniel")!
    static let identifier = Bundle.main.bundleIdentifier ?? "app"

    /// The tests start the app with this. It only makes the text of the terminal readable for them
    /// and lets them begin with an empty app. In the app from the App Store it does not exist.
    #if DEBUG
        static let isTested = ProcessInfo.processInfo.arguments.contains("-ui-test")
    #else
        static let isTested = false
    #endif
}

/// Every text that people see goes through here, so that `Tools/check_texts.py` can read all of them. The app speaks
/// English, whatever the phone speaks.
func T(_ text: String, _ arguments: any CVarArg...) -> String {
    arguments.isEmpty ? text : String(format: text, locale: .current, arguments: arguments)
}
