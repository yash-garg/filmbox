import FilmboxCore
import SwiftUI

struct CropInspector: View {
    @Bindable var state: AppState

    private let ratioColumns = [
        GridItem(.flexible(), spacing: ToolboxTheme.s1),
        GridItem(.flexible(), spacing: ToolboxTheme.s1),
        GridItem(.flexible(), spacing: ToolboxTheme.s1),
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: ToolboxTheme.s5) {
            VStack(alignment: .leading, spacing: ToolboxTheme.s2) {
                SectionLabel("Aspect ratio")

                LazyVGrid(columns: ratioColumns, spacing: ToolboxTheme.s1) {
                    ForEach(AspectRatioPreset.allCases) { preset in
                        let isSelected = state.session.currentEdit.crop.aspect == preset
                        Button {
                            applyAspectPreset(preset)
                        } label: {
                            Text(preset.displayName)
                                .font(ToolboxTheme.small.weight(.semibold))
                                .foregroundStyle(isSelected ? ToolboxTheme.ink : ToolboxTheme.dim)
                                .frame(maxWidth: .infinity)
                                .frame(height: 32)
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
            }

            VStack(alignment: .leading, spacing: ToolboxTheme.s2) {
                SectionLabel("Straighten")
                ToolboxSlider(
                    title: "Angle",
                    value: Binding(
                        get: { state.session.currentEdit.crop.straightenDegrees },
                        set: { deg in
                            state.updateCurrentEdit(recordUndo: false) { $0.crop.straightenDegrees = deg }
                        }
                    ),
                    range: -45 ... 45,
                    defaultValue: 0,
                    formatValue: { String(format: "%+.1f°", $0) },
                    onDragStart: { state.beginInteractiveEdit() },
                    onDragEnd: { state.endInteractiveEdit() }
                )
            }

            VStack(alignment: .leading, spacing: ToolboxTheme.s2) {
                SectionLabel("Transform")
                HStack(spacing: ToolboxTheme.s2) {
                    ToolboxButton(
                        title: "Rotate",
                        systemImage: "rotate.left",
                        role: .secondary,
                        compact: true,
                        fullWidth: true
                    ) {
                        state.rotateCCW()
                    }

                    ToolboxButton(
                        title: "Flip",
                        systemImage: "arrow.left.and.right.righttriangle.left.righttriangle.right",
                        role: .secondary,
                        compact: true,
                        fullWidth: true,
                        isActive: state.session.currentEdit.crop.flippedHorizontal
                    ) {
                        state.flipHorizontal()
                    }
                }
            }

            ToolboxButton(
                title: "Reset crop",
                systemImage: "arrow.counterclockwise",
                role: .secondary,
                compact: true,
                fullWidth: true
            ) {
                state.resetCrop()
            }
            .disabled(state.session.currentEdit.crop.isIdentity)
            .opacity(state.session.currentEdit.crop.isIdentity ? 0.45 : 1.0)
        }
    }

    private func applyAspectPreset(_ preset: AspectRatioPreset) {
        state.updateCurrentEdit(recordUndo: true) { edit in
            edit.crop.aspect = preset
            guard preset != .free else { return }

            let baseAspect: Double
            if let rendered = state.currentRenderedImage, rendered.extent.height > 0 {
                baseAspect = Double(rendered.extent.width / rendered.extent.height)
            } else {
                baseAspect = 1.5
            }

            let targetRatio: Double
            if preset == .source {
                targetRatio = baseAspect
            } else {
                targetRatio = preset.fixedRatio ?? baseAspect
            }

            let normAspect = targetRatio / max(baseAspect, 0.01)
            let w: Double
            let h: Double
            if normAspect >= 1.0 {
                w = 1.0
                h = min(1.0, 1.0 / normAspect)
            } else {
                h = 1.0
                w = min(1.0, normAspect)
            }
            edit.crop.rect = NormalizedRect(
                x: (1.0 - w) / 2.0,
                y: (1.0 - h) / 2.0,
                width: w,
                height: h
            ).clamped()
        }
    }
}
