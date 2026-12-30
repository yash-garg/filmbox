import FilmboxCore
import SwiftUI

struct FilmstripView: View {
	let state: AppState

	var body: some View {
		let activeFilter = state.session.filter
		let isFiltered = activeFilter != .all

		VStack(spacing: 0) {
			// Compact filter dropdown pill
			Menu {
				filterMenuButton(.all)
				Divider()
				filterMenuButton(.kept)
				filterMenuButton(.unkept)
				Divider()
				filterMenuButton(.edited)
				filterMenuButton(.unedited)
				Divider()
				filterMenuButton(.rawOnly)
			} label: {
				HStack(spacing: 6) {
					Image(systemName: "line.3.horizontal.decrease")
						.font(.system(size: 11, weight: .semibold))
					Text(activeFilter.displayName)
						.font(ToolboxTheme.small.weight(.semibold))
						.lineLimit(1)
					Spacer(minLength: 4)
					Text("\(state.session.visibleItems.count)")
						.font(ToolboxTheme.monoSmall)
						.foregroundStyle(isFiltered ? ToolboxTheme.ink.opacity(0.75) : ToolboxTheme.dim)
					Image(systemName: "chevron.up.chevron.down")
						.font(.system(size: 9, weight: .semibold))
						.foregroundStyle(isFiltered ? ToolboxTheme.ink.opacity(0.7) : ToolboxTheme.faint)
				}
				.foregroundStyle(isFiltered ? ToolboxTheme.ink : ToolboxTheme.text)
				.padding(.horizontal, 10)
				.frame(height: 32)
				.frame(maxWidth: .infinity)
				.background(
					RoundedRectangle(cornerRadius: ToolboxTheme.rM, style: .continuous)
						.fill(isFiltered ? ToolboxTheme.paper : ToolboxTheme.bg)
				)
			}
			.menuStyle(.borderlessButton)
			.menuIndicator(.hidden)
			.padding(ToolboxTheme.s3)

			Rectangle()
				.fill(ToolboxTheme.line)
				.frame(height: 1)

			// Vertical scrollable photo cards (or empty filter state)
			if state.session.visibleItems.isEmpty {
				VStack(spacing: ToolboxTheme.s3) {
					Spacer()
					Text("No \(activeFilter.displayName.lowercased()) photos")
						.font(ToolboxTheme.small)
						.foregroundStyle(ToolboxTheme.dim)
						.multilineTextAlignment(.center)
					ToolboxButton(title: "Show all", role: .secondary, compact: true) {
						state.setFilter(.all)
					}
					Spacer()
				}
				.padding(ToolboxTheme.s4)
			} else {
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
					.onChange(of: state.scrollToSelectionToken) { _, _ in
						if let id = state.session.selectedID {
							withAnimation(.easeOut(duration: 0.16)) {
								proxy.scrollTo(id)
							}
						}
					}
				}
			}
		}
		.frame(width: 176)
		.frame(maxHeight: .infinity)
		.background(ToolboxTheme.surface)
	}

	private func filterMenuButton(_ filter: PhotoFilter) -> some View {
		let count = state.session.count(for: filter)
		return Button {
			state.setFilter(filter)
		} label: {
			if state.session.filter == filter {
				Label("\(filter.displayName) (\(count))", systemImage: "checkmark")
			} else {
				Text("\(filter.displayName) (\(count))")
			}
		}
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
				ZStack(alignment: .topLeading) {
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
					.overlay(alignment: .topTrailing) {
						if hasEdits {
							EditedCornerTriangle()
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

private struct EditedCornerTriangle: View {
	private let size: CGFloat = 14

	var body: some View {
		Path { p in
			p.move(to: .zero)
			p.addLine(to: CGPoint(x: size, y: 0))
			p.addLine(to: CGPoint(x: size, y: size))
			p.closeSubpath()
		}
		.fill(ToolboxTheme.accent)
		.frame(width: size, height: size)
		.allowsHitTesting(false)
	}
}
