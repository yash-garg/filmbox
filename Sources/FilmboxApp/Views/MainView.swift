import AppKit
import FilmboxCore
import PhotosUI
import SwiftUI

struct MainView: View {
	@Bindable var state: AppState
	@AppStorage("Filmbox.inspectorWidth") private var inspectorWidth: Double = 348
	@State private var dragStartInspectorWidth: Double?
	@State private var isHoveringDivider = false
	@State private var isDropTargeted = false
	@State private var isFullScreen = false
	@State private var photosSelection: [PhotosPickerItem] = []
	@State private var spaceMonitor: Any?

	var body: some View {
		VStack(spacing: 0) {
			TopBarView(state: state, isFullScreen: isFullScreen)

			updateHeaderBar

			Group {
				if state.folderURL == nil || state.session.items.isEmpty {
					EmptyStateView(state: state)
				} else {
					editorWorkspace
				}
			}
			.frame(maxWidth: .infinity, maxHeight: .infinity)
		}
		.overlay(alignment: .top) {
			if let errorBanner = state.errorBanner {
				toastBanner(errorBanner)
					.padding(.top, 60)
			}
		}
		.background(ToolboxTheme.bg)
		.background(WindowChromeAccessor(titlebarHeight: 52, isFullScreen: $isFullScreen))
		.preferredColorScheme(.dark)
		.ignoresSafeArea(.container, edges: .top)
		.sheet(isPresented: $state.showExportSheet) {
			ExportSheet(state: state)
		}
		.photosPicker(
			isPresented: $state.showPhotosPicker,
			selection: $photosSelection,
			maxSelectionCount: 50,
			matching: .images
		)
		.onChange(of: photosSelection) { _, newItems in
			guard !newItems.isEmpty else { return }
			state.importFromPhotosLibrary(newItems)
			photosSelection = []
		}
		.alert(
			"Reset all \(state.session.editedCount) edited photos?",
			isPresented: $state.showResetAllConfirmation
		) {
			Button("Cancel", role: .cancel) {}
			Button("Reset All", role: .destructive) {
				state.resetAllPhotosInFolder()
			}
		} message: {
			Text("Clears Look, Light, Crop, and Clean edits across this folder. Your Kept flags stay intact, and each photo can still be undone with ⌘Z.")
		}
		.onDrop(of: [.fileURL], isTargeted: $isDropTargeted) { providers in
			DropURLCollector.collect(providers: providers) { urls in
				state.handleDroppedURLs(urls)
			}
		}
		.onAppear {
			installSpaceHoldMonitor()
			state.updater.checkIfDueOnLaunch()
		}
		.onDisappear {
			if let monitor = spaceMonitor {
				NSEvent.removeMonitor(monitor)
				spaceMonitor = nil
			}
		}
	}

	private var editorWorkspace: some View {
		HStack(spacing: 0) {
			if state.showFilmstrip {
				FilmstripView(state: state)

				Rectangle()
					.fill(ToolboxTheme.line)
					.frame(width: 1)
			}

			VStack(spacing: 0) {
				CanvasStageView(state: state)
				ReadoutBar(state: state)
			}
			.frame(maxWidth: .infinity, maxHeight: .infinity)

			inspectorResizeDivider

			inspectorSidebar
				.frame(width: CGFloat(max(310, inspectorWidth)))
				.frame(maxHeight: .infinity)
				.background(ToolboxTheme.bg)
		}
	}

	private var inspectorResizeDivider: some View {
		ZStack {
			Rectangle()
				.fill(isHoveringDivider ? ToolboxTheme.dim : ToolboxTheme.line)
				.frame(width: isHoveringDivider ? 2 : 1)
		}
		.frame(width: 8)
		.frame(maxHeight: .infinity)
		.contentShape(Rectangle())
		.onHover { hovering in
			isHoveringDivider = hovering
			if hovering {
				NSCursor.resizeLeftRight.push()
			} else {
				NSCursor.pop()
			}
		}
		.gesture(
			DragGesture(minimumDistance: 0, coordinateSpace: .global)
				.onChanged { value in
					if dragStartInspectorWidth == nil {
						dragStartInspectorWidth = inspectorWidth
					}
					let base = dragStartInspectorWidth ?? inspectorWidth
					inspectorWidth = min(max(base - Double(value.translation.width), 310), 500)
				}
				.onEnded { _ in
					dragStartInspectorWidth = nil
				}
		)
		.onTapGesture(count: 2) {
			inspectorWidth = 348
		}
		.help("Drag to resize sidebar (double-click to reset)")
	}

	private var inspectorSidebar: some View {
		VStack(spacing: 0) {
			ToolboxSegmented(
				options: InspectorTab.allCases,
				selection: Binding(
					get: { state.activeTab },
					set: { next in
						state.activeTab = next
						state.isPickingWhiteBalance = false
						if next == .crop || next == .clean {
							state.resetZoom()
						}
						state.rerenderCurrentFromBase()
					}
				),
				label: { $0.rawValue },
				compact: true
			)
			.padding(ToolboxTheme.s4)

			Rectangle()
				.fill(ToolboxTheme.line)
				.frame(height: 1)

			ScrollView {
				Group {
					switch state.activeTab {
					case .look: LookInspector(state: state)
					case .light: LightInspector(state: state)
					case .crop: CropInspector(state: state)
					case .clean: CleanInspector(state: state)
					case .info: InfoInspector(state: state)
					}
				}
				.padding(ToolboxTheme.s4)
			}
		}
	}

	@ViewBuilder
	private var updateHeaderBar: some View {
		switch state.updater.state {
		case .idle, .checking:
			EmptyView()
		case let .available(release):
			HStack(spacing: ToolboxTheme.s3) {
				Circle()
					.fill(ToolboxTheme.paper)
					.frame(width: 6, height: 6)

				Text("New nightly build available")
					.font(ToolboxTheme.small.weight(.semibold))
					.foregroundStyle(ToolboxTheme.text)

				if let sha = release.shortSHA {
					Text(sha)
						.font(ToolboxTheme.monoSmall)
						.foregroundStyle(ToolboxTheme.dim)
						.padding(.horizontal, 6)
						.padding(.vertical, 2)
						.background(
							RoundedRectangle(cornerRadius: ToolboxTheme.rS, style: .continuous)
								.fill(ToolboxTheme.raised)
						)
				}

				Spacer()

				ToolboxButton(
					title: "Later",
					role: .ghost,
					compact: true
				) {
					state.updater.dismissUpdate()
				}

				ToolboxButton(
					title: "Update & Relaunch",
					systemImage: "arrow.down.circle",
					role: .secondary,
					compact: true,
					isActive: true
				) {
					state.installAvailableUpdate()
				}
			}
			.padding(.horizontal, ToolboxTheme.s4)
			.frame(height: 40)
			.background(ToolboxTheme.surface)
			.overlay(alignment: .bottom) {
				Rectangle().fill(ToolboxTheme.line).frame(height: 1)
			}
		case let .downloading(_, progress):
			HStack(spacing: ToolboxTheme.s3) {
				ProgressView()
					.controlSize(.small)
				Text("Downloading update…")
					.font(ToolboxTheme.small.weight(.semibold))
					.foregroundStyle(ToolboxTheme.text)
				Text("\(Int((progress * 100).rounded()))%")
					.font(ToolboxTheme.monoSmall)
					.foregroundStyle(ToolboxTheme.dim)
				Spacer()
				GeometryReader { geo in
					ZStack(alignment: .leading) {
						Capsule().fill(ToolboxTheme.raised)
						Capsule()
							.fill(ToolboxTheme.paper)
							.frame(width: max(4, geo.size.width * progress))
					}
				}
				.frame(width: 140, height: 4)
			}
			.padding(.horizontal, ToolboxTheme.s4)
			.frame(height: 40)
			.background(ToolboxTheme.surface)
			.overlay(alignment: .bottom) {
				Rectangle().fill(ToolboxTheme.line).frame(height: 1)
			}
		case .installing:
			HStack(spacing: ToolboxTheme.s3) {
				ProgressView()
					.controlSize(.small)
				Text("Verifying & installing update… Filmbox will relaunch shortly.")
					.font(ToolboxTheme.small.weight(.semibold))
					.foregroundStyle(ToolboxTheme.text)
				Spacer()
			}
			.padding(.horizontal, ToolboxTheme.s4)
			.frame(height: 40)
			.background(ToolboxTheme.surface)
			.overlay(alignment: .bottom) {
				Rectangle().fill(ToolboxTheme.line).frame(height: 1)
			}
		case let .failed(message):
			HStack(spacing: ToolboxTheme.s3) {
				Text(message)
					.font(ToolboxTheme.small)
					.foregroundStyle(ToolboxTheme.text)
					.lineLimit(1)
				Spacer()
				ToolboxButton(title: "Retry", role: .secondary, compact: true) {
					state.checkForUpdates(userInitiated: true)
				}
				ToolboxButton(title: "Dismiss", role: .ghost, compact: true) {
					state.updater.dismissUpdate()
				}
			}
			.padding(.horizontal, ToolboxTheme.s4)
			.frame(height: 40)
			.background(ToolboxTheme.surface)
			.overlay(alignment: .bottom) {
				Rectangle().fill(ToolboxTheme.line).frame(height: 1)
			}
		}
	}

	private func toastBanner(_ message: String) -> some View {
		HStack(spacing: ToolboxTheme.s2) {
			Text(message)
				.font(ToolboxTheme.small)
				.foregroundStyle(ToolboxTheme.text)
			Button("Dismiss") { state.errorBanner = nil }
				.buttonStyle(.plain)
				.font(ToolboxTheme.small.weight(.semibold))
				.foregroundStyle(ToolboxTheme.accent)
		}
		.padding(.horizontal, ToolboxTheme.s4)
		.padding(.vertical, ToolboxTheme.s2)
		.background(
			RoundedRectangle(cornerRadius: ToolboxTheme.rM, style: .continuous)
				.fill(ToolboxTheme.raised)
		)
	}

	private func installSpaceHoldMonitor() {
		guard spaceMonitor == nil else { return }
		spaceMonitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .keyUp]) { event in
			guard event.keyCode == 49,
			      event.modifierFlags.intersection([.command, .option, .control]).isEmpty,
			      !state.showExportSheet,
			      state.session.selectedItem != nil
			else {
				return event
			}
			if let responder = NSApp.keyWindow?.firstResponder, responder is NSTextView {
				return event
			}
			if event.type == .keyDown {
				if !event.isARepeat {
					state.setShowOriginal(true)
				}
				return nil
			} else if event.type == .keyUp {
				state.setShowOriginal(false)
				return nil
			}
			return event
		}
	}
}
