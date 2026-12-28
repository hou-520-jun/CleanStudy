import Foundation

public struct PendingCapturePayload: Codable, Equatable, Sendable {
    public enum Kind: String, Codable, Sendable {
        case image
        case text
        case clipboard
    }

    public var id: UUID
    public var kind: Kind
    public var source: CaptureSource
    public var createdAt: Date
    public var imageFilename: String?
    public var text: String?

    public init(
        id: UUID = UUID(),
        kind: Kind,
        source: CaptureSource,
        createdAt: Date = Date(),
        imageFilename: String? = nil,
        text: String? = nil
    ) {
        self.id = id
        self.kind = kind
        self.source = source
        self.createdAt = createdAt
        self.imageFilename = imageFilename
        self.text = text
    }
}

/// File-backed App Group inbox shared by CleanStudy app, AppIntents, and Share Extension.
public final class AppGroupInbox: @unchecked Sendable {
    private let baseDirectory: URL
    private let fileManager: FileManager
    private let payloadFilename = "pending_capture.json"

    public init(
        baseDirectory: URL? = nil,
        fileManager: FileManager = .default
    ) {
        self.fileManager = fileManager
        let root = baseDirectory ?? AppGroupConfig.containerDirectory(fileManager: fileManager)
        self.baseDirectory = root.appendingPathComponent("CleanStudyInbox", isDirectory: true)
    }

    private var payloadURL: URL {
        baseDirectory.appendingPathComponent(payloadFilename)
    }

    private func ensureDirectory() throws {
        if !fileManager.fileExists(atPath: baseDirectory.path) {
            try fileManager.createDirectory(at: baseDirectory, withIntermediateDirectories: true)
        }
    }

    @discardableResult
    public func saveImageCapture(_ imageData: Data, source: CaptureSource) throws -> PendingCapturePayload {
        try ensureDirectory()
        let filename = "capture_\(UUID().uuidString).jpg"
        let fileURL = baseDirectory.appendingPathComponent(filename)
        try imageData.write(to: fileURL, options: .atomic)

        let payload = PendingCapturePayload(
            kind: .image,
            source: source,
            imageFilename: filename,
            text: nil
        )
        let encoded = try JSONEncoder().encode(payload)
        try encoded.write(to: payloadURL, options: .atomic)
        return payload
    }

    @discardableResult
    public func saveTextCapture(_ text: String, source: CaptureSource) throws -> PendingCapturePayload {
        try ensureDirectory()
        let payload = PendingCapturePayload(
            kind: .text,
            source: source,
            imageFilename: nil,
            text: text
        )
        let encoded = try JSONEncoder().encode(payload)
        try encoded.write(to: payloadURL, options: .atomic)
        return payload
    }

    @discardableResult
    public func saveClipboardRequest(source: CaptureSource = .clipboard) throws -> PendingCapturePayload {
        try ensureDirectory()
        let payload = PendingCapturePayload(
            kind: .clipboard,
            source: source,
            imageFilename: nil,
            text: nil
        )
        let encoded = try JSONEncoder().encode(payload)
        try encoded.write(to: payloadURL, options: .atomic)
        return payload
    }

    public func consumePendingCapture() -> PendingCapturePayload? {
        guard fileManager.fileExists(atPath: payloadURL.path),
              let data = try? Data(contentsOf: payloadURL),
              let payload = try? JSONDecoder().decode(PendingCapturePayload.self, from: data) else {
            return nil
        }
        try? fileManager.removeItem(at: payloadURL)
        return payload
    }

    public func loadImageData(filename: String, deleteAfterRead: Bool = true) -> Data? {
        let fileURL = baseDirectory.appendingPathComponent(filename)
        guard fileManager.fileExists(atPath: fileURL.path),
              let data = try? Data(contentsOf: fileURL) else {
            return nil
        }
        if deleteAfterRead {
            try? fileManager.removeItem(at: fileURL)
        }
        return data
    }
}
