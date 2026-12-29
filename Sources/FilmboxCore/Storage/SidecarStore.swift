import Foundation

public struct SidecarStore: Sendable {
    private struct Payload: Codable {
        var version: Int = 1
        var edits: [String: PhotoEdit]
    }

    public static func sidecarURL(for folderURL: URL) -> URL {
        folderURL
            .appendingPathComponent(".filmbox", isDirectory: true)
            .appendingPathComponent("edits.json")
    }

    public static func load(from folderURL: URL) -> [String: PhotoEdit] {
        let url = sidecarURL(for: folderURL)
        guard let data = try? Data(contentsOf: url) else {
            return [:]
        }
        let decoder = JSONDecoder()
        guard let payload = try? decoder.decode(Payload.self, from: data) else {
            return [:]
        }
        return payload.edits
    }

    public static func save(_ edits: [String: PhotoEdit], to folderURL: URL) throws {
        let url = sidecarURL(for: folderURL)
        let dir = url.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)

        let nonDefault = edits.filter { _, edit in
            edit != .default
        }
        let payload = Payload(version: 1, edits: nonDefault)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(payload)
        try data.write(to: url, options: .atomic)
    }
}
