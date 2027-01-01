import FilmboxCore
import SwiftUI

struct LightInspector: View {
	@Bindable var state: AppState

	@AppStorage("Filmbox.light.toneOpen") private var toneOpen = true
	@AppStorage("Filmbox.light.wbOpen") private var wbOpen = false
	@AppStorage("Filmbox.light.colorOpen") private var colorOpen = false
	@AppStorage("Filmbox.light.subjectOpen") private var subjectOpen = false
	@AppStorage("Filmbox.light.rawOpen") private var rawOpen = false

	private let wbColumns = [
		GridItem(.flexible(), spacing: ToolboxTheme.s1),
		GridItem(.flexible(), spacing: ToolboxTheme.s1),
		GridItem(.flexible(), spacing: ToolboxTheme.s1),
	]

	private var light: LightSettings {
		state.session.currentEdit.light
	}

	var body: some View {
		VStack(alignment: .leading, spacing: ToolboxTheme.s2) {
			// 1. Tone (expanded by default)
			LightSectionCard(
				title: "Tone",
				isExpanded: $toneOpen,
				isModified: isToneModified,
				summary: toneSummary,
				onReset: resetTone
			) {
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

			// 2. White balance
			LightSectionCard(
				title: "White balance",
				isExpanded: $wbOpen,
				isModified: isWhiteBalanceModified,
				summary: wbSummary,
				onReset: resetWhiteBalance
			) {
				ToolboxButton(
					title: state.isPickingWhiteBalance ? "Click neutral spot…" : "Pick from photo",
					systemImage: "eyedropper",
					role: .secondary,
					compact: true,
					fullWidth: true,
					isActive: state.isPickingWhiteBalance
				) {
					state.isPickingWhiteBalance.toggle()
					if state.isPickingWhiteBalance {
						state.resetZoom()
					}
				}
				.help("Click a neutral gray or white surface on the photo to neutralize white balance")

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
								.frame(height: 28)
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
						.fill(ToolboxTheme.bg)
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

			// 3. Color & detail
			LightSectionCard(
				title: "Color & detail",
				isExpanded: $colorOpen,
				isModified: isColorDetailModified,
				summary: colorDetailSummary,
				onReset: resetColorDetail
			) {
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

			// 4. Subject (Vision)
			LightSectionCard(
				title: "Subject (Vision)",
				isExpanded: $subjectOpen,
				isModified: isSubjectModified,
				summary: subjectSummary,
				onReset: resetSubject
			) {
				if state.isGeneratingSubjectMask {
					Text("Detecting subject…")
						.font(ToolboxTheme.label)
						.foregroundStyle(ToolboxTheme.dim)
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

			// 5. RAW & output
			LightSectionCard(
				title: "RAW & output",
				isExpanded: $rawOpen,
				isModified: isRawOutputModified,
				summary: rawOutputSummary,
				onReset: nil
			) {
				if state.session.selectedItem?.isRAW == true {
					VStack(alignment: .leading, spacing: ToolboxTheme.s1) {
						Text("RAW profile")
							.font(ToolboxTheme.small)
							.foregroundStyle(ToolboxTheme.dim)
						ToolboxSegmented(
							options: [false, true],
							selection: Binding(
								get: { state.session.currentEdit.rawFlat },
								set: { flat in
									state.updateCurrentEdit(recordUndo: true, reloadRAWIfNeeded: true) { $0.rawFlat = flat }
								}
							),
							label: { $0 ? "Flat RAW" : "Standard" },
							compact: true,
							trackColor: ToolboxTheme.bg
						)
					}
				}

				VStack(alignment: .leading, spacing: ToolboxTheme.s1) {
					Text("Color space")
						.font(ToolboxTheme.small)
						.foregroundStyle(ToolboxTheme.dim)
					ToolboxSegmented(
						options: OutputColorSpace.allCases,
						selection: Binding(
							get: { state.session.currentEdit.colorSpace },
							set: { space in
								state.updateCurrentEdit(recordUndo: true) { $0.colorSpace = space }
							}
						),
						label: { $0.displayName },
						compact: true,
						trackColor: ToolboxTheme.bg
					)
				}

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
						.fill(ToolboxTheme.bg)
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
			.disabled(light.isIdentity)
			.opacity(light.isIdentity ? 0.45 : 1.0)
			.padding(.top, ToolboxTheme.s2)
		}
	}

	// MARK: - Section State & Summaries

	private var isToneModified: Bool {
		abs(light.exposure) > 0.001
			|| abs(light.contrast) > 0.01
			|| abs(light.highlights) > 0.01
			|| abs(light.shadows) > 0.01
			|| abs(light.whites) > 0.01
			|| abs(light.blacks) > 0.01
	}

	private var toneSummary: String? {
		guard !toneOpen, isToneModified else { return nil }
		let active = [
			abs(light.exposure) > 0.001 ? String(format: "%+.2f EV", light.exposure) : nil,
			abs(light.contrast) > 0.01 ? "C \(signedInt(light.contrast))" : nil,
			abs(light.highlights) > 0.01 ? "H \(signedInt(light.highlights))" : nil,
			abs(light.shadows) > 0.01 ? "S \(signedInt(light.shadows))" : nil,
			abs(light.whites) > 0.01 ? "W \(signedInt(light.whites))" : nil,
			abs(light.blacks) > 0.01 ? "B \(signedInt(light.blacks))" : nil,
		].compactMap(\.self)
		if active.count == 1 { return active[0] }
		return "\(active.count) edited"
	}

	private var isWhiteBalanceModified: Bool {
		abs(light.warmth) > 0.01 || abs(light.tint) > 0.01
	}

	private var wbSummary: String? {
		if state.isPickingWhiteBalance { return "Picking…" }
		guard !wbOpen, isWhiteBalanceModified else { return nil }
		if let preset = WhiteBalancePreset.allCases.first(where: { $0 != .asShot && isPresetActive($0) }) {
			return preset.displayName
		}
		return "\(signedInt(light.warmth)) / \(signedInt(light.tint))"
	}

	private var isColorDetailModified: Bool {
		abs(light.vibrance) > 0.01
			|| abs(light.saturation) > 0.01
			|| abs(light.clarity) > 0.01
			|| abs(light.sharpness) > 0.01
			|| abs(light.vignette) > 0.01
	}

	private var colorDetailSummary: String? {
		guard !colorOpen, isColorDetailModified else { return nil }
		let active = [
			abs(light.vibrance) > 0.01 ? "Vib \(signedInt(light.vibrance))" : nil,
			abs(light.saturation) > 0.01 ? "Sat \(signedInt(light.saturation))" : nil,
			abs(light.clarity) > 0.01 ? "Clr \(signedInt(light.clarity))" : nil,
			abs(light.sharpness) > 0.01 ? "Shp \(Int(light.sharpness.rounded()))" : nil,
			abs(light.vignette) > 0.01 ? "Vig \(signedInt(light.vignette))" : nil,
		].compactMap(\.self)
		if active.count == 1 { return active[0] }
		return "\(active.count) edited"
	}

	private var isSubjectModified: Bool {
		abs(light.subjectExposure) > 0.001 || abs(light.backgroundDim) > 0.001
	}

	private var subjectSummary: String? {
		if state.isGeneratingSubjectMask { return "Detecting…" }
		guard !subjectOpen, isSubjectModified else { return nil }
		if abs(light.subjectExposure) > 0.001, abs(light.backgroundDim) <= 0.001 {
			return String(format: "%+.2f EV", light.subjectExposure)
		}
		if abs(light.backgroundDim) > 0.001, abs(light.subjectExposure) <= 0.001 {
			return String(format: "BG %+.2f", light.backgroundDim)
		}
		return "2 edited"
	}

	private var isRawOutputModified: Bool {
		let edit = state.session.currentEdit
		return (state.session.selectedItem?.isRAW == true && edit.rawFlat)
			|| edit.colorSpace != .displayP3
			|| edit.hdrEnabled
	}

	private var rawOutputSummary: String? {
		guard !rawOpen else { return nil }
		let edit = state.session.currentEdit
		var parts: [String] = []
		if state.session.selectedItem?.isRAW == true, edit.rawFlat {
			parts.append("Flat")
		}
		parts.append(edit.colorSpace == .displayP3 ? "P3" : "sRGB")
		if edit.hdrEnabled {
			parts.append("HDR")
		}
		return parts.joined(separator: " · ")
	}

	// MARK: - Actions

	private func resetTone() {
		state.updateCurrentEdit(recordUndo: true, reloadRAWIfNeeded: true) { edit in
			edit.light.exposure = 0
			edit.light.contrast = 0
			edit.light.highlights = 0
			edit.light.shadows = 0
			edit.light.whites = 0
			edit.light.blacks = 0
		}
	}

	private func resetWhiteBalance() {
		state.updateCurrentEdit(recordUndo: true, reloadRAWIfNeeded: true) { edit in
			edit.light.warmth = 0
			edit.light.tint = 0
		}
	}

	private func resetColorDetail() {
		state.updateCurrentEdit(recordUndo: true) { edit in
			edit.light.vibrance = 0
			edit.light.saturation = 0
			edit.light.clarity = 0
			edit.light.sharpness = 0
			edit.light.vignette = 0
		}
	}

	private func resetSubject() {
		state.updateCurrentEdit(recordUndo: true) { edit in
			edit.light.subjectExposure = 0
			edit.light.backgroundDim = 0
		}
	}

	private func isPresetActive(_ preset: WhiteBalancePreset) -> Bool {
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

private struct LightSectionCard<Content: View>: View {
	let title: String
	@Binding var isExpanded: Bool
	let isModified: Bool
	let summary: String?
	let onReset: (() -> Void)?
	@ViewBuilder let content: Content

	@State private var isHovered = false

	var body: some View {
		VStack(alignment: .leading, spacing: 0) {
			HStack(spacing: 0) {
				Button {
					withAnimation(.easeOut(duration: 0.16)) {
						isExpanded.toggle()
					}
				} label: {
					HStack(spacing: ToolboxTheme.s2) {
						Image(systemName: isExpanded ? "chevron.down" : "chevron.right")
							.font(.system(size: 10, weight: .semibold))
							.foregroundStyle(ToolboxTheme.faint)
							.frame(width: 12)

						Text(title.uppercased())
							.font(ToolboxTheme.label)
							.tracking(0.88)
							.foregroundStyle(isExpanded || isModified ? ToolboxTheme.text : ToolboxTheme.dim)

						if isModified {
							Circle()
								.fill(ToolboxTheme.paper)
								.frame(width: 5, height: 5)
						}

						Spacer(minLength: 4)

						if let summary {
							Text(summary)
								.font(ToolboxTheme.monoSmall)
								.foregroundStyle(ToolboxTheme.dim)
								.lineLimit(1)
						}
					}
					.padding(.leading, ToolboxTheme.s3)
					.padding(.trailing, isModified && onReset != nil ? ToolboxTheme.s2 : ToolboxTheme.s3)
					.frame(maxWidth: .infinity, maxHeight: .infinity)
					.contentShape(Rectangle())
				}
				.buttonStyle(.plain)

				if isModified, let onReset {
					Button(action: onReset) {
						Image(systemName: "arrow.counterclockwise")
							.font(.system(size: 10.5, weight: .semibold))
							.foregroundStyle(ToolboxTheme.dim)
							.frame(width: 22, height: 22)
							.background(
								RoundedRectangle(cornerRadius: ToolboxTheme.rS, style: .continuous)
									.fill(ToolboxTheme.raised)
							)
							.contentShape(RoundedRectangle(cornerRadius: ToolboxTheme.rS, style: .continuous))
					}
					.buttonStyle(.plain)
					.padding(.trailing, ToolboxTheme.s3)
					.help("Reset \(title.lowercased())")
				}
			}
			.frame(height: 38)
			.background(isHovered ? ToolboxTheme.raised.opacity(0.45) : .clear)
			.onHover { isHovered = $0 }

			if isExpanded {
				Rectangle()
					.fill(ToolboxTheme.line)
					.frame(height: 1)
					.padding(.horizontal, ToolboxTheme.s3)

				VStack(alignment: .leading, spacing: ToolboxTheme.s3) {
					content
				}
				.padding(ToolboxTheme.s3)
			}
		}
		.background(
			RoundedRectangle(cornerRadius: ToolboxTheme.rM, style: .continuous)
				.fill(ToolboxTheme.surface)
		)
		.clipShape(RoundedRectangle(cornerRadius: ToolboxTheme.rM, style: .continuous))
	}
}
