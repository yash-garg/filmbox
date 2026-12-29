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

                Text("\(state.session.visibleItems.count) photos")
                    .font(ToolboxTheme.label.monospacedDigit())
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
        .frame(height: 92)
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

    var body: some View {
        Button(action: action) {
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
                .frame(width: 72, height: 68)
                .clipShape(RoundedRectangle(cornerRadius: ToolboxTheme.rS, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: ToolboxTheme.rS, style: .continuous)
                        .stroke(isSelected ? ToolboxTheme.accent : .clear, lineWidth: 2)
                )

                // Top-right kept / edited indicator dot
                if isKept || hasEdits {
                    Circle()
                        .fill(isKept ? ToolboxTheme.paper : ToolboxTheme.dim)
                        .frame(width: 6, height: 6)
                        .padding(5)
                }
            }
            .contentShape(RoundedRectangle(cornerRadius: ToolboxTheme.rS, style: .continuous))
        }
        .buttonStyle(.plain)
        .help(item.stem)
        .task(id: item.sourceURL) {
            thumbnail = await cache.filmstripThumbnail(for: item, maxPixelSize: 180)
        }
    }
}
