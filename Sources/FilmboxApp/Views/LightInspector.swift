import FilmboxCore
import SwiftUI

struct LightInspector: View {
	@Bindable var state: AppState

	private let wbColumns = [
		GridItem(.flexible(), spacing: ToolboxTheme.s1),
		GridItem(.flexible(), spacing: ToolboxTheme.s1),
		GridItem(.flexible(), spacing: ToolboxTheme.s1),
	]

	var body: some View {
		VStack(alignment: .leading, spacing: ToolboxTheme.s5) {
			// Live RGB & Luma Histogram
			VStack(alignment: .leading, spacing: ToolboxTheme.s2) {
				HStack {
					SectionLabel("Histogram")
					if let hist = state.currentHistogram {
						HStack(spacing: 6) {
							if hist.shadowClipped {
								Circle()
									.fill(Color(hex: 0x4A9EFF))
									.frame(width: 6, height: 6)
									.help("Shadows clipped")
							}
							if hist.highlightClipped {
								Circle()
									.fill(ToolboxTheme.accent)
									.frame(width: 6, height: 6)
									.help("Highlights clipped")
							}
						}
					}
				}
				HistogramView(histogram: state.currentHistogram)
			}

			// RAW Decode & Color Space
			VStack(alignment: .leading, spacing: ToolboxTheme.s3) {
				if state.session.selectedItem?.isRAW == true {
					SectionLabel("RAW profile")
					ToolboxSegmented(
						options: [false, true],
						selection: Binding(
							get: { state.session.currentEdit.rawFlat },
							set: { flat in
								state.updateCurrentEdit(recordUndo: true, reloadRAWIfNeeded: true) { $0.rawFlat = flat }
							}
						),
						label: { $0 ? "Flat RAW" : "Standard" },
						compact: true
					)
				}

				SectionLabel("Color space")
				ToolboxSegmented(
					options: OutputColorSpace.allCases,
					selection: Binding(
						get: { state.session.currentEdit.colorSpace },
						set: { space in
							state.updateCurrentEdit(recordUndo: true) { $0.colorSpace = space }
						}
					),
					label: { $0.displayName },
					compact: true
				)
			}

			// White Balance
			VStack(alignment: .leading, spacing: ToolboxTheme.s3) {
				SectionLabel("White balance")

				LazyVGrid(columns: wbColumns, spacing: ToolboxTheme.s1) {
					ForEach(WhiteBalancePreset.allCases) { preset in
						let isSelected = isPresetActive(preset)
						Button {
							applyWhiteBalance(preset)
						} label: {
							Text(preset.displayName)
								.font(ToolboxTheme.small.weight(.semibold))
								.foregroundStyle(isSelected ? ToolboxTheme.ink : ToolboxTheme.dim)
								.frame(maxWidth: .infinity)
								.frame(height: 30)
								.background(
									RoundedRectangle(cornerRadius: ToolboxTheme.rS, style: .continuous)
										.fill(isSelected ? ToolboxTheme.paper : ToolboxTheme.surface)
								)
						}
						.buttonStyle(.plain)
					}
				}
				.padding(ToolboxTheme.s1)
				.background(
					RoundedRectangle(cornerRadius: ToolboxTheme.rM, style: .continuous)
						.fill(ToolboxTheme.surface)
				)

				ToolboxSlider(
					title: "Temperature",
					value: lightBinding(\.warmth, reloadRAW: true),
					range: -100 ... 100,
					defaultValue: 0,
					formatValue: { signedInt($0) },
					onDragStart: { state.beginInteractiveEdit() },
					onDragEnd: { state.endInteractiveEdit() }
				)

				ToolboxSlider(
					title: "Tint",
					value: lightBinding(\.tint, reloadRAW: true),
					range: -100 ... 100,
					defaultValue: 0,
					formatValue: { signedInt($0) },
					onDragStart: { state.beginInteractiveEdit() },
					onDragEnd: { state.endInteractiveEdit() }
				)
			}

			// Tone
			VStack(alignment: .leading, spacing: ToolboxTheme.s3) {
				SectionLabel("Tone")

				ToolboxSlider(
					title: "Exposure",
					value: lightBinding(\.exposure, reloadRAW: true),
					range: -3.0 ... 3.0,
					defaultValue: 0,
					formatValue: { String(format: "%+.2f EV", $0) },
					onDragStart: { state.beginInteractiveEdit() },
					onDragEnd: { state.endInteractiveEdit() }
				)

				ToolboxSlider(
					title: "Contrast",
					value: lightBinding(\.contrast),
					range: -100 ... 100,
					defaultValue: 0,
					formatValue: { signedInt($0) },
					onDragStart: { state.beginInteractiveEdit() },
					onDragEnd: { state.endInteractiveEdit() }
				)

				ToolboxSlider(
					title: "Highlights",
					value: lightBinding(\.highlights),
					range: -100 ... 100,
					defaultValue: 0,
					formatValue: { signedInt($0) },
					onDragStart: { state.beginInteractiveEdit() },
					onDragEnd: { state.endInteractiveEdit() }
				)

				ToolboxSlider(
					title: "Shadows",
					value: lightBinding(\.shadows),
					range: -100 ... 100,
					defaultValue: 0,
					formatValue: { signedInt($0) },
					onDragStart: { state.beginInteractiveEdit() },
					onDragEnd: { state.endInteractiveEdit() }
				)

				ToolboxSlider(
					title: "Whites",
					value: lightBinding(\.whites),
					range: -100 ... 100,
					defaultValue: 0,
					formatValue: { signedInt($0) },
					onDragStart: { state.beginInteractiveEdit() },
					onDragEnd: { state.endInteractiveEdit() }
				)

				ToolboxSlider(
					title: "Blacks",
					value: lightBinding(\.blacks),
					range: -100 ... 100,
					defaultValue: 0,
					formatValue: { signedInt($0) },
					onDragStart: { state.beginInteractiveEdit() },
					onDragEnd: { state.endInteractiveEdit() }
				)
			}

			// Color & Detail
			VStack(alignment: .leading, spacing: ToolboxTheme.s3) {
				SectionLabel("Color & detail")

				ToolboxSlider(
					title: "Vibrance",
					value: lightBinding(\.vibrance),
					range: -100 ... 100,
					defaultValue: 0,
					formatValue: { signedInt($0) },
					onDragStart: { state.beginInteractiveEdit() },
					onDragEnd: { state.endInteractiveEdit() }
				)

				ToolboxSlider(
					title: "Saturation",
					value: lightBinding(\.saturation),
					range: -100 ... 100,
					defaultValue: 0,
					formatValue: { signedInt($0) },
					onDragStart: { state.beginInteractiveEdit() },
					onDragEnd: { state.endInteractiveEdit() }
				)

				ToolboxSlider(
					title: "Clarity",
					value: lightBinding(\.clarity),
					range: -100 ... 100,
					defaultValue: 0,
					formatValue: { signedInt($0) },
					onDragStart: { state.beginInteractiveEdit() },
					onDragEnd: { state.endInteractiveEdit() }
				)

				ToolboxSlider(
					title: "Sharpness",
					value: lightBinding(\.sharpness),
					range: 0 ... 100,
					defaultValue: 0,
					formatValue: { "\(Int($0.rounded()))" },
					onDragStart: { state.beginInteractiveEdit() },
					onDragEnd: { state.endInteractiveEdit() }
				)

				ToolboxSlider(
					title: "Vignette",
					value: lightBinding(\.vignette),
					range: -100 ... 100,
					defaultValue: 0,
					formatValue: { signedInt($0) },
					onDragStart: { state.beginInteractiveEdit() },
					onDragEnd: { state.endInteractiveEdit() }
				)
			}

			ToolboxButton(
				title: "Reset light",
				systemImage: "arrow.counterclockwise",
				role: .secondary,
				compact: true,
				fullWidth: true
			) {
				state.resetLight()
			}
			.disabled(state.session.currentEdit.light.isIdentity)
			.opacity(state.session.currentEdit.light.isIdentity ? 0.45 : 1.0)
		}
		.onAppear {
			state.scheduleHistogramRefresh()
		}
	}

	private func isPresetActive(_ preset: WhiteBalancePreset) -> Bool {
		let light = state.session.currentEdit.light
		let target = preset.values
		return abs(light.warmth - target.warmth) < 0.5 && abs(light.tint - target.tint) < 0.5
	}

	private func applyWhiteBalance(_ preset: WhiteBalancePreset) {
		let target = preset.values
		state.updateCurrentEdit(recordUndo: true, reloadRAWIfNeeded: true) { edit in
			edit.light.warmth = target.warmth
			edit.light.tint = target.tint
		}
	}

	private func lightBinding(_ keyPath: WritableKeyPath<LightSettings, Double>, reloadRAW: Bool = false) -> Binding<Double> {
		Binding(
			get: { state.session.currentEdit.light[keyPath: keyPath] },
			set: { newValue in
				state.updateCurrentEdit(recordUndo: false, reloadRAWIfNeeded: reloadRAW) { edit in
					edit.light[keyPath: keyPath] = newValue
				}
			}
		)
	}

	private func signedInt(_ value: Double) -> String {
		let rounded = Int(value.rounded())
		if rounded > 0 { return "+\(rounded)" }
		return "\(rounded)"
	}
}

private struct HistogramView: View {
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
