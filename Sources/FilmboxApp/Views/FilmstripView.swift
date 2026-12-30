import FilmboxCore
import SwiftUI

struct FilmstripView: View {
	let state: AppState

	var body: some View {
		HStack(spacing: ToolboxTheme.s3) {
			// Compact All / Kept filter
			VStack(alignment: .leading, spacing: ToolboxTheme.s1) {
				ToolboxSegmented(
					options: [false, true],
					selection: Binding(
						get: { state.session.filterKeptOnly },
						set: { state.setFilterKeptOnly($0) }
					),
					label: { keptOnly in
						keptOnly ? "Kept (\(state.session.keptCount))" : "All"
					},
					compact: true
				)
				.frame(width: 148)

				Text("\(state.session.visibleItems.count) \(state.session.visibleItems.count == 1 ? "photo" : "photos")")
					.font(ToolboxTheme.label)
					.foregroundStyle(ToolboxTheme.faint)
					.padding(.leading, 4)
			}

			Rectangle()
				.fill(ToolboxTheme.line)
				.frame(width: 1)
				.padding(.vertical, ToolboxTheme.s2)

			ScrollViewReader { proxy in
				ScrollView(.horizontal, showsIndicators: false) {
					LazyHStack(spacing: ToolboxTheme.s2) {
						ForEach(state.session.visibleItems) { item in
							let edit = state.session.edit(for: item.id)
							FilmstripCell(
								item: item,
								isSelected: state.session.selectedID == item.id,
								isKept: edit.kept,
								hasEdits: edit.hasEdits,
								cache: state.cache
							) {
								state.selectPhoto(id: item.id)
							}
							.id(item.id)
						}
					}
					.padding(.horizontal, ToolboxTheme.s1)
					.padding(.vertical, ToolboxTheme.s2)
				}
				.onChange(of: state.session.selectedID) { _, newID in
					if let newID {
						withAnimation(.easeOut(duration: 0.16)) {
							proxy.scrollTo(newID, anchor: .center)
						}
					}
				}
			}
		}
		.padding(.horizontal, ToolboxTheme.s4)
		.frame(height: 98)
		.background(ToolboxTheme.surface)
	}
}

private struct FilmstripCell: View {
	let item: PhotoItem
	let isSelected: Bool
	let isKept: Bool
	let hasEdits: Bool
	let cache: ThumbnailCache
	let action: () -> Void

	@State private var thumbnail: CGImage?
	@State private var isHovered = false

	var body: some View {
		Button(action: action) {
			VStack(spacing: 4) {
				ZStack(alignment: .topTrailing) {
					Group {
						if let thumbnail {
							Image(decorative: thumbnail, scale: 1.0)
								.resizable()
								.aspectRatio(contentMode: .fill)
						} else {
							ToolboxTheme.raised
						}
					}
					.frame(width: 86, height: 58)
					.clipShape(RoundedRectangle(cornerRadius: ToolboxTheme.rS, style: .continuous))
					.overlay(
						RoundedRectangle(cornerRadius: ToolboxTheme.rS, style: .continuous)
							.stroke(isSelected ? ToolboxTheme.accent : .clear, lineWidth: 2)
					)

					HStack(spacing: 3) {
						if hasEdits {
							Circle()
								.fill(ToolboxTheme.accent)
								.frame(width: 5, height: 5)
						}
						if isKept {
							Image(systemName: "checkmark.circle.fill")
								.font(.system(size: 11, weight: .semibold))
								.foregroundStyle(ToolboxTheme.paper)
								.shadow(color: .black.opacity(0.65), radius: 2)
						}
					}
					.padding(4)
				}

				Text(item.stem)
					.font(ToolboxTheme.label)
					.foregroundStyle(isSelected ? ToolboxTheme.text : ToolboxTheme.faint)
					.lineLimit(1)
					.frame(width: 86)
			}
			.padding(3)
			.background(
				RoundedRectangle(cornerRadius: ToolboxTheme.rS + 2, style: .continuous)
					.fill(isSelected ? ToolboxTheme.raised : (isHovered ? ToolboxTheme.raised.opacity(0.45) : .clear))
			)
			.contentShape(RoundedRectangle(cornerRadius: ToolboxTheme.rS + 2, style: .continuous))
		}
		.buttonStyle(.plain)
		.onHover { isHovered = $0 }
		.help(item.sourceURL.lastPathComponent)
		.task(id: item.sourceURL) {
			let retryDelaysMs: [UInt64] = [0, 350, 750, 1500, 3000]
			for delay in retryDelaysMs {
				if Task.isCancelled { return }
				if delay > 0 {
					try? await Task.sleep(for: .milliseconds(delay))
				}
				if Task.isCancelled { return }
				if let img = await cache.filmstripThumbnail(for: item, maxPixelSize: 200) {
					thumbnail = img
					return
				}
			}
		}
	}
}
