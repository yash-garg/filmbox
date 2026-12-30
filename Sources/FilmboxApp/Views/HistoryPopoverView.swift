import FilmboxCore
import SwiftUI

struct HistoryPopoverView: View {
	@Bindable var state: AppState
	@State private var versionName: String = ""

	var body: some View {
		let history = state.session.currentHistory
		let currentEdit = state.session.currentEdit

		VStack(alignment: .leading, spacing: ToolboxTheme.s4) {
			// Header
			HStack {
				Text("History")
					.font(ToolboxTheme.body)
					.foregroundStyle(ToolboxTheme.text)
				Spacer()
				Text("\(history.entries.count - 1) \(history.entries.count - 1 == 1 ? "edit" : "edits")")
					.font(ToolboxTheme.monoSmall)
					.foregroundStyle(ToolboxTheme.dim)
			}

			// Named Versions (Save snapshot & A/B switch)
			VStack(alignment: .leading, spacing: ToolboxTheme.s2) {
				SectionLabel("Versions")

				HStack(spacing: ToolboxTheme.s2) {
					TextField("Version name…", text: $versionName)
						.textFieldStyle(.plain)
						.font(ToolboxTheme.small)
						.foregroundStyle(ToolboxTheme.text)
						.padding(.horizontal, ToolboxTheme.s2)
						.frame(height: 30)
						.background(
							RoundedRectangle(cornerRadius: ToolboxTheme.rS, style: .continuous)
								.fill(ToolboxTheme.bg)
						)
						.onSubmit {
							saveCurrentVersion()
						}

					ToolboxButton(title: "Save", role: .secondary, compact: true) {
						saveCurrentVersion()
					}
				}

				if !history.versions.isEmpty {
					FlowVersionList(
						versions: history.versions,
						currentEdit: currentEdit,
						onApply: { state.applyVersion(id: $0) },
						onDelete: { state.deleteVersion(id: $0) }
					)
				}
			}

			Rectangle()
				.fill(ToolboxTheme.line)
				.frame(height: 1)

			// Linear Git-style timeline (newest at top, Original at bottom)
			VStack(alignment: .leading, spacing: ToolboxTheme.s2) {
				SectionLabel("Timeline")

				ScrollView {
					LazyVStack(spacing: 0) {
						let reversedIndices = Array((0 ..< history.entries.count).reversed())
						ForEach(Array(reversedIndices.enumerated()), id: \.element) { pos, idx in
							let entry = history.entries[idx]
							let isCurrent = idx == history.currentIndex
							let isFuture = idx > history.currentIndex
							let isFirstRow = pos == 0
							let isLastRow = pos == reversedIndices.count - 1

							HistoryRow(
								entry: entry,
								isCurrent: isCurrent,
								isFuture: isFuture,
								showTopRail: !isFirstRow,
								showBottomRail: !isLastRow
							) {
								state.jumpToHistory(index: idx)
							}
						}
					}
				}
				.frame(maxHeight: 280)
			}

			if state.session.editedCount > 0 {
				Rectangle()
					.fill(ToolboxTheme.line)
					.frame(height: 1)

				ToolboxButton(
					title: "Reset all photos (\(state.session.editedCount))",
					systemImage: "arrow.counterclockwise",
					role: .secondary,
					compact: true,
					fullWidth: true
				) {
					state.showHistoryPopover = false
					state.showResetAllConfirmation = true
				}
				.help("Reset edits on every edited photo in this folder (keeps Kept flags)")
			}
		}
		.padding(ToolboxTheme.s4)
		.frame(width: 316)
		.background(ToolboxTheme.surface)
		.preferredColorScheme(.dark)
	}

	private func saveCurrentVersion() {
		state.saveVersion(name: versionName)
		versionName = ""
	}
}

private struct FlowVersionList: View {
	let versions: [NamedVersion]
	let currentEdit: PhotoEdit
	let onApply: (UUID) -> Void
	let onDelete: (UUID) -> Void

	var body: some View {
		ScrollView(.horizontal, showsIndicators: false) {
			HStack(spacing: ToolboxTheme.s1) {
				ForEach(versions) { version in
					let isMatch = version.snapshot == currentEdit
					HStack(spacing: 4) {
						Button {
							onApply(version.id)
						} label: {
							Text(version.name)
								.font(ToolboxTheme.small.weight(.semibold))
								.foregroundStyle(isMatch ? ToolboxTheme.ink : ToolboxTheme.text)
								.lineLimit(1)
						}
						.buttonStyle(.plain)

						Button {
							onDelete(version.id)
						} label: {
							Image(systemName: "xmark")
								.font(.system(size: 9, weight: .bold))
								.foregroundStyle(isMatch ? ToolboxTheme.ink.opacity(0.65) : ToolboxTheme.faint)
						}
						.buttonStyle(.plain)
						.help("Delete version")
					}
					.padding(.horizontal, ToolboxTheme.s2)
					.frame(height: 26)
					.background(
						RoundedRectangle(cornerRadius: ToolboxTheme.rS, style: .continuous)
							.fill(isMatch ? ToolboxTheme.paper : ToolboxTheme.raised)
					)
				}
			}
		}
	}
}

private struct HistoryRow: View {
	let entry: EditHistoryEntry
	let isCurrent: Bool
	let isFuture: Bool
	let showTopRail: Bool
	let showBottomRail: Bool
	let action: () -> Void

	@State private var isHovered = false

	var body: some View {
		Button(action: action) {
			HStack(spacing: ToolboxTheme.s3) {
				// Git-style vertical rail + node dot
				ZStack {
					VStack(spacing: 0) {
						Rectangle()
							.fill(showTopRail ? ToolboxTheme.line : .clear)
							.frame(width: 1.5)
						Rectangle()
							.fill(showBottomRail ? ToolboxTheme.line : .clear)
							.frame(width: 1.5)
					}

					if isCurrent {
						Circle()
							.fill(ToolboxTheme.accent)
							.frame(width: 9, height: 9)
					} else if isFuture {
						Circle()
							.stroke(ToolboxTheme.faint, lineWidth: 1.5)
							.background(Circle().fill(ToolboxTheme.surface))
							.frame(width: 8, height: 8)
					} else {
						Circle()
							.fill(ToolboxTheme.paper.opacity(0.75))
							.frame(width: 7, height: 7)
					}
				}
				.frame(width: 14, height: 34)

				Text(entry.label)
					.font(ToolboxTheme.small.weight(isCurrent ? .semibold : .medium))
					.foregroundStyle(isCurrent ? ToolboxTheme.text : (isFuture ? ToolboxTheme.faint : ToolboxTheme.dim))
					.lineLimit(1)

				Spacer(minLength: 6)

				Text(relativeTime(entry.timestamp))
					.font(ToolboxTheme.label)
					.foregroundStyle(ToolboxTheme.faint)
			}
			.padding(.horizontal, ToolboxTheme.s2)
			.frame(height: 34)
			.background(
				RoundedRectangle(cornerRadius: ToolboxTheme.rS, style: .continuous)
					.fill(isCurrent ? ToolboxTheme.raised : (isHovered ? ToolboxTheme.raised.opacity(0.45) : .clear))
			)
			.contentShape(Rectangle())
		}
		.buttonStyle(.plain)
		.onHover { isHovered = $0 }
	}

	private func relativeTime(_ date: Date) -> String {
		let seconds = Int(Date().timeIntervalSince(date))
		if seconds < 15 { return "now" }
		if seconds < 60 { return "\(seconds)s" }
		let mins = seconds / 60
		if mins < 60 { return "\(mins)m" }
		let hrs = mins / 60
		if hrs < 24 { return "\(hrs)h" }
		let days = hrs / 24
		return "\(days)d"
	}
}
