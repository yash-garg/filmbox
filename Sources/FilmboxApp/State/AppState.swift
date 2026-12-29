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
    case clean = "Clean"
    case info = "Info"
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
    var spotBrushRadius: Double = 0.022
    var showOriginal: Bool = false
    var zoomToActualPixels: Bool = false
    var isLoadingWorkingImage: Bool = false
    var showExportSheet: Bool = false
    var errorBanner: String?

    // Rendered preview state
    var currentBaseImage: CIImage?
    var currentOriginalBaseImage: CIImage?
    var currentBaseRAWLight: (exposure: Double, warmth: Double, tint: Double)?
    var currentRenderedImage: CIImage?
    var lookThumbnails: [LookID: CGImage] = [:]

    // Export state
    var exportSettings = ExportSettings()
    var exportDestinationURL: URL?
    var formatEstimates: [ExportFormat: Int] = [:]
    var exportPhase: ExportPhase = .configuring

    // Private tasks
    private var openTask: Task<Void, Never>?
    private var saveTask: Task<Void, Never>?
    private var loadTask: Task<Void, Never>?
    private var prefetchTask: Task<Void, Never>?
    private var estimateTask: Task<Void, Never>?
    private var lookThumbTask: Task<Void, Never>?
    private var exportTask: Task<Void, Never>?
    private var dragUndoSnapshot: PhotoEdit?
    private var pendingRAWReloadAfterDrag = false
    private var hasUnsavedSidecarChanges = false

    private static let recentFoldersKey = "Filmbox.recentFolders"

    init() {
        let pipeline = ImagePipeline()
        self.pipeline = pipeline
        cache = ThumbnailCache(pipeline: pipeline)
        recentFolders = Self.loadRecentFolders()
        customLooks = CustomLUTStore.listCustomLooks()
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
        panel.canChooseFiles = true
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = true
        var types: [UTType] = [.folder, .jpeg, .heic]
        if let arw = UTType("com.sony.arw-raw-image") {
            types.append(arw)
        }
        panel.allowedContentTypes = types
        panel.prompt = "Open"
        panel.message = "Choose a Sony ARW/JPEG photo or a folder of photos"
        if panel.runModal() == .OK, !panel.urls.isEmpty {
            handleDroppedURLs(panel.urls)
        }
    }

    func handleDroppedURLs(_ urls: [URL]) {
        guard let target = FolderScanner.resolveDropTarget(urls: urls) else { return }
        openFolder(target.folderURL, selectStem: target.targetStem)
    }

    func openFolder(_ url: URL, selectStem: String? = nil) {
        flushPendingSidecarSave()
        openTask?.cancel()
        loadTask?.cancel()
        prefetchTask?.cancel()
        errorBanner = nil

        openTask = Task { [weak self] in
            guard let self else { return }
            do {
                let (result, loadStatus) = try await Task.detached(priority: .userInitiated) {
                    let scanned = try FolderScanner.scan(folderURL: url, initialSelectionStem: selectStem)
                    let status = SidecarStore.loadWithStatus(from: scanned.folderURL)
                    return (scanned, status)
                }.value
                guard !Task.isCancelled else { return }

                self.folderURL = result.folderURL
                self.exportDestinationURL = result.folderURL.appendingPathComponent("Exports", isDirectory: true)
                self.session = PhotoSessionState(
                    items: result.items,
                    edits: loadStatus.edits,
                    selectedID: result.initialSelectionID
                )
                self.showOriginal = false
                self.zoomToActualPixels = false
                self.currentBaseImage = nil
                self.currentOriginalBaseImage = nil
                self.currentBaseRAWLight = nil

                if let backup = loadStatus.corruptBackupURL {
                    self.errorBanner = "Previous edits file was unreadable and backed up to \(backup.lastPathComponent)."
                } else if result.items.isEmpty {
                    self.errorBanner = "No Sony ARW, JPEG, or HEIC photos found in \(result.folderURL.lastPathComponent)."
                }

                self.recordRecentFolder(result.folderURL)
                await self.cache.clear()
                self.loadSelectedPhoto()
            } catch {
                guard !Task.isCancelled else { return }
                self.errorBanner = "Could not open folder: \(error.localizedDescription)"
            }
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
           !session.visibleItems.contains(where: { $0.id == selectedID })
        {
            session.selectedID = session.visibleItems.first?.id
            loadSelectedPhoto()
        }
    }

    // MARK: - Editing & Undo

    func beginInteractiveEdit() {
        dragUndoSnapshot = session.currentEdit
        pendingRAWReloadAfterDrag = false
    }

    func endInteractiveEdit() {
        guard let id = session.selectedID, let snapshot = dragUndoSnapshot else { return }
        dragUndoSnapshot = nil
        session.commitUndoSnapshot(for: id, previous: snapshot)
        if pendingRAWReloadAfterDrag {
            pendingRAWReloadAfterDrag = false
            loadSelectedPhoto(refreshLookThumbnails: false, prefetch: false)
        }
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
            if dragUndoSnapshot != nil {
                // During active drag: fast GPU delta preview on existing base, full CIRAWFilter decode on drag end
                pendingRAWReloadAfterDrag = true
                rerenderCurrentFromBase()
            } else {
                loadSelectedPhoto(refreshLookThumbnails: false, prefetch: false)
            }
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
        updateCurrentEdit(recordUndo: true) { edit in
            edit.crop.quarterTurnsCCW = (edit.crop.quarterTurnsCCW + 1) % 4
            if edit.crop.aspect != .free {
                edit.crop.rect = .full
            }
        }
    }

    func flipHorizontal() {
        updateCurrentEdit(recordUndo: true) {
            $0.crop.flippedHorizontal.toggle()
        }
    }

    func addSpot(x: Double, y: Double) {
        let spot = SpotHeal(x: x, y: y, radius: spotBrushRadius)
        updateCurrentEdit(recordUndo: true) {
            $0.spots.append(spot)
        }
    }

    func removeSpot(id: UUID) {
        updateCurrentEdit(recordUndo: true) {
            $0.spots.removeAll { $0.id == id }
        }
    }

    func clearSpots() {
        updateCurrentEdit(recordUndo: true) {
            $0.spots.removeAll()
        }
    }

    func applySpotsToAllPhotos() {
        let count = session.applyCurrentSpotsToAll()
        if count > 0 {
            scheduleSidecarSave()
            errorBanner = "Applied \(session.currentEdit.spots.count) dust spot(s) to \(count) other photo(s)."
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
                if case let .custom(_, fileName) = imported {
                    pipeline.invalidateCustomCubeCache(fileName: fileName)
                }
                customLooks = CustomLUTStore.listCustomLooks()
                updateCurrentEdit(recordUndo: true) { $0.look = imported }
                refreshLookThumbnails()
            } catch {
                errorBanner = "Could not import LUT: \(error.localizedDescription)"
            }
        }
    }

    // MARK: - Rendering & Prefetch

    func setShowOriginal(_ showing: Bool) {
        guard showOriginal != showing else { return }
        showOriginal = showing
        if showOriginal,
           let item = session.selectedItem,
           item.isRAW,
           currentOriginalBaseImage == nil
        {
            let cache = self.cache
            Task { [weak self] in
                guard let self else { return }
                let orig = await cache.workingImage(for: item, edit: .default, maxLongEdge: 2048)
                guard self.session.selectedID == item.id else { return }
                self.currentOriginalBaseImage = orig
                self.rerenderCurrentFromBase()
            }
        } else {
            rerenderCurrentFromBase()
        }
    }

    func toggleShowOriginal() {
        setShowOriginal(!showOriginal)
    }

    func loadSelectedPhoto(refreshLookThumbnails shouldRefreshThumbs: Bool = true, prefetch shouldPrefetch: Bool = true) {
        loadTask?.cancel()
        guard let item = session.selectedItem else {
            currentBaseImage = nil
            currentOriginalBaseImage = nil
            currentBaseRAWLight = nil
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
            if item.isRAW {
                self.currentBaseRAWLight = (edit.light.exposure, edit.light.warmth, edit.light.tint)
                if edit.light.exposure == 0 && edit.light.warmth == 0 && edit.light.tint == 0 {
                    self.currentOriginalBaseImage = base
                } else {
                    self.currentOriginalBaseImage = nil
                }
            } else {
                self.currentBaseRAWLight = nil
                self.currentOriginalBaseImage = base
            }
            self.isLoadingWorkingImage = false
            self.rerenderCurrentFromBase()
            if shouldRefreshThumbs {
                self.refreshLookThumbnails()
            }
            self.scheduleEstimateRefresh()
            if shouldPrefetch {
                self.prefetchNeighbors(around: item.id)
            }
        }
    }

    func rerenderCurrentFromBase() {
        guard let base = currentBaseImage, let item = session.selectedItem else {
            currentRenderedImage = nil
            return
        }
        let applyCrop = activeTab != .crop && activeTab != .clean
        if showOriginal {
            let origBase = currentOriginalBaseImage ?? base
            currentRenderedImage = pipeline.render(baseImage: origBase, isRAW: false, edit: .default, applyCrop: applyCrop)
        } else {
            var edit = session.edit(for: item.id)
            if item.isRAW, let baked = currentBaseRAWLight {
                // Apply any interactive delta on top of the baked CIRAWFilter base
                let dExp = edit.light.exposure - baked.exposure
                let dWarmth = edit.light.warmth - baked.warmth
                let dTint = edit.light.tint - baked.tint
                if abs(dExp) > 0.001 || abs(dWarmth) > 0.01 || abs(dTint) > 0.01 {
                    edit.light.exposure = dExp
                    edit.light.warmth = dWarmth
                    edit.light.tint = dTint
                    currentRenderedImage = pipeline.render(baseImage: base, isRAW: false, edit: edit, applyCrop: applyCrop)
                } else {
                    currentRenderedImage = pipeline.render(baseImage: base, isRAW: true, edit: edit, applyCrop: applyCrop)
                }
            } else {
                currentRenderedImage = pipeline.render(baseImage: base, isRAW: item.isRAW, edit: edit, applyCrop: applyCrop)
            }
        }
    }

    private func prefetchNeighbors(around id: String) {
        prefetchTask?.cancel()
        let list = session.visibleItems
        guard let idx = list.firstIndex(where: { $0.id == id }) else { return }
        let neighborIndices = [idx + 1, idx - 1, idx + 2].filter { $0 >= 0 && $0 < list.count }
        let neighbors = neighborIndices.map { (list[$0], session.edit(for: list[$0].id)) }
        let cache = self.cache
        prefetchTask = Task.detached(priority: .utility) {
            for (item, edit) in neighbors {
                if Task.isCancelled { return }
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
            let finalMap = pipeline.estimateExportBytesByFormat(for: item, edit: edit, settings: settings)
            if Task.isCancelled { return }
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
                       let size = attrs[.size] as? Int64
                    {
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

    func flushPendingSidecarSave() {
        saveTask?.cancel()
        saveTask = nil
        guard hasUnsavedSidecarChanges, let folder = folderURL else { return }
        hasUnsavedSidecarChanges = false
        try? SidecarStore.save(session.edits, to: folder)
    }

    private func scheduleSidecarSave() {
        saveTask?.cancel()
        guard let folder = folderURL else { return }
        hasUnsavedSidecarChanges = true
        let editsSnapshot = session.edits
        saveTask = Task.detached(priority: .utility) { [weak self] in
            try? await Task.sleep(for: .milliseconds(300))
            if Task.isCancelled { return }
            try? SidecarStore.save(editsSnapshot, to: folder)
            await MainActor.run {
                self?.hasUnsavedSidecarChanges = false
            }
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
