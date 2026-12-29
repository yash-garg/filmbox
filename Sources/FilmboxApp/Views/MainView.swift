import AppKit
import FilmboxCore
import SwiftUI

struct MainView: View {
    @Bindable var state: AppState
    @State private var isDropTargeted = false
    @State private var panOffset: CGSize = .zero
    @State private var dragStartPan: CGSize = .zero
    @State private var spaceMonitor: Any?

    var body: some View {
        Group {
            if state.folderURL == nil || state.session.items.isEmpty {
                EmptyStateView(state: state)
            } else {
                editorWorkspace
            }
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
                .padding(.top, ToolboxTheme.s3)
            }
        }
        .background(ToolboxTheme.bg)
        .preferredColorScheme(.dark)
        .navigationTitle(windowTitle)
        .navigationSubtitle(windowSubtitle)
        .toolbar {
            toolbarContent
        }
        .sheet(isPresented: $state.showExportSheet) {
            ExportSheet(state: state)
        }
        .onDrop(of: [.fileURL], isTargeted: $isDropTargeted) { providers in
            handleDrop(providers: providers)
        }
        .onChange(of: state.session.selectedID) { _, _ in
            panOffset = .zero
            dragStartPan = .zero
        }
        .onChange(of: state.zoomToActualPixels) { _, isZoomed in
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
            // Left/center: canvas + readout + filmstrip
            VStack(spacing: 0) {
                canvasStage
                ReadoutBar(state: state)
                FilmstripView(state: state)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            Rectangle()
                .fill(ToolboxTheme.line)
                .frame(width: 1)

            // Right inspector panel (320 px)
            inspectorSidebar
                .frame(width: 320)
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
                zoomToActualPixels: state.zoomToActualPixels,
                panOffset: panOffset
            )
            .padding(ToolboxTheme.s4)
            .gesture(
                DragGesture(minimumDistance: 2)
                    .onChanged { value in
                        guard state.zoomToActualPixels, state.activeTab != .crop else { return }
                        panOffset = CGSize(
                            width: dragStartPan.width + value.translation.width,
                            height: dragStartPan.height + value.translation.height
                        )
                    }
                    .onEnded { _ in
                        dragStartPan = panOffset
                    }
            )
            .onTapGesture(count: 2) {
                if state.activeTab != .crop {
                    state.zoomToActualPixels.toggle()
                    if !state.zoomToActualPixels {
                        panOffset = .zero
                        dragStartPan = .zero
                    }
                }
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
            }

            // Status overlay tags (top-left)
            VStack {
                HStack {
                    if state.showOriginal {
                        OverlayTag(text: "Original", showDot: true)
                    } else if state.isLoadingWorkingImage {
                        OverlayTag(text: state.session.selectedItem?.isRAW == true ? "Loading RAW" : "Loading")
                    } else if state.zoomToActualPixels {
                        OverlayTag(text: "100%")
                    }
                    Spacer()
                }
                Spacer()
            }
            .padding(ToolboxTheme.s4)
            .allowsHitTesting(false)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var inspectorSidebar: some View {
        VStack(spacing: 0) {
            ToolboxSegmented(
                options: InspectorTab.allCases,
                selection: Binding(
                    get: { state.activeTab },
                    set: { next in
                        state.activeTab = next
                        if next == .crop {
                            state.zoomToActualPixels = false
                        }
                        state.rerenderCurrentFromBase()
                    }
                ),
                label: { $0.rawValue }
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
                    }
                }
                .padding(ToolboxTheme.s4)
            }
        }
    }

    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        ToolbarItemGroup(placement: .navigation) {
            Button {
                state.presentOpenFolderPanel()
            } label: {
                Label("Open Folder", systemImage: "folder")
            }
            .help("Open folder (⌘O)")
        }

        if state.folderURL != nil && !state.session.items.isEmpty {
            ToolbarItemGroup(placement: .principal) {
                Button {
                    state.toggleShowOriginal()
                } label: {
                    Label("Original", systemImage: state.showOriginal ? "eye.slash.fill" : "eye")
                }
                .help("Compare original (Space)")

                Button {
                    state.toggleKeep()
                } label: {
                    Label(
                        state.session.currentEdit.kept ? "Kept" : "Keep",
                        systemImage: state.session.currentEdit.kept ? "checkmark.circle.fill" : "checkmark.circle"
                    )
                }
                .help("Mark photo as Kept (K)")

                Button {
                    state.copyLook()
                } label: {
                    Label("Copy Look", systemImage: "doc.on.doc")
                }
                .help("Copy Look & Light (⌥⌘C)")

                Button {
                    state.pasteLook()
                } label: {
                    Label("Paste Look", systemImage: "doc.on.clipboard")
                }
                .disabled(state.session.copiedLook == nil)
                .help("Paste Look & Light (⌥⌘V)")
            }

            ToolbarItem(placement: .primaryAction) {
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
