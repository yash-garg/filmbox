import Foundation
import UniformTypeIdentifiers

public enum ExportScope: String, Codable, CaseIterable, Sendable, Identifiable {
    case current
    case kept
    case allEdited

    public var id: String { rawValue }
}

public enum ExportFormat: String, Codable, CaseIterable, Sendable, Identifiable {
    case jpeg
    case heif
    case png

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .jpeg: return "JPEG"
        case .heif: return "HEIF"
        case .png: return "PNG"
        }
    }

    public var subtitle: String {
        switch self {
        case .jpeg: return "Plays everywhere. Great balance of size and quality."
        case .heif: return "Smaller files, native on Apple devices."
        case .png: return "Lossless, largest files."
        }
    }

    public var fileExtension: String {
        switch self {
        case .jpeg: return "jpg"
        case .heif: return "heic"
        case .png: return "png"
        }
    }

    public var utType: UTType {
        switch self {
        case .jpeg: return .jpeg
        case .heif: return .heic
        case .png: return .png
        }
    }

    public var supportsQuality: Bool {
        self != .png
    }
}

public enum ExportQuality: String, Codable, CaseIterable, Sendable, Identifiable {
    case best
    case good
    case small

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .best: return "Best"
        case .good: return "Good"
        case .small: return "Small"
        }
    }

    public var compressionFactor: Double {
        switch self {
        case .best: return 0.95
        case .good: return 0.85
        case .small: return 0.72
        }
    }
}

public struct ExportSettings: Equatable, Codable, Sendable {
    public static let sizeSteps: [Int?] = [1200, 2048, 3000, 4000, nil]

    public var scope: ExportScope
    public var format: ExportFormat
    public var quality: ExportQuality
    public var maxLongEdge: Int?
    public var removeLocation: Bool

    public init(
        scope: ExportScope = .current,
        format: ExportFormat = .jpeg,
        quality: ExportQuality = .best,
        maxLongEdge: Int? = nil,
        removeLocation: Bool = true
    ) {
        self.scope = scope
        self.format = format
        self.quality = quality
        self.maxLongEdge = maxLongEdge
        self.removeLocation = removeLocation
    }
}
