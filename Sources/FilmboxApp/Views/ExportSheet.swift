import FilmboxCore
import SwiftUI

struct ExportSheet: View {
	@Bindable var state: AppState
	@Environment(\.dismiss) private var dismiss

	private var isExporting: Bool {
		if case .exporting = state.exportPhase { return true }
		return false
	}

	var body: some View {
		Group {
			switch state.exportPhase {
			case .configuring:
				configuringView
			case let .exporting(completed, total, currentName):
				exportingView(completed: completed, total: total, currentName: currentName)
			case let .finished(count, totalBytes, destinationURL, firstFileURL):
				finishedView(count: count, totalBytes: totalBytes, destinationURL: destinationURL, firstFileURL: firstFileURL)
			case let .failed(message):
				failedView(message: message)
			}
		}
		.padding(ToolboxTheme.s5)
		.frame(width: 456)
		.background(ToolboxTheme.surface)
		.preferredColorScheme(.dark)
		.interactiveDismissDisabled(isExporting)
		.onChange(of: state.exportSettings) { _, _ in
			state.scheduleEstimateRefresh()
		}
	}

	// MARK: - Configuring

	private var configuringView: some View {
		let count = state.session.items(for: state.exportSettings.scope).count

		return VStack(alignment: .leading, spacing: ToolboxTheme.s4) {
			// Header
			HStack(alignment: .center) {
				Text("Save as")
					.font(ToolboxTheme.title)
					.foregroundStyle(ToolboxTheme.text)
				Spacer()
				Button {
					dismiss()
				} label: {
					Image(systemName: "xmark")
						.font(.system(size: 12, weight: .semibold))
						.foregroundStyle(ToolboxTheme.dim)
						.frame(width: 28, height: 28)
						.background(Circle().fill(ToolboxTheme.raised))
				}
				.buttonStyle(.plain)
				.help("Close")
			}

			// Scope
			VStack(alignment: .leading, spacing: ToolboxTheme.s2) {
				SectionLabel("Photos")
				ToolboxSegmented(
					options: ExportScope.allCases,
					selection: $state.exportSettings.scope,
					label: { scope in
						switch scope {
						case .current: "This photo"
						case .kept: "Kept (\(state.session.keptCount))"
						case .allEdited: "Edited (\(state.session.editedCount))"
						}
					},
					compact: true,
					trackColor: ToolboxTheme.bg
				)
			}

			// Format stacked cards
			VStack(spacing: ToolboxTheme.s1) {
				ForEach(ExportFormat.allCases) { format in
					let isSelected = state.exportSettings.format == format
					Button {
						state.exportSettings.format = format
					} label: {
						HStack(alignment: .center, spacing: ToolboxTheme.s3) {
							VStack(alignment: .leading, spacing: 2) {
								Text(format.displayName)
									.font(ToolboxTheme.body)
									.foregroundStyle(isSelected ? ToolboxTheme.ink : ToolboxTheme.text)
								Text(format.subtitle)
									.font(ToolboxTheme.small)
									.foregroundStyle(isSelected ? ToolboxTheme.ink.opacity(0.75) : ToolboxTheme.dim)
							}
							Spacer()
							Text(formattedEstimate(for: format, count: count))
								.font(ToolboxTheme.monoSmall.weight(.semibold))
								.foregroundStyle(isSelected ? ToolboxTheme.ink : ToolboxTheme.text)
								.fixedSize()
						}
						.padding(.horizontal, ToolboxTheme.s3)
						.padding(.vertical, 10)
						.background(
							RoundedRectangle(cornerRadius: ToolboxTheme.rS, style: .continuous)
								.fill(isSelected ? ToolboxTheme.paper : .clear)
						)
						.contentShape(RoundedRectangle(cornerRadius: ToolboxTheme.rS, style: .continuous))
					}
					.buttonStyle(.plain)
				}
			}
			.padding(ToolboxTheme.s1)
			.background(
				RoundedRectangle(cornerRadius: ToolboxTheme.rM, style: .continuous)
					.fill(ToolboxTheme.bg)
			)

			// Quality
			if state.exportSettings.format.supportsQuality {
				VStack(alignment: .leading, spacing: ToolboxTheme.s2) {
					SectionLabel("Quality")
					ToolboxSegmented(
						options: ExportQuality.allCases,
						selection: $state.exportSettings.quality,
						label: { $0.displayName },
						compact: true,
						trackColor: ToolboxTheme.bg
					)
				}
			}

			// Resolution presets (1080p / 2K / 4K / Full)
			VStack(alignment: .leading, spacing: ToolboxTheme.s2) {
				HStack(alignment: .firstTextBaseline) {
					SectionLabel("Size")
					Text(outputDimensionsLabel)
						.font(ToolboxTheme.monoSmall)
						.foregroundStyle(ToolboxTheme.text)
						.fixedSize()
				}
				ToolboxSegmented(
					options: ExportSizePreset.all,
					selection: Binding(
						get: {
							ExportSizePreset.all.first { $0.maxLongEdge == state.exportSettings.maxLongEdge }
								?? ExportSizePreset.all.last!
						},
						set: { preset in
							state.exportSettings.maxLongEdge = preset.maxLongEdge
						}
					),
					label: { $0.label },
					compact: true,
					trackColor: ToolboxTheme.bg
				)
			}

			// Gallery frame
			VStack(alignment: .leading, spacing: ToolboxTheme.s2) {
				SectionLabel("Frame")
				ToolboxSegmented(
					options: ExportBorderStyle.allCases,
					selection: $state.exportSettings.borderStyle,
					label: { $0.displayName },
					compact: true,
					trackColor: ToolboxTheme.bg
				)
			}

			// Grouped options card: EXIF caption (when framed) + Remove location + Save destination
			VStack(spacing: 0) {
				if state.exportSettings.borderStyle != .none {
					HStack(alignment: .center, spacing: ToolboxTheme.s3) {
						VStack(alignment: .leading, spacing: 2) {
							Text("EXIF caption")
								.font(ToolboxTheme.body)
								.foregroundStyle(ToolboxTheme.text)
							Text("Prints camera & exposure along the bottom frame")
								.font(ToolboxTheme.small)
								.foregroundStyle(ToolboxTheme.dim)
						}
						Spacer()
						ToolboxSwitch(isOn: $state.exportSettings.includeExifCaption)
					}
					.padding(.horizontal, ToolboxTheme.s3)
					.padding(.vertical, 10)

					Rectangle()
						.fill(ToolboxTheme.line)
						.frame(height: 1)
						.padding(.horizontal, ToolboxTheme.s3)
				}

				HStack(alignment: .center, spacing: ToolboxTheme.s3) {
					VStack(alignment: .leading, spacing: 2) {
						Text("Remove location")
							.font(ToolboxTheme.body)
							.foregroundStyle(ToolboxTheme.text)
						Text("Strips GPS while keeping camera & date EXIF")
							.font(ToolboxTheme.small)
							.foregroundStyle(ToolboxTheme.dim)
					}
					Spacer()
					ToolboxSwitch(isOn: $state.exportSettings.removeLocation)
				}
				.padding(.horizontal, ToolboxTheme.s3)
				.padding(.vertical, 10)

				Rectangle()
					.fill(ToolboxTheme.line)
					.frame(height: 1)
					.padding(.horizontal, ToolboxTheme.s3)

				HStack(alignment: .center, spacing: ToolboxTheme.s3) {
					VStack(alignment: .leading, spacing: 2) {
						Text("Save to")
							.font(ToolboxTheme.small)
							.foregroundStyle(ToolboxTheme.dim)
						Text(state.resolvedExportDirectory?.lastPathComponent ?? "Exports")
							.font(ToolboxTheme.body)
							.foregroundStyle(ToolboxTheme.text)
							.lineLimit(1)
					}
					Spacer()
					ToolboxButton(title: "Change…", role: .secondary, compact: true) {
						state.chooseExportDirectory()
					}
				}
				.padding(.horizontal, ToolboxTheme.s3)
				.padding(.vertical, 10)
			}
			.background(
				RoundedRectangle(cornerRadius: ToolboxTheme.rM, style: .continuous)
					.fill(ToolboxTheme.bg)
			)

			// Primary signal-orange Save button
			ToolboxButton(
				title: saveButtonTitle(count: count),
				systemImage: "arrow.down.circle",
				role: .primary,
				fullWidth: true
			) {
				state.startExport()
			}
			.disabled(count == 0)
			.opacity(count == 0 ? 0.45 : 1.0)
		}
	}

	// MARK: - Progress / Done / Failed

	private func exportingView(completed: Int, total: Int, currentName: String) -> some View {
		let pct = total > 0 ? Int((Double(completed) / Double(total) * 100.0).rounded()) : 0
		return VStack(alignment: .center, spacing: ToolboxTheme.s4) {
			Text("\(pct)%")
				.font(ToolboxTheme.display)
				.foregroundStyle(ToolboxTheme.text)

			ProgressView(value: Double(completed), total: Double(max(1, total)))
				.tint(ToolboxTheme.accent)

			Text("Exporting \(currentName) (\(completed + 1) of \(total))")
				.font(ToolboxTheme.monoSmall)
				.foregroundStyle(ToolboxTheme.dim)

			ToolboxButton(title: "Cancel", role: .secondary, fullWidth: true) {
				state.cancelExport()
			}
			.padding(.top, ToolboxTheme.s2)
		}
		.frame(maxWidth: .infinity)
		.padding(.vertical, ToolboxTheme.s4)
	}

	private func finishedView(count: Int, totalBytes: Int64, destinationURL: URL, firstFileURL: URL?) -> some View {
		let sizeText = ByteCountFormatter.string(fromByteCount: totalBytes, countStyle: .file)
		return VStack(alignment: .center, spacing: ToolboxTheme.s5) {
			VStack(alignment: .center, spacing: ToolboxTheme.s2) {
				Image(systemName: "checkmark.circle.fill")
					.font(.system(size: 36))
					.foregroundStyle(ToolboxTheme.paper)
				Text(sizeText)
					.font(ToolboxTheme.display)
					.foregroundStyle(ToolboxTheme.text)
				Text("\(count) \(count == 1 ? "photo" : "photos") saved to \(destinationURL.lastPathComponent)")
					.font(ToolboxTheme.small)
					.foregroundStyle(ToolboxTheme.dim)
					.multilineTextAlignment(.center)
			}

			HStack(spacing: ToolboxTheme.s2) {
				ToolboxButton(
					title: "Reveal in Finder",
					systemImage: "folder",
					role: .secondary,
					fullWidth: true
				) {
					state.revealExportedInFinder(url: firstFileURL ?? destinationURL)
				}

				ToolboxButton(
					title: "Done",
					role: .primary,
					fullWidth: true
				) {
					dismiss()
				}
			}
		}
		.frame(maxWidth: .infinity)
		.padding(.vertical, ToolboxTheme.s4)
	}

	private func failedView(message: String) -> some View {
		VStack(alignment: .center, spacing: ToolboxTheme.s4) {
			Text("Export failed")
				.font(ToolboxTheme.title)
				.foregroundStyle(ToolboxTheme.text)
			Text(message)
				.font(ToolboxTheme.small)
				.foregroundStyle(ToolboxTheme.dim)
				.multilineTextAlignment(.center)
			ToolboxButton(title: "Back", role: .secondary, fullWidth: true) {
				state.exportPhase = .configuring
			}
		}
		.frame(maxWidth: .infinity)
		.padding(.vertical, ToolboxTheme.s4)
	}

	// MARK: - Helpers

	private var outputDimensionsLabel: String {
		guard let item = state.session.selectedItem else {
			return state.exportSettings.maxLongEdge.map { "\($0) px" } ?? "Full resolution"
		}
		let cropped = item.croppedDimensions(for: state.session.edit(for: item.id).crop)
		guard cropped.width > 0, cropped.height > 0 else {
			return state.exportSettings.maxLongEdge.map { "\($0) px" } ?? "Full"
		}
		if let maxEdge = state.exportSettings.maxLongEdge {
			let longEdge = max(cropped.width, cropped.height)
			if longEdge > maxEdge {
				let scale = Double(maxEdge) / Double(longEdge)
				let w = max(1, Int((Double(cropped.width) * scale).rounded()))
				let h = max(1, Int((Double(cropped.height) * scale).rounded()))
				return "\(w) × \(h)"
			}
		}
		return "\(cropped.width) × \(cropped.height)"
	}

	private func formattedEstimate(for format: ExportFormat, count: Int) -> String {
		guard count > 0, let perPhoto = state.formatEstimates[format] else { return "—" }
		let total = Int64(perPhoto) * Int64(count)
		let prefix = count > 1 ? "≈ " : ""
		return prefix + ByteCountFormatter.string(fromByteCount: total, countStyle: .file)
	}

	private func saveButtonTitle(count: Int) -> String {
		let fmt = state.exportSettings.format.displayName
		if count == 0 { return "No photos to save" }
		if count == 1 {
			if let est = state.formatEstimates[state.exportSettings.format] {
				let s = ByteCountFormatter.string(fromByteCount: Int64(est), countStyle: .file)
				return "Save \(fmt) · ≈ \(s)"
			}
			return "Save \(fmt)"
		}
		return "Save \(count) \(fmt)s"
	}
}
