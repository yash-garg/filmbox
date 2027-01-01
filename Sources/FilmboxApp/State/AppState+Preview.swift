@preconcurrency import CoreImage
import FilmboxCore
import Foundation

extension AppState {
	// MARK: - Before / After

	func setShowOriginal(_ showing: Bool) {
		guard showOriginal != showing else { return }
		showOriginal = showing
		if showOriginal,
		   let item = session.selectedItem,
		   item.isRAW,
		   currentOriginalBaseImage == nil
		{
			let cache = cache
			Task { [weak self] in
				guard let self else { return }
				let orig = await cache.workingImageWithStatus(for: item, edit: .default, maxLongEdge: 2048)?.image
				guard session.selectedID == item.id else { return }
				currentOriginalBaseImage = orig
				rerenderCurrentFromBase()
			}
		} else {
			rerenderCurrentFromBase()
		}
	}

	func pickWhiteBalance(atNormalizedX x: Double, y: Double) {
		isPickingWhiteBalance = false
		guard let base = currentOriginalBaseImage ?? currentBaseImage else { return }
		guard let offset = ImageAnalyzer.whiteBalanceOffsetForNeutralSample(
			from: base,
			context: pipeline.context,
			normalizedX: x,
			normalizedY: y
		) else {
			showTransientBanner("Could not sample white balance.")
			return
		}
		updateCurrentEdit(recordUndo: true, reloadRAWIfNeeded: true) { edit in
			edit.light.warmth = offset.warmth
			edit.light.tint = offset.tint
		}
		let w = Int(offset.warmth.rounded())
		let t = Int(offset.tint.rounded())
		showTransientBanner("White balance · Temp \(w > 0 ? "+\(w)" : "\(w)"), Tint \(t > 0 ? "+\(t)" : "\(t)")")
	}

	func toggleShowOriginal() {
		setShowOriginal(!showOriginal)
	}

	// MARK: - Working Image Load & Instant Embedded First-Paint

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

			// Fast path: if already cached in memory, show immediately with zero flash
			if let cached = await cache.cachedWorkingImage(for: item, edit: edit, maxLongEdge: 2048) {
				guard !Task.isCancelled else { return }
				applyLoadedWorkingImage(cached, for: item, edit: edit, shouldRefreshThumbs: shouldRefreshThumbs, shouldPrefetch: shouldPrefetch)
				return
			}

			// Instant first-paint for uncached RAWs: display embedded JPEG preview (~4 ms)
			// while 16-bit CIRAWFilter demosaics in the background.
			if item.isRAW, let fastPreview = await cache.fastPreviewImage(for: item, maxPixelSize: 1600) {
				guard !Task.isCancelled else { return }
				currentBaseImage = fastPreview.image
				currentDecodedAsRAW = false
				currentBaseRAWLight = nil
				currentOriginalBaseImage = fastPreview.image
				rerenderCurrentFromBase()
			}

			// Full 16-bit CIRAWFilter / working-res decode off-actor
			let loaded = await cache.workingImageWithStatus(for: item, edit: edit, maxLongEdge: 2048)
			guard !Task.isCancelled else { return }
			applyLoadedWorkingImage(loaded, for: item, edit: edit, shouldRefreshThumbs: shouldRefreshThumbs, shouldPrefetch: shouldPrefetch)
		}
	}

	private func applyLoadedWorkingImage(
		_ loaded: WorkingImageResult?,
		for item: PhotoItem,
		edit: PhotoEdit,
		shouldRefreshThumbs: Bool,
		shouldPrefetch: Bool
	) {
		currentBaseImage = loaded?.image
		currentDecodedAsRAW = loaded?.decodedAsRAW ?? false
		if currentDecodedAsRAW {
			currentBaseRAWLight = (edit.light.exposure, edit.light.warmth, edit.light.tint)
			if !edit.rawFlat, edit.light.exposure == 0, edit.light.warmth == 0, edit.light.tint == 0 {
				currentOriginalBaseImage = loaded?.image
			} else {
				currentOriginalBaseImage = nil
			}
		} else {
			currentBaseRAWLight = nil
			currentOriginalBaseImage = loaded?.image
		}
		isLoadingWorkingImage = false
		if currentSubjectMaskPhotoID != item.id {
			currentSubjectMask = nil
			currentSubjectMaskPhotoID = nil
		}
		rerenderCurrentFromBase()
		if edit.light.usesSubjectMask {
			ensureSubjectMaskIfNeeded()
		}
		if shouldRefreshThumbs {
			if activeTab == .look {
				refreshLookThumbnails()
			} else {
				lookThumbnailsPhotoID = nil
			}
		}
		scheduleEstimateRefresh()
		if shouldPrefetch {
			prefetchNeighbors(around: item.id)
		}
	}

	func rerenderCurrentFromBase() {
		guard let base = currentBaseImage, let item = session.selectedItem else {
			currentRenderedImage = nil
			return
		}
		let applyCrop = activeTab != .crop && activeTab != .clean
		let mask = (currentSubjectMaskPhotoID == item.id) ? currentSubjectMask : nil
		if showOriginal {
			let origBase = currentOriginalBaseImage ?? base
			currentRenderedImage = pipeline.render(baseImage: origBase, isRAW: false, edit: .default, applyCrop: applyCrop)
		} else {
			var edit = session.edit(for: item.id)
			if edit.light.usesSubjectMask, mask == nil {
				ensureSubjectMaskIfNeeded()
			}
			if currentDecodedAsRAW, let baked = currentBaseRAWLight {
				let dExp = edit.light.exposure - baked.exposure
				let dWarmth = edit.light.warmth - baked.warmth
				let dTint = edit.light.tint - baked.tint
				if abs(dExp) > 0.001 || abs(dWarmth) > 0.01 || abs(dTint) > 0.01 {
					edit.light.exposure = dExp
					edit.light.warmth = dWarmth
					edit.light.tint = dTint
					currentRenderedImage = pipeline.render(baseImage: base, isRAW: false, edit: edit, applyCrop: applyCrop, subjectMask: mask)
				} else {
					currentRenderedImage = pipeline.render(baseImage: base, isRAW: true, edit: edit, applyCrop: applyCrop, subjectMask: mask)
				}
			} else {
				currentRenderedImage = pipeline.render(baseImage: base, isRAW: false, edit: edit, applyCrop: applyCrop, subjectMask: mask)
			}
		}
		if activeTab == .look {
			scheduleHistogramRefresh()
		}
	}

	// MARK: - Histogram, Prefetch & Progressive Look Thumbnails

	func scheduleHistogramRefresh() {
		histogramTask?.cancel()
		guard let rendered = currentRenderedImage else {
			currentHistogram = nil
			return
		}
		let box = WorkingImageResult(image: rendered, decodedAsRAW: false)
		let pipeline = pipeline
		histogramTask = Task { [weak self] in
			try? await Task.sleep(for: .milliseconds(60))
			guard !Task.isCancelled else { return }
			let hist = await Task.detached(priority: .utility) {
				ImageAnalyzer.computeHistogram(from: box.image, context: pipeline.context)
			}.value
			guard !Task.isCancelled, let self else { return }
			currentHistogram = hist
		}
	}

	func prefetchNeighbors(around id: String) {
		prefetchTask?.cancel()
		let list = session.visibleItems
		guard let idx = list.firstIndex(where: { $0.id == id }) else { return }
		let neighborIndices = [idx + 1, idx - 1, idx + 2].filter { $0 >= 0 && $0 < list.count }
		let neighbors = neighborIndices.map { (list[$0], session.edit(for: list[$0].id)) }
		let cache = cache
		prefetchTask = Task.detached(priority: .utility) {
			for (item, edit) in neighbors {
				if Task.isCancelled { return }
				await cache.prefetchWorkingImage(for: item, edit: edit, maxLongEdge: 2048)
			}
		}
	}

	func ensureLookThumbnailsForCurrentPhoto() {
		guard let id = session.selectedID else { return }
		if lookThumbnailsPhotoID != id {
			refreshLookThumbnails()
		}
	}

	func refreshLookThumbnails() {
		lookThumbTask?.cancel()
		guard let item = session.selectedItem else {
			lookThumbnails = [:]
			lookThumbnailsPhotoID = nil
			return
		}
		let targetPhotoID = item.id
		let looks = allLooks
		let pipeline = pipeline
		let cache = cache

		lookThumbTask = Task { [weak self] in
			guard let cgThumb = await cache.filmstripThumbnail(for: item, maxPixelSize: 220), !Task.isCancelled else { return }

			// Render & publish in progressive batches of 6 so top visible Cinematic Grades appear immediately
			var accumulated: [LookID: CGImage] = [:]
			let batchSize = 6
			var start = 0
			while start < looks.count {
				if Task.isCancelled { return }
				let end = min(start + batchSize, looks.count)
				let slice = Array(looks[start ..< end])
				let batchMap = await Task.detached(priority: .userInitiated) {
					let baseCI = CIImage(cgImage: cgThumb)
					var partial: [LookID: CGImage] = [:]
					for look in slice {
						if Task.isCancelled { return partial }
						if let rendered = pipeline.renderThumbnailCGImage(baseImage: baseCI, look: look) {
							partial[look] = rendered
						}
					}
					return partial
				}.value
				guard !Task.isCancelled, let self, session.selectedID == targetPhotoID else { return }
				for (k, v) in batchMap {
					accumulated[k] = v
				}
				lookThumbnails = accumulated
				start = end
			}
			self?.lookThumbnailsPhotoID = targetPhotoID
		}
	}
}
