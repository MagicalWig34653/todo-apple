import Foundation

/// Deployment configuration with placeholders. No real domain exists yet.
enum AppConfig {
    /// Default server shown on the login screen; the user can change it (persisted in UserDefaults).
    static let defaultBaseURL = "http://127.0.0.1:28080"

    private static let key = "serverBaseURL"
    static var savedBaseURL: String {
        get { UserDefaults.standard.string(forKey: key) ?? defaultBaseURL }
        set { UserDefaults.standard.set(newValue, forKey: key) }
    }
}
