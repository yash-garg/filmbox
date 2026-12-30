import AppKit
import FilmboxCore
import SwiftUI

struct InfoInspector: View {
	let state: AppState
	@State private var metadata: PhotoMetadata?

	var body: some View {
		VStack(alignment: .leading, spacing: ToolboxTheme.s5) {
			if let metadata {
				// Quick 4-column exposure readout strip
				if metadata.focalLength != nil || metadata.aperture != nil || metadata.shutterSpeed != nil || metadata.iso != nil {
					VStack(alignment: .leading, spacing: ToolboxTheme.s2) {
						SectionLabel("Exposure")
						HStack(spacing: 0) {
							exposureCell(metadata.focalLength ?? "—")
							cellDivider
							exposureCell(metadata.aperture ?? "—")
							cellDivider
							exposureCell(metadata.shutterSpeed ?? "—")
							cellDivider
							exposureCell(metadata.iso ?? "—")
						}
						.frame(height: 40)
						.background(
							RoundedRectangle(cornerRadius: ToolboxTheme.rM, style: .continuous)
								.fill(ToolboxTheme.surface)
						)
					}
				}

				// Camera & lens
				let cameraRows: [(String, String)] = [
					metadata.camera.map { ("Body", $0) },
					metadata.lens.map { ("Lens", $0) },
					metadata.exposureBias.map { ("Bias", $0) },
					metadata.capturedAt.map { ("Taken", $0) },
				].compactMap(\.self)

				if !cameraRows.isEmpty {
					VStack(alignment: .leading, spacing: ToolboxTheme.s2) {
						SectionLabel("Camera")
						factTable(cameraRows)
					}
				}

				// File & size details
				let decodeLabel: String = {
					if state.session.selectedItem?.isRAW == true {
						return state.currentDecodedAsRAW ? "True RAW (CIRAW 16-bit)" : "Embedded preview (fallback)"
					}
					return "Standard raster"
				}()
				let fileRows: [(String, String)] = [
					("Name", metadata.fileName),
					("Format", metadata.fileFormat),
					("Decode", decodeLabel),
					("Size", metadata.formattedFileSize),
					("Dimensions", metadata.megapixels.map { "\(metadata.dimensions) · \($0)" } ?? metadata.dimensions),
					metadata.colorProfile.map { ("Profile", $0) },
					metadata.pairedJPEGName.map { name in
						let text = metadata.formattedPairedJPEGSize.map { "\(name) · \($0)" } ?? name
						return ("Paired JPEG", text)
					},
				].compactMap(\.self)

				VStack(alignment: .leading, spacing: ToolboxTheme.s2) {
					SectionLabel("File")
					factTable(fileRows)
				}

				// Location (if GPS present)
				if let coords = metadata.formattedCoordinates,
				   let lat = metadata.latitude,
				   let lon = metadata.longitude
				{
					VStack(alignment: .leading, spacing: ToolboxTheme.s2) {
						SectionLabel("Location")
						factTable([("GPS", coords)])
						ToolboxButton(
							title: "Open in Maps",
							systemImage: "map",
							role: .secondary,
							compact: true,
							fullWidth: true
						) {
							if let url = URL(string: "https://maps.apple.com/?ll=\(lat),\(lon)") {
								NSWorkspace.shared.open(url)
							}
						}
					}
				}

				if let sourceURL = state.session.selectedItem?.sourceURL {
					ToolboxButton(
						title: "Reveal original in Finder",
						systemImage: "folder",
						role: .secondary,
						compact: true,
						fullWidth: true
					) {
						state.revealExportedInFinder(url: sourceURL)
					}
				}
			} else {
				Text("No metadata available")
					.font(ToolboxTheme.small)
					.foregroundStyle(ToolboxTheme.dim)
			}
		}
		.task(id: state.session.selectedItem?.sourceURL) {
			guard let item = state.session.selectedItem else {
				metadata = nil
				return
			}
			let loaded = await Task.detached(priority: .userInitiated) {
				PhotoMetadata.read(for: item)
			}.value
			metadata = loaded
		}
	}

	private func exposureCell(_ text: String) -> some View {
		Text(text)
			.font(ToolboxTheme.monoSmall.weight(.semibold))
			.foregroundStyle(ToolboxTheme.text)
			.lineLimit(1)
			.minimumScaleFactor(0.8)
			.frame(maxWidth: .infinity)
	}

	private var cellDivider: some View {
		Rectangle()
			.fill(ToolboxTheme.line)
			.frame(width: 1, height: 20)
	}

	private func factTable(_ rows: [(String, String)]) -> some View {
		VStack(spacing: 0) {
			ForEach(Array(rows.enumerated()), id: \.offset) { idx, row in
				factRow(row.0, row.1, showDivider: idx < rows.count - 1)
			}
		}
		.padding(.horizontal, ToolboxTheme.s3)
		.background(
			RoundedRectangle(cornerRadius: ToolboxTheme.rM, style: .continuous)
				.fill(ToolboxTheme.surface)
		)
	}

	private func factRow(_ label: String, _ value: String, showDivider: Bool) -> some View {
		HStack(alignment: .firstTextBaseline, spacing: ToolboxTheme.s3) {
			Text(label)
				.font(ToolboxTheme.small)
				.foregroundStyle(ToolboxTheme.dim)
				.frame(width: 78, alignment: .leading)
			Text(value)
				.font(ToolboxTheme.small.weight(.semibold).monospacedDigit())
				.foregroundStyle(ToolboxTheme.text)
				.frame(maxWidth: .infinity, alignment: .trailing)
				.multilineTextAlignment(.trailing)
				.fixedSize(horizontal: false, vertical: true)
				.textSelection(.enabled)
		}
		.padding(.vertical, 9)
		.overlay(alignment: .bottom) {
			if showDivider {
				Rectangle().fill(ToolboxTheme.line.opacity(0.6)).frame(height: 1)
			}
		}
	}
}
