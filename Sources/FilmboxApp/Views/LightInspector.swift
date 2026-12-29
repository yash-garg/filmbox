import FilmboxCore
import SwiftUI

struct LightInspector: View {
    @Bindable var state: AppState

    var body: some View {
        VStack(alignment: .leading, spacing: ToolboxTheme.s5) {
            VStack(alignment: .leading, spacing: ToolboxTheme.s3) {
                SectionLabel("Tone")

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
            }

            VStack(alignment: .leading, spacing: ToolboxTheme.s3) {
                SectionLabel("Color")

                ToolboxSlider(
                    title: "Warmth",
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

                ToolboxSlider(
                    title: "Vibrance",
                    value: lightBinding(\.vibrance),
                    range: -100 ... 100,
                    defaultValue: 0,
                    formatValue: { signedInt($0) },
                    onDragStart: { state.beginInteractiveEdit() },
                    onDragEnd: { state.endInteractiveEdit() }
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
            .disabled(state.session.currentEdit.light.isIdentity)
            .opacity(state.session.currentEdit.light.isIdentity ? 0.45 : 1.0)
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
