import AppKit
import FilmboxCore
import SwiftUI

struct FilmstripView: View {
	let state: AppState
	@State private var showFilterPopover = false

	var body: some View {
		let activeFilter = state.session.filter
		let isFiltered = activeFilter != .all

		VStack(spacing: 0) {
			// Toolbox-styled filter button + matching dark popover
			Button {
				showFilterPopover.toggle()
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
					Image(systemName: "chevron.down")
						.font(.system(size: 9, weight: .semibold))
						.foregroundStyle(isFiltered ? ToolboxTheme.ink.opacity(0.7) : ToolboxTheme.faint)
				}
				.foregroundStyle(isFiltered ? ToolboxTheme.ink : ToolboxTheme.text)
				.padding(.horizontal, 10)
				.frame(height: 32)
				.frame(maxWidth: .infinity)
				.background(
					RoundedRectangle(cornerRadius: ToolboxTheme.rM, style: .continuous)
						.fill(isFiltered ? ToolboxTheme.paper : ToolboxTheme.raised)
				)
				.contentShape(RoundedRectangle(cornerRadius: ToolboxTheme.rM, style: .continuous))
			}
			.buttonStyle(.plain)
			.popover(isPresented: $showFilterPopover, arrowEdge: .bottom) {
				filterPopover
			}
			.padding(ToolboxTheme.s3)

			Rectangle()
				.fill(ToolboxTheme.line)
				.frame(height: 1)

			if state.session.selectedCount > 1 {
				HStack(spacing: ToolboxTheme.s2) {
					Text("\(state.session.selectedCount) selected")
						.font(ToolboxTheme.monoSmall)
						.foregroundStyle(ToolboxTheme.paper)
					Spacer()
					Button("Clear") {
						state.clearMultiSelection()
					}
					.buttonStyle(.plain)
					.font(ToolboxTheme.small.weight(.semibold))
					.foregroundStyle(ToolboxTheme.dim)
				}
				.padding(.horizontal, ToolboxTheme.s3)
				.frame(height: 30)
				.background(ToolboxTheme.raised)

				Rectangle()
					.fill(ToolboxTheme.line)
					.frame(height: 1)
			}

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
					ScrollView(.vertical, showsIndicators: true) {
						LazyVStack(spacing: ToolboxTheme.s2) {
							ForEach(state.session.visibleItems) { item in
								let edit = state.session.edit(for: item.id)
								let isPrimary = state.session.selectedID == item.id
								let isInSelection = state.session.selectedIDs.contains(item.id)
								FilmstripCard(
									item: item,
									isPrimarySelected: isPrimary,
									isMultiSelected: isInSelection,
									isKept: edit.kept,
									hasEdits: edit.hasEdits,
									cache: state.cache
								) {
									let flags = NSEvent.modifierFlags
									if flags.contains(.command) {
										state.togglePhotoSelection(id: item.id)
									} else if flags.contains(.shift) {
										state.selectPhotoRange(to: item.id)
									} else {
										state.selectPhoto(id: item.id)
									}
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

	private var filterPopover: some View {
		VStack(spacing: ToolboxTheme.s1) {
			filterRow(.all)
			filterDivider
			filterRow(.kept)
			filterRow(.unkept)
			filterDivider
			filterRow(.edited)
			filterRow(.unedited)
			filterDivider
			filterRow(.rawOnly)
		}
		.padding(ToolboxTheme.s2)
		.frame(width: 190)
		.background(ToolboxTheme.surface)
		.preferredColorScheme(.dark)
	}

	private var filterDivider: some View {
		Rectangle()
			.fill(ToolboxTheme.line)
			.frame(height: 1)
			.padding(.vertical, 2)
			.padding(.horizontal, 4)
	}

	private func filterRow(_ filter: PhotoFilter) -> some View {
		let isSelected = state.session.filter == filter
		let count = state.session.count(for: filter)
		return Button {
			state.setFilter(filter)
			showFilterPopover = false
		} label: {
			HStack {
				Text(filter.displayName)
					.font(ToolboxTheme.small.weight(.semibold))
					.foregroundStyle(isSelected ? ToolboxTheme.ink : ToolboxTheme.text)
				Spacer()
				Text("\(count)")
					.font(ToolboxTheme.monoSmall)
					.foregroundStyle(isSelected ? ToolboxTheme.ink.opacity(0.75) : ToolboxTheme.dim)
			}
			.padding(.horizontal, 10)
			.frame(height: 30)
			.background(
				RoundedRectangle(cornerRadius: ToolboxTheme.rS, style: .continuous)
					.fill(isSelected ? ToolboxTheme.paper : .clear)
			)
			.contentShape(RoundedRectangle(cornerRadius: ToolboxTheme.rS, style: .continuous))
		}
		.buttonStyle(.plain)
	}
}

private struct FilmstripCard: View {
	let item: PhotoItem
	let isPrimarySelected: Bool
	let isMultiSelected: Bool
	let isKept: Bool
	let hasEdits: Bool
	let cache: ThumbnailCache
	let action: () -> Void

	@State private var thumbnail: CGImage?
	@State private var isHovered = false

	private var ringColor: Color {
		if isPrimarySelected { return ToolboxTheme.accent }
		if isMultiSelected { return ToolboxTheme.paper }
		return .clear
	}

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
							.stroke(ringColor, lineWidth: 2)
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
						.foregroundStyle(isMultiSelected || isPrimarySelected ? ToolboxTheme.text : ToolboxTheme.dim)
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
					.fill(isMultiSelected || isPrimarySelected ? ToolboxTheme.raised : (isHovered ? ToolboxTheme.raised.opacity(0.5) : .clear))
			)
			.contentShape(RoundedRectangle(cornerRadius: ToolboxTheme.rM, style: .continuous))
		}
		.buttonStyle(.plain)
		.onHover { isHovered = $0 }
		.help("\(item.sourceURL.lastPathComponent) — ⌘-click to multi-select, ⇧-click for range")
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
