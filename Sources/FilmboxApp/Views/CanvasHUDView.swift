import SwiftUI

struct CanvasHUDView: View {
	let state: AppState

	var body: some View {
		let canPrev = (state.session.selectedIndexInVisible ?? 0) > 0
		let canNext: Bool = {
			guard let idx = state.session.selectedIndexInVisible else { return false }
			return idx + 1 < state.session.visibleItems.count
		}()

		HStack(spacing: ToolboxTheme.s1) {
			hudIconButton("chevron.left", help: "Previous photo (↑)", disabled: !canPrev) {
				state.selectPrevious()
			}
			hudIconButton("chevron.right", help: "Next photo (↓)", disabled: !canNext) {
				state.selectNext()
			}

			hudDivider

			hudIconButton("minus.magnifyingglass", help: "Zoom out (⌘-)", disabled: !state.isZoomed) {
				state.zoomOut()
			}

			Button {
				state.toggleZoom()
			} label: {
				Text(state.isZoomed ? "\(Int((state.zoomScale * 100).rounded()))%" : "Fit")
					.font(ToolboxTheme.monoSmall.weight(.semibold))
					.foregroundStyle(state.isZoomed ? ToolboxTheme.ink : ToolboxTheme.text)
					.frame(minWidth: 46, minHeight: 26)
					.padding(.horizontal, 6)
					.background(
						RoundedRectangle(cornerRadius: ToolboxTheme.rS, style: .continuous)
							.fill(state.isZoomed ? ToolboxTheme.paper : .clear)
					)
			}
			.buttonStyle(.plain)
			.help("Toggle Fit / Zoom (⌘0 or double-click)")

			hudIconButton("plus.magnifyingglass", help: "Zoom in (⌘+)", disabled: state.zoomScale >= 4.99) {
				state.zoomIn()
			}

			hudDivider

			hudIconButton("grid", help: "Composition grid (G)", isActive: state.showGrid) {
				state.showGrid.toggle()
			}

			hudIconButton("rotate.left", help: "Rotate 90°") {
				state.rotateCCW()
			}

			hudDivider

			hudIconButton("doc.on.doc", help: "Copy edited photo (⌘C)") {
				state.copyEditedPhotoToClipboard()
			}

			hudIconButton(
				"arrow.counterclockwise",
				help: "Reset all edits (⇧⌘R)",
				disabled: !state.session.currentEdit.hasEdits
			) {
				state.resetAllEdits()
			}
		}
		.padding(.horizontal, 6)
		.frame(height: 36)
		.background(
			RoundedRectangle(cornerRadius: ToolboxTheme.rM, style: .continuous)
				.fill(ToolboxTheme.bg.opacity(0.84))
		)
	}

	private func hudIconButton(
		_ systemImage: String,
		help: String,
		isActive: Bool = false,
		disabled: Bool = false,
		action: @escaping () -> Void
	) -> some View {
		Button(action: action) {
			Image(systemName: systemImage)
				.font(.system(size: 13, weight: .medium))
				.foregroundStyle(isActive ? ToolboxTheme.ink : (disabled ? ToolboxTheme.faint : ToolboxTheme.text))
				.frame(width: 28, height: 26)
				.background(
					RoundedRectangle(cornerRadius: ToolboxTheme.rS, style: .continuous)
						.fill(isActive ? ToolboxTheme.paper : .clear)
				)
				.contentShape(RoundedRectangle(cornerRadius: ToolboxTheme.rS, style: .continuous))
		}
		.buttonStyle(.plain)
		.disabled(disabled)
		.help(help)
	}

	private var hudDivider: some View {
		Rectangle()
			.fill(ToolboxTheme.line)
			.frame(width: 1, height: 16)
			.padding(.horizontal, 2)
	}
}
