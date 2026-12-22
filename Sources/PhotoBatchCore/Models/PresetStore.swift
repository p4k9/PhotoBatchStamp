import Foundation

/// A named user-saved `BatchEditPreset` persisted on disk as JSON.
public struct SavedPreset: Identifiable, Codable, Equatable, Hashable, Sendable {
    public let id: UUID
    public var name: String
    public var createdAt: Date
    public var preset: BatchEditPreset

    public init(
        id: UUID = UUID(),
        name: String,
        createdAt: Date = Date(),
        preset: BatchEditPreset
    ) {
        self.id = id
        self.name = name
        self.createdAt = createdAt
        self.preset = preset
    }
}

/// Manages persistence and JSON import/export of custom `SavedPreset`s.
public struct PresetStore: Sendable {
    public let directoryURL: URL

    public init(directoryURL: URL = PresetStore.defaultDirectoryURL()) {
        self.directoryURL = directoryURL
    }

    public static func defaultDirectoryURL() -> URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        return base
            .appendingPathComponent("PhotoBatchStamp", isDirectory: true)
            .appendingPathComponent("Presets", isDirectory: true)
    }

    /// Loads all saved presets sorted newest first.
    public func loadAll() -> [SavedPreset] {
        guard let urls = try? FileManager.default.contentsOfDirectory(
            at: directoryURL,
            includingPropertiesForKeys: nil,
            options: [.skipsHiddenFiles]
        ) else {
            return []
        }

        let decoder = makeDecoder()
        var presets: [SavedPreset] = []
        for url in urls where url.pathExtension.lowercased() == "json" {
            if let data = try? Data(contentsOf: url),
               let saved = try? decoder.decode(SavedPreset.self, from: data) {
                presets.append(saved)
            }
        }
        return presets.sorted { $0.createdAt > $1.createdAt }
    }

    /// Saves or updates a `SavedPreset` in the store directory.
    public func save(_ savedPreset: SavedPreset) throws {
        try FileManager.default.createDirectory(at: directoryURL, withIntermediateDirectories: true)
        let fileURL = fileURL(for: savedPreset.id)
        let data = try makeEncoder().encode(savedPreset)
        try data.write(to: fileURL, options: [.atomic])
    }

    /// Deletes a saved preset by ID.
    public func delete(id: UUID) throws {
        let url = fileURL(for: id)
        if FileManager.default.fileExists(atPath: url.path) {
            try FileManager.default.removeItem(at: url)
        }
    }

    /// Exports a `SavedPreset` to an arbitrary shareable JSON file URL.
    public func exportPreset(_ savedPreset: SavedPreset, to url: URL) throws {
        let parent = url.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: parent, withIntermediateDirectories: true)
        let data = try makeEncoder().encode(savedPreset)
        try data.write(to: url, options: [.atomic])
    }

    /// Imports a `SavedPreset` (or raw `BatchEditPreset`) JSON file and persists it into the store.
    public func importPreset(from url: URL) throws -> SavedPreset {
        let data = try Data(contentsOf: url)
        let decoder = makeDecoder()
        let imported: SavedPreset
        if let saved = try? decoder.decode(SavedPreset.self, from: data) {
            // Assign fresh ID to avoid clobbering an existing local preset on re-import.
            imported = SavedPreset(id: UUID(), name: saved.name, createdAt: Date(), preset: saved.preset)
        } else {
            let rawPreset = try decoder.decode(BatchEditPreset.self, from: data)
            let fallbackName = url.deletingPathExtension().lastPathComponent
            imported = SavedPreset(id: UUID(), name: fallbackName, createdAt: Date(), preset: rawPreset)
        }
        try save(imported)
        return imported
    }

    private func fileURL(for id: UUID) -> URL {
        directoryURL.appendingPathComponent("\(id.uuidString).json")
    }

    private func makeEncoder() -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }

    private func makeDecoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }
}
