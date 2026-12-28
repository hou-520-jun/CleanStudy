import Foundation

/// Persists non-sensitive app preferences in App Group UserDefaults.
public final class SettingsStore: @unchecked Sendable {
    private let defaults: UserDefaults

    private enum Keys {
        static let translationEngine = "cleanstudy.translationEngine"
        static let displayMode = "cleanstudy.displayMode"
        static let autoCopyTranslation = "cleanstudy.autoCopyTranslation"
        static let aiConfig = "cleanstudy.aiProviderConfig"
    }

    public init(defaults: UserDefaults = AppGroupConfig.sharedDefaults) {
        self.defaults = defaults
    }

    public var translationEngine: TranslationEngineKind {
        get {
            guard let raw = defaults.string(forKey: Keys.translationEngine),
                  let value = TranslationEngineKind(rawValue: raw) else {
                return .appleOnDevice
            }
            return value
        }
        set {
            defaults.set(newValue.rawValue, forKey: Keys.translationEngine)
        }
    }

    public var displayMode: DisplayMode {
        get {
            guard let raw = defaults.string(forKey: Keys.displayMode),
                  let value = DisplayMode(rawValue: raw) else {
                return .bilingual
            }
            return value
        }
        set {
            defaults.set(newValue.rawValue, forKey: Keys.displayMode)
        }
    }

    public var autoCopyTranslation: Bool {
        get { defaults.bool(forKey: Keys.autoCopyTranslation) }
        set { defaults.set(newValue, forKey: Keys.autoCopyTranslation) }
    }

    public var aiProviderConfig: AIProviderConfig {
        get {
            guard let data = defaults.data(forKey: Keys.aiConfig),
                  let config = try? JSONDecoder().decode(AIProviderConfig.self, from: data) else {
                return AIProviderConfig()
            }
            return config
        }
        set {
            if let data = try? JSONEncoder().encode(newValue) {
                defaults.set(data, forKey: Keys.aiConfig)
            }
        }
    }
}
