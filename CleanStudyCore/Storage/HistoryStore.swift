import Foundation
import Darwin

private enum HistoryStoreLockRegistry {
    private static let registryLock = NSLock()
    private static var pathLocks: [String: NSLock] = [:]

    static func lock(forPath path: String) -> NSLock {
        registryLock.lock()
        defer { registryLock.unlock() }
        if let existing = pathLocks[path] {
            return existing
        }
        let created = NSLock()
        pathLocks[path] = created
        return created
    }
}

/// Local JSON persistence for recent study records (up to 200 items).
/// Uses per-path NSLock + POSIX flock to guarantee atomic read-modify-write transactions
/// across threads and extension/intent processes without NSFileCoordinator overhead.
public final class HistoryStore: @unchecked Sendable {
    private let fileURL: URL
    private let lockFileURL: URL
    private let fileManager: FileManager
    private let maxRecords: Int

    public init(
        baseDirectory: URL? = nil,
        fileManager: FileManager = .default,
        maxRecords: Int = 200
    ) {
        self.fileManager = fileManager
        self.maxRecords = maxRecords
        let dir = baseDirectory ?? AppGroupConfig.containerDirectory(fileManager: fileManager)
        let historyDir = dir.appendingPathComponent("CleanStudyHistory", isDirectory: true)
        self.fileURL = historyDir.appendingPathComponent("history.json")
        self.lockFileURL = historyDir.appendingPathComponent("history.json.lock")
    }

    public func load() -> [StudyRecord] {
        guard fileManager.fileExists(atPath: fileURL.path) else {
            return []
        }
        return (try? withFileLock(exclusive: false) {
            loadUnlocked()
        }) ?? []
    }

    public func save(_ records: [StudyRecord]) throws {
        _ = try withFileLock(exclusive: true) {
            try saveUnlocked(records)
        }
    }

    @discardableResult
    public func upsert(_ record: StudyRecord) throws -> [StudyRecord] {
        try mutate { current in
            if let index = current.firstIndex(where: { $0.id == record.id }) {
                current[index] = record
            } else {
                current.insert(record, at: 0)
            }
            return true
        }
    }

    @discardableResult
    public func delete(id: UUID) throws -> [StudyRecord] {
        try mutate { current in
            let originalCount = current.count
            current.removeAll { $0.id == id }
            return current.count != originalCount
        }
    }

    @discardableResult
    public func togglePin(id: UUID) throws -> [StudyRecord] {
        try mutate { current in
            guard let index = current.firstIndex(where: { $0.id == id }) else {
                return false
            }
            current[index].isPinned.toggle()
            current[index].updatedAt = Date()
            return true
        }
    }

    @discardableResult
    public func appendMessage(_ message: QAMessage, to recordID: UUID) throws -> [StudyRecord] {
        try mutate { current in
            guard let index = current.firstIndex(where: { $0.id == recordID }) else {
                return false
            }
            current[index].qaMessages.append(message)
            current[index].updatedAt = Date()
            return true
        }
    }

    @discardableResult
    public func updateMessageTrustLevel(
        recordID: UUID,
        messageID: UUID,
        trustLevel: KnowledgeTrustLevel
    ) throws -> [StudyRecord] {
        try mutate { current in
            guard let rIdx = current.firstIndex(where: { $0.id == recordID }),
                  let mIdx = current[rIdx].qaMessages.firstIndex(where: { $0.id == messageID }) else {
                return false
            }
            current[rIdx].qaMessages[mIdx].trustLevel = trustLevel
            current[rIdx].updatedAt = Date()
            return true
        }
    }

    @discardableResult
    public func updateTaskContext(
        recordID: UUID,
        goal: String,
        confirmedSummary: String
    ) throws -> [StudyRecord] {
        try mutate { current in
            guard let index = current.firstIndex(where: { $0.id == recordID }) else {
                return false
            }
            current[index].taskGoal = goal
            current[index].confirmedSummary = confirmedSummary
            current[index].updatedAt = Date()
            return true
        }
    }

    public func clearAll() throws {
        try save([])
    }

    public func search(records: [StudyRecord], query: String) -> [StudyRecord] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return records }
        return records.filter { record in
            record.title.localizedCaseInsensitiveContains(trimmed)
                || record.fullOriginalText.localizedCaseInsensitiveContains(trimmed)
                || record.fullTranslatedText.localizedCaseInsensitiveContains(trimmed)
                || record.qaMessages.contains { $0.content.localizedCaseInsensitiveContains(trimmed) }
        }
    }

    private func mutate(_ transform: (inout [StudyRecord]) -> Bool) throws -> [StudyRecord] {
        try withFileLock(exclusive: true) {
            var current = loadUnlocked()
            if transform(&current) {
                return try saveUnlocked(current)
            }
            return Array(sortRecords(current).prefix(maxRecords))
        }
    }

    private func loadUnlocked() -> [StudyRecord] {
        guard fileManager.fileExists(atPath: fileURL.path),
              let data = try? Data(contentsOf: fileURL) else {
            return []
        }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let decoded = (try? decoder.decode([StudyRecord].self, from: data)) ?? []
        return sortRecords(decoded)
    }

    @discardableResult
    private func saveUnlocked(_ records: [StudyRecord]) throws -> [StudyRecord] {
        let directory = fileURL.deletingLastPathComponent()
        if !fileManager.fileExists(atPath: directory.path) {
            try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
        }
        let sorted = Array(sortRecords(records).prefix(maxRecords))
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode(sorted)
        try data.write(to: fileURL, options: .atomic)
        return sorted
    }

    private func withFileLock<T>(exclusive: Bool, _ body: () throws -> T) throws -> T {
        let directory = lockFileURL.deletingLastPathComponent()
        if !fileManager.fileExists(atPath: directory.path) {
            try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
        }

        let canonicalPath = lockFileURL.standardizedFileURL.path
        let processLock = HistoryStoreLockRegistry.lock(forPath: canonicalPath)
        processLock.lock()
        defer { processLock.unlock() }

        let fd = open(canonicalPath, O_CREAT | O_RDWR, S_IRUSR | S_IWUSR)
        guard fd >= 0 else {
            throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
        }
        defer { close(fd) }

        let operation = exclusive ? LOCK_EX : LOCK_SH
        while flock(fd, operation) != 0 {
            if errno == EINTR { continue }
            throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
        }
        defer { _ = flock(fd, LOCK_UN) }

        return try body()
    }

    private func sortRecords(_ records: [StudyRecord]) -> [StudyRecord] {
        records.sorted { lhs, rhs in
            if lhs.isPinned != rhs.isPinned {
                return lhs.isPinned && !rhs.isPinned
            }
            return lhs.updatedAt > rhs.updatedAt
        }
    }
}
