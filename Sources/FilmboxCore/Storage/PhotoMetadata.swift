import Foundation
import ImageIO

public struct PhotoMetadata: Equatable, Sendable {
    public let fileName: String
    public let fileFormat: String
    public let fileSizeBytes: Int64
    public let pairedJPEGName: String?
    public let pairedJPEGSizeBytes: Int64?
    public let dimensions: String
    public let megapixels: String?
    public let colorProfile: String?
    public let camera: String?
    public let lens: String?
    public let focalLength: String?
    public let aperture: String?
    public let shutterSpeed: String?
    public let iso: String?
    public let exposureBias: String?
    public let capturedAt: String?
    public let latitude: Double?
    public let longitude: Double?

    public var hasGPS: Bool {
        latitude != nil && longitude != nil
    }

    public var formattedFileSize: String {
        ByteCountFormatter.string(fromByteCount: fileSizeBytes, countStyle: .file)
    }

    public var formattedPairedJPEGSize: String? {
        guard let bytes = pairedJPEGSizeBytes else { return nil }
        return ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
    }

    public var formattedCoordinates: String? {
        guard let lat = latitude, let lon = longitude else { return nil }
        let latDir = lat >= 0 ? "N" : "S"
        let lonDir = lon >= 0 ? "E" : "W"
        return String(format: "%.5f° %@, %.5f° %@", abs(lat), latDir, abs(lon), lonDir)
    }

    public static func read(for item: PhotoItem) -> PhotoMetadata {
        let fm = FileManager.default
        let fileSize = (try? fm.attributesOfItem(atPath: item.sourceURL.path)[.size] as? Int64) ?? 0
        let pairedSize: Int64? = item.pairedJPEGURL.flatMap {
            try? fm.attributesOfItem(atPath: $0.path)[.size] as? Int64
        }

        let props: [CFString: Any]
        if let source = CGImageSourceCreateWithURL(item.sourceURL as CFURL, nil),
           let dict = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any]
        {
            props = dict
        } else {
            props = [:]
        }

        let exif = props[kCGImagePropertyExifDictionary] as? [CFString: Any]
        let tiff = props[kCGImagePropertyTIFFDictionary] as? [CFString: Any]
        let gps = props[kCGImagePropertyGPSDictionary] as? [CFString: Any]

        var w = (props[kCGImagePropertyPixelWidth] as? Int) ?? item.pixelWidth
        var h = (props[kCGImagePropertyPixelHeight] as? Int) ?? item.pixelHeight
        let orientation = (props[kCGImagePropertyOrientation] as? Int) ?? 1
        if (5 ... 8).contains(orientation), w == (props[kCGImagePropertyPixelWidth] as? Int) {
            swap(&w, &h)
        }
        let dims = (w > 0 && h > 0) ? "\(w) × \(h)" : item.dimensionsLabel
        let mp: String? = (w > 0 && h > 0)
            ? String(format: "%.1f MP", Double(w * h) / 1_000_000.0)
            : nil

        let make = (tiff?[kCGImagePropertyTIFFMake] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
        let model = (tiff?[kCGImagePropertyTIFFModel] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
        let camera: String? = {
            switch (make, model) {
            case let (mk?, md?) where !mk.isEmpty && !md.isEmpty:
                return md.localizedCaseInsensitiveContains(mk) ? md : "\(mk) \(md)"
            case let (_, md?) where !md.isEmpty:
                return md
            case let (mk?, _) where !mk.isEmpty:
                return mk
            default:
                return nil
            }
        }()

        let lens = (exif?[kCGImagePropertyExifLensModel] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
        let focal: String? = (exif?[kCGImagePropertyExifFocalLength] as? Double).map {
            $0.truncatingRemainder(dividingBy: 1) == 0 ? "\(Int($0)) mm" : String(format: "%.1f mm", $0)
        }
        let aperture: String? = (exif?[kCGImagePropertyExifFNumber] as? Double).map {
            String(format: "f/%.1f", $0)
        }
        let shutter: String? = (exif?[kCGImagePropertyExifExposureTime] as? Double).map { t in
            if t <= 0 { return "—" }
            if t >= 1.0 {
                return String(format: "%.1f s", t)
            }
            let denom = Int((1.0 / t).rounded())
            return "1/\(max(1, denom)) s"
        }
        let iso: String? = (exif?[kCGImagePropertyExifISOSpeedRatings] as? [Int])?.first.map { "ISO \($0)" }
        let bias: String? = (exif?[kCGImagePropertyExifExposureBiasValue] as? Double).map {
            String(format: "%+.1f EV", $0)
        }
        let captured = (exif?[kCGImagePropertyExifDateTimeOriginal] as? String)
            ?? (tiff?[kCGImagePropertyTIFFDateTime] as? String)
        let profile = props[kCGImagePropertyProfileName] as? String

        var lat: Double?
        var lon: Double?
        if let rawLat = gps?[kCGImagePropertyGPSLatitude] as? Double,
           let rawLon = gps?[kCGImagePropertyGPSLongitude] as? Double
        {
            let latRef = (gps?[kCGImagePropertyGPSLatitudeRef] as? String)?.uppercased()
            let lonRef = (gps?[kCGImagePropertyGPSLongitudeRef] as? String)?.uppercased()
            lat = latRef == "S" ? -abs(rawLat) : rawLat
            lon = lonRef == "W" ? -abs(rawLon) : rawLon
        }

        let ext = item.sourceURL.pathExtension.uppercased()
        let formatLabel = item.isRAW ? "RAW (\(ext))" : ext

        return PhotoMetadata(
            fileName: item.sourceURL.lastPathComponent,
            fileFormat: formatLabel,
            fileSizeBytes: fileSize,
            pairedJPEGName: item.pairedJPEGURL?.lastPathComponent,
            pairedJPEGSizeBytes: pairedSize,
            dimensions: dims,
            megapixels: mp,
            colorProfile: profile,
            camera: camera,
            lens: (lens?.isEmpty == false) ? lens : nil,
            focalLength: focal,
            aperture: aperture,
            shutterSpeed: shutter,
            iso: iso,
            exposureBias: bias,
            capturedAt: captured,
            latitude: lat,
            longitude: lon
        )
    }
}
