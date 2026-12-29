import FilmboxCore
import SwiftUI

struct CleanInspector: View {
    @Bindable var state: AppState

    var body: some View {
        let spotCount = state.session.currentEdit.spots.count
        let otherCount = max(0, state.session.items.count - 1)

        VStack(alignment: .leading, spacing: ToolboxTheme.s5) {
            VStack(alignment: .leading, spacing: ToolboxTheme.s2) {
                SectionLabel("Dust & spot heal")
                Text("Click any lens dust dot on the photo to heal it. Click an existing ring to remove it.")
                    .font(ToolboxTheme.small)
                    .foregroundStyle(ToolboxTheme.dim)
                    .fixedSize(horizontal: false, vertical: true)
            }

            VStack(alignment: .leading, spacing: ToolboxTheme.s2) {
                SectionLabel("Brush")
                ToolboxSlider(
                    title: "Spot size",
                    value: Binding(
                        get: { state.spotBrushRadius * 100.0 },
                        set: { pct in state.spotBrushRadius = min(max(pct / 100.0, 0.006), 0.08) }
                    ),
                    range: 0.6 ... 8.0,
                    defaultValue: 2.2,
                    formatValue: { String(format: "%.1f%%", $0) }
                )
            }

            VStack(alignment: .leading, spacing: ToolboxTheme.s2) {
                SectionLabel("Spots on this photo")
                Text(spotCount == 0 ? "None" : "\(spotCount) \(spotCount == 1 ? "spot" : "spots")")
                    .font(ToolboxTheme.body.monospacedDigit())
                    .foregroundStyle(spotCount == 0 ? ToolboxTheme.faint : ToolboxTheme.text)
            }

            if otherCount > 0 {
                VStack(alignment: .leading, spacing: ToolboxTheme.s2) {
                    SectionLabel("Batch lens dust")
                    ToolboxButton(
                        title: "Apply spots to all (\(otherCount))",
                        systemImage: "sparkles.rectangle.stack",
                        role: .secondary,
                        compact: true,
                        fullWidth: true
                    ) {
                        state.applySpotsToAllPhotos()
                    }
                    .disabled(spotCount == 0)
                    .opacity(spotCount == 0 ? 0.45 : 1.0)
                    .help("Copies these sensor dust positions to every other photo in the folder")
                }
            }

            ToolboxButton(
                title: "Clear spots",
                systemImage: "arrow.counterclockwise",
                role: .secondary,
                compact: true,
                fullWidth: true
            ) {
                state.clearSpots()
            }
            .disabled(spotCount == 0)
            .opacity(spotCount == 0 ? 0.45 : 1.0)
        }
    }
}
