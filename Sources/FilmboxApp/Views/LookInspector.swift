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
                SectionLabel("Film grain")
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
            }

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

            ToolboxButton(
                title: "Import .cube…",
                systemImage: "square.and.arrow.down",
                role: .secondary,
                compact: true,
                fullWidth: true
            ) {
                state.presentImportCubePanel()
            }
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
