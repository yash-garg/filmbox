import FilmboxCore
import Foundation

extension AppState {
	// MARK: - Clipboard & Custom .cube LUTs

	func copyEditedPhotoToClipboard() {
		guard let item = session.selectedItem else { return }
		let edit = session.edit(for: item.id)
		let pipeline = pipeline

		Task { [weak self] in
			let jpegData = await Task.detached(priority: .userInitiated) {
				pipeline.renderClipboardJPEGData(for: item, edit: edit, maxLongEdge: 2400)
			}.value
			guard let self else { return }
			guard let jpegData, SystemPanels.writeJPEGToPasteboard(jpegData) else {
				errorBanner = "Could not copy photo to clipboard."
				return
			}
			showTransientBanner("Copied \(item.stem) to clipboard")
		}
	}

	func presentImportCubePanel() {
		guard let url = SystemPanels.pickCubeToImport() else { return }
		do {
			let imported = try CustomLUTStore.importCube(from: url)
			if case let .custom(_, fileName) = imported {
				pipeline.invalidateCustomCubeCache(fileName: fileName)
			}
			customLooks = CustomLUTStore.listCustomLooks()
			updateCurrentEdit(recordUndo: true) { $0.look = imported }
			refreshLookThumbnails()
		} catch {
			FilmboxLog.export.error("Import LUT failed: \(error.localizedDescription, privacy: .public)")
			errorBanner = "Could not import LUT: \(error.localizedDescription)"
		}
	}

	func presentExportCubePanel() {
		let currentLook = session.currentEdit.look
		let cube: ColorCube? = switch currentLook {
		case let .builtIn(builtIn):
			FujifilmLUTs.cube(for: builtIn)
		case let .custom(_, fileName):
			try? CustomLUTStore.loadCube(fileName: fileName)
		}
		guard let cube else { return }

		let safeName = currentLook.displayName
			.replacingOccurrences(of: " ", with: "_")
			.replacingOccurrences(of: "+", with: "Plus")
		guard let url = SystemPanels.pickCubeSaveDestination(defaultFileName: "\(safeName).cube") else { return }
		do {
			try CubeExporter.write(cube, to: url)
			showTransientBanner("Exported \(url.lastPathComponent)")
		} catch {
			FilmboxLog.export.error("Export LUT failed: \(error.localizedDescription, privacy: .public)")
			errorBanner = "Could not export LUT: \(error.localizedDescription)"
		}
	}

	// MARK: - Live Export Size Estimation

	func scheduleEstimateRefresh() {
		estimateTask?.cancel()
		guard let item = session.selectedItem else {
			formatEstimates = [:]
			return
		}
		let edit = session.edit(for: item.id)
		let settings = exportSettings
		let pipeline = pipeline

		estimateTask = Task { [weak self] in
			try? await Task.sleep(for: .milliseconds(160))
			guard !Task.isCancelled else { return }
			let finalMap = await Task.detached(priority: .utility) {
				pipeline.estimateExportBytesByFormat(for: item, edit: edit, settings: settings)
			}.value
			guard !Task.isCancelled, let self else { return }
			formatEstimates = finalMap
		}
	}

	// MARK: - Export Sheet & Batch Export

	func openExportSheet() {
		if session.selectedCount > 1 {
			exportSettings.scope = .current
		}
		exportPhase = .configuring
		showExportSheet = true
		scheduleEstimateRefresh()
	}

	func chooseExportDirectory() {
		if let url = SystemPanels.pickExportDirectory(initialDirectory: resolvedExportDirectory) {
			exportDestinationURL = url
		}
	}

	func startExport() {
		guard let destination = resolvedExportDirectory else { return }
		let itemsToExport = session.items(for: exportSettings.scope)
		guard !itemsToExport.isEmpty else { return }

		let pairs = itemsToExport.map { ($0, session.edit(for: $0.id)) }
		let settings = exportSettings
		let pipeline = pipeline

		exportPhase = .exporting(completed: 0, total: pairs.count, currentName: pairs[0].0.stem)

		exportTask?.cancel()
		exportTask = Task { [weak self] in
			var totalBytes: Int64 = 0
			var firstFile: URL?
			var completed = 0

			for (item, edit) in pairs {
				if Task.isCancelled {
					self?.exportPhase = .configuring
					return
				}
				self?.exportPhase = .exporting(completed: completed, total: pairs.count, currentName: item.stem)
				do {
					let outURL = try await Task.detached(priority: .userInitiated) {
						try pipeline.export(item: item, edit: edit, settings: settings, toDirectory: destination)
					}.value
					if firstFile == nil { firstFile = outURL }
					if let attrs = try? FileManager.default.attributesOfItem(atPath: outURL.path),
					   let size = attrs[.size] as? Int64
					{
						totalBytes += size
					}
					completed += 1
				} catch {
					FilmboxLog.export.error("Export failed on \(item.stem, privacy: .public): \(error.localizedDescription, privacy: .public)")
					self?.exportPhase = .failed("Export failed on \(item.stem): \(error.localizedDescription)")
					return
				}
			}

			self?.exportPhase = .finished(count: completed, totalBytes: totalBytes, destinationURL: destination, firstFileURL: firstFile)
		}
	}

	func cancelExport() {
		exportTask?.cancel()
		exportTask = nil
		exportPhase = .configuring
	}

	func revealExportedInFinder(url: URL) {
		SystemPanels.revealInFinder(url)
	}
}
