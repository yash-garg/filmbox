import Foundation

public struct CopiedLook: Equatable, Sendable {
	public let look: LookID
	public let lookStrength: Double
	public let grain: GrainLevel
	public let light: LightSettings

	public init(look: LookID, lookStrength: Double, grain: GrainLevel, light: LightSettings) {
		self.look = look
		self.lookStrength = lookStrength
		self.grain = grain
		self.light = light
	}
}

public enum PhotoFilter: String, CaseIterable, Sendable, Identifiable {
	case all
	case kept
	case unkept
	case edited
	case unedited
	case rawOnly

	public var id: String { rawValue }

	public var displayName: String {
		switch self {
		case .all: "All"
		case .kept: "Kept"
		case .unkept: "Not kept"
		case .edited: "Edited"
		case .unedited: "Unedited"
		case .rawOnly: "RAW only"
		}
	}
}

public struct PhotoSessionState: Sendable {
	public var items: [PhotoItem]
	public var edits: [String: PhotoEdit]
	public var histories: [String: PhotoHistory]
	public var selectedID: String?
	public var selectedIDs: Set<String>
	public var selectionAnchorID: String?
	public var filter: PhotoFilter = .all
	public var copiedLook: CopiedLook?

	private let maxHistoryDepth = 50

	public init(
		items: [PhotoItem] = [],
		edits: [String: PhotoEdit] = [:],
		histories: [String: PhotoHistory] = [:],
		selectedID: String? = nil
	) {
		self.items = items
		self.edits = edits
		self.histories = histories
		let initialID = selectedID ?? items.first?.id
		self.selectedID = initialID
		selectedIDs = initialID.map { [$0] } ?? []
		selectionAnchorID = initialID
	}

	public var visibleItems: [PhotoItem] {
		items(matching: filter)
	}

	public func items(matching filter: PhotoFilter) -> [PhotoItem] {
		switch filter {
		case .all: items
		case .kept: items.filter { edit(for: $0.id).kept }
		case .unkept: items.filter { !edit(for: $0.id).kept }
		case .edited: items.filter { edit(for: $0.id).hasEdits }
		case .unedited: items.filter { !edit(for: $0.id).hasEdits }
		case .rawOnly: items.filter(\.isRAW)
		}
	}

	public func count(for filter: PhotoFilter) -> Int {
		items(matching: filter).count
	}

	public var selectedItem: PhotoItem? {
		guard let id = selectedID else { return nil }
		return items.first { $0.id == id }
	}

	public var selectedItems: [PhotoItem] {
		let visible = visibleItems
		let ids = selectedIDs
		if !ids.isEmpty {
			let matched = visible.filter { ids.contains($0.id) }
			if !matched.isEmpty { return matched }
		}
		if let id = selectedID, let item = visible.first(where: { $0.id == id }) {
			return [item]
		}
		return []
	}

	public var selectedCount: Int {
		selectedItems.count
	}

	public mutating func selectSingle(id: String) {
		selectedID = id
		selectedIDs = [id]
		selectionAnchorID = id
	}

	public mutating func toggleSelection(id: String) {
		if selectedIDs.contains(id) {
			guard selectedIDs.count > 1 else { return }
			selectedIDs.remove(id)
			if selectedID == id {
				selectedID = visibleItems.first(where: { selectedIDs.contains($0.id) })?.id
					?? items.first(where: { selectedIDs.contains($0.id) })?.id
			}
			if selectionAnchorID == id {
				selectionAnchorID = selectedID
			}
		} else {
			if let current = selectedID, selectedIDs.isEmpty {
				selectedIDs.insert(current)
			}
			selectedIDs.insert(id)
			selectedID = id
			selectionAnchorID = id
		}
	}

	public mutating func selectRange(to id: String) {
		let list = visibleItems
		guard let targetIdx = list.firstIndex(where: { $0.id == id }),
		      let anchorID = selectionAnchorID ?? selectedID,
		      let anchorIdx = list.firstIndex(where: { $0.id == anchorID })
		else {
			selectSingle(id: id)
			return
		}
		let lower = min(anchorIdx, targetIdx)
		let upper = max(anchorIdx, targetIdx)
		selectedIDs = Set(list[lower ... upper].map(\.id))
		selectedID = id
	}

	public mutating func selectAllVisible() {
		let list = visibleItems
		guard !list.isEmpty else { return }
		selectedIDs = Set(list.map(\.id))
		if selectedID == nil || !selectedIDs.contains(selectedID!) {
			selectedID = list.first?.id
			selectionAnchorID = selectedID
		}
	}

	public mutating func clearMultiSelection() {
		if let current = selectedID {
			selectedIDs = [current]
			selectionAnchorID = current
		} else {
			selectedIDs = []
			selectionAnchorID = nil
		}
	}

	@discardableResult
	public mutating func reconcileSelection() -> Bool {
		let previousActive = selectedID
		let visibleSet = Set(visibleItems.map(\.id))
		selectedIDs = selectedIDs.intersection(visibleSet)

		if let current = selectedID, visibleSet.contains(current) {
			if selectedIDs.isEmpty {
				selectedIDs = [current]
			}
			if let anchor = selectionAnchorID, !visibleSet.contains(anchor) {
				selectionAnchorID = current
			}
		} else if let firstID = visibleItems.first?.id {
			selectSingle(id: firstID)
		} else {
			selectedID = nil
			selectedIDs = []
			selectionAnchorID = nil
		}

		return selectedID != previousActive
	}

	public var selectedIndexInVisible: Int? {
		guard let id = selectedID else { return nil }
		return visibleItems.firstIndex { $0.id == id }
	}

	public var keptCount: Int {
		items.reduce(0) { $0 + (edit(for: $1.id).kept ? 1 : 0) }
	}

	public var editedCount: Int {
		items.reduce(0) { $0 + (edit(for: $1.id).hasEdits ? 1 : 0) }
	}

	public func edit(for id: String) -> PhotoEdit {
		edits[id] ?? .default
	}

	public var currentEdit: PhotoEdit {
		guard let id = selectedID else { return .default }
		return edit(for: id)
	}

	public func history(for id: String) -> PhotoHistory {
		if let existing = histories[id] {
			return existing
		}
		let current = edit(for: id)
		if current == .default {
			return PhotoHistory()
		}
		return PhotoHistory(
			entries: [
				EditHistoryEntry(label: "Original", snapshot: .default),
				EditHistoryEntry(label: "Saved edits", snapshot: current),
			],
			currentIndex: 1
		)
	}

	public var currentHistory: PhotoHistory {
		guard let id = selectedID else { return PhotoHistory() }
		return history(for: id)
	}

	public var canUndo: Bool {
		guard let id = selectedID else { return false }
		return history(for: id).canUndo
	}

	public var canRedo: Bool {
		guard let id = selectedID else { return false }
		return history(for: id).canRedo
	}

	public mutating func updateEdit(
		for id: String,
		recordUndo: Bool,
		historyLabel: String? = nil,
		_ mutate: (inout PhotoEdit) -> Void
	) {
		let previous = edit(for: id)
		var next = previous
		mutate(&next)
		guard next != previous else { return }

		edits[id] = next
		if recordUndo {
			let label = historyLabel ?? EditDiffDescriber.describe(from: previous, to: next)
			appendHistoryEntry(for: id, previous: previous, next: next, label: label)
		}
	}

	public mutating func commitUndoSnapshot(for id: String, previous: PhotoEdit, historyLabel: String? = nil) {
		let current = edit(for: id)
		guard current != previous else { return }
		let label = historyLabel ?? EditDiffDescriber.describe(from: previous, to: current)
		appendHistoryEntry(for: id, previous: previous, next: current, label: label)
	}

	@discardableResult
	public mutating func undo() -> Bool {
		guard let id = selectedID else { return false }
		var hist = history(for: id)
		guard hist.canUndo else { return false }
		hist.currentIndex -= 1
		histories[id] = hist
		edits[id] = hist.entries[hist.currentIndex].snapshot
		return true
	}

	@discardableResult
	public mutating func redo() -> Bool {
		guard let id = selectedID else { return false }
		var hist = history(for: id)
		guard hist.canRedo else { return false }
		hist.currentIndex += 1
		histories[id] = hist
		edits[id] = hist.entries[hist.currentIndex].snapshot
		return true
	}

	@discardableResult
	public mutating func jumpToHistory(index: Int) -> Bool {
		guard let id = selectedID else { return false }
		var hist = history(for: id)
		guard index >= 0, index < hist.entries.count, index != hist.currentIndex else { return false }
		hist.currentIndex = index
		histories[id] = hist
		edits[id] = hist.entries[index].snapshot
		return true
	}

	public mutating func saveVersion(name: String) {
		guard let id = selectedID else { return }
		let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
		let label = trimmed.isEmpty ? "Version \(history(for: id).versions.count + 1)" : trimmed
		var hist = history(for: id)
		hist.versions.append(NamedVersion(name: label, snapshot: edit(for: id)))
		histories[id] = hist
	}

	@discardableResult
	public mutating func applyVersion(id versionID: UUID) -> Bool {
		guard let photoID = selectedID else { return false }
		let hist = history(for: photoID)
		guard let version = hist.versions.first(where: { $0.id == versionID }) else { return false }
		updateEdit(for: photoID, recordUndo: true, historyLabel: "Version · \(version.name)") { edit in
			edit = version.snapshot
		}
		return true
	}

	public mutating func deleteVersion(id versionID: UUID) {
		guard let photoID = selectedID else { return }
		var hist = history(for: photoID)
		hist.versions.removeAll { $0.id == versionID }
		histories[photoID] = hist
	}

	public mutating func copyLookFromSelected() {
		guard let id = selectedID else { return }
		let e = edit(for: id)
		copiedLook = CopiedLook(look: e.look, lookStrength: e.lookStrength, grain: e.grain, light: e.light)
	}

	public mutating func pasteLookToSelected() {
		guard let id = selectedID, let copied = copiedLook else { return }
		updateEdit(for: id, recordUndo: true, historyLabel: "Paste look") { e in
			e.look = copied.look
			e.lookStrength = copied.lookStrength
			e.grain = copied.grain
			e.light = copied.light
		}
	}

	@discardableResult
	public mutating func resetAllPhotos() -> Int {
		var count = 0
		for item in items {
			let current = edit(for: item.id)
			guard current.hasEdits else { continue }
			updateEdit(for: item.id, recordUndo: true, historyLabel: "Reset all") { edit in
				let kept = edit.kept
				let space = edit.colorSpace
				edit = .default
				edit.kept = kept
				edit.colorSpace = space
			}
			count += 1
		}
		return count
	}

	@discardableResult
	public mutating func applyCurrentSpotsToAll() -> Int {
		guard let sourceID = selectedID else { return 0 }
		let sourceSpots = edit(for: sourceID).spots
		guard !sourceSpots.isEmpty else { return 0 }

		var updatedCount = 0
		for item in items where item.id != sourceID {
			updateEdit(for: item.id, recordUndo: true, historyLabel: "Batch dust spots") { target in
				for spot in sourceSpots {
					let alreadyPresent = target.spots.contains { existing in
						abs(existing.x - spot.x) < 0.005 && abs(existing.y - spot.y) < 0.005
					}
					if !alreadyPresent {
						target.spots.append(SpotHeal(x: spot.x, y: spot.y, radius: spot.radius))
					}
				}
			}
			updatedCount += 1
		}
		return updatedCount
	}

	public mutating func selectNext() {
		let list = visibleItems
		guard !list.isEmpty else { return }
		guard let idx = selectedIndexInVisible else {
			if let first = list.first?.id { selectSingle(id: first) }
			return
		}
		if idx + 1 < list.count {
			selectSingle(id: list[idx + 1].id)
		}
	}

	public mutating func selectPrevious() {
		let list = visibleItems
		guard !list.isEmpty else { return }
		guard let idx = selectedIndexInVisible else {
			if let first = list.first?.id { selectSingle(id: first) }
			return
		}
		if idx > 0 {
			selectSingle(id: list[idx - 1].id)
		}
	}

	public func items(for scope: ExportScope) -> [PhotoItem] {
		switch scope {
		case .current:
			selectedItems
		case .kept:
			items.filter { edit(for: $0.id).kept }
		case .allEdited:
			items.filter { edit(for: $0.id).hasEdits }
		}
	}

	private mutating func appendHistoryEntry(for id: String, previous: PhotoEdit, next: PhotoEdit, label: String) {
		var hist = histories[id] ?? PhotoHistory(
			entries: [EditHistoryEntry(label: "Original", snapshot: previous)],
			currentIndex: 0
		)
		// Drop any redo branch ahead of currentIndex
		if hist.currentIndex + 1 < hist.entries.count {
			hist.entries = Array(hist.entries.prefix(hist.currentIndex + 1))
		}
		hist.entries.append(EditHistoryEntry(label: label, snapshot: next))
		if hist.entries.count > maxHistoryDepth {
			// Keep index 0 ("Original") pinned, drop oldest intermediate step
			hist.entries.remove(at: 1)
		}
		hist.currentIndex = hist.entries.count - 1
		histories[id] = hist
	}
}
