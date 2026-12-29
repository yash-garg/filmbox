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
                if metadata.camera != nil || metadata.lens != nil || metadata.exposureBias != nil || metadata.capturedAt != nil {
                    VStack(alignment: .leading, spacing: ToolboxTheme.s2) {
                        SectionLabel("Camera")
                        factTable {
                            if let camera = metadata.camera {
                                factRow("Body", camera)
                            }
                            if let lens = metadata.lens {
                                factRow("Lens", lens)
                            }
                            if let bias = metadata.exposureBias {
                                factRow("Bias", bias)
                            }
                            if let date = metadata.capturedAt {
                                factRow("Taken", date)
                            }
                        }
                    }
                }

                // File & size details
                VStack(alignment: .leading, spacing: ToolboxTheme.s2) {
                    SectionLabel("File")
                    factTable {
                        factRow("Name", metadata.fileName)
                        factRow("Format", metadata.fileFormat)
                        factRow("Size", metadata.formattedFileSize)
                        factRow("Dimensions", metadata.megapixels.map { "\(metadata.dimensions) · \($0)" } ?? metadata.dimensions)
                        if let profile = metadata.colorProfile {
                            factRow("Profile", profile)
                        }
                        if let pairedName = metadata.pairedJPEGName {
                            let pairedText = metadata.formattedPairedJPEGSize.map { "\(pairedName) · \($0)" } ?? pairedName
                            factRow("Paired JPEG", pairedText)
                        }
                    }
                }

                // Location (if GPS present)
                if let coords = metadata.formattedCoordinates,
                   let lat = metadata.latitude,
                   let lon = metadata.longitude
                {
                    VStack(alignment: .leading, spacing: ToolboxTheme.s2) {
                        SectionLabel("Location")
                        factTable {
                            factRow("GPS", coords)
                        }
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
            .font(ToolboxTheme.small.weight(.semibold).monospacedDigit())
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

    private func factTable<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        VStack(spacing: 0) {
            content()
        }
        .padding(.horizontal, ToolboxTheme.s3)
        .background(
            RoundedRectangle(cornerRadius: ToolboxTheme.rM, style: .continuous)
                .fill(ToolboxTheme.surface)
        )
    }

    private func factRow(_ label: String, _ value: String) -> some View {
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
                .textSelection(.enabled)
        }
        .padding(.vertical, 9)
        .overlay(alignment: .bottom) {
            Rectangle().fill(ToolboxTheme.line.opacity(0.6)).frame(height: 1)
        }
    }
}
