import FilmboxCore
import SwiftUI

struct CropOverlayView: View {
    let imageAspect: CGFloat
    @Binding var crop: CropSettings
    var onDragStart: () -> Void
    var onDragEnd: () -> Void

    @State private var isDragging = false
    @State private var dragStartRect: NormalizedRect?

    private enum Handle {
        case topLeft, topRight, bottomLeft, bottomRight, move
    }

    var body: some View {
        GeometryReader { geo in
            let imageFrame = fittedRect(in: geo.size, aspect: imageAspect)
            let r = crop.rect.clamped()
            let cropFrame = CGRect(
                x: imageFrame.minX + r.x * imageFrame.width,
                y: imageFrame.minY + r.y * imageFrame.height,
                width: r.width * imageFrame.width,
                height: r.height * imageFrame.height
            )

            ZStack(alignment: .topLeading) {
                // Dimmed exterior outside crop box
                Path { path in
                    path.addRect(imageFrame)
                    path.addRect(cropFrame)
                }
                .fill(ToolboxTheme.bg.opacity(0.62), style: FillStyle(eoFill: true))
                .allowsHitTesting(false)

                // Rule-of-thirds grid while dragging
                if isDragging {
                    Path { path in
                        for i in 1 ... 2 {
                            let fx = cropFrame.minX + cropFrame.width * CGFloat(i) / 3.0
                            let fy = cropFrame.minY + cropFrame.height * CGFloat(i) / 3.0
                            path.move(to: CGPoint(x: fx, y: cropFrame.minY))
                            path.addLine(to: CGPoint(x: fx, y: cropFrame.maxY))
                            path.move(to: CGPoint(x: cropFrame.minX, y: fy))
                            path.addLine(to: CGPoint(x: cropFrame.maxX, y: fy))
                        }
                    }
                    .stroke(ToolboxTheme.paper.opacity(0.35), lineWidth: 1)
                    .allowsHitTesting(false)
                }

                // Crop border (orange = "this goes into your output")
                Rectangle()
                    .stroke(ToolboxTheme.accent, lineWidth: 2)
                    .frame(width: cropFrame.width, height: cropFrame.height)
                    .position(x: cropFrame.midX, y: cropFrame.midY)
                    .allowsHitTesting(false)

                // Draggable interior for panning the crop box
                Rectangle()
                    .fill(.clear)
                    .contentShape(Rectangle())
                    .frame(width: max(20, cropFrame.width - 28), height: max(20, cropFrame.height - 28))
                    .position(x: cropFrame.midX, y: cropFrame.midY)
                    .gesture(dragGesture(for: .move, imageFrame: imageFrame))

                // Four orange corner handles with dark grip marks
                cornerHandle(at: CGPoint(x: cropFrame.minX, y: cropFrame.minY), handle: .topLeft, imageFrame: imageFrame)
                cornerHandle(at: CGPoint(x: cropFrame.maxX, y: cropFrame.minY), handle: .topRight, imageFrame: imageFrame)
                cornerHandle(at: CGPoint(x: cropFrame.minX, y: cropFrame.maxY), handle: .bottomLeft, imageFrame: imageFrame)
                cornerHandle(at: CGPoint(x: cropFrame.maxX, y: cropFrame.maxY), handle: .bottomRight, imageFrame: imageFrame)
            }
        }
    }

    private func cornerHandle(at point: CGPoint, handle: Handle, imageFrame: CGRect) -> some View {
        ZStack {
            RoundedRectangle(cornerRadius: 5, style: .continuous)
                .fill(ToolboxTheme.accent)
                .frame(width: 20, height: 20)
            RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                .fill(ToolboxTheme.ink)
                .frame(width: 6, height: 6)
        }
        .frame(width: 36, height: 36)
        .contentShape(Rectangle())
        .position(point)
        .gesture(dragGesture(for: handle, imageFrame: imageFrame))
    }

    private func dragGesture(for handle: Handle, imageFrame: CGRect) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                if !isDragging {
                    isDragging = true
                    dragStartRect = crop.rect.clamped()
                    onDragStart()
                }
                guard let start = dragStartRect, imageFrame.width > 1, imageFrame.height > 1 else { return }
                let dx = Double(value.translation.width / imageFrame.width)
                let dy = Double(value.translation.height / imageFrame.height)

                var next = start
                let minSize = 0.08

                switch handle {
                case .move:
                    next.x = min(max(start.x + dx, 0), 1.0 - start.width)
                    next.y = min(max(start.y + dy, 0), 1.0 - start.height)
                case .topLeft:
                    let maxX = start.x + start.width - minSize
                    let maxY = start.y + start.height - minSize
                    let nx = min(max(start.x + dx, 0), maxX)
                    let ny = min(max(start.y + dy, 0), maxY)
                    next.width = (start.x + start.width) - nx
                    next.height = (start.y + start.height) - ny
                    next.x = nx
                    next.y = ny
                case .topRight:
                    let maxY = start.y + start.height - minSize
                    let ny = min(max(start.y + dy, 0), maxY)
                    next.width = min(max(start.width + dx, minSize), 1.0 - start.x)
                    next.height = (start.y + start.height) - ny
                    next.y = ny
                case .bottomLeft:
                    let maxX = start.x + start.width - minSize
                    let nx = min(max(start.x + dx, 0), maxX)
                    next.width = (start.x + start.width) - nx
                    next.height = min(max(start.height + dy, minSize), 1.0 - start.y)
                    next.x = nx
                case .bottomRight:
                    next.width = min(max(start.width + dx, minSize), 1.0 - start.x)
                    next.height = min(max(start.height + dy, minSize), 1.0 - start.y)
                }

                // Enforce aspect ratio lock anchored to the opposite corner
                if handle != .move, let targetAspect = targetNormalizedAspect() {
                    let anchorX: Double
                    let anchorY: Double
                    let maxAvailW: Double
                    let maxAvailH: Double
                    switch handle {
                    case .topLeft:
                        anchorX = start.x + start.width
                        anchorY = start.y + start.height
                        maxAvailW = anchorX
                        maxAvailH = anchorY
                    case .topRight:
                        anchorX = start.x
                        anchorY = start.y + start.height
                        maxAvailW = 1.0 - anchorX
                        maxAvailH = anchorY
                    case .bottomLeft:
                        anchorX = start.x + start.width
                        anchorY = start.y
                        maxAvailW = anchorX
                        maxAvailH = 1.0 - anchorY
                    case .bottomRight:
                        anchorX = start.x
                        anchorY = start.y
                        maxAvailW = 1.0 - anchorX
                        maxAvailH = 1.0 - anchorY
                    case .move:
                        anchorX = 0; anchorY = 0; maxAvailW = 1; maxAvailH = 1
                    }

                    let candidateW = abs(dx) >= abs(dy) ? next.width : next.height * targetAspect
                    let maxW = min(maxAvailW, maxAvailH * targetAspect)
                    let minW = max(minSize, minSize * targetAspect)
                    let finalW = min(max(candidateW, minW), maxW)
                    let finalH = finalW / targetAspect

                    next.width = finalW
                    next.height = finalH
                    next.x = (handle == .topLeft || handle == .bottomLeft) ? (anchorX - finalW) : anchorX
                    next.y = (handle == .topLeft || handle == .topRight) ? (anchorY - finalH) : anchorY
                }

                crop.rect = next.clamped(minSize: minSize)
            }
            .onEnded { _ in
                isDragging = false
                dragStartRect = nil
                onDragEnd()
            }
    }

    private func targetNormalizedAspect() -> Double? {
        guard imageAspect > 0 else { return nil }
        switch crop.aspect {
        case .free: return nil
        case .source: return 1.0
        default:
            guard let fixed = crop.aspect.fixedRatio else { return nil }
            return fixed / Double(imageAspect)
        }
    }

    private func fittedRect(in size: CGSize, aspect: CGFloat) -> CGRect {
        guard size.width > 0, size.height > 0, aspect > 0 else {
            return CGRect(origin: .zero, size: size)
        }
        let containerAspect = size.width / size.height
        if containerAspect > aspect {
            let h = size.height
            let w = h * aspect
            return CGRect(x: (size.width - w) / 2, y: 0, width: w, height: h)
        } else {
            let w = size.width
            let h = w / aspect
            return CGRect(x: 0, y: (size.height - h) / 2, width: w, height: h)
        }
    }
}
