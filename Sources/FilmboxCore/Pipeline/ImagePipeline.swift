import CoreGraphics
import CoreImage
import CoreImage.CIFilterBuiltins
import Foundation
import ImageIO
import Metal
import UniformTypeIdentifiers

public enum ImagePipelineError: Error, Sendable {
	case failedToLoadSource(URL)
	case failedToRenderCGImage
	case failedToCreateDestination(URL)
	case failedToFinalizeExport(URL)
}

public final class ImagePipeline: @unchecked Sendable {
	public let device: MTLDevice?
	public let context: CIContext
	private let srgbColorSpace = CGColorSpace(name: CGColorSpace.sRGB)!
	private let displayP3ColorSpace = CGColorSpace(name: CGColorSpace.displayP3)!
	public let extendedLinearDisplayP3ColorSpace = CGColorSpace(name: CGColorSpace.extendedLinearDisplayP3)!
	private let lock = NSLock()
	private var customCubeCache: [String: ColorCube] = [:]

	public func cgColorSpace(for space: OutputColorSpace) -> CGColorSpace {
		switch space {
		case .displayP3: displayP3ColorSpace
		case .sRGB: srgbColorSpace
		}
	}

	public init() {
		let mtlDevice = MTLCreateSystemDefaultDevice()
		device = mtlDevice
		let options: [CIContextOption: Any] = [
			.workingColorSpace: CGColorSpace(name: CGColorSpace.extendedLinearSRGB)!,
			.workingFormat: CIFormat.RGBAh,
			.cacheIntermediates: true,
		]
		if let mtlDevice {
			context = CIContext(mtlDevice: mtlDevice, options: options)
		} else {
			context = CIContext(options: options)
		}
	}

	public func invalidateCustomCubeCache(fileName: String) {
		lock.lock()
		customCubeCache.removeValue(forKey: fileName)
		lock.unlock()
	}

	// MARK: - Loading Base Image

	public func loadBaseImageWithStatus(for item: PhotoItem, edit: PhotoEdit, maxLongEdge: Int?) -> (image: CIImage, decodedAsRAW: Bool)? {
		if item.isRAW {
			if let rawFilter = CIRAWFilter(imageURL: item.sourceURL) {
				if let maxLongEdge, item.pixelWidth > 0, item.pixelHeight > 0 {
					let longEdge = max(item.pixelWidth, item.pixelHeight)
					if longEdge > maxLongEdge {
						rawFilter.scaleFactor = Float(maxLongEdge) / Float(longEdge)
					}
				}
				rawFilter.exposure = Float(edit.light.exposure)
				if edit.rawFlat {
					rawFilter.boostAmount = 0.0
					rawFilter.boostShadowAmount = 0.0
				}
				if edit.hdrEnabled {
					rawFilter.extendedDynamicRangeAmount = 1.0
				}
				if abs(edit.light.warmth) > 0.01 {
					let baseTemp = rawFilter.neutralTemperature
					rawFilter.neutralTemperature = max(2000, min(50000, baseTemp + Float(edit.light.warmth * 28.0)))
				}
				if abs(edit.light.tint) > 0.01 {
					let baseTint = rawFilter.neutralTint
					rawFilter.neutralTint = max(-150, min(150, baseTint + Float(edit.light.tint * 1.2)))
				}
				if let output = rawFilter.outputImage {
					return (output, true)
				}
			}
			guard let fallback = loadRasterImage(url: item.sourceURL, maxLongEdge: maxLongEdge, hdrEnabled: edit.hdrEnabled) else {
				return nil
			}
			return (fallback, false)
		} else {
			guard let raster = loadRasterImage(url: item.sourceURL, maxLongEdge: maxLongEdge, hdrEnabled: edit.hdrEnabled) else {
				return nil
			}
			return (raster, false)
		}
	}

	public func loadBaseImage(for item: PhotoItem, edit: PhotoEdit, maxLongEdge: Int?) -> CIImage? {
		loadBaseImageWithStatus(for: item, edit: edit, maxLongEdge: maxLongEdge)?.image
	}

	private func scaleToFitLongEdge(_ image: CIImage, maxLongEdge: Int) -> CIImage {
		let extent = image.extent
		let longEdge = max(extent.width, extent.height)
		guard longEdge > CGFloat(maxLongEdge), longEdge > 0 else {
			return ensureOpaqueIntegerExtent(image)
		}
		let normalized = extent.origin == .zero
			? image
			: image.transformed(by: CGAffineTransform(translationX: -extent.origin.x, y: -extent.origin.y))
		let scale = CGFloat(maxLongEdge) / longEdge
		let targetW = max(1, floor(extent.width * scale))
		let targetH = max(1, floor(extent.height * scale))
		let lanczos = CIFilter.lanczosScaleTransform()
		lanczos.inputImage = normalized.clampedToExtent()
		lanczos.scale = Float(scale)
		lanczos.aspectRatio = 1.0
		guard let scaled = lanczos.outputImage else {
			return ensureOpaqueIntegerExtent(normalized)
		}
		return scaled.cropped(to: CGRect(x: 0, y: 0, width: targetW, height: targetH))
	}

	private func ensureOpaqueIntegerExtent(_ image: CIImage) -> CIImage {
		let extent = image.extent
		guard !extent.isEmpty else { return image }
		let normalized = extent.origin == .zero
			? image
			: image.transformed(by: CGAffineTransform(translationX: -extent.origin.x, y: -extent.origin.y))
		let w = max(1, floor(extent.width))
		let h = max(1, floor(extent.height))
		let rect = CGRect(x: 0, y: 0, width: w, height: h)
		return normalized.clampedToExtent().cropped(to: rect)
	}

	private func loadRasterImage(url: URL, maxLongEdge: Int?, hdrEnabled: Bool = false) -> CIImage? {
		var opts: [CIImageOption: Any] = [.applyOrientationProperty: true]
		if hdrEnabled {
			opts[.expandToHDR] = true
		}
		guard var image = CIImage(contentsOf: url, options: opts) else {
			return nil
		}
		if let maxLongEdge {
			image = scaleToFitLongEdge(image, maxLongEdge: maxLongEdge)
		}
		return image
	}

	// MARK: - Full Filter Chain

	public func render(baseImage: CIImage, isRAW: Bool, edit: PhotoEdit, applyCrop: Bool) -> CIImage {
		var image = baseImage

		// Normalize origin to (0, 0)
		if image.extent.origin != .zero {
			image = image.transformed(by: CGAffineTransform(translationX: -image.extent.origin.x, y: -image.extent.origin.y))
		}

		// 0. Sensor/lens dust spot healing (in uncropped sensor space, before grading & grain)
		if !edit.spots.isEmpty {
			image = applySpotHeals(to: image, spots: edit.spots)
		}

		// 1. Light adjustments (for RAW, exposure + warmth/tint are already applied in linear RAW space)
		if !isRAW {
			if abs(edit.light.exposure) > 0.001 {
				let f = CIFilter.exposureAdjust()
				f.inputImage = image
				f.ev = Float(edit.light.exposure)
				if let out = f.outputImage { image = out }
			}
			if abs(edit.light.warmth) > 0.01 || abs(edit.light.tint) > 0.01 {
				let f = CIFilter.temperatureAndTint()
				f.inputImage = image
				// In CoreImage, higher `neutral.x` tells the filter the source was bluer, warming the output.
				let sourceTemp = max(2000, min(15000, 6500.0 + edit.light.warmth * 28.0))
				let sourceTint = max(-150, min(150, edit.light.tint * 1.2))
				f.neutral = CIVector(x: sourceTemp, y: sourceTint)
				f.targetNeutral = CIVector(x: 6500, y: 0)
				if let out = f.outputImage { image = out }
			}
		}

		if abs(edit.light.highlights) > 0.01 || abs(edit.light.shadows) > 0.01 {
			let f = CIFilter.highlightShadowAdjust()
			f.inputImage = image
			// CIHighlightShadowAdjust defaults: highlightAmount = 1.0 (lower recovers highlights), shadowAmount = 0.0 (-1..1)
			f.highlightAmount = Float(max(0.0, min(1.0, 1.0 - max(0, -edit.light.highlights) / 100.0)))
			f.shadowAmount = Float(max(-1.0, min(1.0, edit.light.shadows / 100.0)))
			if let out = f.outputImage { image = out }
			// Positive highlights boost gentle exposure lift in upper tones via gamma
			if edit.light.highlights > 0.01 {
				let gamma = CIFilter.gammaAdjust()
				gamma.inputImage = image
				gamma.power = Float(max(0.75, 1.0 - (edit.light.highlights / 100.0) * 0.18))
				if let out = gamma.outputImage { image = out }
			}
		}

		if abs(edit.light.whites) > 0.01 || abs(edit.light.blacks) > 0.01 {
			let f = CIFilter.toneCurve()
			f.inputImage = image
			let blackLift = max(-0.14, min(0.14, (edit.light.blacks / 100.0) * 0.14))
			let whiteShift = max(-0.14, min(0.14, (edit.light.whites / 100.0) * 0.14))
			f.point0 = CGPoint(x: 0.0, y: max(0.0, min(0.25, blackLift)))
			f.point1 = CGPoint(x: 0.25, y: max(0.05, min(0.45, 0.25 + blackLift * 0.55)))
			f.point2 = CGPoint(x: 0.5, y: 0.5)
			f.point3 = CGPoint(x: 0.75, y: max(0.55, min(0.95, 0.75 + whiteShift * 0.55)))
			f.point4 = CGPoint(x: 1.0, y: max(0.75, min(1.0, 1.0 + whiteShift)))
			if let out = f.outputImage { image = out }
		}

		if abs(edit.light.contrast) > 0.01 || abs(edit.light.saturation) > 0.01 {
			let f = CIFilter.colorControls()
			f.inputImage = image
			f.contrast = Float(max(0.5, 1.0 + (edit.light.contrast / 100.0) * 0.45))
			f.saturation = Float(max(0.0, 1.0 + (edit.light.saturation / 100.0)))
			if let out = f.outputImage { image = out }
		}

		if abs(edit.light.vibrance) > 0.01 {
			let f = CIFilter.vibrance()
			f.inputImage = image
			f.amount = Float(edit.light.vibrance / 100.0)
			if let out = f.outputImage { image = out }
		}

		if abs(edit.light.clarity) > 0.01 {
			let extent = image.extent
			let radius = Float(max(6.0, max(extent.width, extent.height) * 0.018))
			if edit.light.clarity > 0 {
				let f = CIFilter.unsharpMask()
				f.inputImage = image.clampedToExtent()
				f.radius = radius
				f.intensity = Float((edit.light.clarity / 100.0) * 0.75)
				if let out = f.outputImage?.cropped(to: extent) { image = out }
			} else {
				// Negative clarity = dreamy halation/soft-focus glow
				let blur = CIFilter.gaussianBlur()
				blur.inputImage = image.clampedToExtent()
				blur.radius = radius * 0.65
				if let blurred = blur.outputImage?.cropped(to: extent) {
					let blend = CIFilter.dissolveTransition()
					blend.inputImage = image
					blend.targetImage = blurred
					blend.time = Float((-edit.light.clarity / 100.0) * 0.42)
					if let out = blend.outputImage { image = out }
				}
			}
		}

		if edit.light.sharpness > 0.01 {
			let f = CIFilter.sharpenLuminance()
			f.inputImage = image
			f.sharpness = Float((edit.light.sharpness / 100.0) * 1.4)
			f.radius = 1.6
			if let out = f.outputImage { image = out }
		}

		// 2. 3D LUT (Look) + Strength blend (preserving HDR highlight headroom > 1.0 when HDR is enabled)
		if edit.lookStrength > 0.001, let cube = resolveCube(for: edit.look) {
			let preLUT = image
			let lutFilter = CIFilter.colorCubeWithColorSpace()
			lutFilter.inputImage = image
			lutFilter.cubeDimension = Float(cube.dimension)
			lutFilter.cubeData = cube.rgbaFloatData
			lutFilter.colorSpace = srgbColorSpace
			if var graded = lutFilter.outputImage {
				if edit.hdrEnabled {
					// Extract >1.0 specular HDR headroom: max(0, preLUT - 1.0) and add back over LUT output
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
					image = graded
				} else {
					let blend = CIFilter.dissolveTransition()
					blend.inputImage = preLUT
					blend.targetImage = graded
					blend.time = Float(min(max(edit.lookStrength, 0), 1))
					if let out = blend.outputImage { image = out }
				}
			}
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

	public func renderPreview(for item: PhotoItem, edit: PhotoEdit, maxLongEdge: Int, applyCrop: Bool) -> CIImage? {
		guard let loaded = loadBaseImageWithStatus(for: item, edit: edit, maxLongEdge: maxLongEdge) else {
			return nil
		}
		return render(baseImage: loaded.image, isRAW: loaded.decodedAsRAW, edit: edit, applyCrop: applyCrop)
	}

	public func renderThumbnailCGImage(baseImage: CIImage, look: LookID) -> CGImage? {
		var edit = PhotoEdit.default
		edit.look = look
		let out = render(baseImage: baseImage, isRAW: false, edit: edit, applyCrop: false)
		return context.createCGImage(out, from: out.extent, format: .RGBA8, colorSpace: srgbColorSpace)
	}

	// MARK: - Export & Size Estimation

	public func estimateExportBytes(for item: PhotoItem, edit: PhotoEdit, settings: ExportSettings) -> Int? {
		estimateExportBytesByFormat(for: item, edit: edit, settings: settings)[settings.format]
	}

	public func estimateExportBytesByFormat(
		for item: PhotoItem,
		edit: PhotoEdit,
		settings: ExportSettings
	) -> [ExportFormat: Int] {
		let sampleEdge = 640
		guard let sampleCI = renderPreview(for: item, edit: edit, maxLongEdge: sampleEdge, applyCrop: true),
		      let cgImage = context.createCGImage(sampleCI, from: sampleCI.extent, format: .RGBA8, colorSpace: srgbColorSpace)
		else {
			return [:]
		}

		let cropped = item.croppedDimensions(for: edit.crop)
		let targetW: Double
		let targetH: Double
		if cropped.width > 0, cropped.height > 0 {
			let longEdge = Double(max(cropped.width, cropped.height))
			if let maxEdge = settings.maxLongEdge, longEdge > Double(maxEdge) {
				let scale = Double(maxEdge) / longEdge
				targetW = Double(cropped.width) * scale
				targetH = Double(cropped.height) * scale
			} else {
				targetW = Double(cropped.width)
				targetH = Double(cropped.height)
			}
		} else {
			targetW = Double(cgImage.width)
			targetH = Double(cgImage.height)
		}

		let samplePixels = max(1.0, Double(cgImage.width * cgImage.height))
		let targetPixels = max(1.0, targetW * targetH)
		let areaRatio = targetPixels / samplePixels

		var estimates: [ExportFormat: Int] = [:]
		for format in ExportFormat.allCases {
			guard let encoded = encodeToMemory(cgImage: cgImage, format: format, quality: settings.quality) else {
				continue
			}
			let exponent = format == .png ? 0.96 : 0.88
			let estimated = Double(encoded.count) * pow(areaRatio, exponent)
			estimates[format] = max(encoded.count, Int(estimated.rounded()))
		}
		return estimates
	}

	public func renderClipboardJPEGData(for item: PhotoItem, edit: PhotoEdit, maxLongEdge: Int = 2400) -> Data? {
		guard let rendered = renderPreview(for: item, edit: edit, maxLongEdge: maxLongEdge, applyCrop: true) else {
			return nil
		}
		let clean = ensureOpaqueIntegerExtent(rendered)
		let space = cgColorSpace(for: edit.colorSpace)
		guard let cgImage = context.createCGImage(clean, from: clean.extent, format: .RGBA8, colorSpace: space) else {
			return nil
		}
		return encodeToMemory(cgImage: cgImage, format: .jpeg, quality: .best)
	}

	public func export(
		item: PhotoItem,
		edit: PhotoEdit,
		settings: ExportSettings,
		toDirectory directory: URL
	) throws -> URL {
		try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)

		guard let loaded = loadBaseImageWithStatus(for: item, edit: edit, maxLongEdge: nil) else {
			throw ImagePipelineError.failedToLoadSource(item.sourceURL)
		}
		var rendered = render(baseImage: loaded.image, isRAW: loaded.decodedAsRAW, edit: edit, applyCrop: true)

		if let maxEdge = settings.maxLongEdge {
			rendered = scaleToFitLongEdge(rendered, maxLongEdge: maxEdge)
		} else {
			rendered = ensureOpaqueIntegerExtent(rendered)
		}

		let finalURL = Self.uniqueDestinationURL(
			directory: directory,
			stem: item.stem,
			ext: settings.format.fileExtension
		)
		let tempURL = directory.appendingPathComponent(".\(UUID().uuidString).tmp.\(settings.format.fileExtension)")
		defer { try? FileManager.default.removeItem(at: tempURL) }

		let outputSpace = cgColorSpace(for: edit.colorSpace)
		let metadata = sanitizedMetadata(
			from: item.sourceURL,
			outputWidth: max(1, Int(rendered.extent.width)),
			outputHeight: max(1, Int(rendered.extent.height)),
			removeLocation: settings.removeLocation
		)

		// HDR Gain-Map export for JPEG & HEIF when HDR is enabled
		if edit.hdrEnabled, settings.format == .jpeg || settings.format == .heif {
			var sdrEdit = edit
			sdrEdit.hdrEnabled = false
			let sdrBase = loadBaseImageWithStatus(for: item, edit: sdrEdit, maxLongEdge: nil)
			var sdrRendered = sdrBase.map { render(baseImage: $0.image, isRAW: $0.decodedAsRAW, edit: sdrEdit, applyCrop: true) } ?? rendered
			if let maxEdge = settings.maxLongEdge {
				sdrRendered = scaleToFitLongEdge(sdrRendered, maxLongEdge: maxEdge)
			} else {
				sdrRendered = ensureOpaqueIntegerExtent(sdrRendered)
			}
			let taggedSDR = sdrRendered.settingProperties(metadata as [AnyHashable: Any])
			let repOpts: [CIImageRepresentationOption: Any] = [
				.hdrImage: rendered,
				CIImageRepresentationOption(rawValue: kCGImageDestinationLossyCompressionQuality as String): settings.quality.compressionFactor,
			]
			if settings.format == .jpeg {
				try context.writeJPEGRepresentation(of: taggedSDR, to: tempURL, colorSpace: outputSpace, options: repOpts)
			} else {
				try context.writeHEIFRepresentation(of: taggedSDR, to: tempURL, format: .RGBA8, colorSpace: outputSpace, options: repOpts)
			}
			try FileManager.default.moveItem(at: tempURL, to: finalURL)
			return finalURL
		}

		guard let cgImage = context.createCGImage(rendered, from: rendered.extent, format: .RGBA8, colorSpace: outputSpace) else {
			throw ImagePipelineError.failedToRenderCGImage
		}

		var finalMeta = metadata
		if settings.format.supportsQuality {
			finalMeta[kCGImageDestinationLossyCompressionQuality] = settings.quality.compressionFactor
		}

		guard let destination = CGImageDestinationCreateWithURL(
			tempURL as CFURL,
			settings.format.utType.identifier as CFString,
			1,
			nil
		) else {
			throw ImagePipelineError.failedToCreateDestination(finalURL)
		}

		CGImageDestinationAddImage(destination, cgImage, finalMeta as CFDictionary)
		guard CGImageDestinationFinalize(destination) else {
			throw ImagePipelineError.failedToFinalizeExport(finalURL)
		}

		try FileManager.default.moveItem(at: tempURL, to: finalURL)
		return finalURL
	}

	public static func uniqueDestinationURL(directory: URL, stem: String, ext: String) -> URL {
		let fm = FileManager.default
		let first = directory.appendingPathComponent("\(stem).\(ext)")
		if !fm.fileExists(atPath: first.path) {
			return first
		}
		var suffix = 2
		while true {
			let candidate = directory.appendingPathComponent("\(stem)-\(suffix).\(ext)")
			if !fm.fileExists(atPath: candidate.path) {
				return candidate
			}
			suffix += 1
		}
	}

	// MARK: - Private Helpers

	private func resolveCube(for look: LookID) -> ColorCube? {
		switch look {
		case let .builtIn(builtIn):
			return FujifilmLUTs.cube(for: builtIn)
		case let .custom(_, fileName):
			lock.lock()
			if let cached = customCubeCache[fileName] {
				lock.unlock()
				return cached
			}
			lock.unlock()
			guard let loaded = try? CustomLUTStore.loadCube(fileName: fileName) else { return nil }
			lock.lock()
			customCubeCache[fileName] = loaded
			lock.unlock()
			return loaded
		}
	}

	private func applySpotHeals(to input: CIImage, spots: [SpotHeal]) -> CIImage {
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

			// Sample clean neighbor ~2.1x radius away; flip inward near the right edge
			let offsetDist = r * 2.1
			let sampleDX = (cx + offsetDist + r < w) ? offsetDist : -offsetDist

			// Shift clamped image so the clean neighbor pixels land on (cx, cy)
			let patch = image
				.clampedToExtent()
				.transformed(by: CGAffineTransform(translationX: -sampleDX, y: 0))
				.cropped(to: extent)

			// Soft feathered radial alpha mask centered on the dust spot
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

	private func applyFilmGrain(to image: CIImage, level: GrainLevel) -> CIImage {
		let extent = image.extent
		guard !extent.isEmpty else { return image }

		let noise = CIFilter.randomGenerator().outputImage ?? CIImage.empty()
		// Scale grain softly relative to image long edge so preview & export grain size match visually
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

	private func applyGeometry(to input: CIImage, crop: CropSettings, applyCrop: Bool) -> CIImage {
		var image = input

		// 1. Quarter-turns CCW
		let turns = ((crop.quarterTurnsCCW % 4) + 4) % 4
		if turns != 0 {
			let angle = CGFloat(turns) * (.pi / 2.0)
			image = image.transformed(by: CGAffineTransform(rotationAngle: angle))
			image = image.transformed(by: CGAffineTransform(translationX: -image.extent.origin.x, y: -image.extent.origin.y))
		}

		// 2. Horizontal flip
		if crop.flippedHorizontal {
			let w = image.extent.width
			image = image.transformed(by: CGAffineTransform(scaleX: -1, y: 1).translatedBy(x: -w, y: 0))
			image = image.transformed(by: CGAffineTransform(translationX: -image.extent.origin.x, y: -image.extent.origin.y))
		}

		// 3. Straighten (rotate around center and zoom in just enough to avoid empty corners)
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

		// 4. Normalized crop rect (UI uses top-left origin; CoreImage uses bottom-left origin)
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

	private func encodeToMemory(cgImage: CGImage, format: ExportFormat, quality: ExportQuality) -> Data? {
		let data = NSMutableData()
		guard let dest = CGImageDestinationCreateWithData(data as CFMutableData, format.utType.identifier as CFString, 1, nil) else {
			return nil
		}
		var opts: [CFString: Any] = [:]
		if format.supportsQuality {
			opts[kCGImageDestinationLossyCompressionQuality] = quality.compressionFactor
		}
		CGImageDestinationAddImage(dest, cgImage, opts as CFDictionary)
		guard CGImageDestinationFinalize(dest) else { return nil }
		return data as Data
	}

	private func sanitizedMetadata(
		from sourceURL: URL,
		outputWidth: Int,
		outputHeight: Int,
		removeLocation: Bool
	) -> [CFString: Any] {
		var result: [CFString: Any] = [kCGImagePropertyOrientation: 1]
		guard let source = CGImageSourceCreateWithURL(sourceURL as CFURL, nil),
		      let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any]
		else {
			return result
		}

		if var exif = props[kCGImagePropertyExifDictionary] as? [CFString: Any] {
			exif[kCGImagePropertyExifPixelXDimension] = outputWidth
			exif[kCGImagePropertyExifPixelYDimension] = outputHeight
			result[kCGImagePropertyExifDictionary] = exif
		}
		if var tiff = props[kCGImagePropertyTIFFDictionary] as? [CFString: Any] {
			tiff[kCGImagePropertyTIFFOrientation] = 1
			result[kCGImagePropertyTIFFDictionary] = tiff
		}
		if !removeLocation, let gps = props[kCGImagePropertyGPSDictionary] {
			result[kCGImagePropertyGPSDictionary] = gps
		}
		return result
	}
}
