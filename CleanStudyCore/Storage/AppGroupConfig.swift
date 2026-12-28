import Foundation

public enum AppGroupConfig {
    public static let suiteName = "group.com.cleanstudy.shared"
    public static let urlScheme = "cleanstudy"
    public static let inboxURLHost = "inbox"

    public static var sharedDefaults: UserDefaults {
        UserDefaults(suiteName: suiteName) ?? .standard
    }

    public static func containerDirectory(fileManager: FileManager = .default) -> URL {
        if let groupURL = fileManager.containerURL(forSecurityApplicationGroupIdentifier: suiteName) {
            return groupURL
        }
        return fileManager.urls(for: .documentDirectory, in: .userDomainMask).first
            ?? fileManager.temporaryDirectory
    }

    public static var inboxURL: URL {
        URL(string: "\(urlScheme)://\(inboxURLHost)")!
    }
}
