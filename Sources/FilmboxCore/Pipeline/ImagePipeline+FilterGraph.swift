import CoreGraphics
@preconcurrency import CoreImage
import CoreImage.CIFilterBuiltins
import Foundation

public extension ImagePipeline {
	func render(
		baseImage: CIImage,
		isRAW: Bool,
		edit: PhotoEdit,
		applyCrop: Bool,
		subjectMask: CIImage? = nil
	) -> CIImage {
		var image = baseImage

		if image.extent.origin != .zero {
			image = image.transformed(by: CGAffineTransform(translationX: -image.extent.origin.x, y: -image.extent.origin.y))
		}

		// 0. Sensor/lens dust spot healing (in uncropped sensor space, before grading & grain)
		if !edit.spots.isEmpty {
			image = applySpotHeals(to: image, spots: edit.spots)
		}

		// 0.5 Smart Subject / Background exposure split (Vision foreground mask)
		if edit.light.usesSubjectMask, let subjectMask {
			image = applySubjectMask(
				to: image,
				mask: subjectMask,
				subjectEV: edit.light.subjectExposure,
				backgroundEV: edit.light.backgroundDim
			)
		}

		// 1. Light & color adjustments
		image = applyLight(to: image, light: edit.light, isRAW: isRAW)

		// 2. 3D LUT (Look) + Strength blend (preserving >1.0 HDR specular headroom when HDR is on)
		image = applyLook(to: image, edit: edit)

		// 2.5 35mm film halation (warm red-orange highlight bleed)
		if edit.halation > 0.01 {
			image = applyHalation(to: image, amount: edit.halation)
		}

		// 3. Film grain (resolution-consistent)
		if edit.grain != .off {
			image = applyFilmGrain(to: image, level: edit.grain)
		}

		// 4. Geometry: quarter turns, horizontal flip, straighten, crop
		image = applyGeometry(to: image, crop: edit.crop, applyCrop: applyCrop)

		// 5. Vignette (applied after crop so corners stay centered on final frame)
		if abs(edit.light.vignette) > 0.01 {
			let f = CIFilter.vignette()
			f.inputImage = image
			f.intensity = Float((edit.light.vignette / 100.0) * 1.6)
			f.radius = 1.8
			if let out = f.outputImage { image = out }
		}

		return image
	}

	func renderPreview(for item: PhotoItem, edit: PhotoEdit, maxLongEdge: Int, applyCrop: Bool) -> CIImage? {
		guard let loaded = loadBaseImageWithStatus(for: item, edit: edit, maxLongEdge: maxLongEdge) else {
			return nil
		}
		return render(baseImage: loaded.image, isRAW: loaded.decodedAsRAW, edit: edit, applyCrop: applyCrop)
	}

	func renderThumbnailCGImage(baseImage: CIImage, look: LookID) -> CGImage? {
		var edit = PhotoEdit.default
		edit.look = look
		let out = render(baseImage: baseImage, isRAW: false, edit: edit, applyCrop: false)
		return context.createCGImage(out, from: out.extent, format: .RGBA8, colorSpace: srgbColorSpace)
	}
}

private extension ImagePipeline {
	func applyLight(to input: CIImage, light: LightSettings, isRAW: Bool) -> CIImage {
		var image = input

		if !isRAW {
			if abs(light.exposure) > 0.001 {
				let f = CIFilter.exposureAdjust()
				f.inputImage = image
				f.ev = Float(light.exposure)
				if let out = f.outputImage { image = out }
			}
			if abs(light.warmth) > 0.01 || abs(light.tint) > 0.01 {
				let f = CIFilter.temperatureAndTint()
				f.inputImage = image
				let sourceTemp = max(2000, min(15000, 6500.0 + light.warmth * 28.0))
				let sourceTint = max(-150, min(150, light.tint * 1.2))
				f.neutral = CIVector(x: sourceTemp, y: sourceTint)
				f.targetNeutral = CIVector(x: 6500, y: 0)
				if let out = f.outputImage { image = out }
			}
		}

		if abs(light.highlights) > 0.01 || abs(light.shadows) > 0.01 {
			let f = CIFilter.highlightShadowAdjust()
			f.inputImage = image
			f.highlightAmount = Float(max(0.0, min(1.0, 1.0 - max(0, -light.highlights) / 100.0)))
			f.shadowAmount = Float(max(-1.0, min(1.0, light.shadows / 100.0)))
			if let out = f.outputImage { image = out }
			if light.highlights > 0.01 {
				let gamma = CIFilter.gammaAdjust()
				gamma.inputImage = image
				gamma.power = Float(max(0.75, 1.0 - (light.highlights / 100.0) * 0.18))
				if let out = gamma.outputImage { image = out }
			}
		}

		if abs(light.whites) > 0.01 || abs(light.blacks) > 0.01 {
			let f = CIFilter.toneCurve()
			f.inputImage = image
			let blackLift = max(-0.14, min(0.14, (light.blacks / 100.0) * 0.14))
			let whiteShift = max(-0.14, min(0.14, (light.whites / 100.0) * 0.14))
			f.point0 = CGPoint(x: 0.0, y: max(0.0, min(0.25, blackLift)))
			f.point1 = CGPoint(x: 0.25, y: max(0.05, min(0.45, 0.25 + blackLift * 0.55)))
			f.point2 = CGPoint(x: 0.5, y: 0.5)
			f.point3 = CGPoint(x: 0.75, y: max(0.55, min(0.95, 0.75 + whiteShift * 0.55)))
			f.point4 = CGPoint(x: 1.0, y: max(0.75, min(1.0, 1.0 + whiteShift)))
			if let out = f.outputImage { image = out }
		}

		if abs(light.contrast) > 0.01 || abs(light.saturation) > 0.01 {
			let f = CIFilter.colorControls()
			f.inputImage = image
			f.contrast = Float(max(0.5, 1.0 + (light.contrast / 100.0) * 0.45))
			f.saturation = Float(max(0.0, 1.0 + (light.saturation / 100.0)))
			if let out = f.outputImage { image = out }
		}

		if abs(light.vibrance) > 0.01 {
			let f = CIFilter.vibrance()
			f.inputImage = image
			f.amount = Float(light.vibrance / 100.0)
			if let out = f.outputImage { image = out }
		}

		if abs(light.clarity) > 0.01 {
			let extent = image.extent
			let radius = Float(max(6.0, max(extent.width, extent.height) * 0.018))
			if light.clarity > 0 {
				let f = CIFilter.unsharpMask()
				f.inputImage = image.clampedToExtent()
				f.radius = radius
				f.intensity = Float((light.clarity / 100.0) * 0.75)
				if let out = f.outputImage?.cropped(to: extent) { image = out }
			} else {
				let blur = CIFilter.gaussianBlur()
				blur.inputImage = image.clampedToExtent()
				blur.radius = radius * 0.65
				if let blurred = blur.outputImage?.cropped(to: extent) {
					let blend = CIFilter.dissolveTransition()
					blend.inputImage = image
					blend.targetImage = blurred
					blend.time = Float((-light.clarity / 100.0) * 0.42)
					if let out = blend.outputImage { image = out }
				}
			}
		}

		if light.sharpness > 0.01 {
			let f = CIFilter.sharpenLuminance()
			f.inputImage = image
			f.sharpness = Float((light.sharpness / 100.0) * 1.4)
			f.radius = 1.6
			if let out = f.outputImage { image = out }
		}

		return image
	}

	func applyLook(to preLUT: CIImage, edit: PhotoEdit) -> CIImage {
		guard edit.lookStrength > 0.001, let cube = resolveCube(for: edit.look) else {
			return preLUT
		}
		let lutFilter = CIFilter.colorCubeWithColorSpace()
		lutFilter.inputImage = preLUT
		lutFilter.cubeDimension = Float(cube.dimension)
		lutFilter.cubeData = cube.rgbaFloatData
		lutFilter.colorSpace = srgbColorSpace
		guard var graded = lutFilter.outputImage else { return preLUT }

		if edit.hdrEnabled {
			let shiftDown = CIFilter.colorMatrix()
			shiftDown.inputImage = preLUT
			shiftDown.biasVector = CIVector(x: -1, y: -1, z: -1, w: 0)
			if let shifted = shiftDown.outputImage {
				let clampPos = CIFilter.colorClamp()
				clampPos.inputImage = shifted
				clampPos.minComponents = CIVector(x: 0, y: 0, z: 0, w: 0)
				clampPos.maxComponents = CIVector(x: 16, y: 16, z: 16, w: 1)
				if let headroom = clampPos.outputImage {
					let add = CIFilter.additionCompositing()
					add.inputImage = headroom
					add.backgroundImage = graded
					if let combined = add.outputImage?.cropped(to: preLUT.extent) {
						graded = combined
					}
				}
			}
		}

		if edit.lookStrength >= 0.999 {
			return graded
		}
		let blend = CIFilter.dissolveTransition()
		blend.inputImage = preLUT
		blend.targetImage = graded
		blend.time = Float(min(max(edit.lookStrength, 0), 1))
		return blend.outputImage ?? graded
	}

	func applySpotHeals(to input: CIImage, spots: [SpotHeal]) -> CIImage {
		let extent = input.extent
		let w = extent.width
		let h = extent.height
		guard w > 1, h > 1 else { return input }
		let longEdge = max(w, h)
		var image = input

		for spot in spots {
			let cx = spot.x * w
			let cy = (1.0 - spot.y) * h
			let r = max(3.0, spot.radius * longEdge)

			let offsetDist = r * 2.1
			let sampleDX = (cx + offsetDist + r < w) ? offsetDist : -offsetDist

			let patch = image
				.clampedToExtent()
				.transformed(by: CGAffineTransform(translationX: -sampleDX, y: 0))
				.cropped(to: extent)

			let maskFilter = CIFilter.radialGradient()
			maskFilter.center = CGPoint(x: cx, y: cy)
			maskFilter.radius0 = Float(r * 0.45)
			maskFilter.radius1 = Float(r * 1.2)
			maskFilter.color0 = CIColor(red: 1, green: 1, blue: 1, alpha: 1)
			maskFilter.color1 = CIColor(red: 0, green: 0, blue: 0, alpha: 0)
			guard let mask = maskFilter.outputImage?.cropped(to: extent) else { continue }

			let blend = CIFilter.blendWithAlphaMask()
			blend.inputImage = patch
			blend.backgroundImage = image
			blend.maskImage = mask
			if let out = blend.outputImage?.cropped(to: extent) {
				image = out
			}
		}
		return image
	}

	func applySubjectMask(to image: CIImage, mask: CIImage, subjectEV: Double, backgroundEV: Double) -> CIImage {
		let extent = image.extent
		guard !extent.isEmpty, !mask.extent.isEmpty else { return image }

		// Scale and softly feather the Vision mask to match image extent
		let scaleX = extent.width / max(1, mask.extent.width)
		let scaleY = extent.height / max(1, mask.extent.height)
		let scaledMask = mask
			.transformed(by: CGAffineTransform(translationX: -mask.extent.origin.x, y: -mask.extent.origin.y))
			.transformed(by: CGAffineTransform(scaleX: scaleX, y: scaleY))
			.clampedToExtent()

		let feather = CIFilter.gaussianBlur()
		feather.inputImage = scaledMask
		feather.radius = Float(max(2.0, max(extent.width, extent.height) * 0.004))
		guard let softMask = feather.outputImage?.cropped(to: extent) else { return image }

		var subjectImg = image
		if abs(subjectEV) > 0.005 {
			let f = CIFilter.exposureAdjust()
			f.inputImage = image
			f.ev = Float(subjectEV)
			if let out = f.outputImage { subjectImg = out }
		}

		var backgroundImg = image
		if abs(backgroundEV) > 0.005 {
			let f = CIFilter.exposureAdjust()
			f.inputImage = image
			f.ev = Float(backgroundEV)
			if let out = f.outputImage { backgroundImg = out }
		}

		let blend = CIFilter.blendWithMask()
		blend.inputImage = subjectImg
		blend.backgroundImage = backgroundImg
		blend.maskImage = softMask
		return blend.outputImage?.cropped(to: extent) ?? image
	}

	func applyHalation(to image: CIImage, amount: Double) -> CIImage {
		let extent = image.extent
		guard !extent.isEmpty else { return image }

		// 1. Isolate bright highlights above 0.76
		let thresh = CIFilter.colorMatrix()
		thresh.inputImage = image
		thresh.rVector = CIVector(x: 4.2, y: 0, z: 0, w: 0)
		thresh.gVector = CIVector(x: 0, y: 4.2, z: 0, w: 0)
		thresh.bVector = CIVector(x: 0, y: 0, z: 4.2, w: 0)
		thresh.biasVector = CIVector(x: -3.2, y: -3.2, z: -3.2, w: 0)
		guard let shifted = thresh.outputImage else { return image }

		let clampPos = CIFilter.colorClamp()
		clampPos.inputImage = shifted
		clampPos.minComponents = CIVector(x: 0, y: 0, z: 0, w: 0)
		clampPos.maxComponents = CIVector(x: 2.0, y: 2.0, z: 2.0, w: 1)
		guard let highlights = clampPos.outputImage else { return image }

		// 2. Tint highlights warm 35mm film-base red-orange scaled by halation strength
		let strength = CGFloat(min(max(amount / 100.0, 0), 1))
		let tint = CIFilter.colorMatrix()
		tint.inputImage = highlights
		tint.rVector = CIVector(x: 0.85 * strength, y: 0.25 * strength, z: 0.05 * strength, w: 0)
		tint.gVector = CIVector(x: 0.16 * strength, y: 0.12 * strength, z: 0.0, w: 0)
		tint.bVector = CIVector(x: 0.02 * strength, y: 0.01 * strength, z: 0.01 * strength, w: 0)
		tint.aVector = CIVector(x: 0, y: 0, z: 0, w: 1)
		guard let tinted = tint.outputImage else { return image }

		// 3. Resolution-consistent optical bloom blur
		let longEdge = max(extent.width, extent.height)
		let radius = Float(max(6.0, longEdge * 0.016))
		let blur = CIFilter.gaussianBlur()
		blur.inputImage = tinted.clampedToExtent()
		blur.radius = radius
		guard let glow = blur.outputImage?.cropped(to: extent) else { return image }

		// 4. Screen blend over image so highlights bloom softly without clipping midtones
		let blend = CIFilter.screenBlendMode()
		blend.inputImage = glow
		blend.backgroundImage = image
		return blend.outputImage?.cropped(to: extent) ?? image
	}

	func applyFilmGrain(to image: CIImage, level: GrainLevel) -> CIImage {
		let extent = image.extent
		guard !extent.isEmpty else { return image }

		let noise = CIFilter.randomGenerator().outputImage ?? CIImage.empty()
		let longEdge = max(extent.width, extent.height)
		let grainScale = max(0.75, longEdge / 1600.0)
		var grain = noise
			.transformed(by: CGAffineTransform(scaleX: grainScale, y: grainScale))
			.cropped(to: extent)

		let mono = CIFilter.colorControls()
		mono.inputImage = grain
		mono.saturation = 0
		if let out = mono.outputImage { grain = out }

		let alphaScale = CIFilter.colorMatrix()
		alphaScale.inputImage = grain
		alphaScale.aVector = CIVector(x: 0, y: 0, z: 0, w: level.intensity)
		if let out = alphaScale.outputImage { grain = out }

		let blend = CIFilter.softLightBlendMode()
		blend.inputImage = grain
		blend.backgroundImage = image
		return blend.outputImage?.cropped(to: extent) ?? image
	}

	func applyGeometry(to input: CIImage, crop: CropSettings, applyCrop: Bool) -> CIImage {
		var image = input

		let turns = ((crop.quarterTurnsCCW % 4) + 4) % 4
		if turns != 0 {
			let angle = CGFloat(turns) * (.pi / 2.0)
			image = image.transformed(by: CGAffineTransform(rotationAngle: angle))
			image = image.transformed(by: CGAffineTransform(translationX: -image.extent.origin.x, y: -image.extent.origin.y))
		}

		if crop.flippedHorizontal {
			let w = image.extent.width
			image = image.transformed(by: CGAffineTransform(scaleX: -1, y: 1).translatedBy(x: -w, y: 0))
			image = image.transformed(by: CGAffineTransform(translationX: -image.extent.origin.x, y: -image.extent.origin.y))
		}

		if abs(crop.straightenDegrees) > 0.01 {
			let w = image.extent.width
			let h = image.extent.height
			let rad = CGFloat(-crop.straightenDegrees) * .pi / 180.0
			let absRad = abs(rad)
			let sinA = sin(absRad)
			let cosA = cos(absRad)
			let scaleW = (w * cosA + h * sinA) / max(1, w)
			let scaleH = (w * sinA + h * cosA) / max(1, h)
			let zoom = max(scaleW, scaleH)

			let cx = w / 2.0
			let cy = h / 2.0
			var transform = CGAffineTransform(translationX: cx, y: cy)
			transform = transform.scaledBy(x: zoom, y: zoom)
			transform = transform.rotated(by: rad)
			transform = transform.translatedBy(x: -cx, y: -cy)

			image = image.transformed(by: transform).cropped(to: CGRect(x: 0, y: 0, width: w, height: h))
		}

		if applyCrop, crop.rect != .full {
			let r = crop.rect.clamped()
			let w = image.extent.width
			let h = image.extent.height
			let cropX = r.x * w
			let cropW = r.width * w
			let cropH = r.height * h
			let cropY = (1.0 - r.y - r.height) * h
			let rect = CGRect(x: cropX, y: cropY, width: cropW, height: cropH).integral
			image = image.cropped(to: rect)
			image = image.transformed(by: CGAffineTransform(translationX: -image.extent.origin.x, y: -image.extent.origin.y))
		}

		return image
	}
}
