/// Names for the sessions of tmux, one for each saved server.
public enum SessionNames {
    /// Two entries for the same login would otherwise land in the same session, and one would take it over from the other.
    /// A name that is not taken stays as it is, so that one finds one's own work again.
    public static func free(_ wanted: String, taken: Set<String>) -> String {
        guard taken.contains(wanted) else { return wanted }
        var number = 2
        while taken.contains("phone-\(number)") { number += 1 }
        return "phone-\(number)"
    }
}
