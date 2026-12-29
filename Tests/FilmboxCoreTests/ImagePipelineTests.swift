import CoreGraphics
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers
@testable import FilmboxCore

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
        kCGImagePropertyOrientation: 6
    ]
    if includeGPS {
        props[kCGImagePropertyGPSDictionary] = [
            kCGImagePropertyGPSLatitude: 35.6762,
            kCGImagePropertyGPSLongitude: 139.6503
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

    let source = CGImageSourceCreateWithURL(firstOut as CFURL, nil)!
    let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as! [CFString: Any]
    let exif = props[kCGImagePropertyExifDictionary] as? [CFString: Any]
    let dateOriginal = exif?[kCGImagePropertyExifDateTimeOriginal] as? String
    #expect(dateOriginal == "2026:12:25 14:30:00")
    #expect(props[kCGImagePropertyGPSDictionary] == nil)
    #expect((props[kCGImagePropertyOrientation] as? Int ?? 1) == 1)

    let estimate = pipeline.estimateExportBytes(for: item, edit: edit, settings: settings)
    #expect((estimate ?? 0) > 500)
}
