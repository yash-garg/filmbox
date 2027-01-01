import CoreGraphics
@preconcurrency import CoreImage
import Foundation
import ImageIO
import UniformTypeIdentifiers

public extension ImagePipeline {
	func estimateExportBytes(for item: PhotoItem, edit: PhotoEdit, settings: ExportSettings) -> Int? {
		estimateExportBytesByFormat(for: item, edit: edit, settings: settings)[settings.format]
	}

	func estimateExportBytesByFormat(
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

	func renderClipboardJPEGData(for item: PhotoItem, edit: PhotoEdit, maxLongEdge: Int = 2400) -> Data? {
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

	func export(
		item: PhotoItem,
		edit: PhotoEdit,
		settings: ExportSettings,
		toDirectory directory: URL
	) throws -> URL {
		try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)

		guard let loaded = loadBaseImageWithStatus(for: item, edit: edit, maxLongEdge: nil) else {
			throw ImagePipelineError.failedToLoadSource(item.sourceURL)
		}
		let subjectMask: CIImage? = edit.light.usesSubjectMask
			? SubjectMasker.generateMask(from: loaded.image, context: context)
			: nil
		var rendered = render(baseImage: loaded.image, isRAW: loaded.decodedAsRAW, edit: edit, applyCrop: true, subjectMask: subjectMask)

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

		// HDR Gain-Map export for JPEG & HEIF when HDR is enabled (without gallery border)
		if edit.hdrEnabled, settings.borderStyle == .none, settings.format == .jpeg || settings.format == .heif {
			var sdrEdit = edit
			sdrEdit.hdrEnabled = false
			let sdrBase = loadBaseImageWithStatus(for: item, edit: sdrEdit, maxLongEdge: nil)
			var sdrRendered = sdrBase.map {
				render(baseImage: $0.image, isRAW: $0.decodedAsRAW, edit: sdrEdit, applyCrop: true, subjectMask: subjectMask)
			} ?? rendered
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

		guard var cgImage = context.createCGImage(rendered, from: rendered.extent, format: .RGBA8, colorSpace: outputSpace) else {
			throw ImagePipelineError.failedToRenderCGImage
		}

		if settings.borderStyle != .none {
			let caption: ExportCaptionParts? = settings.includeExifCaption
				? ExportBorderRenderer.captionParts(for: PhotoMetadata.read(for: item))
				: nil
			if let framed = ExportBorderRenderer.apply(
				to: cgImage,
				style: settings.borderStyle,
				caption: caption,
				colorSpace: outputSpace
			) {
				cgImage = framed
			}
		}

		var finalMeta = sanitizedMetadata(
			from: item.sourceURL,
			outputWidth: cgImage.width,
			outputHeight: cgImage.height,
			removeLocation: settings.removeLocation
		)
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

	static func uniqueDestinationURL(directory: URL, stem: String, ext: String) -> URL {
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
}

private extension ImagePipeline {
	func encodeToMemory(cgImage: CGImage, format: ExportFormat, quality: ExportQuality) -> Data? {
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

	func sanitizedMetadata(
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
