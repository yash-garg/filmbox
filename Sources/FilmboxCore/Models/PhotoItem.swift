import Foundation

public struct PhotoItem: Identifiable, Equatable, Hashable, Sendable {
    public let id: String
    public let stem: String
    public let sourceURL: URL
    public let pairedJPEGURL: URL?
    public let isRAW: Bool
    public let captureDate: Date?
    public let pixelWidth: Int
    public let pixelHeight: Int

    public init(
        id: String,
        stem: String,
        sourceURL: URL,
        pairedJPEGURL: URL?,
        isRAW: Bool,
        captureDate: Date?,
        pixelWidth: Int,
        pixelHeight: Int
    ) {
        self.id = id
        self.stem = stem
        self.sourceURL = sourceURL
        self.pairedJPEGURL = pairedJPEGURL
        self.isRAW = isRAW
        self.captureDate = captureDate
        self.pixelWidth = pixelWidth
        self.pixelHeight = pixelHeight
    }

    public var badgeLabel: String {
        isRAW ? "RAW" : "JPG"
    }

    public var dimensionsLabel: String {
        if pixelWidth > 0 && pixelHeight > 0 {
            return "\(pixelWidth) × \(pixelHeight)"
        }
        return "—"
    }

    public func croppedDimensions(for crop: CropSettings) -> (width: Int, height: Int) {
        guard pixelWidth > 0, pixelHeight > 0 else { return (0, 0) }
        let oddTurns = abs(crop.quarterTurnsCCW) % 2 == 1
        let baseW = oddTurns ? pixelHeight : pixelWidth
        let baseH = oddTurns ? pixelWidth : pixelHeight
        let clamped = crop.rect.clamped()
        return (
            max(1, Int((Double(baseW) * clamped.width).rounded())),
            max(1, Int((Double(baseH) * clamped.height).rounded()))
        )
    }
}
