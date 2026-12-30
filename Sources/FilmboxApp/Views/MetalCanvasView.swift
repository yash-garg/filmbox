import AppKit
@preconcurrency import CoreImage
import FilmboxCore
import Metal
import MetalKit
import SwiftUI

struct MetalCanvasView: NSViewRepresentable {
	let image: CIImage?
	let pipeline: ImagePipeline
	let zoomScale: CGFloat
	var colorSpace: OutputColorSpace = .displayP3
	var hdrEnabled: Bool = false
	var panOffset: CGSize = .zero

	func makeCoordinator() -> Coordinator {
		Coordinator(pipeline: pipeline)
	}

	func makeNSView(context: Context) -> MTKView {
		let mtkView = MTKView(frame: .zero, device: pipeline.device ?? MTLCreateSystemDefaultDevice())
		mtkView.delegate = context.coordinator
		mtkView.enableSetNeedsDisplay = true
		mtkView.isPaused = true
		mtkView.framebufferOnly = false
		mtkView.colorPixelFormat = .rgba16Float
		mtkView.clearColor = MTLClearColor(
			red: 0x0F / 255.0,
			green: 0x0E / 255.0,
			blue: 0x0C / 255.0,
			alpha: 1.0
		)
		mtkView.layer?.backgroundColor = ToolboxTheme.bgNSColor.cgColor
		if let metalLayer = mtkView.layer as? CAMetalLayer {
			metalLayer.wantsExtendedDynamicRangeContent = hdrEnabled
		}
		return mtkView
	}

	func updateNSView(_ nsView: MTKView, context: Context) {
		context.coordinator.update(
			image: image,
			zoomScale: zoomScale,
			outputColorSpace: colorSpace,
			hdrEnabled: hdrEnabled,
			panOffset: panOffset
		)
		if let metalLayer = nsView.layer as? CAMetalLayer {
			metalLayer.wantsExtendedDynamicRangeContent = hdrEnabled
		}
		nsView.colorspace = hdrEnabled
			? pipeline.extendedLinearDisplayP3ColorSpace
			: pipeline.cgColorSpace(for: colorSpace)
		nsView.setNeedsDisplay(nsView.bounds)
	}

	final class Coordinator: NSObject, MTKViewDelegate {
		let pipeline: ImagePipeline
		let device: MTLDevice?
		let commandQueue: MTLCommandQueue?
		var outputColorSpace: OutputColorSpace = .displayP3
		var hdrEnabled: Bool = false
		var zoomScale: CGFloat = 1.0
		var panOffset: CGSize = .zero

		private var sourceImage: CIImage?
		private var bakedTexture: MTLTexture?
		private var bakedCIImage: CIImage?
		private var bakedColorSpace: OutputColorSpace?
		private var bakedHDR: Bool?
		private var needsRebake = false

		init(pipeline: ImagePipeline) {
			self.pipeline = pipeline
			let dev = pipeline.device ?? MTLCreateSystemDefaultDevice()
			device = dev
			commandQueue = dev?.makeCommandQueue()
		}

		func update(image: CIImage?, zoomScale: CGFloat, outputColorSpace: OutputColorSpace, hdrEnabled: Bool, panOffset: CGSize) {
			let imageChanged = image !== sourceImage
			let spaceChanged = outputColorSpace != bakedColorSpace || hdrEnabled != bakedHDR
			if imageChanged || spaceChanged {
				sourceImage = image
				bakedColorSpace = outputColorSpace
				bakedHDR = hdrEnabled
				needsRebake = true
				if image == nil {
					bakedTexture = nil
					bakedCIImage = nil
				}
			}
			self.zoomScale = zoomScale
			self.outputColorSpace = outputColorSpace
			self.hdrEnabled = hdrEnabled
			self.panOffset = panOffset
		}

		func mtkView(_ view: MTKView, drawableSizeWillChange _: CGSize) {
			view.setNeedsDisplay(view.bounds)
		}

		func draw(in view: MTKView) {
			guard let drawable = view.currentDrawable,
			      let commandBuffer = commandQueue?.makeCommandBuffer(),
			      let descriptor = view.currentRenderPassDescriptor
			else {
				return
			}

			// Clear background to Toolbox bg (#0F0E0C)
			if let encoder = commandBuffer.makeRenderCommandEncoder(descriptor: descriptor) {
				encoder.endEncoding()
			}

			// Bake the CoreImage filter graph ONCE per edit into a GPU MTLTexture.
			// Subsequent zoom/pan frames blit this baked texture with zero filter re-evaluation (120 fps).
			if needsRebake {
				needsRebake = false
				if let sourceImage, !sourceImage.extent.isEmpty {
					bakeSourceImage(sourceImage, commandBuffer: commandBuffer)
				} else {
					bakedTexture = nil
					bakedCIImage = nil
				}
			}

			if let displayImage = bakedCIImage ?? sourceImage, !displayImage.extent.isEmpty {
				let drawableSize = view.drawableSize
				let imgExtent = displayImage.extent
				let scaleX = drawableSize.width / max(1, imgExtent.width)
				let scaleY = drawableSize.height / max(1, imgExtent.height)
				let fitScale = min(scaleX, scaleY)
				let clampedZoom = max(1.0, min(zoomScale, 5.0))
				let scale = fitScale * clampedZoom

				let scaledW = imgExtent.width * scale
				let scaledH = imgExtent.height * scale
				let backingScale = max(1.0, view.layer?.contentsScale ?? 2.0)
				let isZoomed = clampedZoom > 1.001
				let panX = isZoomed ? panOffset.width * backingScale : 0
				let panY = isZoomed ? -panOffset.height * backingScale : 0
				let offsetX = (drawableSize.width - scaledW) / 2.0 + panX
				let offsetY = (drawableSize.height - scaledH) / 2.0 + panY

				let transform = CGAffineTransform(translationX: offsetX, y: offsetY)
					.scaledBy(x: scale, y: scale)
					.translatedBy(x: -imgExtent.origin.x, y: -imgExtent.origin.y)

				let bounds = CGRect(origin: .zero, size: drawableSize)
				let bg = CIImage(
					color: CIColor(
						red: 0x0F / 255.0,
						green: 0x0E / 255.0,
						blue: 0x0C / 255.0,
						alpha: 1.0
					)
				).cropped(to: bounds)
				let composited = displayImage.transformed(by: transform).composited(over: bg)

				let renderSpace = hdrEnabled
					? pipeline.extendedLinearDisplayP3ColorSpace
					: pipeline.cgColorSpace(for: outputColorSpace)
				pipeline.context.render(
					composited,
					to: drawable.texture,
					commandBuffer: commandBuffer,
					bounds: bounds,
					colorSpace: renderSpace
				)
			}

			commandBuffer.present(drawable)
			commandBuffer.commit()
		}

		private func bakeSourceImage(_ image: CIImage, commandBuffer: MTLCommandBuffer) {
			guard let device else {
				bakedTexture = nil
				bakedCIImage = nil
				return
			}
			let w = max(1, Int(image.extent.width.rounded()))
			let h = max(1, Int(image.extent.height.rounded()))
			let pixelFormat: MTLPixelFormat = hdrEnabled ? .rgba16Float : .bgra8Unorm

			// Reuse existing GPU texture if dimensions and format match
			let texture: MTLTexture
			if let existing = bakedTexture,
			   existing.width == w,
			   existing.height == h,
			   existing.pixelFormat == pixelFormat
			{
				texture = existing
			} else {
				let desc = MTLTextureDescriptor.texture2DDescriptor(
					pixelFormat: pixelFormat,
					width: w,
					height: h,
					mipmapped: false
				)
				desc.usage = [.shaderRead, .shaderWrite]
				desc.storageMode = .private
				guard let newTex = device.makeTexture(descriptor: desc) else {
					bakedTexture = nil
					bakedCIImage = nil
					return
				}
				bakedTexture = newTex
				texture = newTex
			}

			let colorSpace = hdrEnabled
				? pipeline.extendedLinearDisplayP3ColorSpace
				: pipeline.cgColorSpace(for: outputColorSpace)
			let normalized = image.extent.origin == .zero
				? image
				: image.transformed(by: CGAffineTransform(translationX: -image.extent.origin.x, y: -image.extent.origin.y))

			pipeline.context.render(
				normalized,
				to: texture,
				commandBuffer: commandBuffer,
				bounds: CGRect(x: 0, y: 0, width: w, height: h),
				colorSpace: colorSpace
			)
			bakedCIImage = CIImage(mtlTexture: texture, options: [.colorSpace: colorSpace])
		}
	}
}
