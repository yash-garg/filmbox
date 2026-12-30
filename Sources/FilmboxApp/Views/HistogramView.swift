import FilmboxCore
import SwiftUI

struct HistogramView: View {
	let histogram: HistogramData?

	var body: some View {
		ZStack {
			RoundedRectangle(cornerRadius: ToolboxTheme.rM, style: .continuous)
				.fill(ToolboxTheme.surface)

			if let histogram {
				Canvas { ctx, size in
					let inset: CGFloat = 6
					let plotRect = CGRect(
						x: inset,
						y: inset,
						width: max(1, size.width - inset * 2),
						height: max(1, size.height - inset * 2)
					)

					// Subtle quarter guides
					for q in 1 ... 3 {
						let x = plotRect.minX + plotRect.width * CGFloat(q) / 4.0
						var line = Path()
						line.move(to: CGPoint(x: x, y: plotRect.minY))
						line.addLine(to: CGPoint(x: x, y: plotRect.maxY))
						ctx.stroke(line, with: .color(ToolboxTheme.line.opacity(0.6)), lineWidth: 1)
					}

					drawChannel(histogram.red, in: plotRect, ctx: &ctx, color: Color(hex: 0xE05A47, opacity: 0.32))
					drawChannel(histogram.green, in: plotRect, ctx: &ctx, color: Color(hex: 0x5EC269, opacity: 0.28))
					drawChannel(histogram.blue, in: plotRect, ctx: &ctx, color: Color(hex: 0x4E8DF5, opacity: 0.32))
					drawCurveStroke(histogram.luma, in: plotRect, ctx: &ctx, color: ToolboxTheme.paper.opacity(0.85))
				}
			} else {
				Text("—")
					.font(ToolboxTheme.monoSmall)
					.foregroundStyle(ToolboxTheme.faint)
			}
		}
		.frame(height: 60)
	}

	private func drawChannel(_ bins: [Float], in rect: CGRect, ctx: inout GraphicsContext, color: Color) {
		guard bins.count > 1 else { return }
		var path = Path()
		let step = rect.width / CGFloat(bins.count - 1)
		path.move(to: CGPoint(x: rect.minX, y: rect.maxY))
		for (i, val) in bins.enumerated() {
			let x = rect.minX + CGFloat(i) * step
			let y = rect.maxY - CGFloat(val) * rect.height
			path.addLine(to: CGPoint(x: x, y: y))
		}
		path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
		path.closeSubpath()
		ctx.fill(path, with: .color(color))
	}

	private func drawCurveStroke(_ bins: [Float], in rect: CGRect, ctx: inout GraphicsContext, color: Color) {
		guard bins.count > 1 else { return }
		var path = Path()
		let step = rect.width / CGFloat(bins.count - 1)
		for (i, val) in bins.enumerated() {
			let x = rect.minX + CGFloat(i) * step
			let y = rect.maxY - CGFloat(val) * rect.height
			if i == 0 {
				path.move(to: CGPoint(x: x, y: y))
			} else {
				path.addLine(to: CGPoint(x: x, y: y))
			}
		}
		ctx.stroke(path, with: .color(color), lineWidth: 1.25)
	}
}
