import CoreGraphics
import CoreImage
@testable import FilmboxCore
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers

private func writeSyntheticJPEG(to url: URL, width: Int = 120, height: Int = 80, includeGPS: Bool = true) throws {
	let colorSpace = CGColorSpace(name: CGColorSpace.sRGB)!
	let ctx = CGContext(
		data: nil,
		width: width,
		height: height,
		bitsPerComponent: 8,
		bytesPerRow: 0,
		space: colorSpace,
		bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
	)!
	ctx.setFillColor(red: 0.7, green: 0.4, blue: 0.25, alpha: 1.0)
	ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))
	let cgImage = ctx.makeImage()!
	let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.jpeg.identifier as CFString, 1, nil)!
	var props: [CFString: Any] = [
		kCGImagePropertyExifDictionary: [kCGImagePropertyExifDateTimeOriginal: "2026:12:25 14:30:00"],
		kCGImagePropertyOrientation: 6,
	]
	if includeGPS {
		props[kCGImagePropertyGPSDictionary] = [
			kCGImagePropertyGPSLatitude: 35.6762,
			kCGImagePropertyGPSLongitude: 139.6503,
		]
	}
	CGImageDestinationAddImage(dest, cgImage, props as CFDictionary)
	CGImageDestinationFinalize(dest)
}

@Test func exportPreservesEXIFStripsGPSBakesOrientationAndAvoidsOverwrite() throws {
	let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
	let outDir = dir.appendingPathComponent("Exports")
	try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
	defer { try? FileManager.default.removeItem(at: dir) }

	let srcURL = dir.appendingPathComponent("TRIP01.jpg")
	try writeSyntheticJPEG(to: srcURL)
	let item = PhotoItem(
		id: "TRIP01",
		stem: "TRIP01",
		sourceURL: srcURL,
		pairedJPEGURL: nil,
		isRAW: false,
		captureDate: nil,
		pixelWidth: 80,
		pixelHeight: 120
	)

	var edit = PhotoEdit.default
	edit.look = .builtIn(.classicChrome)
	edit.light.contrast = 15

	let pipeline = ImagePipeline()
	let settings = ExportSettings(scope: .current, format: .jpeg, quality: .best, maxLongEdge: nil, removeLocation: true)
	let firstOut = try pipeline.export(item: item, edit: edit, settings: settings, toDirectory: outDir)
	let secondOut = try pipeline.export(item: item, edit: edit, settings: settings, toDirectory: outDir)

	#expect(firstOut.lastPathComponent == "TRIP01.jpg")
	#expect(secondOut.lastPathComponent == "TRIP01-2.jpg")

	let source = try #require(CGImageSourceCreateWithURL(firstOut as CFURL, nil))
	let props = try #require(CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any])
	let exif = props[kCGImagePropertyExifDictionary] as? [CFString: Any]
	let dateOriginal = exif?[kCGImagePropertyExifDateTimeOriginal] as? String
	#expect(dateOriginal == "2026:12:25 14:30:00")
	#expect((exif?[kCGImagePropertyExifPixelXDimension] as? Int) == 80)
	#expect((exif?[kCGImagePropertyExifPixelYDimension] as? Int) == 120)
	#expect(props[kCGImagePropertyGPSDictionary] == nil)
	#expect((props[kCGImagePropertyOrientation] as? Int ?? 1) == 1)

	let estimates = pipeline.estimateExportBytesByFormat(for: item, edit: edit, settings: settings)
	#expect((estimates[.jpeg] ?? 0) > 100)
	#expect((estimates[.heif] ?? 0) > 100)
	#expect((estimates[.png] ?? 0) > 100)
}

@Test func positiveWarmthMakesJPEGWarmerNotCooler() throws {
	let colorSpace = try #require(CGColorSpace(name: CGColorSpace.sRGB))
	let ctx = try #require(CGContext(
		data: nil, width: 16, height: 16, bitsPerComponent: 8, bytesPerRow: 0,
		space: colorSpace, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
	))
	ctx.setFillColor(red: 0.5, green: 0.5, blue: 0.5, alpha: 1.0)
	ctx.fill(CGRect(x: 0, y: 0, width: 16, height: 16))
	let base = try CIImage(cgImage: #require(ctx.makeImage()))

	var edit = PhotoEdit.default
	edit.light.warmth = 60

	let pipeline = ImagePipeline()
	let rendered = pipeline.render(baseImage: base, isRAW: false, edit: edit, applyCrop: false)
	let pixelAfter = samplePixel(pipeline: pipeline, image: rendered, x: 8, y: 8, colorSpace: colorSpace)
	#expect(pixelAfter[0] > pixelAfter[2])
}

@Test func spotHealRemovesDarkDustDotOnSmoothBackground() throws {
	let colorSpace = try #require(CGColorSpace(name: CGColorSpace.sRGB))
	let ctx = try #require(CGContext(
		data: nil, width: 100, height: 100, bitsPerComponent: 8, bytesPerRow: 0,
		space: colorSpace, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
	))
	// Bright blue sky background
	ctx.setFillColor(red: 0.4, green: 0.65, blue: 0.9, alpha: 1.0)
	ctx.fill(CGRect(x: 0, y: 0, width: 100, height: 100))
	// Dark lens dust dot at center (50, 50)
	ctx.setFillColor(red: 0.05, green: 0.05, blue: 0.05, alpha: 1.0)
	ctx.fillEllipse(in: CGRect(x: 47, y: 47, width: 6, height: 6))

	let base = try CIImage(cgImage: #require(ctx.makeImage()))
	let pipeline = ImagePipeline()

	var edit = PhotoEdit.default
	edit.spots = [SpotHeal(x: 0.5, y: 0.5, radius: 0.06)]
	let healed = pipeline.render(baseImage: base, isRAW: false, edit: edit, applyCrop: false)

	let centerPixel = samplePixel(pipeline: pipeline, image: healed, x: 50, y: 50, colorSpace: colorSpace)
	// Center should now match the bright blue sky instead of the dark dot (0.05 * 255 ≈ 13)
	#expect(centerPixel[2] > 180)
	#expect(centerPixel[1] > 130)
}

@Test func jpegExportDownscaledFractionalAspectHasNoWhiteBorderLine() throws {
	let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
	let outDir = dir.appendingPathComponent("Exports")
	try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
	defer { try? FileManager.default.removeItem(at: dir) }

	// Odd dimensions that produce fractional height when scaled to 100 px long edge
	let srcURL = dir.appendingPathComponent("DARK.jpg")
	let colorSpace = try #require(CGColorSpace(name: CGColorSpace.sRGB))
	let ctx = try #require(CGContext(
		data: nil, width: 301, height: 201, bitsPerComponent: 8, bytesPerRow: 0,
		space: colorSpace, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
	))
	ctx.setFillColor(red: 0.08, green: 0.08, blue: 0.08, alpha: 1.0)
	ctx.fill(CGRect(x: 0, y: 0, width: 301, height: 201))
	let dest = try #require(CGImageDestinationCreateWithURL(srcURL as CFURL, UTType.jpeg.identifier as CFString, 1, nil))
	try CGImageDestinationAddImage(dest, #require(ctx.makeImage()), nil)
	CGImageDestinationFinalize(dest)

	let item = PhotoItem(
		id: "DARK", stem: "DARK", sourceURL: srcURL, pairedJPEGURL: nil,
		isRAW: false, captureDate: nil, pixelWidth: 301, pixelHeight: 201
	)
	let pipeline = ImagePipeline()
	let settings = ExportSettings(scope: .current, format: .jpeg, quality: .best, maxLongEdge: 100, removeLocation: false)
	let outURL = try pipeline.export(item: item, edit: .default, settings: settings, toDirectory: outDir)

	let outCI = try #require(CIImage(contentsOf: outURL))
	let w = Int(outCI.extent.width)
	let h = Int(outCI.extent.height)
	for (x, y) in [(w / 2, 0), (w / 2, h - 1), (0, h / 2), (w - 1, h / 2)] {
		let px = samplePixel(pipeline: pipeline, image: outCI, x: x, y: y, colorSpace: colorSpace)
		#expect(px[0] < 60 && px[1] < 60 && px[2] < 60)
	}
}

@Test func halationAddsWarmRedOrangeGlowAroundBrightHighlight() throws {
	let colorSpace = try #require(CGColorSpace(name: CGColorSpace.sRGB))
	let ctx = try #require(CGContext(
		data: nil, width: 120, height: 120, bitsPerComponent: 8, bytesPerRow: 0,
		space: colorSpace, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
	))
	ctx.setFillColor(red: 0.05, green: 0.05, blue: 0.05, alpha: 1.0)
	ctx.fill(CGRect(x: 0, y: 0, width: 120, height: 120))
	ctx.setFillColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 1.0)
	ctx.fillEllipse(in: CGRect(x: 52, y: 52, width: 16, height: 16))

	let base = try CIImage(cgImage: #require(ctx.makeImage()))
	let pipeline = ImagePipeline()
	var edit = PhotoEdit.default
	edit.halation = 85

	let rendered = pipeline.render(baseImage: base, isRAW: false, edit: edit, applyCrop: false)
	// Sample 4 px outside the white circle: should have a warm red-orange halo (R > G > B)
	let halo = samplePixel(pipeline: pipeline, image: rendered, x: 72, y: 60, colorSpace: colorSpace)
	#expect(halo[0] > 35)
	#expect(halo[0] > halo[1])
	#expect(halo[1] > halo[2])
}

@Test func subjectMaskBlendsSubjectExposureAndBackgroundDimCleanly() throws {
	let colorSpace = try #require(CGColorSpace(name: CGColorSpace.sRGB))
	let base = CIImage(color: CIColor(red: 0.4, green: 0.4, blue: 0.4, alpha: 1.0))
		.cropped(to: CGRect(x: 0, y: 0, width: 100, height: 100))

	// Synthetic foreground mask: white center square (30..70), black background
	let maskCtx = try #require(CGContext(
		data: nil, width: 100, height: 100, bitsPerComponent: 8, bytesPerRow: 0,
		space: colorSpace, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
	))
	maskCtx.setFillColor(red: 0, green: 0, blue: 0, alpha: 1)
	maskCtx.fill(CGRect(x: 0, y: 0, width: 100, height: 100))
	maskCtx.setFillColor(red: 1, green: 1, blue: 1, alpha: 1)
	maskCtx.fill(CGRect(x: 30, y: 30, width: 40, height: 40))
	let maskCI = try CIImage(cgImage: #require(maskCtx.makeImage()))

	var edit = PhotoEdit.default
	edit.light.subjectExposure = 1.0
	edit.light.backgroundDim = -1.0

	let pipeline = ImagePipeline()
	let rendered = pipeline.render(baseImage: base, isRAW: false, edit: edit, applyCrop: false, subjectMask: maskCI)

	let subjectPx = samplePixel(pipeline: pipeline, image: rendered, x: 50, y: 50, colorSpace: colorSpace)
	let bgPx = samplePixel(pipeline: pipeline, image: rendered, x: 10, y: 10, colorSpace: colorSpace)
	#expect(subjectPx[0] > 140)
	#expect(bgPx[0] < 80)
}

@Test func exportWithGalleryBorderExpandsDimensionsAndDrawsFrameColor() throws {
	let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
	let outDir = dir.appendingPathComponent("Exports")
	try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
	defer { try? FileManager.default.removeItem(at: dir) }

	let srcURL = dir.appendingPathComponent("FRAME.jpg")
	try writeSyntheticJPEG(to: srcURL, width: 200, height: 150, includeGPS: false)
	let item = PhotoItem(
		id: "FRAME", stem: "FRAME", sourceURL: srcURL, pairedJPEGURL: nil,
		isRAW: false, captureDate: nil, pixelWidth: 150, pixelHeight: 200
	)

	let pipeline = ImagePipeline()
	let settings = ExportSettings(
		scope: .current,
		format: .png,
		quality: .best,
		maxLongEdge: nil,
		removeLocation: false,
		borderStyle: .warmPaper,
		includeExifCaption: true
	)
	let outURL = try pipeline.export(item: item, edit: .default, settings: settings, toDirectory: outDir)
	let outCI = try #require(CIImage(contentsOf: outURL))
	// Bottom-only strip keeps width identical and adds bottom bar height
	#expect(outCI.extent.width == 150)
	#expect(outCI.extent.height > 200)

	let colorSpace = try #require(CGColorSpace(name: CGColorSpace.sRGB))
	let corner = samplePixel(pipeline: pipeline, image: outCI, x: 2, y: 2, colorSpace: colorSpace)
	// Warm paper (#F2ECE1) -> bright warm cream
	#expect(corner[0] > 230 && corner[1] > 225 && corner[2] > 215)
}

private func samplePixel(pipeline: ImagePipeline, image: CIImage, x: Int, y: Int, colorSpace: CGColorSpace) -> [UInt8] {
	var pixel = [UInt8](repeating: 0, count: 4)
	pipeline.context.render(
		image,
		toBitmap: &pixel,
		rowBytes: 4,
		bounds: CGRect(x: x, y: y, width: 1, height: 1),
		format: .RGBA8,
		colorSpace: colorSpace
	)
	return pixel
}
