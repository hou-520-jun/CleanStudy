import Foundation

/// Local JSON persistence for recent study records (up to 200 items).
public final class HistoryStore: @unchecked Sendable {
    private let fileURL: URL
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
        self.fileURL = dir.appendingPathComponent("CleanStudyHistory", isDirectory: true)
            .appendingPathComponent("history.json")
    }

    public func load() -> [StudyRecord] {
        guard fileManager.fileExists(atPath: fileURL.path),
              let data = try? Data(contentsOf: fileURL) else {
            return []
        }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let decoded = (try? decoder.decode([StudyRecord].self, from: data)) ?? []
        return sortRecords(decoded)
    }

    public func save(_ records: [StudyRecord]) throws {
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
    }

    @discardableResult
    public func upsert(_ record: StudyRecord) throws -> [StudyRecord] {
        var current = load()
        if let index = current.firstIndex(where: { $0.id == record.id }) {
            current[index] = record
        } else {
            current.insert(record, at: 0)
        }
        try save(current)
        return Array(sortRecords(current).prefix(maxRecords))
    }

    @discardableResult
    public func delete(id: UUID) throws -> [StudyRecord] {
        var current = load()
        current.removeAll { $0.id == id }
        try save(current)
        return current
    }

    @discardableResult
    public func togglePin(id: UUID) throws -> [StudyRecord] {
        var current = load()
        if let index = current.firstIndex(where: { $0.id == id }) {
            current[index].isPinned.toggle()
            current[index].updatedAt = Date()
        }
        try save(current)
        return sortRecords(current)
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

    private func sortRecords(_ records: [StudyRecord]) -> [StudyRecord] {
        records.sorted { lhs, rhs in
            if lhs.isPinned != rhs.isPinned {
                return lhs.isPinned && !rhs.isPinned
            }
            return lhs.updatedAt > rhs.updatedAt
        }
    }
}
