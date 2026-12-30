import AppKit
import FilmboxCore
import SwiftUI

struct MainView: View {
	@Bindable var state: AppState
	@AppStorage("Filmbox.inspectorWidth") private var inspectorWidth: Double = 348
	@State private var dragStartInspectorWidth: Double?
	@State private var isHoveringDivider = false
	@State private var isDropTargeted = false
	@State private var isFullScreen = false
	@State private var panOffset: CGSize = .zero
	@State private var dragStartPan: CGSize = .zero
	@State private var pinchBaseZoom: CGFloat?
	@State private var spaceMonitor: Any?

	var body: some View {
		VStack(spacing: 0) {
			topBar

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
				HStack(spacing: ToolboxTheme.s2) {
					Text(errorBanner)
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
			handleDrop(providers: providers)
		}
		.onChange(of: state.session.selectedID) { _, _ in
			panOffset = .zero
			dragStartPan = .zero
			state.resetZoom()
		}
		.onChange(of: state.isZoomed) { _, isZoomed in
			if !isZoomed {
				panOffset = .zero
				dragStartPan = .zero
			}
		}
		.onAppear {
			installSpaceHoldMonitor()
		}
		.onDisappear {
			if let monitor = spaceMonitor {
				NSEvent.removeMonitor(monitor)
				spaceMonitor = nil
			}
		}
	}

	private var windowTitle: String {
		state.folderURL?.lastPathComponent ?? "Filmbox"
	}

	private var windowSubtitle: String {
		guard !state.session.visibleItems.isEmpty else { return "" }
		let idx = (state.session.selectedIndexInVisible ?? 0) + 1
		let name = state.session.selectedItem?.stem ?? ""
		return "\(idx) / \(state.session.visibleItems.count) · \(name)"
	}

	private var editorWorkspace: some View {
		HStack(spacing: 0) {
			// Left vertical photo sidebar
			if state.showFilmstrip {
				FilmstripView(state: state)

				Rectangle()
					.fill(ToolboxTheme.line)
					.frame(width: 1)
			}

			// Center: canvas + readout bar
			VStack(spacing: 0) {
				canvasStage
				ReadoutBar(state: state)
			}
			.frame(maxWidth: .infinity, maxHeight: .infinity)

			// Resizable hairline divider between canvas and inspector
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

			// Right inspector panel (resizable 310...500 px)
			inspectorSidebar
				.frame(width: CGFloat(max(310, inspectorWidth)))
				.frame(maxHeight: .infinity)
				.background(ToolboxTheme.bg)
		}
	}

	private var canvasStage: some View {
		ZStack {
			ToolboxTheme.bg

			MetalCanvasView(
				image: state.currentRenderedImage,
				pipeline: state.pipeline,
				zoomScale: state.zoomScale,
				colorSpace: state.session.currentEdit.colorSpace,
				hdrEnabled: state.session.currentEdit.hdrEnabled,
				panOffset: panOffset
			)
			.padding(ToolboxTheme.s4)
			.gesture(
				DragGesture(minimumDistance: 2)
					.onChanged { value in
						guard state.isZoomed, state.activeTab != .crop, state.activeTab != .clean else { return }
						panOffset = CGSize(
							width: dragStartPan.width + value.translation.width,
							height: dragStartPan.height + value.translation.height
						)
					}
					.onEnded { _ in
						dragStartPan = panOffset
					}
			)
			.simultaneousGesture(
				MagnifyGesture()
					.onChanged { value in
						guard state.activeTab != .crop, state.activeTab != .clean else { return }
						if pinchBaseZoom == nil {
							pinchBaseZoom = state.zoomScale
						}
						let base = pinchBaseZoom ?? 1.0
						let next = max(1.0, min(5.0, base * value.magnification))
						state.zoomScale = next <= 1.03 ? 1.0 : next
					}
					.onEnded { _ in
						pinchBaseZoom = nil
					}
			)
			.onTapGesture(count: 2) {
				if state.activeTab != .crop, state.activeTab != .clean {
					state.toggleZoom()
				}
			}

			// Optional 3x3 rule-of-thirds composition grid
			if state.showGrid, state.activeTab != .crop, !state.isZoomed,
			   let rendered = state.currentRenderedImage, rendered.extent.height > 0
			{
				GeometryReader { geo in
					let stageRect = CGRect(origin: .zero, size: geo.size).insetBy(dx: ToolboxTheme.s4, dy: ToolboxTheme.s4)
					let imgRect = fittedImageRect(in: stageRect, aspect: rendered.extent.width / rendered.extent.height)
					Path { path in
						for i in 1 ... 2 {
							let fx = imgRect.minX + imgRect.width * CGFloat(i) / 3.0
							let fy = imgRect.minY + imgRect.height * CGFloat(i) / 3.0
							path.move(to: CGPoint(x: fx, y: imgRect.minY))
							path.addLine(to: CGPoint(x: fx, y: imgRect.maxY))
							path.move(to: CGPoint(x: imgRect.minX, y: fy))
							path.addLine(to: CGPoint(x: imgRect.maxX, y: fy))
						}
					}
					.stroke(ToolboxTheme.paper.opacity(0.28), lineWidth: 1)
				}
				.allowsHitTesting(false)
			}

			if state.activeTab == .crop, let rendered = state.currentRenderedImage {
				let aspect = rendered.extent.width / max(1, rendered.extent.height)
				CropOverlayView(
					imageAspect: aspect,
					crop: Binding(
						get: { state.session.currentEdit.crop },
						set: { newCrop in
							state.updateCurrentEdit(recordUndo: false) { $0.crop = newCrop }
						}
					),
					onDragStart: { state.beginInteractiveEdit() },
					onDragEnd: { state.endInteractiveEdit() }
				)
				.padding(ToolboxTheme.s4)
			} else if state.activeTab == .clean, let rendered = state.currentRenderedImage {
				let aspect = rendered.extent.width / max(1, rendered.extent.height)
				CleanOverlayView(
					imageAspect: aspect,
					spots: state.session.currentEdit.spots,
					brushRadius: state.spotBrushRadius,
					onAddSpot: { x, y in state.addSpot(x: x, y: y) },
					onRemoveSpot: { id in state.removeSpot(id: id) }
				)
				.padding(ToolboxTheme.s4)
			}

			// Status overlay tags (12 px inset from top-left of the displayed image)
			GeometryReader { geo in
				let stageRect = CGRect(origin: .zero, size: geo.size).insetBy(dx: ToolboxTheme.s4, dy: ToolboxTheme.s4)
				let tagOrigin: CGPoint = {
					if !state.isZoomed,
					   let rendered = state.currentRenderedImage,
					   rendered.extent.height > 0
					{
						let imgRect = fittedImageRect(in: stageRect, aspect: rendered.extent.width / rendered.extent.height)
						return CGPoint(x: imgRect.minX + ToolboxTheme.s3, y: imgRect.minY + ToolboxTheme.s3)
					}
					return CGPoint(x: stageRect.minX + ToolboxTheme.s3, y: stageRect.minY + ToolboxTheme.s3)
				}()

				Group {
					if state.showOriginal {
						OverlayTag(text: "Original", showDot: true)
					} else if state.isLoadingWorkingImage {
						OverlayTag(text: state.session.selectedItem?.isRAW == true ? "Loading RAW" : "Loading")
					} else if state.isZoomed {
						OverlayTag(text: "\(Int((state.zoomScale * 100).rounded()))%")
					}
				}
				.offset(x: tagOrigin.x, y: tagOrigin.y)
			}
			.allowsHitTesting(false)

			// Floating bottom-center canvas controls HUD
			if state.activeTab != .crop, state.activeTab != .clean {
				VStack {
					Spacer()
					canvasControlsHUD
						.padding(.bottom, ToolboxTheme.s5)
				}
			}
		}
		.frame(maxWidth: .infinity, maxHeight: .infinity)
	}

	private var canvasControlsHUD: some View {
		let canPrev = (state.session.selectedIndexInVisible ?? 0) > 0
		let canNext: Bool = {
			guard let idx = state.session.selectedIndexInVisible else { return false }
			return idx + 1 < state.session.visibleItems.count
		}()

		return HStack(spacing: ToolboxTheme.s1) {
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

	private func fittedImageRect(in stageRect: CGRect, aspect: CGFloat) -> CGRect {
		let containerAspect = stageRect.width / max(1, stageRect.height)
		if containerAspect > aspect {
			let h = stageRect.height
			let w = h * aspect
			return CGRect(x: stageRect.minX + (stageRect.width - w) / 2, y: stageRect.minY, width: w, height: h)
		} else {
			let w = stageRect.width
			let h = w / aspect
			return CGRect(x: stageRect.minX, y: stageRect.minY + (stageRect.height - h) / 2, width: w, height: h)
		}
	}

	private var inspectorSidebar: some View {
		VStack(spacing: 0) {
			ToolboxSegmented(
				options: InspectorTab.allCases,
				selection: Binding(
					get: { state.activeTab },
					set: { next in
						state.activeTab = next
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
					case .look:
						LookInspector(state: state)
					case .light:
						LightInspector(state: state)
					case .crop:
						CropInspector(state: state)
					case .clean:
						CleanInspector(state: state)
					case .info:
						InfoInspector(state: state)
					}
				}
				.padding(ToolboxTheme.s4)
			}
		}
	}

	private var topBar: some View {
		let hasPhotos = state.folderURL != nil && !state.session.items.isEmpty

		return ZStack {
			// Minimal centered title: active photo name only
			if hasPhotos {
				Text(state.session.selectedItem?.stem ?? windowTitle)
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

			// Left & right button clusters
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
							title: "Export",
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

	private func installSpaceHoldMonitor() {
		guard spaceMonitor == nil else { return }
		spaceMonitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .keyUp]) { event in
			// Spacebar keyCode is 49; ignore when export sheet is open or modifiers are held
			guard event.keyCode == 49,
			      event.modifierFlags.intersection([.command, .option, .control]).isEmpty,
			      !state.showExportSheet,
			      state.session.selectedItem != nil
			else {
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

	private func handleDrop(providers: [NSItemProvider]) -> Bool {
		DropURLCollector.collect(providers: providers) { urls in
			state.handleDroppedURLs(urls)
		}
	}
}

private struct WindowDragArea: NSViewRepresentable {
	func makeNSView(context _: Context) -> NSView {
		DragView()
	}

	func updateNSView(_: NSView, context _: Context) {}

	private final class DragView: NSView {
		override var mouseDownCanMoveWindow: Bool { true }

		override func mouseDown(with event: NSEvent) {
			window?.performDrag(with: event)
		}
	}
}

private struct WindowChromeAccessor: NSViewRepresentable {
	let titlebarHeight: CGFloat
	@Binding var isFullScreen: Bool

	func makeCoordinator() -> Coordinator {
		Coordinator(titlebarHeight: titlebarHeight, onFullScreenChanged: { full in
			isFullScreen = full
		})
	}

	func makeNSView(context: Context) -> NSView {
		let view = NSView(frame: .zero)
		DispatchQueue.main.async {
			if let window = view.window {
				context.coordinator.attach(to: window)
			}
		}
		return view
	}

	func updateNSView(_ nsView: NSView, context: Context) {
		context.coordinator.onFullScreenChanged = { full in
			isFullScreen = full
		}
		if let window = nsView.window {
			context.coordinator.attach(to: window)
		}
	}

	static func dismantleNSView(_: NSView, coordinator: Coordinator) {
		coordinator.detach()
	}

	@MainActor
	final class Coordinator: NSObject {
		let titlebarHeight: CGFloat
		var onFullScreenChanged: (Bool) -> Void
		private weak var window: NSWindow?
		private var observers: [NSObjectProtocol] = []

		init(titlebarHeight: CGFloat, onFullScreenChanged: @escaping (Bool) -> Void) {
			self.titlebarHeight = titlebarHeight
			self.onFullScreenChanged = onFullScreenChanged
		}

		func detach() {
			for obs in observers {
				NotificationCenter.default.removeObserver(obs)
			}
			observers.removeAll()
		}

		func attach(to window: NSWindow) {
			if self.window === window {
				centerTrafficLights(in: window)
				return
			}
			self.window = window
			window.titlebarAppearsTransparent = true
			window.titleVisibility = .hidden
			window.isMovableByWindowBackground = true
			window.backgroundColor = ToolboxTheme.bgNSColor
			onFullScreenChanged(window.styleMask.contains(.fullScreen))

			let names: [Notification.Name] = [
				NSWindow.didResizeNotification,
				NSWindow.didEndLiveResizeNotification,
				NSWindow.didExitFullScreenNotification,
				NSWindow.didBecomeKeyNotification,
			]
			for name in names {
				let obs = NotificationCenter.default.addObserver(
					forName: name,
					object: window,
					queue: .main
				) { [weak self, weak window] _ in
					Task { @MainActor in
						if let window {
							self?.centerTrafficLights(in: window)
						}
					}
				}
				observers.append(obs)
			}

			let enterObs = NotificationCenter.default.addObserver(
				forName: NSWindow.willEnterFullScreenNotification,
				object: window,
				queue: .main
			) { [weak self] _ in
				Task { @MainActor in
					self?.onFullScreenChanged(true)
				}
			}
			let exitObs = NotificationCenter.default.addObserver(
				forName: NSWindow.willExitFullScreenNotification,
				object: window,
				queue: .main
			) { [weak self, weak window] _ in
				Task { @MainActor in
					self?.onFullScreenChanged(false)
					if let window {
						self?.centerTrafficLights(in: window)
					}
				}
			}
			observers.append(enterObs)
			observers.append(exitObs)

			centerTrafficLights(in: window)
		}

		private func centerTrafficLights(in window: NSWindow) {
			let buttonTypes: [NSWindow.ButtonType] = [.closeButton, .miniaturizeButton, .zoomButton]
			guard let closeBtn = window.standardWindowButton(.closeButton),
			      let titlebarView = closeBtn.superview
			else {
				return
			}

			// Expand the titlebar container to match our 52 px top bar and center the 3 dots vertically
			var containerFrame = titlebarView.frame
			if let superview = titlebarView.superview {
				containerFrame.size.height = titlebarHeight
				containerFrame.origin.y = superview.bounds.height - titlebarHeight
				titlebarView.frame = containerFrame
			}

			let btnH = closeBtn.frame.height
			let centeredY = ((titlebarHeight - btnH) / 2.0).rounded()
			let xs: [CGFloat] = [18, 38, 58]

			for (idx, type) in buttonTypes.enumerated() {
				guard let btn = window.standardWindowButton(type) else { continue }
				var f = btn.frame
				f.origin.x = xs[idx]
				f.origin.y = centeredY
				btn.frame = f
			}
		}
	}
}
