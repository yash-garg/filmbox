import SwiftUI

struct TopBarView: View {
	@Bindable var state: AppState
	let isFullScreen: Bool

	private var hasPhotos: Bool {
		state.folderURL != nil && !state.session.items.isEmpty
	}

	var body: some View {
		ZStack {
			// Minimal centered title: active photo name only
			if hasPhotos {
				Text(state.session.selectedItem?.stem ?? (state.folderURL?.lastPathComponent ?? "Filmbox"))
					.font(ToolboxTheme.body)
					.foregroundStyle(ToolboxTheme.text)
					.lineLimit(1)
					.allowsHitTesting(false)
			} else {
				Text("Filmbox")
					.font(ToolboxTheme.body)
					.foregroundStyle(ToolboxTheme.dim)
					.allowsHitTesting(false)
			}

			HStack(spacing: ToolboxTheme.s2) {
				// Space for macOS traffic lights when windowed; collapses to 16 px gutter in fullscreen
				Color.clear.frame(width: isFullScreen ? ToolboxTheme.s4 : 78, height: 1)
					.animation(.easeInOut(duration: 0.2), value: isFullScreen)

				ToolboxButton(
					title: hasPhotos ? "" : "Open",
					systemImage: "folder",
					role: .secondary,
					compact: true
				) {
					state.presentOpenFolderPanel()
				}
				.help("Open photo or folder (⌘O)")

				if hasPhotos {
					ToolboxButton(
						title: "",
						systemImage: "sidebar.left",
						role: .secondary,
						compact: true,
						isActive: state.showFilmstrip
					) {
						withAnimation(.easeOut(duration: 0.16)) {
							state.showFilmstrip.toggle()
						}
					}
					.help("Toggle photo sidebar (⌘\\)")
				}

				Spacer()

				if hasPhotos {
					HStack(spacing: ToolboxTheme.s2) {
						ToolboxButton(
							title: "",
							systemImage: "clock.arrow.circlepath",
							role: .secondary,
							compact: true,
							isActive: state.showHistoryPopover
						) {
							state.showHistoryPopover.toggle()
						}
						.help("Edit history & versions (⌘Y)")
						.popover(isPresented: $state.showHistoryPopover, arrowEdge: .bottom) {
							HistoryPopoverView(state: state)
						}

						ToolboxButton(
							title: "Original",
							systemImage: state.showOriginal ? "eye.slash.fill" : "eye",
							role: .secondary,
							compact: true,
							isActive: state.showOriginal
						) {
							state.toggleShowOriginal()
						}
						.help("Compare original (hold Space)")

						ToolboxButton(
							title: state.session.currentEdit.kept ? "Kept" : "Keep",
							systemImage: state.session.currentEdit.kept ? "checkmark.circle.fill" : "checkmark.circle",
							role: .secondary,
							compact: true,
							isActive: state.session.currentEdit.kept
						) {
							state.toggleKeep()
						}
						.help("Mark photo as Kept (K)")

						ToolboxButton(
							title: state.session.selectedCount > 1 ? "Export (\(state.session.selectedCount))" : "Export",
							systemImage: "square.and.arrow.up",
							role: .primary,
							compact: true
						) {
							state.openExportSheet()
						}
						.help("Export photos (⌘E)")
					}
				}
			}
			.padding(.trailing, ToolboxTheme.s4)
		}
		.frame(height: 52)
		.background(
			ZStack {
				ToolboxTheme.bg
				WindowDragArea()
			}
		)
		.overlay(alignment: .bottom) {
			Rectangle().fill(ToolboxTheme.line).frame(height: 1)
		}
	}
}
