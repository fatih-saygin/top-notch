import Foundation
import SwiftUI

/// The language the app speaks: follow the system, or force Turkish / English.
///
/// The choice is stored in UserDefaults and applied in two ways:
/// - at launch it is written to this app's `AppleLanguages`, so the bundle and system-provided
///   strings use it from the first moment;
/// - while running, SwiftUI views get it through `\.locale` and AppKit strings through `L(_:)`,
///   so changing it in the setup assistant or Settings takes effect immediately, without a restart.
enum AppLanguage: String, CaseIterable, Identifiable {
    case system, tr, en

    static let defaultsKey = "appLanguage"

    var id: String { rawValue }

    static var current: AppLanguage {
        get { AppLanguage(rawValue: UserDefaults.standard.string(forKey: defaultsKey) ?? "") ?? .system }
        set {
            UserDefaults.standard.set(newValue.rawValue, forKey: defaultsKey)
            newValue.writeAppleLanguages()
        }
    }

    /// Native name, so each option is readable whatever language is active.
    var nativeName: String {
        switch self {
        case .system: return L("System language")
        case .tr: return "Türkçe"
        case .en: return "English"
        }
    }

    /// Language code actually used (`tr` or `en`).
    var resolvedCode: String {
        switch self {
        case .tr: return "tr"
        case .en: return "en"
        case .system:
            let global = UserDefaults(suiteName: UserDefaults.globalDomain)?.stringArray(forKey: "AppleLanguages")
                ?? Locale.preferredLanguages
            return Bundle.preferredLocalizations(from: ["en", "tr"], forPreferences: global).first ?? "en"
        }
    }

    static var locale: Locale {
        let code = current.resolvedCode
        // Keep the user's region (date and number formats); only swap the language.
        if let region = Locale.current.region?.identifier {
            return Locale(identifier: "\(code)_\(region)")
        }
        return Locale(identifier: code)
    }

    /// Called once at launch, before any window is created.
    static func applyAtLaunch() { current.writeAppleLanguages() }

    private func writeAppleLanguages() {
        if self == .system {
            UserDefaults.standard.removeObject(forKey: "AppleLanguages")
        } else {
            UserDefaults.standard.set([rawValue], forKey: "AppleLanguages")
        }
    }

    fileprivate static var bundleCache: (code: String, bundle: Bundle)?

    fileprivate static var bundle: Bundle {
        let code = current.resolvedCode
        if let cached = bundleCache, cached.code == code { return cached.bundle }
        let bundle = Bundle.main.path(forResource: code, ofType: "lproj").flatMap(Bundle.init(path:)) ?? .main
        bundleCache = (code, bundle)
        return bundle
    }
}

/// Localized string in the app's chosen language (for AppKit menus, window titles…).
func L(_ key: String) -> String {
    AppLanguage.bundle.localizedString(forKey: key, value: key, table: nil)
}

/// Applies the chosen language to a SwiftUI tree and refreshes it when the choice changes.
struct LocalizedRoot<Content: View>: View {
    @Environment(AppEnvironment.self) private var env
    @ViewBuilder var content: Content

    var body: some View {
        let _ = env.prefsVersion
        content.environment(\.locale, AppLanguage.locale)
    }
}
