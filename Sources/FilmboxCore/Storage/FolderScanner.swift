import Foundation
import ImageIO

public struct FolderScanResult: Sendable {
    public let folderURL: URL
    public let items: [PhotoItem]
    public let initialSelectionID: String?

    public init(folderURL: URL, items: [PhotoItem], initialSelectionID: String?) {
        self.folderURL = folderURL
        self.items = items
        self.initialSelectionID = initialSelectionID
    }
}

public enum FolderScanner {
    public static let supportedRAWExtensions: Set<String> = ["arw"]
    public static let supportedRasterExtensions: Set<String> = ["jpg", "jpeg", "heic"]
    public static let allSupportedExtensions: Set<String> = supportedRAWExtensions.union(supportedRasterExtensions)

    public static func resolveDropTarget(urls: [URL]) -> (folderURL: URL, targetStem: String?)? {
        for url in urls {
            let standardized = url.standardizedFileURL
            var isDir: ObjCBool = false
            guard FileManager.default.fileExists(atPath: standardized.path, isDirectory: &isDir) else {
                continue
            }
            if isDir.boolValue {
                return (standardized, nil)
            }
            let ext = standardized.pathExtension.lowercased()
            if allSupportedExtensions.contains(ext) {
                let stem = standardized.deletingPathExtension().lastPathComponent
                return (standardized.deletingLastPathComponent(), stem)
            }
        }
        return nil
    }

    public static func scan(folderURL: URL, initialSelectionStem: String? = nil) throws -> FolderScanResult {
        let standardizedFolder = folderURL.standardizedFileURL
        let entries = try FileManager.default.contentsOfDirectory(
            at: standardizedFolder,
            includingPropertiesForKeys: [.isRegularFileKey, .creationDateKey],
            options: [.skipsHiddenFiles, .skipsSubdirectoryDescendants]
        )

        struct Group {
            var stem: String
            var rawURL: URL?
            var rasterURL: URL?
        }

        var groups: [String: Group] = [:]

        for entry in entries {
            let values = try? entry.resourceValues(forKeys: [.isRegularFileKey])
            guard values?.isRegularFile == true else { continue }
            let ext = entry.pathExtension.lowercased()
            guard allSupportedExtensions.contains(ext) else { continue }

            let stem = entry.deletingPathExtension().lastPathComponent
            let key = stem.lowercased()
            var group = groups[key] ?? Group(stem: stem, rawURL: nil, rasterURL: nil)
            if supportedRAWExtensions.contains(ext) {
                group.rawURL = entry
                group.stem = stem
            } else if group.rasterURL == nil {
                group.rasterURL = entry
            }
            groups[key] = group
        }

        var items: [PhotoItem] = []
        items.reserveCapacity(groups.count)

        for group in groups.values {
            let sourceURL: URL
            let pairedJPEG: URL?
            let isRAW: Bool

            if let raw = group.rawURL {
                sourceURL = raw
                pairedJPEG = group.rasterURL
                isRAW = true
            } else if let raster = group.rasterURL {
                sourceURL = raster
                pairedJPEG = nil
                isRAW = false
            } else {
                continue
            }

            let meta = readImageMetadata(from: sourceURL)
            items.append(
                PhotoItem(
                    id: group.stem,
                    stem: group.stem,
                    sourceURL: sourceURL,
                    pairedJPEGURL: pairedJPEG,
                    isRAW: isRAW,
                    captureDate: meta.captureDate,
                    pixelWidth: meta.width,
                    pixelHeight: meta.height
                )
            )
        }

        items.sort { lhs, rhs in
            switch (lhs.captureDate, rhs.captureDate) {
            case let (l?, r?) where l != r:
                return l < r
            case (_?, nil):
                return true
            case (nil, _?):
                return false
            default:
                return lhs.stem.localizedStandardCompare(rhs.stem) == .orderedAscending
            }
        }

        let resolvedSelection: String?
        if let targetStem = initialSelectionStem?.lowercased(),
           let match = items.first(where: { $0.stem.lowercased() == targetStem })
        {
            resolvedSelection = match.id
        } else {
            resolvedSelection = items.first?.id
        }

        return FolderScanResult(
            folderURL: standardizedFolder,
            items: items,
            initialSelectionID: resolvedSelection
        )
    }

    private static func readImageMetadata(from url: URL) -> (width: Int, height: Int, captureDate: Date?) {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any]
        else {
            return (0, 0, nil)
        }

        var width = (props[kCGImagePropertyPixelWidth] as? Int) ?? 0
        var height = (props[kCGImagePropertyPixelHeight] as? Int) ?? 0
        let orientation = (props[kCGImagePropertyOrientation] as? Int) ?? 1
        if (5 ... 8).contains(orientation) {
            swap(&width, &height)
        }

        var captureDate: Date?
        if let exif = props[kCGImagePropertyExifDictionary] as? [CFString: Any],
           let dateStr = exif[kCGImagePropertyExifDateTimeOriginal] as? String
        {
            captureDate = parseExifDate(dateStr)
        }

        return (width, height, captureDate)
    }

    private static func parseExifDate(_ string: String) -> Date? {
        // Fast allocation-free parse for "YYYY:MM:DD HH:MM:SS"
        let parts = string.split { $0 == ":" || $0 == " " }
        guard parts.count >= 6,
              let year = Int(parts[0]), let month = Int(parts[1]), let day = Int(parts[2]),
              let hour = Int(parts[3]), let minute = Int(parts[4]), let second = Int(parts[5])
        else {
            return nil
        }
        var comps = DateComponents()
        comps.calendar = Calendar(identifier: .gregorian)
        comps.year = year
        comps.month = month
        comps.day = day
        comps.hour = hour
        comps.minute = minute
        comps.second = second
        return comps.date
    }
}
