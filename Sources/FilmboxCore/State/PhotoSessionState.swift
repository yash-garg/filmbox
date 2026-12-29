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

public struct PhotoSessionState: Sendable {
    public var items: [PhotoItem]
    public var edits: [String: PhotoEdit]
    public var selectedID: String?
    public var filterKeptOnly: Bool = false
    public var copiedLook: CopiedLook?

    private var undoStacks: [String: [PhotoEdit]] = [:]
    private var redoStacks: [String: [PhotoEdit]] = [:]
    private let maxUndoDepth = 50

    public init(items: [PhotoItem] = [], edits: [String: PhotoEdit] = [:], selectedID: String? = nil) {
        self.items = items
        self.edits = edits
        self.selectedID = selectedID ?? items.first?.id
    }

    public var visibleItems: [PhotoItem] {
        guard filterKeptOnly else { return items }
        return items.filter { edit(for: $0.id).kept }
    }

    public var selectedItem: PhotoItem? {
        guard let id = selectedID else { return nil }
        return items.first { $0.id == id }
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

    public var canUndo: Bool {
        guard let id = selectedID else { return false }
        return !(undoStacks[id]?.isEmpty ?? true)
    }

    public var canRedo: Bool {
        guard let id = selectedID else { return false }
        return !(redoStacks[id]?.isEmpty ?? true)
    }

    public mutating func updateEdit(for id: String, recordUndo: Bool, _ mutate: (inout PhotoEdit) -> Void) {
        let previous = edit(for: id)
        var next = previous
        mutate(&next)
        guard next != previous else { return }

        if recordUndo {
            pushUndo(previous, for: id)
        }
        edits[id] = next
    }

    public mutating func commitUndoSnapshot(for id: String, previous: PhotoEdit) {
        let current = edit(for: id)
        guard current != previous else { return }
        pushUndo(previous, for: id)
    }

    @discardableResult
    public mutating func undo() -> Bool {
        guard let id = selectedID,
              var stack = undoStacks[id],
              let previous = stack.popLast()
        else {
            return false
        }
        let current = edit(for: id)
        undoStacks[id] = stack
        redoStacks[id, default: []].append(current)
        edits[id] = previous
        return true
    }

    @discardableResult
    public mutating func redo() -> Bool {
        guard let id = selectedID,
              var stack = redoStacks[id],
              let next = stack.popLast()
        else {
            return false
        }
        let current = edit(for: id)
        redoStacks[id] = stack
        undoStacks[id, default: []].append(current)
        edits[id] = next
        return true
    }

    public mutating func copyLookFromSelected() {
        guard let id = selectedID else { return }
        let e = edit(for: id)
        copiedLook = CopiedLook(look: e.look, lookStrength: e.lookStrength, grain: e.grain, light: e.light)
    }

    public mutating func pasteLookToSelected() {
        guard let id = selectedID, let copied = copiedLook else { return }
        updateEdit(for: id, recordUndo: true) { e in
            e.look = copied.look
            e.lookStrength = copied.lookStrength
            e.grain = copied.grain
            e.light = copied.light
        }
    }

    @discardableResult
    public mutating func applyCurrentSpotsToAll() -> Int {
        guard let sourceID = selectedID else { return 0 }
        let sourceSpots = edit(for: sourceID).spots
        guard !sourceSpots.isEmpty else { return 0 }

        var updatedCount = 0
        for item in items where item.id != sourceID {
            updateEdit(for: item.id, recordUndo: true) { target in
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
            selectedID = list.first?.id
            return
        }
        if idx + 1 < list.count {
            selectedID = list[idx + 1].id
        }
    }

    public mutating func selectPrevious() {
        let list = visibleItems
        guard !list.isEmpty else { return }
        guard let idx = selectedIndexInVisible else {
            selectedID = list.first?.id
            return
        }
        if idx > 0 {
            selectedID = list[idx - 1].id
        }
    }

    public func items(for scope: ExportScope) -> [PhotoItem] {
        switch scope {
        case .current:
            if let item = selectedItem { return [item] }
            return []
        case .kept:
            return items.filter { edit(for: $0.id).kept }
        case .allEdited:
            return items.filter { edit(for: $0.id).hasEdits }
        }
    }

    private mutating func pushUndo(_ snapshot: PhotoEdit, for id: String) {
        var stack = undoStacks[id] ?? []
        stack.append(snapshot)
        if stack.count > maxUndoDepth {
            stack.removeFirst(stack.count - maxUndoDepth)
        }
        undoStacks[id] = stack
        redoStacks[id] = []
    }
}
