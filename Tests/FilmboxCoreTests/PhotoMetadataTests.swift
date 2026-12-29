import CoreGraphics
@testable import FilmboxCore
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers

@Test func photoMetadataReadsCameraExposureAndFileSize() throws {
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: dir) }

    let url = dir.appendingPathComponent("SONY01.jpg")
    let colorSpace = try #require(CGColorSpace(name: CGColorSpace.sRGB))
    let ctx = try #require(CGContext(
        data: nil, width: 200, height: 100, bitsPerComponent: 8, bytesPerRow: 0,
        space: colorSpace, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    ))
    ctx.setFillColor(red: 0.2, green: 0.4, blue: 0.6, alpha: 1.0)
    ctx.fill(CGRect(x: 0, y: 0, width: 200, height: 100))
    let dest = try #require(CGImageDestinationCreateWithURL(url as CFURL, UTType.jpeg.identifier as CFString, 1, nil))
    let props: [CFString: Any] = [
        kCGImagePropertyTIFFDictionary: [
            kCGImagePropertyTIFFMake: "SONY",
            kCGImagePropertyTIFFModel: "ILCE-7M4",
        ],
        kCGImagePropertyExifDictionary: [
            kCGImagePropertyExifLensModel: "FE 35mm F1.4 GM",
            kCGImagePropertyExifFocalLength: 35.0,
            kCGImagePropertyExifFNumber: 1.4,
            kCGImagePropertyExifExposureTime: 0.001,
            kCGImagePropertyExifISOSpeedRatings: [100],
            kCGImagePropertyExifDateTimeOriginal: "2026:12:25 14:30:00",
        ],
    ]
    try CGImageDestinationAddImage(dest, #require(ctx.makeImage()), props as CFDictionary)
    CGImageDestinationFinalize(dest)

    let item = PhotoItem(
        id: "SONY01", stem: "SONY01", sourceURL: url, pairedJPEGURL: nil,
        isRAW: false, captureDate: nil, pixelWidth: 200, pixelHeight: 100
    )
    let meta = PhotoMetadata.read(for: item)
    #expect(meta.camera == "SONY ILCE-7M4")
    #expect(meta.lens == "FE 35mm F1.4 GM")
    #expect(meta.focalLength == "35 mm")
    #expect(meta.aperture == "f/1.4")
    #expect(meta.shutterSpeed == "1/1000 s")
    #expect(meta.iso == "ISO 100")
    #expect(meta.fileSizeBytes > 0)
}
