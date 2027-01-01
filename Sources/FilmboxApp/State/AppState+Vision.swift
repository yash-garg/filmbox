import FilmboxCore
import Foundation

extension AppState {
	func autoGradeCurrentPhoto() {
		guard !isAutoGrading, let item = session.selectedItem else { return }
		let cache = cache
		let pipeline = pipeline
		isAutoGrading = true
		autoGradeStatus = "Analyzing…"

		autoGradeTask?.cancel()
		autoGradeTask = Task { [weak self] in
			let result: AutoGradeResult? = await Task.detached(priority: .userInitiated) {
				guard let thumb = await cache.filmstripThumbnail(for: item, maxPixelSize: 512) else {
					return nil
				}
				return AutoGrader.analyze(cgImage: thumb, context: pipeline.context)
			}.value
			guard !Task.isCancelled, let self else { return }
			isAutoGrading = false
			autoGradeStatus = nil
			guard let result else {
				showTransientBanner("Could not analyze photo.")
				return
			}
			updateCurrentEdit(recordUndo: true, reloadRAWIfNeeded: true) { edit in
				edit.look = .builtIn(result.look)
				edit.lookStrength = result.lookStrength
				edit.grain = result.grain
				edit.light = result.light
			}
			showTransientBanner("\(result.sceneLabel) · Applied \(result.look.displayName)")
		}
	}

	func autoGradeUneditedFolder() {
		guard !isAutoGrading else { return }
		let targets = session.items.filter { !session.edit(for: $0.id).hasEdits }
		guard !targets.isEmpty else {
			showTransientBanner("All photos already have edits.")
			return
		}
		let cache = cache
		let pipeline = pipeline
		isAutoGrading = true
		autoGradeStatus = "Auto-grading 0 / \(targets.count)…"

		autoGradeTask?.cancel()
		autoGradeTask = Task { [weak self] in
			var graded = 0
			for (idx, item) in targets.enumerated() {
				if Task.isCancelled { break }
				self?.autoGradeStatus = "Auto-grading \(idx + 1) / \(targets.count)…"
				let result: AutoGradeResult? = await Task.detached(priority: .userInitiated) {
					guard let thumb = await cache.filmstripThumbnail(for: item, maxPixelSize: 512) else {
						return nil
					}
					return AutoGrader.analyze(cgImage: thumb, context: pipeline.context)
				}.value
				guard !Task.isCancelled, let self else { return }
				if let result {
					session.updateEdit(for: item.id, recordUndo: true) { edit in
						edit.look = .builtIn(result.look)
						edit.lookStrength = result.lookStrength
						edit.grain = result.grain
						edit.light = result.light
					}
					graded += 1
					if session.selectedID == item.id {
						loadSelectedPhoto(refreshLookThumbnails: false, prefetch: false)
					}
				}
			}
			guard let self else { return }
			isAutoGrading = false
			autoGradeStatus = nil
			if graded > 0 {
				scheduleSidecarSave()
				scheduleEstimateRefresh()
				showTransientBanner("Auto-graded \(graded) \(graded == 1 ? "photo" : "photos")")
			}
		}
	}

	func ensureSubjectMaskIfNeeded() {
		guard let item = session.selectedItem,
		      session.edit(for: item.id).light.usesSubjectMask,
		      currentSubjectMaskPhotoID != item.id,
		      !isGeneratingSubjectMask,
		      let base = currentOriginalBaseImage ?? currentBaseImage
		else {
			return
		}
		let targetID = item.id
		let box = WorkingImageResult(image: base, decodedAsRAW: false)
		let pipeline = pipeline
		isGeneratingSubjectMask = true

		subjectMaskTask?.cancel()
		subjectMaskTask = Task { [weak self] in
			let maskBox: WorkingImageResult? = await Task.detached(priority: .userInitiated) {
				guard let mask = SubjectMasker.generateMask(from: box.image, context: pipeline.context) else {
					return nil
				}
				return WorkingImageResult(image: mask, decodedAsRAW: false)
			}.value
			guard !Task.isCancelled, let self, session.selectedID == targetID else { return }
			isGeneratingSubjectMask = false
			currentSubjectMaskPhotoID = targetID
			currentSubjectMask = maskBox?.image
			if maskBox == nil {
				showTransientBanner("No foreground subject detected on this photo.")
			} else {
				rerenderCurrentFromBase()
			}
		}
	}

	func autoStraightenHorizon() {
		guard !isDetectingHorizon, let base = currentBaseImage, let item = session.selectedItem else { return }
		var editNoStraighten = session.edit(for: item.id)
		editNoStraighten.crop.straightenDegrees = 0
		let imageForVision = pipeline.render(baseImage: base, isRAW: currentDecodedAsRAW, edit: editNoStraighten, applyCrop: false)
		let box = WorkingImageResult(image: imageForVision, decodedAsRAW: false)
		let pipeline = pipeline
		isDetectingHorizon = true

		Task { [weak self] in
			let detected = await Task.detached(priority: .userInitiated) {
				ImageAnalyzer.detectHorizonAngleDegrees(from: box.image, context: pipeline.context)
			}.value
			guard let self else { return }
			isDetectingHorizon = false
			if let angle = detected {
				updateCurrentEdit(recordUndo: true) { $0.crop.straightenDegrees = angle }
			} else {
				FilmboxLog.vision.info("No clear horizon detected on \(item.stem, privacy: .public)")
				showTransientBanner("No clear horizon detected on this photo.")
			}
		}
	}
}
