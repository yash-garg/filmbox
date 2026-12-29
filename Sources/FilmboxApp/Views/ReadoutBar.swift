import FilmboxCore
import SwiftUI

struct ReadoutBar: View {
    let state: AppState

    var body: some View {
        HStack(spacing: ToolboxTheme.s2) {
            if let item = state.session.selectedItem {
                let edit = state.session.edit(for: item.id)
                let dims = item.croppedDimensions(for: edit.crop)
                let dimText = dims.width > 0 ? "\(dims.width) × \(dims.height)" : item.dimensionsLabel

                HStack(spacing: 6) {
                    Text(dimText)
                        .foregroundStyle(ToolboxTheme.dim)
                    Text("·")
                        .foregroundStyle(ToolboxTheme.faint)
                    Text(item.badgeLabel)
                        .foregroundStyle(ToolboxTheme.dim)
                    Text("·")
                        .foregroundStyle(ToolboxTheme.faint)
                    Text(edit.look.displayName)
                        .foregroundStyle(ToolboxTheme.text)
                }
                .font(ToolboxTheme.small.monospacedDigit())

                Spacer()

                Button {
                    state.openExportSheet()
                } label: {
                    HStack(spacing: 4) {
                        Text(estimateLabel)
                            .font(ToolboxTheme.small.weight(.semibold).monospacedDigit())
                            .foregroundStyle(ToolboxTheme.text)
                        Image(systemName: "chevron.right")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(ToolboxTheme.dim)
                    }
                    .padding(.horizontal, ToolboxTheme.s2)
                    .frame(height: 28)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("Open Export sheet")
            }
        }
        .padding(.horizontal, ToolboxTheme.s4)
        .frame(height: 40)
        .background(ToolboxTheme.bg)
        .overlay(alignment: .top) {
            Rectangle().fill(ToolboxTheme.line).frame(height: 1)
        }
        .overlay(alignment: .bottom) {
            Rectangle().fill(ToolboxTheme.line).frame(height: 1)
        }
    }

    private var estimateLabel: String {
        let fmt = state.exportSettings.format.displayName
        if let bytes = state.currentEstimatedBytes {
            return "\(fmt) ≈ \(ByteCountFormatter.string(fromByteCount: Int64(bytes), countStyle: .file))"
        }
        return "\(fmt) · Export"
    }
}
