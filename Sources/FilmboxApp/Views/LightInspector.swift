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

				HStack(alignment: .center, spacing: ToolboxTheme.s3) {
					VStack(alignment: .leading, spacing: 2) {
						Text("HDR (XDR)")
							.font(ToolboxTheme.small.weight(.semibold))
							.foregroundStyle(ToolboxTheme.text)
						Text("EDR preview & gain-map export")
							.font(ToolboxTheme.label)
							.foregroundStyle(ToolboxTheme.faint)
					}
					Spacer()
					ToolboxSwitch(
						isOn: Binding(
							get: { state.session.currentEdit.hdrEnabled },
							set: { enabled in
								state.updateCurrentEdit(recordUndo: true, reloadRAWIfNeeded: true) {
									$0.hdrEnabled = enabled
								}
							}
						)
					)
				}
				.padding(.horizontal, ToolboxTheme.s3)
				.padding(.vertical, 8)
				.background(
					RoundedRectangle(cornerRadius: ToolboxTheme.rM, style: .continuous)
						.fill(ToolboxTheme.surface)
				)
			}

			// White Balance
			VStack(alignment: .leading, spacing: ToolboxTheme.s3) {
				HStack {
					SectionLabel("White balance")
					ToolboxButton(
						title: state.isPickingWhiteBalance ? "Click photo…" : "Pick",
						systemImage: "eyedropper",
						role: .secondary,
						compact: true,
						isActive: state.isPickingWhiteBalance
					) {
						state.isPickingWhiteBalance.toggle()
						if state.isPickingWhiteBalance {
							state.resetZoom()
						}
					}
					.help("Click a neutral gray or white surface on the photo to neutralize white balance")
				}

				LazyVGrid(columns: wbColumns, spacing: ToolboxTheme.s1) {
					ForEach(WhiteBalancePreset.allCases) { preset in
						let isSelected = isPresetActive(preset)
						Button {
							applyWhiteBalance(preset)
						} label: {
							Text(preset.displayName)
								.font(ToolboxTheme.small.weight(.semibold))
								.foregroundStyle(isSelected ? ToolboxTheme.ink : ToolboxTheme.dim)
								.lineLimit(1)
								.minimumScaleFactor(0.82)
								.padding(.horizontal, 4)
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

			// Smart Subject Lift (Apple Vision foreground mask)
			VStack(alignment: .leading, spacing: ToolboxTheme.s3) {
				HStack {
					SectionLabel("Subject (Vision)")
					if state.isGeneratingSubjectMask {
						Text("Detecting…")
							.font(ToolboxTheme.label)
							.foregroundStyle(ToolboxTheme.dim)
					}
				}

				ToolboxSlider(
					title: "Subject",
					value: lightBinding(\.subjectExposure),
					range: -1.5 ... 1.5,
					defaultValue: 0,
					formatValue: { String(format: "%+.2f EV", $0) },
					onDragStart: {
						state.beginInteractiveEdit()
						state.ensureSubjectMaskIfNeeded()
					},
					onDragEnd: { state.endInteractiveEdit() }
				)

				ToolboxSlider(
					title: "Background",
					value: lightBinding(\.backgroundDim),
					range: -1.5 ... 1.5,
					defaultValue: 0,
					formatValue: { String(format: "%+.2f EV", $0) },
					onDragStart: {
						state.beginInteractiveEdit()
						state.ensureSubjectMaskIfNeeded()
					},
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
