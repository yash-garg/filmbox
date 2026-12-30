import FilmboxCore
import SwiftUI

struct FilmstripView: View {
	let state: AppState

	var body: some View {
		VStack(spacing: 0) {
			// Top filter & photo count
			VStack(alignment: .leading, spacing: ToolboxTheme.s2) {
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

				HStack {
					Text("\(state.session.visibleItems.count) \(state.session.visibleItems.count == 1 ? "photo" : "photos")")
						.font(ToolboxTheme.label)
						.foregroundStyle(ToolboxTheme.faint)
					Spacer()
				}
				.padding(.horizontal, 2)
			}
			.padding(ToolboxTheme.s3)

			Rectangle()
				.fill(ToolboxTheme.line)
				.frame(height: 1)

			// Vertical scrollable photo cards
			ScrollViewReader { proxy in
				ScrollView(.vertical, showsIndicators: false) {
					LazyVStack(spacing: ToolboxTheme.s2) {
						ForEach(state.session.visibleItems) { item in
							let edit = state.session.edit(for: item.id)
							FilmstripCard(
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
					.padding(ToolboxTheme.s3)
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
		.frame(width: 176)
		.frame(maxHeight: .infinity)
		.background(ToolboxTheme.surface)
	}
}

private struct FilmstripCard: View {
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
			VStack(alignment: .leading, spacing: 6) {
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
					.frame(width: 144, height: 96)
					.overlay(alignment: .topLeading) {
						if hasEdits {
							EditedCornerFlap(isSelected: isSelected)
						}
					}
					.clipShape(RoundedRectangle(cornerRadius: ToolboxTheme.rS, style: .continuous))
					.overlay(
						RoundedRectangle(cornerRadius: ToolboxTheme.rS, style: .continuous)
							.stroke(isSelected ? ToolboxTheme.accent : .clear, lineWidth: 2)
					)

					if isKept {
						Image(systemName: "checkmark.circle.fill")
							.font(.system(size: 13, weight: .semibold))
							.foregroundStyle(ToolboxTheme.paper)
							.shadow(color: .black.opacity(0.65), radius: 2)
							.padding(6)
					}
				}

				HStack(spacing: 4) {
					Text(item.stem)
						.font(ToolboxTheme.monoSmall)
						.foregroundStyle(isSelected ? ToolboxTheme.text : ToolboxTheme.dim)
						.lineLimit(1)
						.truncationMode(.middle)
					Spacer(minLength: 4)
					Text(item.badgeLabel)
						.font(ToolboxTheme.label)
						.foregroundStyle(item.isRAW ? ToolboxTheme.dim : ToolboxTheme.faint)
				}
				.padding(.horizontal, 2)
			}
			.padding(4)
			.background(
				RoundedRectangle(cornerRadius: ToolboxTheme.rM, style: .continuous)
					.fill(isSelected ? ToolboxTheme.raised : (isHovered ? ToolboxTheme.raised.opacity(0.5) : .clear))
			)
			.contentShape(RoundedRectangle(cornerRadius: ToolboxTheme.rM, style: .continuous))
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
				if let img = await cache.filmstripThumbnail(for: item, maxPixelSize: 280) {
					thumbnail = img
					return
				}
			}
		}
	}
}

private struct EditedCornerFlap: View {
	let isSelected: Bool
	private let size: CGFloat = 18

	var body: some View {
		ZStack {
			// Dark recessed triangle behind the folded corner
			Path { p in
				p.move(to: .zero)
				p.addLine(to: CGPoint(x: size, y: 0))
				p.addLine(to: CGPoint(x: 0, y: size))
				p.closeSubpath()
			}
			.fill(ToolboxTheme.bg.opacity(0.82))

			// Folded corner flap
			Path { p in
				p.move(to: CGPoint(x: size, y: 0))
				p.addLine(to: CGPoint(x: 0, y: size))
				p.addLine(to: CGPoint(x: size, y: size))
				p.closeSubpath()
			}
			.fill(isSelected ? ToolboxTheme.accent : ToolboxTheme.paper.opacity(0.88))
			.shadow(color: .black.opacity(0.45), radius: 1.5, x: 1, y: 1)
		}
		.frame(width: size, height: size)
		.allowsHitTesting(false)
	}
}
