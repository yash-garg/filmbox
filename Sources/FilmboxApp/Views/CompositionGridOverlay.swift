import SwiftUI

enum CompositionGrid: String, CaseIterable, Hashable, Identifiable {
	case off
	case thirds
	case goldenRatio
	case goldenSpiral
	case diagonals
	case crosshair
	case frame4x5

	var id: String { rawValue }

	var displayName: String {
		switch self {
		case .off: "Off"
		case .thirds: "Rule of Thirds"
		case .goldenRatio: "Golden Ratio"
		case .goldenSpiral: "Golden Spiral"
		case .diagonals: "Diagonals"
		case .crosshair: "Center Crosshair"
		case .frame4x5: "4:5 Safe Frame"
		}
	}

	var next: CompositionGrid {
		let all = Self.allCases
		guard let idx = all.firstIndex(of: self) else { return .thirds }
		return all[(idx + 1) % all.count]
	}
}

struct CompositionGridOverlay: View {
	let grid: CompositionGrid
	let rect: CGRect
	var opacity: Double = 0.34

	var body: some View {
		if grid != .off, rect.width > 1, rect.height > 1 {
			Canvas { ctx, _ in
				let strokeColor = ToolboxTheme.paper.opacity(opacity)
				switch grid {
				case .off:
					break
				case .thirds:
					drawGridLines(in: rect, fractions: [1.0 / 3.0, 2.0 / 3.0], ctx: &ctx, color: strokeColor)
				case .goldenRatio:
					drawGridLines(in: rect, fractions: [0.381966, 0.618034], ctx: &ctx, color: strokeColor)
				case .diagonals:
					drawDiagonals(in: rect, ctx: &ctx, color: strokeColor)
				case .crosshair:
					drawCrosshair(in: rect, ctx: &ctx, color: strokeColor)
				case .goldenSpiral:
					drawGoldenSpiral(in: rect, ctx: &ctx, color: strokeColor)
				case .frame4x5:
					drawSafeFrame4x5(in: rect, ctx: &ctx, color: strokeColor)
				}
			}
			.allowsHitTesting(false)
		}
	}

	private func drawGridLines(in r: CGRect, fractions: [CGFloat], ctx: inout GraphicsContext, color: Color) {
		var path = Path()
		for f in fractions {
			let x = r.minX + r.width * f
			let y = r.minY + r.height * f
			path.move(to: CGPoint(x: x, y: r.minY))
			path.addLine(to: CGPoint(x: x, y: r.maxY))
			path.move(to: CGPoint(x: r.minX, y: y))
			path.addLine(to: CGPoint(x: r.maxX, y: y))
		}
		ctx.stroke(path, with: .color(color), lineWidth: 1)
	}

	private func drawDiagonals(in r: CGRect, ctx: inout GraphicsContext, color: Color) {
		var path = Path()
		// Main corner-to-corner diagonals
		path.move(to: CGPoint(x: r.minX, y: r.minY))
		path.addLine(to: CGPoint(x: r.maxX, y: r.maxY))
		path.move(to: CGPoint(x: r.maxX, y: r.minY))
		path.addLine(to: CGPoint(x: r.minX, y: r.maxY))

		// 45-degree dynamic diagonals from corners
		let side = min(r.width, r.height)
		if r.width >= r.height {
			path.move(to: CGPoint(x: r.minX, y: r.minY))
			path.addLine(to: CGPoint(x: r.minX + side, y: r.maxY))
			path.move(to: CGPoint(x: r.minX, y: r.maxY))
			path.addLine(to: CGPoint(x: r.minX + side, y: r.minY))
			path.move(to: CGPoint(x: r.maxX, y: r.minY))
			path.addLine(to: CGPoint(x: r.maxX - side, y: r.maxY))
			path.move(to: CGPoint(x: r.maxX, y: r.maxY))
			path.addLine(to: CGPoint(x: r.maxX - side, y: r.minY))
		} else {
			path.move(to: CGPoint(x: r.minX, y: r.minY))
			path.addLine(to: CGPoint(x: r.maxX, y: r.minY + side))
			path.move(to: CGPoint(x: r.maxX, y: r.minY))
			path.addLine(to: CGPoint(x: r.minX, y: r.minY + side))
			path.move(to: CGPoint(x: r.minX, y: r.maxY))
			path.addLine(to: CGPoint(x: r.maxX, y: r.maxY - side))
			path.move(to: CGPoint(x: r.maxX, y: r.maxY))
			path.addLine(to: CGPoint(x: r.minX, y: r.maxY - side))
		}
		ctx.stroke(path, with: .color(color), lineWidth: 1)
	}

	private func drawCrosshair(in r: CGRect, ctx: inout GraphicsContext, color: Color) {
		var path = Path()
		path.move(to: CGPoint(x: r.midX, y: r.minY))
		path.addLine(to: CGPoint(x: r.midX, y: r.maxY))
		path.move(to: CGPoint(x: r.minX, y: r.midY))
		path.addLine(to: CGPoint(x: r.maxX, y: r.midY))
		ctx.stroke(path, with: .color(color), lineWidth: 1)

		let reticle = CGRect(x: r.midX - 10, y: r.midY - 10, width: 20, height: 20)
		ctx.stroke(Path(ellipseIn: reticle), with: .color(color.opacity(1.2)), lineWidth: 1)
	}

	private func drawGoldenSpiral(in r: CGRect, ctx: inout GraphicsContext, color: Color) {
		// Recursive golden-ratio subdivision (7 quarter-ellipses fitted smoothly into `r`)
		let invPhi: CGFloat = 0.61803398875
		var box = r
		var spiral = Path()
		var divisions = Path()

		for step in 0 ..< 7 {
			let dir = step % 4
			let sub: CGRect
			let arcCenter: CGPoint
			let rx: CGFloat
			let ry: CGFloat
			let startAngle: CGFloat
			let endAngle: CGFloat

			switch dir {
			case 0: // Cut left block, arc from bottom-left to top-right
				let cutW = box.width * invPhi
				sub = CGRect(x: box.minX, y: box.minY, width: cutW, height: box.height)
				box = CGRect(x: box.minX + cutW, y: box.minY, width: box.width - cutW, height: box.height)
				divisions.move(to: CGPoint(x: sub.maxX, y: sub.minY))
				divisions.addLine(to: CGPoint(x: sub.maxX, y: sub.maxY))
				arcCenter = CGPoint(x: sub.maxX, y: sub.maxY)
				rx = sub.width; ry = sub.height
				startAngle = .pi; endAngle = 1.5 * .pi
			case 1: // Cut top block, arc from top-left to bottom-right
				let cutH = box.height * invPhi
				sub = CGRect(x: box.minX, y: box.minY, width: box.width, height: cutH)
				box = CGRect(x: box.minX, y: box.minY + cutH, width: box.width, height: box.height - cutH)
				divisions.move(to: CGPoint(x: sub.minX, y: sub.maxY))
				divisions.addLine(to: CGPoint(x: sub.maxX, y: sub.maxY))
				arcCenter = CGPoint(x: sub.minX, y: sub.maxY)
				rx = sub.width; ry = sub.height
				startAngle = 1.5 * .pi; endAngle = 2.0 * .pi
			case 2: // Cut right block, arc from top-right to bottom-left
				let cutW = box.width * invPhi
				sub = CGRect(x: box.maxX - cutW, y: box.minY, width: cutW, height: box.height)
				box = CGRect(x: box.minX, y: box.minY, width: box.width - cutW, height: box.height)
				divisions.move(to: CGPoint(x: sub.minX, y: sub.minY))
				divisions.addLine(to: CGPoint(x: sub.minX, y: sub.maxY))
				arcCenter = CGPoint(x: sub.minX, y: sub.minY)
				rx = sub.width; ry = sub.height
				startAngle = 0; endAngle = 0.5 * .pi
			default: // Cut bottom block, arc from bottom-right to top-left
				let cutH = box.height * invPhi
				sub = CGRect(x: box.minX, y: box.maxY - cutH, width: box.width, height: cutH)
				box = CGRect(x: box.minX, y: box.minY, width: box.width, height: box.height - cutH)
				divisions.move(to: CGPoint(x: sub.minX, y: sub.minY))
				divisions.addLine(to: CGPoint(x: sub.maxX, y: sub.minY))
				arcCenter = CGPoint(x: sub.maxX, y: sub.minY)
				rx = sub.width; ry = sub.height
				startAngle = 0.5 * .pi; endAngle = .pi
			}

			let segments = 20
			for s in 0 ... segments {
				let t = CGFloat(s) / CGFloat(segments)
				let a = startAngle + (endAngle - startAngle) * t
				let pt = CGPoint(x: arcCenter.x + cos(a) * rx, y: arcCenter.y + sin(a) * ry)
				if step == 0, s == 0 {
					spiral.move(to: pt)
				} else {
					spiral.addLine(to: pt)
				}
			}
		}

		ctx.stroke(divisions, with: .color(color.opacity(0.45)), lineWidth: 1)
		ctx.stroke(spiral, with: .color(color.opacity(1.25)), lineWidth: 1.5)
	}

	private func drawSafeFrame4x5(in r: CGRect, ctx: inout GraphicsContext, color: Color) {
		let targetAspect: CGFloat = 4.0 / 5.0
		let currentAspect = r.width / max(1, r.height)
		let frame: CGRect
		if currentAspect > targetAspect {
			let h = r.height
			let w = h * targetAspect
			frame = CGRect(x: r.midX - w / 2, y: r.minY, width: w, height: h)
		} else {
			let w = r.width
			let h = w / targetAspect
			frame = CGRect(x: r.minX, y: r.midY - h / 2, width: w, height: h)
		}

		// Subtle exterior mask outside 4:5 safe frame
		var mask = Path()
		mask.addRect(r)
		mask.addRect(frame)
		ctx.fill(mask, with: .color(ToolboxTheme.bg.opacity(0.38)), style: FillStyle(eoFill: true))
		ctx.stroke(Path(frame), with: .color(color.opacity(1.4)), lineWidth: 1.25)
	}
}
