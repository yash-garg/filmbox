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
		case .jpeg: "JPEG"
		case .heif: "HEIF"
		case .png: "PNG"
		}
	}

	public var subtitle: String {
		switch self {
		case .jpeg: "Plays everywhere. Great balance of size and quality."
		case .heif: "Smaller files, native on Apple devices."
		case .png: "Lossless, largest files."
		}
	}

	public var fileExtension: String {
		switch self {
		case .jpeg: "jpg"
		case .heif: "heic"
		case .png: "png"
		}
	}

	public var utType: UTType {
		switch self {
		case .jpeg: .jpeg
		case .heif: .heic
		case .png: .png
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
		case .best: "Best"
		case .good: "Good"
		case .small: "Small"
		}
	}

	public var compressionFactor: Double {
		switch self {
		case .best: 0.95
		case .good: 0.85
		case .small: 0.72
		}
	}
}

public struct ExportSizePreset: Equatable, Hashable, Sendable {
	public let label: String
	public let maxLongEdge: Int?

	public static let all: [ExportSizePreset] = [
		ExportSizePreset(label: "1080p", maxLongEdge: 1920),
		ExportSizePreset(label: "2K", maxLongEdge: 2560),
		ExportSizePreset(label: "4K", maxLongEdge: 3840),
		ExportSizePreset(label: "Full", maxLongEdge: nil),
	]
}

public enum ExportBorderStyle: String, Codable, CaseIterable, Sendable, Identifiable {
	case none
	case white
	case warmPaper
	case obsidian

	public var id: String { rawValue }

	public var displayName: String {
		switch self {
		case .none: "None"
		case .white: "White"
		case .warmPaper: "Paper"
		case .obsidian: "Dark"
		}
	}
}

public struct ExportSettings: Equatable, Codable, Sendable {
	public static let sizeSteps: [Int?] = ExportSizePreset.all.map(\.maxLongEdge)

	public var scope: ExportScope
	public var format: ExportFormat
	public var quality: ExportQuality
	public var maxLongEdge: Int?
	public var removeLocation: Bool
	public var borderStyle: ExportBorderStyle
	public var includeExifCaption: Bool

	public init(
		scope: ExportScope = .current,
		format: ExportFormat = .png,
		quality: ExportQuality = .best,
		maxLongEdge: Int? = nil,
		removeLocation: Bool = false,
		borderStyle: ExportBorderStyle = .none,
		includeExifCaption: Bool = false
	) {
		self.scope = scope
		self.format = format
		self.quality = quality
		self.maxLongEdge = maxLongEdge
		self.removeLocation = removeLocation
		self.borderStyle = borderStyle
		self.includeExifCaption = includeExifCaption
	}
}
