import Foundation

/// The name stands in `project.yml` (APP_NAME) and nowhere else.
enum AppInfo {
    static let name = Bundle.main.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String ?? ""
    static let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
    static let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? ""
    /// Where people can ask, and where the source code is.
    static let page = URL(string: "https://github.com/Claniel/duskshell")!
    static let identifier = Bundle.main.bundleIdentifier ?? "app"

    /// The tests start the app with this. It only makes the text of the terminal readable for them
    /// and lets them begin with an empty app. In the app from the App Store it does not exist.
    #if DEBUG
        static let isTested = ProcessInfo.processInfo.arguments.contains("-ui-test")
    #else
        static let isTested = false
    #endif
}

/// Every text that people see goes through here. The words stand in `Localizable.xcstrings`,
/// and `Tools/check_texts.py` finds each one that is missing there.
func T(_ key: String, _ arguments: any CVarArg...) -> String {
    let text = Bundle.main.localizedString(forKey: key, value: key, table: nil)
    return arguments.isEmpty ? text : String(format: text, locale: .current, arguments: arguments)
}
