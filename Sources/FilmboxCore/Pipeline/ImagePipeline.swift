import CoreGraphics
@preconcurrency import CoreImage
import Foundation
import Metal

public enum ImagePipelineError: Error, Sendable {
	case failedToLoadSource(URL)
	case failedToRenderCGImage
	case failedToCreateDestination(URL)
	case failedToFinalizeExport(URL)
}

public final class ImagePipeline: @unchecked Sendable {
	public let device: MTLDevice?
	public let context: CIContext
	let srgbColorSpace = CGColorSpace(name: CGColorSpace.sRGB)!
	let displayP3ColorSpace = CGColorSpace(name: CGColorSpace.displayP3)!
	public let extendedLinearDisplayP3ColorSpace = CGColorSpace(name: CGColorSpace.extendedLinearDisplayP3)!

	private let lock = NSLock()
	private var customCubeCache: [String: ColorCube] = [:]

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

	public func cgColorSpace(for space: OutputColorSpace) -> CGColorSpace {
		switch space {
		case .displayP3: displayP3ColorSpace
		case .sRGB: srgbColorSpace
		}
	}

	public func invalidateCustomCubeCache(fileName: String) {
		lock.lock()
		customCubeCache.removeValue(forKey: fileName)
		lock.unlock()
	}

	func resolveCube(for look: LookID) -> ColorCube? {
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
}
