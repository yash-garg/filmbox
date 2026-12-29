import FilmboxCore
import SwiftUI

struct CleanOverlayView: View {
    let imageAspect: CGFloat
    let spots: [SpotHeal]
    let brushRadius: Double
    let onAddSpot: (Double, Double) -> Void
    let onRemoveSpot: (UUID) -> Void

    @State private var hoverPoint: CGPoint?

    var body: some View {
        GeometryReader { geo in
            let imageFrame = fittedRect(in: geo.size, aspect: imageAspect)
            let longEdge = max(imageFrame.width, imageFrame.height)
            let previewDiameter = max(10, CGFloat(brushRadius) * longEdge * 2.0)

            ZStack(alignment: .topLeading) {
                // Transparent click & hover surface over the image
                Rectangle()
                    .fill(.clear)
                    .contentShape(Rectangle())
                    .frame(width: imageFrame.width, height: imageFrame.height)
                    .position(x: imageFrame.midX, y: imageFrame.midY)
                    .onContinuousHover { phase in
                        switch phase {
                        case let .active(loc):
                            hoverPoint = CGPoint(
                                x: imageFrame.minX + loc.x,
                                y: imageFrame.minY + loc.y
                            )
                        case .ended:
                            hoverPoint = nil
                        }
                    }
                    .onTapGesture { loc in
                        guard imageFrame.width > 1, imageFrame.height > 1 else { return }
                        let nx = Double(loc.x / imageFrame.width)
                        let ny = Double(loc.y / imageFrame.height)
                        onAddSpot(nx, ny)
                    }

                // Existing heal spots (click ring to remove)
                ForEach(spots) { spot in
                    let sx = imageFrame.minX + CGFloat(spot.x) * imageFrame.width
                    let sy = imageFrame.minY + CGFloat(spot.y) * imageFrame.height
                    let diameter = max(14, CGFloat(spot.radius) * longEdge * 2.0)

                    Button {
                        onRemoveSpot(spot.id)
                    } label: {
                        Circle()
                            .stroke(ToolboxTheme.paper.opacity(0.85), lineWidth: 1.5)
                            .background(Circle().fill(ToolboxTheme.bg.opacity(0.15)))
                            .frame(width: diameter, height: diameter)
                    }
                    .buttonStyle(.plain)
                    .position(x: sx, y: sy)
                    .help("Click to remove heal spot")
                }

                // Live brush cursor ring
                if let hoverPoint, imageFrame.contains(hoverPoint) {
                    Circle()
                        .stroke(ToolboxTheme.accent, style: StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
                        .frame(width: previewDiameter, height: previewDiameter)
                        .position(hoverPoint)
                        .allowsHitTesting(false)
                }
            }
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
