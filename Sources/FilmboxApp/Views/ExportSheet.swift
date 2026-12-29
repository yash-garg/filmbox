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
        VStack(alignment: .leading, spacing: ToolboxTheme.s5) {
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
        .frame(width: 460)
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

        return VStack(alignment: .leading, spacing: ToolboxTheme.s5) {
            HStack {
                Text("Save as")
                    .font(ToolboxTheme.title)
                    .foregroundStyle(ToolboxTheme.text)
                Spacer()
                Button {
                    dismiss()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(ToolboxTheme.dim)
                        .frame(width: 28, height: 28)
                        .background(Circle().fill(ToolboxTheme.raised))
                }
                .buttonStyle(.plain)
            }

            // Scope
            VStack(alignment: .leading, spacing: ToolboxTheme.s2) {
                SectionLabel("Photos")
                ToolboxSegmented(
                    options: ExportScope.allCases,
                    selection: $state.exportSettings.scope,
                    label: { scope in
                        switch scope {
                        case .current: return "This photo"
                        case .kept: return "Kept (\(state.session.keptCount))"
                        case .allEdited: return "Edited (\(state.session.editedCount))"
                        }
                    },
                    compact: true
                )
            }

            // Format stacked cards (matching android-toolbox Export sheet)
            VStack(spacing: ToolboxTheme.s1) {
                ForEach(ExportFormat.allCases) { format in
                    let isSelected = state.exportSettings.format == format
                    Button {
                        state.exportSettings.format = format
                    } label: {
                        HStack {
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
                                .font(ToolboxTheme.body.monospacedDigit())
                                .foregroundStyle(isSelected ? ToolboxTheme.ink : ToolboxTheme.text)
                        }
                        .padding(.horizontal, ToolboxTheme.s4)
                        .padding(.vertical, ToolboxTheme.s3)
                        .background(
                            RoundedRectangle(cornerRadius: ToolboxTheme.rM, style: .continuous)
                                .fill(isSelected ? ToolboxTheme.paper : ToolboxTheme.bg)
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(ToolboxTheme.s1)
            .background(
                RoundedRectangle(cornerRadius: ToolboxTheme.rM + 4, style: .continuous)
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
                        compact: true
                    )
                }
            }

            // Long-edge size steps
            VStack(alignment: .leading, spacing: ToolboxTheme.s2) {
                HStack {
                    SectionLabel("Size")
                    Spacer()
                    Text(sizeStepLabel)
                        .font(ToolboxTheme.small.weight(.semibold).monospacedDigit())
                        .foregroundStyle(ToolboxTheme.text)
                }
                ToolboxSegmented(
                    options: Array(0 ..< ExportSettings.sizeSteps.count),
                    selection: Binding(
                        get: {
                            ExportSettings.sizeSteps.firstIndex(of: state.exportSettings.maxLongEdge) ?? (ExportSettings.sizeSteps.count - 1)
                        },
                        set: { idx in
                            state.exportSettings.maxLongEdge = ExportSettings.sizeSteps[idx]
                        }
                    ),
                    label: { idx in
                        if let px = ExportSettings.sizeSteps[idx] {
                            return "\(px)"
                        }
                        return "Full"
                    },
                    compact: true
                )
            }

            // Metadata toggle + Destination
            VStack(spacing: ToolboxTheme.s3) {
                Toggle(isOn: $state.exportSettings.removeLocation) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Remove location")
                            .font(ToolboxTheme.body)
                            .foregroundStyle(ToolboxTheme.text)
                        Text("Strips GPS coordinates while keeping camera & date EXIF")
                            .font(ToolboxTheme.small)
                            .foregroundStyle(ToolboxTheme.dim)
                    }
                }
                .toggleStyle(.switch)

                HStack {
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
            }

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
        return VStack(spacing: ToolboxTheme.s5) {
            Text("\(pct)%")
                .font(ToolboxTheme.display)
                .foregroundStyle(ToolboxTheme.text)

            ProgressView(value: Double(completed), total: Double(max(1, total)))
                .tint(ToolboxTheme.accent)

            Text("Exporting \(currentName) (\(completed + 1) of \(total))")
                .font(ToolboxTheme.small.monospacedDigit())
                .foregroundStyle(ToolboxTheme.dim)

            ToolboxButton(title: "Cancel", role: .secondary, fullWidth: true) {
                state.cancelExport()
            }
        }
        .padding(.vertical, ToolboxTheme.s4)
    }

    private func finishedView(count: Int, totalBytes: Int64, destinationURL: URL, firstFileURL: URL?) -> some View {
        let sizeText = ByteCountFormatter.string(fromByteCount: totalBytes, countStyle: .file)
        return VStack(spacing: ToolboxTheme.s5) {
            VStack(spacing: ToolboxTheme.s2) {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 36))
                    .foregroundStyle(ToolboxTheme.paper)
                Text(sizeText)
                    .font(ToolboxTheme.display)
                    .foregroundStyle(ToolboxTheme.text)
                Text("\(count) \(count == 1 ? "photo" : "photos") saved to \(destinationURL.lastPathComponent)")
                    .font(ToolboxTheme.small)
                    .foregroundStyle(ToolboxTheme.dim)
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
        .padding(.vertical, ToolboxTheme.s4)
    }

    private func failedView(message: String) -> some View {
        VStack(spacing: ToolboxTheme.s4) {
            Text("Export failed")
                .font(ToolboxTheme.title)
                .foregroundStyle(ToolboxTheme.text)
            Text(message)
                .font(ToolboxTheme.small)
                .foregroundStyle(ToolboxTheme.dim)
            ToolboxButton(title: "Back", role: .secondary, fullWidth: true) {
                state.exportPhase = .configuring
            }
        }
        .padding(.vertical, ToolboxTheme.s4)
    }

    // MARK: - Helpers

    private var sizeStepLabel: String {
        if let px = state.exportSettings.maxLongEdge {
            return "\(px) px long edge"
        }
        return "Full resolution"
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
