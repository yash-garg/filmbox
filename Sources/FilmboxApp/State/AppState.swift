import AppKit
import CoreImage
import FilmboxCore
import Foundation
import Observation
import UniformTypeIdentifiers

enum InspectorTab: String, CaseIterable, Hashable {
    case look = "Look"
    case light = "Light"
    case crop = "Crop"
}

enum ExportPhase: Equatable {
    case configuring
    case exporting(completed: Int, total: Int, currentName: String)
    case finished(count: Int, totalBytes: Int64, destinationURL: URL, firstFileURL: URL?)
    case failed(String)
}

@MainActor
@Observable
final class AppState {
    // Core services
    let pipeline: ImagePipeline
    let cache: ThumbnailCache

    // Folder & session
    var folderURL: URL?
    var session = PhotoSessionState()
    var recentFolders: [URL] = []
    var customLooks: [LookID] = []

    // UI state
    var activeTab: InspectorTab = .look
    var showOriginal: Bool = false
    var zoomToActualPixels: Bool = false
    var isLoadingWorkingImage: Bool = false
    var showExportSheet: Bool = false
    var errorBanner: String?

    // Rendered preview state
    var currentBaseImage: CIImage?
    var currentRenderedImage: CIImage?
    var lookThumbnails: [LookID: CGImage] = [:]

    // Export state
    var exportSettings = ExportSettings()
    var exportDestinationURL: URL?
    var formatEstimates: [ExportFormat: Int] = [:]
    var exportPhase: ExportPhase = .configuring

    // Private tasks
    private var saveTask: Task<Void, Never>?
    private var loadTask: Task<Void, Never>?
    private var estimateTask: Task<Void, Never>?
    private var lookThumbTask: Task<Void, Never>?
    private var exportTask: Task<Void, Never>?
    private var dragUndoSnapshot: PhotoEdit?

    private static let recentFoldersKey = "Filmbox.recentFolders"

    init() {
        let pipeline = ImagePipeline()
        self.pipeline = pipeline
        self.cache = ThumbnailCache(pipeline: pipeline)
        self.recentFolders = Self.loadRecentFolders()
        self.customLooks = CustomLUTStore.listCustomLooks()
    }

    var allLooks: [LookID] {
        BuiltInLook.allCases.map { .builtIn($0) } + customLooks
    }

    var currentEstimatedBytes: Int? {
        formatEstimates[exportSettings.format]
    }

    var defaultExportDirectory: URL? {
        folderURL?.appendingPathComponent("Exports", isDirectory: true)
    }

    var resolvedExportDirectory: URL? {
        exportDestinationURL ?? defaultExportDirectory
    }

    // MARK: - Opening Folders & Drops

    func presentOpenFolderPanel() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.prompt = "Open Folder"
        panel.message = "Choose a folder of Sony ARW or JPEG photos"
        if panel.runModal() == .OK, let url = panel.url {
            openFolder(url)
        }
    }

    func handleDroppedURLs(_ urls: [URL]) {
        guard let target = FolderScanner.resolveDropTarget(urls: urls) else { return }
        openFolder(target.folderURL, selectStem: target.targetStem)
    }

    func openFolder(_ url: URL, selectStem: String? = nil) {
        errorBanner = nil
        do {
            let result = try FolderScanner.scan(folderURL: url, initialSelectionStem: selectStem)
            let savedEdits = SidecarStore.load(from: result.folderURL)
            self.folderURL = result.folderURL
            self.exportDestinationURL = result.folderURL.appendingPathComponent("Exports", isDirectory: true)
            self.session = PhotoSessionState(
                items: result.items,
                edits: savedEdits,
                selectedID: result.initialSelectionID
            )
            self.showOriginal = false
            self.zoomToActualPixels = false
            recordRecentFolder(result.folderURL)

            Task {
                await cache.clear()
                loadSelectedPhoto()
            }
        } catch {
            errorBanner = "Could not open folder: \(error.localizedDescription)"
        }
    }

    // MARK: - Selection & Navigation

    func selectPhoto(id: String) {
        guard session.selectedID != id else { return }
        session.selectedID = id
        showOriginal = false
        loadSelectedPhoto()
    }

    func selectNext() {
        session.selectNext()
        showOriginal = false
        loadSelectedPhoto()
    }

    func selectPrevious() {
        session.selectPrevious()
        showOriginal = false
        loadSelectedPhoto()
    }

    func setFilterKeptOnly(_ keptOnly: Bool) {
        session.filterKeptOnly = keptOnly
        if let selectedID = session.selectedID,
           !session.visibleItems.contains(where: { $0.id == selectedID }) {
            session.selectedID = session.visibleItems.first?.id
            loadSelectedPhoto()
        }
    }

    // MARK: - Editing & Undo

    func beginInteractiveEdit() {
        dragUndoSnapshot = session.currentEdit
    }

    func endInteractiveEdit() {
        guard let id = session.selectedID, let snapshot = dragUndoSnapshot else { return }
        dragUndoSnapshot = nil
        session.commitUndoSnapshot(for: id, previous: snapshot)
        scheduleSidecarSave()
        scheduleEstimateRefresh()
    }

    func updateCurrentEdit(recordUndo: Bool = true, reloadRAWIfNeeded: Bool = false, _ mutate: (inout PhotoEdit) -> Void) {
        guard let id = session.selectedID else { return }
        let before = session.edit(for: id)
        session.updateEdit(for: id, recordUndo: recordUndo, mutate)
        let after = session.edit(for: id)
        guard after != before else { return }

        let needsRAWReload = reloadRAWIfNeeded
            && (session.selectedItem?.isRAW == true)
            && (before.light.exposure != after.light.exposure
                || before.light.warmth != after.light.warmth
                || before.light.tint != after.light.tint)

        if needsRAWReload {
            loadSelectedPhoto(refreshLookThumbnails: false)
        } else {
            rerenderCurrentFromBase()
        }

        if recordUndo {
            scheduleSidecarSave()
            scheduleEstimateRefresh()
        }
    }

    func toggleKeep() {
        updateCurrentEdit(recordUndo: true) { $0.kept.toggle() }
    }

    func undo() {
        if session.undo() {
            loadSelectedPhoto(refreshLookThumbnails: false)
            scheduleSidecarSave()
            scheduleEstimateRefresh()
        }
    }

    func redo() {
        if session.redo() {
            loadSelectedPhoto(refreshLookThumbnails: false)
            scheduleSidecarSave()
            scheduleEstimateRefresh()
        }
    }

    func copyLook() {
        session.copyLookFromSelected()
    }

    func pasteLook() {
        session.pasteLookToSelected()
        loadSelectedPhoto(refreshLookThumbnails: false)
        scheduleSidecarSave()
        scheduleEstimateRefresh()
    }

    func resetLight() {
        updateCurrentEdit(recordUndo: true, reloadRAWIfNeeded: true) {
            $0.light = .identity
        }
    }

    func resetCrop() {
        updateCurrentEdit(recordUndo: true) {
            $0.crop = .identity
        }
    }

    func rotateCCW() {
        updateCurrentEdit(recordUndo: true) {
            $0.crop.quarterTurnsCCW = ($0.crop.quarterTurnsCCW + 1) % 4
        }
    }

    func flipHorizontal() {
        updateCurrentEdit(recordUndo: true) {
            $0.crop.flippedHorizontal.toggle()
        }
    }

    // MARK: - Custom LUT Import

    func presentImportCubePanel() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.allowedContentTypes = [UTType(filenameExtension: "cube") ?? .data]
        panel.prompt = "Import LUT"
        if panel.runModal() == .OK, let url = panel.url {
            do {
                let imported = try CustomLUTStore.importCube(from: url)
                customLooks = CustomLUTStore.listCustomLooks()
                updateCurrentEdit(recordUndo: true) { $0.look = imported }
                refreshLookThumbnails()
            } catch {
                errorBanner = "Could not import LUT: \(error.localizedDescription)"
            }
        }
    }

    // MARK: - Rendering & Prefetch

    func loadSelectedPhoto(refreshLookThumbnails shouldRefreshThumbs: Bool = true) {
        loadTask?.cancel()
        guard let item = session.selectedItem else {
            currentBaseImage = nil
            currentRenderedImage = nil
            isLoadingWorkingImage = false
            return
        }
        let edit = session.edit(for: item.id)
        isLoadingWorkingImage = true

        loadTask = Task { [weak self] in
            guard let self else { return }
            let base = await cache.workingImage(for: item, edit: edit, maxLongEdge: 2048)
            guard !Task.isCancelled else { return }
            self.currentBaseImage = base
            self.isLoadingWorkingImage = false
            self.rerenderCurrentFromBase()
            if shouldRefreshThumbs {
                self.refreshLookThumbnails()
            }
            self.scheduleEstimateRefresh()
            self.prefetchNeighbors(around: item.id)
        }
    }

    func rerenderCurrentFromBase() {
        guard let base = currentBaseImage, let item = session.selectedItem else {
            currentRenderedImage = nil
            return
        }
        if showOriginal {
            let applyCrop = activeTab != .crop
            currentRenderedImage = pipeline.render(baseImage: base, isRAW: item.isRAW, edit: .default, applyCrop: applyCrop)
        } else {
            let edit = session.edit(for: item.id)
            let applyCrop = activeTab != .crop
            currentRenderedImage = pipeline.render(baseImage: base, isRAW: item.isRAW, edit: edit, applyCrop: applyCrop)
        }
    }

    private func prefetchNeighbors(around id: String) {
        let list = session.visibleItems
        guard let idx = list.firstIndex(where: { $0.id == id }) else { return }
        let neighborIndices = [idx + 1, idx - 1, idx + 2].filter { $0 >= 0 && $0 < list.count }
        let neighbors = neighborIndices.map { (list[$0], session.edit(for: list[$0].id)) }
        let cache = self.cache
        Task.detached(priority: .utility) {
            for (item, edit) in neighbors {
                _ = await cache.workingImage(for: item, edit: edit, maxLongEdge: 2048)
            }
        }
    }

    func refreshLookThumbnails() {
        lookThumbTask?.cancel()
        guard let item = session.selectedItem else {
            lookThumbnails = [:]
            return
        }
        let looks = allLooks
        let pipeline = self.pipeline
        let cache = self.cache

        lookThumbTask = Task.detached(priority: .userInitiated) { [weak self] in
            guard let cgThumb = await cache.filmstripThumbnail(for: item, maxPixelSize: 220) else { return }
            let baseCI = CIImage(cgImage: cgThumb)
            var result: [LookID: CGImage] = [:]
            for look in looks {
                if Task.isCancelled { return }
                if let rendered = pipeline.renderThumbnailCGImage(baseImage: baseCI, look: look) {
                    result[look] = rendered
                }
            }
            let finalMap = result
            await MainActor.run {
                self?.lookThumbnails = finalMap
            }
        }
    }

    func scheduleEstimateRefresh() {
        estimateTask?.cancel()
        guard let item = session.selectedItem else {
            formatEstimates = [:]
            return
        }
        let edit = session.edit(for: item.id)
        let settings = exportSettings
        let pipeline = self.pipeline

        estimateTask = Task.detached(priority: .utility) { [weak self] in
            try? await Task.sleep(for: .milliseconds(160))
            if Task.isCancelled { return }
            var map: [ExportFormat: Int] = [:]
            for format in ExportFormat.allCases {
                if Task.isCancelled { return }
                var s = settings
                s.format = format
                if let bytes = pipeline.estimateExportBytes(for: item, edit: edit, settings: s) {
                    map[format] = bytes
                }
            }
            let finalMap = map
            await MainActor.run {
                self?.formatEstimates = finalMap
            }
        }
    }

    // MARK: - Export

    func openExportSheet() {
        exportPhase = .configuring
        showExportSheet = true
        scheduleEstimateRefresh()
    }

    func chooseExportDirectory() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        panel.allowsMultipleSelection = false
        panel.prompt = "Save Here"
        if let current = resolvedExportDirectory {
            panel.directoryURL = current
        }
        if panel.runModal() == .OK, let url = panel.url {
            exportDestinationURL = url
        }
    }

    func startExport() {
        guard let destination = resolvedExportDirectory else { return }
        let itemsToExport = session.items(for: exportSettings.scope)
        guard !itemsToExport.isEmpty else { return }

        let pairs = itemsToExport.map { ($0, session.edit(for: $0.id)) }
        let settings = exportSettings
        let pipeline = self.pipeline

        exportPhase = .exporting(completed: 0, total: pairs.count, currentName: pairs[0].0.stem)

        exportTask?.cancel()
        exportTask = Task.detached(priority: .userInitiated) { [weak self] in
            var totalBytes: Int64 = 0
            var firstFile: URL?
            var completed = 0

            for (item, edit) in pairs {
                if Task.isCancelled {
                    await MainActor.run {
                        self?.exportPhase = .configuring
                    }
                    return
                }
                await MainActor.run {
                    self?.exportPhase = .exporting(completed: completed, total: pairs.count, currentName: item.stem)
                }
                do {
                    let outURL = try pipeline.export(item: item, edit: edit, settings: settings, toDirectory: destination)
                    if firstFile == nil { firstFile = outURL }
                    if let attrs = try? FileManager.default.attributesOfItem(atPath: outURL.path),
                       let size = attrs[.size] as? Int64 {
                        totalBytes += size
                    }
                    completed += 1
                } catch {
                    await MainActor.run {
                        self?.exportPhase = .failed("Export failed on \(item.stem): \(error.localizedDescription)")
                    }
                    return
                }
            }

            let savedCount = completed
            let savedBytes = totalBytes
            let first = firstFile
            await MainActor.run {
                self?.exportPhase = .finished(count: savedCount, totalBytes: savedBytes, destinationURL: destination, firstFileURL: first)
            }
        }
    }

    func cancelExport() {
        exportTask?.cancel()
        exportTask = nil
        exportPhase = .configuring
    }

    func revealExportedInFinder(url: URL) {
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }

    // MARK: - Persistence

    private func scheduleSidecarSave() {
        saveTask?.cancel()
        guard let folder = folderURL else { return }
        let editsSnapshot = session.edits
        saveTask = Task.detached(priority: .utility) {
            try? await Task.sleep(for: .milliseconds(300))
            if Task.isCancelled { return }
            try? SidecarStore.save(editsSnapshot, to: folder)
        }
    }

    private func recordRecentFolder(_ url: URL) {
        var list = recentFolders.filter { $0.standardizedFileURL != url.standardizedFileURL }
        list.insert(url.standardizedFileURL, at: 0)
        if list.count > 6 { list = Array(list.prefix(6)) }
        recentFolders = list
        UserDefaults.standard.set(list.map(\.path), forKey: Self.recentFoldersKey)
    }

    private static func loadRecentFolders() -> [URL] {
        let paths = UserDefaults.standard.stringArray(forKey: recentFoldersKey) ?? []
        return paths.compactMap { path -> URL? in
            var isDir: ObjCBool = false
            guard FileManager.default.fileExists(atPath: path, isDirectory: &isDir), isDir.boolValue else {
                return nil
            }
            return URL(fileURLWithPath: path)
        }
    }
}
