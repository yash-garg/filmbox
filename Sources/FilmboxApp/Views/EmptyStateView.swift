import SwiftUI

struct EmptyStateView: View {
    let state: AppState
    @State private var isDropTargeted = false

    var body: some View {
        VStack(spacing: ToolboxTheme.s5) {
            VStack(spacing: ToolboxTheme.s3) {
                Image(systemName: "film.stack")
                    .font(.system(size: 40, weight: .regular))
                    .foregroundStyle(isDropTargeted ? ToolboxTheme.accent : ToolboxTheme.dim)

                Text("Filmbox")
                    .font(ToolboxTheme.title)
                    .foregroundStyle(ToolboxTheme.text)

                Text("Drop a folder of Sony ARW or JPEG photos here, or open one to start.")
                    .font(ToolboxTheme.small)
                    .foregroundStyle(ToolboxTheme.dim)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 340)
            }

            ToolboxButton(
                title: "Open photo or folder",
                systemImage: "photo.on.rectangle.angled",
                role: .primary
            ) {
                state.presentOpenFolderPanel()
            }

            if !state.recentFolders.isEmpty {
                VStack(alignment: .leading, spacing: ToolboxTheme.s2) {
                    SectionLabel("Recent folders")
                    VStack(spacing: ToolboxTheme.s1) {
                        ForEach(state.recentFolders, id: \.self) { url in
                            Button {
                                state.openFolder(url)
                            } label: {
                                HStack(spacing: ToolboxTheme.s2) {
                                    Image(systemName: "folder")
                                        .font(.system(size: 13))
                                        .foregroundStyle(ToolboxTheme.dim)
                                    Text(url.lastPathComponent)
                                        .font(ToolboxTheme.body)
                                        .foregroundStyle(ToolboxTheme.text)
                                        .lineLimit(1)
                                    Spacer()
                                    Text(url.deletingLastPathComponent().lastPathComponent)
                                        .font(ToolboxTheme.small)
                                        .foregroundStyle(ToolboxTheme.faint)
                                        .lineLimit(1)
                                }
                                .padding(.horizontal, ToolboxTheme.s3)
                                .frame(height: 36)
                                .background(
                                    RoundedRectangle(cornerRadius: ToolboxTheme.rS, style: .continuous)
                                        .fill(ToolboxTheme.surface)
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .frame(maxWidth: 360)
                .padding(.top, ToolboxTheme.s2)
            }
        }
        .padding(ToolboxTheme.s6)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(
            RoundedRectangle(cornerRadius: ToolboxTheme.rL, style: .continuous)
                .fill(isDropTargeted ? ToolboxTheme.surface : ToolboxTheme.bg)
                .padding(ToolboxTheme.s4)
        )
        .background(ToolboxTheme.bg)
        .onDrop(of: [.fileURL], isTargeted: $isDropTargeted) { providers in
            handleDrop(providers: providers)
        }
    }

    private func handleDrop(providers: [NSItemProvider]) -> Bool {
        DropURLCollector.collect(providers: providers) { urls in
            state.handleDroppedURLs(urls)
        }
    }
}

enum DropURLCollector {
    static func collect(providers: [NSItemProvider], onComplete: @escaping @MainActor ([URL]) -> Void) -> Bool {
        let validProviders = providers.filter { $0.canLoadObject(ofClass: URL.self) }
        guard !validProviders.isEmpty else { return false }

        final class Box: @unchecked Sendable {
            private let lock = NSLock()
            private var urls: [URL] = []
            func append(_ url: URL) {
                lock.lock()
                urls.append(url)
                lock.unlock()
            }

            func snapshot() -> [URL] {
                lock.lock()
                defer { lock.unlock() }
                return urls
            }
        }

        let box = Box()
        let group = DispatchGroup()
        for provider in validProviders {
            group.enter()
            _ = provider.loadObject(ofClass: URL.self) { url, _ in
                if let url { box.append(url) }
                group.leave()
            }
        }
        group.notify(queue: .main) {
            let collected = box.snapshot()
            Task { @MainActor in
                onComplete(collected)
            }
        }
        return true
    }
}
