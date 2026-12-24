import Foundation

/// The languages in which this package can speak to a person.
public enum CoreLanguage: String, Sendable, CaseIterable {
    case english = "en"
    case bulgarian = "bg"

    /// The language in which the app is shown at the moment.
    public static var current: CoreLanguage {
        let shown = Bundle.main.preferredLocalizations.first ?? "en"
        return shown.hasPrefix("bg") ? .bulgarian : .english
    }

    func callAsFunction(_ english: String, _ bulgarian: String) -> String {
        self == .bulgarian ? bulgarian : english
    }
}
