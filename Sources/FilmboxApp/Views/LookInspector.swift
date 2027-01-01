import FilmboxCore
import SwiftUI

struct LookInspector: View {
	@Bindable var state: AppState

	private let columns = [
		GridItem(.flexible(), spacing: ToolboxTheme.s2),
		GridItem(.flexible(), spacing: ToolboxTheme.s2),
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

			VStack(alignment: .leading, spacing: ToolboxTheme.s2) {
				SectionLabel("Auto grade")
				HStack(spacing: ToolboxTheme.s2) {
					ToolboxButton(
						title: state.isAutoGrading ? (state.autoGradeStatus ?? "Working…") : "Auto photo",
						systemImage: "sparkles",
						role: .secondary,
						compact: true,
						fullWidth: true
					) {
						state.autoGradeCurrentPhoto()
					}
					.disabled(state.isAutoGrading)
					.help("Detect scene with Apple Vision and apply a matching film look (⇧⌘A)")

					if state.uneditedCount > 0, !state.isAutoGrading {
						ToolboxButton(
							title: "All (\(state.uneditedCount))",
							systemImage: "wand.and.stars",
							role: .secondary,
							compact: true
						) {
							state.autoGradeUneditedFolder()
						}
						.help("Auto-grade all unedited photos in this folder")
					}
				}
			}

			if state.session.currentEdit.look != .builtIn(.original) {
				VStack(alignment: .leading, spacing: ToolboxTheme.s2) {
					SectionLabel("Intensity")
					ToolboxSlider(
						title: "Strength",
						value: Binding(
							get: { state.session.currentEdit.lookStrength * 100.0 },
							set: { pct in
								state.updateCurrentEdit(recordUndo: false) {
									$0.lookStrength = min(max(pct / 100.0, 0), 1)
								}
							}
						),
						range: 0 ... 100,
						defaultValue: 100,
						formatValue: { "\(Int($0.rounded()))%" },
						onDragStart: { state.beginInteractiveEdit() },
						onDragEnd: { state.endInteractiveEdit() }
					)
				}
			}

			VStack(alignment: .leading, spacing: ToolboxTheme.s2) {
				SectionLabel("Film texture")
				ToolboxSegmented(
					options: GrainLevel.allCases,
					selection: Binding(
						get: { state.session.currentEdit.grain },
						set: { level in
							state.updateCurrentEdit(recordUndo: true) { $0.grain = level }
						}
					),
					label: { $0.displayName },
					compact: true
				)

				ToolboxSlider(
					title: "Halation",
					value: Binding(
						get: { state.session.currentEdit.halation },
						set: { val in
							state.updateCurrentEdit(recordUndo: false) { $0.halation = val }
						}
					),
					range: 0 ... 100,
					defaultValue: 0,
					formatValue: { "\(Int($0.rounded()))%" },
					onDragStart: { state.beginInteractiveEdit() },
					onDragEnd: { state.endInteractiveEdit() }
				)
				.padding(.top, ToolboxTheme.s1)
			}

			lookSection(
				title: "Cinematic grades",
				looks: BuiltInLook.cinematicGrades.map { .builtIn($0) }
			)

			lookSection(
				title: "Cinema & spectral film",
				looks: BuiltInLook.cinemaLooks.map { .builtIn($0) }
			)

			lookSection(
				title: "Fuji simulations",
				looks: BuiltInLook.fujiSimulations.map { .builtIn($0) }
			)

			lookSection(
				title: "Film recipes",
				looks: BuiltInLook.filmRecipes.map { .builtIn($0) }
			)

			if !state.customLooks.isEmpty {
				lookSection(title: "Custom LUTs", looks: state.customLooks)
			}

			HStack(spacing: ToolboxTheme.s2) {
				ToolboxButton(
					title: "Import .cube…",
					systemImage: "square.and.arrow.down",
					role: .secondary,
					compact: true,
					fullWidth: true
				) {
					state.presentImportCubePanel()
				}

				ToolboxButton(
					title: "Export .cube…",
					systemImage: "square.and.arrow.up",
					role: .secondary,
					compact: true,
					fullWidth: true
				) {
					state.presentExportCubePanel()
				}
				.disabled(state.session.currentEdit.look == .builtIn(.original))
				.opacity(state.session.currentEdit.look == .builtIn(.original) ? 0.45 : 1.0)
				.help("Export the selected look as a 33³ .cube 3D LUT")
			}
		}
		.onAppear {
			state.scheduleHistogramRefresh()
			state.ensureLookThumbnailsForCurrentPhoto()
		}
	}

	private func lookSection(title: String, looks: [LookID]) -> some View {
		VStack(alignment: .leading, spacing: ToolboxTheme.s2) {
			SectionLabel(title)

			LazyVGrid(columns: columns, spacing: ToolboxTheme.s2) {
				ForEach(looks, id: \.self) { look in
					let isSelected = state.session.currentEdit.look == look
					LookCard(
						name: look.displayName,
						thumbnail: state.lookThumbnails[look],
						isSelected: isSelected
					) {
						state.updateCurrentEdit(recordUndo: true) { $0.look = look }
					}
				}
			}
		}
	}
}

private struct LookCard: View {
	let name: String
	let thumbnail: CGImage?
	let isSelected: Bool
	let action: () -> Void

	@State private var isHovered = false

	var body: some View {
		Button(action: action) {
			VStack(spacing: 0) {
				Group {
					if let thumbnail {
						Image(decorative: thumbnail, scale: 1.0)
							.resizable()
							.aspectRatio(contentMode: .fill)
					} else {
						ToolboxTheme.raised
					}
				}
				.frame(height: 68)
				.clipped()

				Text(name)
					.font(ToolboxTheme.small.weight(.semibold))
					.foregroundStyle(isSelected ? ToolboxTheme.ink : ToolboxTheme.text)
					.lineLimit(1)
					.minimumScaleFactor(0.82)
					.frame(maxWidth: .infinity, alignment: .leading)
					.padding(.horizontal, ToolboxTheme.s2)
					.frame(height: 28)
					.background(isSelected ? ToolboxTheme.paper : (isHovered ? ToolboxTheme.raisedHover : ToolboxTheme.raised))
			}
			.clipShape(RoundedRectangle(cornerRadius: ToolboxTheme.rM, style: .continuous))
			.contentShape(RoundedRectangle(cornerRadius: ToolboxTheme.rM, style: .continuous))
		}
		.buttonStyle(.plain)
		.onHover { isHovered = $0 }
	}
}
