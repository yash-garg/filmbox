import FilmboxCore
import SwiftUI

struct CanvasStageView: View {
	@Bindable var state: AppState
	@State private var panOffset: CGSize = .zero
	@State private var dragStartPan: CGSize = .zero
	@State private var pinchBaseZoom: CGFloat?

	var body: some View {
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

			// Optional composition grid overlay
			if state.isGridActive, state.activeTab != .crop, !state.isZoomed,
			   let rendered = state.currentRenderedImage, rendered.extent.height > 0
			{
				GeometryReader { geo in
					let stageRect = CGRect(origin: .zero, size: geo.size).insetBy(dx: ToolboxTheme.s4, dy: ToolboxTheme.s4)
					let imgRect = fittedImageRect(in: stageRect, aspect: rendered.extent.width / rendered.extent.height)
					CompositionGridOverlay(grid: state.compositionGrid, rect: imgRect)
				}
				.allowsHitTesting(false)
			}

			// Mode overlays (Crop / Clean)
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
					grid: state.isGridActive ? state.compositionGrid : .thirds,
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
			} else if state.isPickingWhiteBalance, let rendered = state.currentRenderedImage {
				GeometryReader { geo in
					let stageRect = CGRect(origin: .zero, size: geo.size).insetBy(dx: ToolboxTheme.s4, dy: ToolboxTheme.s4)
					let imgRect = fittedImageRect(in: stageRect, aspect: rendered.extent.width / max(1, rendered.extent.height))
					Rectangle()
						.fill(.clear)
						.contentShape(Rectangle())
						.frame(width: imgRect.width, height: imgRect.height)
						.onTapGesture(coordinateSpace: .local) { loc in
							let nx = Double(loc.x / max(1, imgRect.width))
							let ny = Double(loc.y / max(1, imgRect.height))
							state.pickWhiteBalance(atNormalizedX: nx, y: ny)
						}
						.onHover { hovering in
							if hovering {
								NSCursor.crosshair.push()
							} else {
								NSCursor.pop()
							}
						}
						.position(x: imgRect.midX, y: imgRect.midY)
				}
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
					if state.isPickingWhiteBalance {
						OverlayTag(text: "Click neutral gray / white", showDot: true)
					} else if state.showOriginal {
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

			// Floating bottom-center canvas HUD
			if state.activeTab != .crop, state.activeTab != .clean {
				VStack {
					Spacer()
					CanvasHUDView(state: state)
						.padding(.bottom, ToolboxTheme.s5)
				}
			}
		}
		.frame(maxWidth: .infinity, maxHeight: .infinity)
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
}
