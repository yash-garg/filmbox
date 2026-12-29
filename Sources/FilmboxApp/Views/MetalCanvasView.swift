import AppKit
import CoreImage
import FilmboxCore
import Metal
import MetalKit
import SwiftUI

struct MetalCanvasView: NSViewRepresentable {
    let image: CIImage?
    let pipeline: ImagePipeline
    let zoomToActualPixels: Bool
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
        mtkView.colorPixelFormat = .bgra8Unorm
        mtkView.clearColor = MTLClearColor(
            red: 0x0F / 255.0,
            green: 0x0E / 255.0,
            blue: 0x0C / 255.0,
            alpha: 1.0
        )
        mtkView.layer?.backgroundColor = ToolboxTheme.bgNSColor.cgColor
        return mtkView
    }

    func updateNSView(_ nsView: MTKView, context: Context) {
        context.coordinator.image = image
        context.coordinator.zoomToActualPixels = zoomToActualPixels
        context.coordinator.panOffset = panOffset
        nsView.setNeedsDisplay(nsView.bounds)
    }

    final class Coordinator: NSObject, MTKViewDelegate {
        let pipeline: ImagePipeline
        let commandQueue: MTLCommandQueue?
        let colorSpace = CGColorSpace(name: CGColorSpace.sRGB)!
        var image: CIImage?
        var zoomToActualPixels: Bool = false
        var panOffset: CGSize = .zero

        init(pipeline: ImagePipeline) {
            self.pipeline = pipeline
            commandQueue = (pipeline.device ?? MTLCreateSystemDefaultDevice())?.makeCommandQueue()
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

            if let image = image, !image.extent.isEmpty {
                let drawableSize = view.drawableSize
                let imgExtent = image.extent
                let scale: CGFloat
                if zoomToActualPixels {
                    scale = 1.0
                } else {
                    let scaleX = drawableSize.width / max(1, imgExtent.width)
                    let scaleY = drawableSize.height / max(1, imgExtent.height)
                    scale = min(scaleX, scaleY)
                }

                let scaledW = imgExtent.width * scale
                let scaledH = imgExtent.height * scale
                let backingScale = max(1.0, view.layer?.contentsScale ?? 2.0)
                let panX = zoomToActualPixels ? panOffset.width * backingScale : 0
                let panY = zoomToActualPixels ? -panOffset.height * backingScale : 0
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
                let composited = image.transformed(by: transform).composited(over: bg)

                pipeline.context.render(
                    composited,
                    to: drawable.texture,
                    commandBuffer: commandBuffer,
                    bounds: bounds,
                    colorSpace: colorSpace
                )
            }

            commandBuffer.present(drawable)
            commandBuffer.commit()
        }
    }
}
