import Foundation

public struct EditHistoryEntry: Identifiable, Equatable, Codable, Sendable {
	public let id: UUID
	public let timestamp: Date
	public let label: String
	public let snapshot: PhotoEdit

	public init(id: UUID = UUID(), timestamp: Date = Date(), label: String, snapshot: PhotoEdit) {
		self.id = id
		self.timestamp = timestamp
		self.label = label
		self.snapshot = snapshot
	}
}

public struct NamedVersion: Identifiable, Equatable, Codable, Sendable {
	public let id: UUID
	public var name: String
	public let createdAt: Date
	public let snapshot: PhotoEdit

	public init(id: UUID = UUID(), name: String, createdAt: Date = Date(), snapshot: PhotoEdit) {
		self.id = id
		self.name = name
		self.createdAt = createdAt
		self.snapshot = snapshot
	}
}

public struct PhotoHistory: Equatable, Codable, Sendable {
	public var entries: [EditHistoryEntry]
	public var currentIndex: Int
	public var versions: [NamedVersion]

	public init(
		entries: [EditHistoryEntry] = [EditHistoryEntry(label: "Original", snapshot: .default)],
		currentIndex: Int = 0,
		versions: [NamedVersion] = []
	) {
		let safeEntries = entries.isEmpty ? [EditHistoryEntry(label: "Original", snapshot: .default)] : entries
		self.entries = safeEntries
		self.currentIndex = min(max(currentIndex, 0), safeEntries.count - 1)
		self.versions = versions
	}

	public var canUndo: Bool {
		currentIndex > 0
	}

	public var canRedo: Bool {
		currentIndex + 1 < entries.count
	}
}

public enum EditDiffDescriber {
	public static func describe(from before: PhotoEdit, to after: PhotoEdit) -> String {
		if !after.hasEdits, before.hasEdits {
			return "Reset all"
		}
		if before.look != after.look {
			if before.light != after.light {
				return "Look → \(after.look.displayName)"
			}
			return "Look → \(after.look.displayName)"
		}
		if abs(before.lookStrength - after.lookStrength) > 0.005 {
			return "Strength \(Int((after.lookStrength * 100).rounded()))%"
		}
		if before.grain != after.grain {
			return "Grain → \(after.grain.displayName)"
		}
		if abs(before.halation - after.halation) > 0.5 {
			return "Halation \(Int(after.halation.rounded()))%"
		}
		if before.rawFlat != after.rawFlat {
			return after.rawFlat ? "RAW → Flat" : "RAW → Standard"
		}
		if before.hdrEnabled != after.hdrEnabled {
			return after.hdrEnabled ? "HDR → On" : "HDR → Off"
		}
		if before.colorSpace != after.colorSpace {
			return "Color → \(after.colorSpace.displayName)"
		}
		if before.spots.count != after.spots.count {
			if after.spots.isEmpty { return "Clear spots" }
			if after.spots.count > before.spots.count {
				return "Spot heal #\(after.spots.count)"
			}
			return "Remove spot"
		}
		if before.crop != after.crop {
			if after.crop.isIdentity { return "Reset crop" }
			if before.crop.quarterTurnsCCW != after.crop.quarterTurnsCCW { return "Rotate 90°" }
			if before.crop.flippedHorizontal != after.crop.flippedHorizontal { return "Flip horizontal" }
			if abs(before.crop.straightenDegrees - after.crop.straightenDegrees) > 0.05 {
				return String(format: "Straighten %+.1f°", after.crop.straightenDegrees)
			}
			if before.crop.aspect != after.crop.aspect {
				return "Crop \(after.crop.aspect.displayName)"
			}
			return "Adjust crop"
		}
		if before.light != after.light {
			if after.light.isIdentity { return "Reset light" }
			return describeLightDiff(from: before.light, to: after.light)
		}
		if before.kept != after.kept {
			return after.kept ? "Marked Kept" : "Unmarked Kept"
		}
		return "Edit"
	}

	private static func describeLightDiff(from b: LightSettings, to a: LightSettings) -> String {
		var changes: [String] = []
		if abs(b.exposure - a.exposure) > 0.005 {
			changes.append(String(format: "Exposure %+.2f EV", a.exposure))
		}
		if abs(b.warmth - a.warmth) > 0.5 || abs(b.tint - a.tint) > 0.5 {
			if abs(b.warmth - a.warmth) > 0.5, abs(b.tint - a.tint) > 0.5 {
				changes.append("White balance")
			} else if abs(b.warmth - a.warmth) > 0.5 {
				changes.append("Temp \(signed(a.warmth))")
			} else {
				changes.append("Tint \(signed(a.tint))")
			}
		}
		if abs(b.contrast - a.contrast) > 0.5 { changes.append("Contrast \(signed(a.contrast))") }
		if abs(b.highlights - a.highlights) > 0.5 { changes.append("Highlights \(signed(a.highlights))") }
		if abs(b.shadows - a.shadows) > 0.5 { changes.append("Shadows \(signed(a.shadows))") }
		if abs(b.whites - a.whites) > 0.5 { changes.append("Whites \(signed(a.whites))") }
		if abs(b.blacks - a.blacks) > 0.5 { changes.append("Blacks \(signed(a.blacks))") }
		if abs(b.vibrance - a.vibrance) > 0.5 { changes.append("Vibrance \(signed(a.vibrance))") }
		if abs(b.saturation - a.saturation) > 0.5 { changes.append("Saturation \(signed(a.saturation))") }
		if abs(b.clarity - a.clarity) > 0.5 { changes.append("Clarity \(signed(a.clarity))") }
		if abs(b.sharpness - a.sharpness) > 0.5 { changes.append("Sharpness \(Int(a.sharpness.rounded()))") }
		if abs(b.vignette - a.vignette) > 0.5 { changes.append("Vignette \(signed(a.vignette))") }
		if abs(b.subjectExposure - a.subjectExposure) > 0.005 {
			changes.append(String(format: "Subject %+.2f EV", a.subjectExposure))
		}
		if abs(b.backgroundDim - a.backgroundDim) > 0.005 {
			changes.append(String(format: "Background %+.2f EV", a.backgroundDim))
		}

		if changes.count == 1 { return changes[0] }
		if changes.count > 1 { return "Light (\(changes.count) changes)" }
		return "Adjust light"
	}

	private static func signed(_ v: Double) -> String {
		let r = Int(v.rounded())
		return r > 0 ? "+\(r)" : "\(r)"
	}
}
