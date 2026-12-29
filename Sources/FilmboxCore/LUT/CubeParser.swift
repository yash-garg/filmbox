import Foundation

public enum CubeParserError: Error, Equatable, Sendable {
    case missingSize
    case unsupportedSize(Int)
    case invalidDataCount(expected: Int, actual: Int)
    case malformedLine(Int)
}

public enum CubeParser {
    public static func parse(_ text: String, fallbackTitle: String) throws -> ColorCube {
        var title = fallbackTitle
        var size: Int?
        var domainMin: (Float, Float, Float) = (0, 0, 0)
        var domainMax: (Float, Float, Float) = (1, 1, 1)
        var floats: [Float] = []

        let lines = text.split(whereSeparator: \.isNewline)
        for (idx, rawLine) in lines.enumerated() {
            let line = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            if line.isEmpty || line.hasPrefix("#") { continue }

            if line.hasPrefix("TITLE") {
                let rest = line.dropFirst("TITLE".count).trimmingCharacters(in: .whitespaces)
                let unquoted = rest.trimmingCharacters(in: CharacterSet(charactersIn: "\""))
                if !unquoted.isEmpty { title = unquoted }
                continue
            }
            if line.hasPrefix("LUT_3D_SIZE") {
                let parts = line.split(whereSeparator: \.isWhitespace)
                guard parts.count >= 2, let n = Int(parts[1]) else {
                    throw CubeParserError.malformedLine(idx + 1)
                }
                guard (2 ... 64).contains(n) else {
                    throw CubeParserError.unsupportedSize(n)
                }
                size = n
                floats.reserveCapacity(n * n * n * 4)
                continue
            }
            if line.hasPrefix("DOMAIN_MIN") {
                let parts = line.split(whereSeparator: \.isWhitespace)
                guard parts.count >= 4,
                      let r = Float(parts[1]), let g = Float(parts[2]), let b = Float(parts[3]),
                      r.isFinite, g.isFinite, b.isFinite
                else {
                    throw CubeParserError.malformedLine(idx + 1)
                }
                domainMin = (r, g, b)
                continue
            }
            if line.hasPrefix("DOMAIN_MAX") {
                let parts = line.split(whereSeparator: \.isWhitespace)
                guard parts.count >= 4,
                      let r = Float(parts[1]), let g = Float(parts[2]), let b = Float(parts[3]),
                      r.isFinite, g.isFinite, b.isFinite
                else {
                    throw CubeParserError.malformedLine(idx + 1)
                }
                domainMax = (r, g, b)
                continue
            }
            if line.hasPrefix("LUT_1D_SIZE") || line.hasPrefix("LUT_3D_INPUT_RANGE") {
                continue
            }

            let parts = line.split(whereSeparator: \.isWhitespace)
            guard parts.count >= 3,
                  let r = Float(parts[0]), let g = Float(parts[1]), let b = Float(parts[2]),
                  r.isFinite, g.isFinite, b.isFinite
            else {
                throw CubeParserError.malformedLine(idx + 1)
            }

            let normR = normalize(r, min: domainMin.0, max: domainMax.0)
            let normG = normalize(g, min: domainMin.1, max: domainMax.1)
            let normB = normalize(b, min: domainMin.2, max: domainMax.2)

            floats.append(normR)
            floats.append(normG)
            floats.append(normB)
            floats.append(1.0)
        }

        guard let dim = size else {
            throw CubeParserError.missingSize
        }
        let expectedTriples = dim * dim * dim
        let actualTriples = floats.count / 4
        guard actualTriples == expectedTriples else {
            throw CubeParserError.invalidDataCount(expected: expectedTriples, actual: actualTriples)
        }

        let data = floats.withUnsafeBufferPointer { Data(buffer: $0) }
        return ColorCube(dimension: dim, title: title, rgbaFloatData: data)
    }

    private static func normalize(_ value: Float, min lo: Float, max hi: Float) -> Float {
        let span = hi - lo
        let scaled = span > 1e-6 ? (value - lo) / span : value
        return Swift.min(Swift.max(scaled, 0.0), 1.0)
    }
}

public struct CustomLUTStore: Sendable {
    public static var directoryURL: URL {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        return appSupport
            .appendingPathComponent("Filmbox", isDirectory: true)
            .appendingPathComponent("LUTs", isDirectory: true)
    }

    public static func listCustomLooks() -> [LookID] {
        guard let files = try? FileManager.default.contentsOfDirectory(
            at: directoryURL,
            includingPropertiesForKeys: nil,
            options: [.skipsHiddenFiles]
        ) else {
            return []
        }
        return files
            .filter { $0.pathExtension.lowercased() == "cube" }
            .sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
            .map { url in
                let name = url.deletingPathExtension().lastPathComponent
                return .custom(name: name, fileName: url.lastPathComponent)
            }
    }

    public static func importCube(from sourceURL: URL) throws -> LookID {
        let text = try String(contentsOf: sourceURL, encoding: .utf8)
        let fallbackName = sourceURL.deletingPathExtension().lastPathComponent
        let cube = try CubeParser.parse(text, fallbackTitle: fallbackName)

        try FileManager.default.createDirectory(at: directoryURL, withIntermediateDirectories: true)
        let destFileName = sourceURL.lastPathComponent
        let destURL = directoryURL.appendingPathComponent(destFileName)
        if FileManager.default.fileExists(atPath: destURL.path) {
            try FileManager.default.removeItem(at: destURL)
        }
        try FileManager.default.copyItem(at: sourceURL, to: destURL)
        return .custom(name: cube.title, fileName: destFileName)
    }

    public static func loadCube(fileName: String) throws -> ColorCube {
        let url = directoryURL.appendingPathComponent(fileName)
        let text = try String(contentsOf: url, encoding: .utf8)
        let fallbackName = url.deletingPathExtension().lastPathComponent
        return try CubeParser.parse(text, fallbackTitle: fallbackName)
    }
}
