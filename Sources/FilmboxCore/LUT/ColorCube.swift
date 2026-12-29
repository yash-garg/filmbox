import Foundation

public struct ColorCube: Sendable, Equatable {
    public let dimension: Int
    public let title: String
    /// Packed RGBA 32-bit floats in CoreImage `CIColorCubeWithColorSpace` layout:
    /// B slowest, G middle, R fastest.
    public let rgbaFloatData: Data

    public init(dimension: Int, title: String, rgbaFloatData: Data) {
        self.dimension = dimension
        self.title = title
        self.rgbaFloatData = rgbaFloatData
    }
}
