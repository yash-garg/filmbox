import AppKit
import SwiftUI

@main
struct FilmboxApp: App {
    @State private var appState = AppState()

    init() {
        ToolboxTheme.registerFonts()
        NSApplication.shared.appearance = NSAppearance(named: .darkAqua)
    }

    var body: some Scene {
        WindowGroup {
            MainView(state: appState)
                .frame(minWidth: 980, minHeight: 640)
        }
        .windowToolbarStyle(.unified(showsTitle: true))
        .defaultSize(width: 1360, height: 860)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("Open Folder…") {
                    appState.presentOpenFolderPanel()
                }
                .keyboardShortcut("o", modifiers: .command)

                Button("Export…") {
                    appState.openExportSheet()
                }
                .keyboardShortcut("e", modifiers: .command)
                .disabled(appState.session.selectedItem == nil)
            }

            CommandGroup(replacing: .undoRedo) {
                Button("Undo") {
                    appState.undo()
                }
                .keyboardShortcut("z", modifiers: .command)
                .disabled(!appState.session.canUndo)

                Button("Redo") {
                    appState.redo()
                }
                .keyboardShortcut("z", modifiers: [.command, .shift])
                .disabled(!appState.session.canRedo)
            }

            CommandGroup(after: .pasteboard) {
                Divider()
                Button("Copy Look") {
                    appState.copyLook()
                }
                .keyboardShortcut("c", modifiers: [.command, .option])
                .disabled(appState.session.selectedItem == nil)

                Button("Paste Look") {
                    appState.pasteLook()
                }
                .keyboardShortcut("v", modifiers: [.command, .option])
                .disabled(appState.session.copiedLook == nil || appState.session.selectedItem == nil)
            }

            CommandMenu("Photo") {
                Button("Previous Photo") {
                    appState.selectPrevious()
                }
                .keyboardShortcut(.leftArrow, modifiers: [])
                .disabled(appState.session.visibleItems.isEmpty)

                Button("Next Photo") {
                    appState.selectNext()
                }
                .keyboardShortcut(.rightArrow, modifiers: [])
                .disabled(appState.session.visibleItems.isEmpty)

                Divider()

                Button(appState.session.currentEdit.kept ? "Unmark Kept" : "Keep Photo") {
                    appState.toggleKeep()
                }
                .keyboardShortcut("k", modifiers: [])
                .disabled(appState.session.selectedItem == nil)

                Button(appState.showOriginal ? "Show Edited" : "Show Original") {
                    appState.showOriginal.toggle()
                    appState.rerenderCurrentFromBase()
                }
                .keyboardShortcut(.space, modifiers: [])
                .disabled(appState.session.selectedItem == nil)

                Divider()

                Button(appState.zoomToActualPixels ? "Zoom to Fit" : "Zoom to 100%") {
                    appState.zoomToActualPixels.toggle()
                }
                .keyboardShortcut("0", modifiers: .command)
                .disabled(appState.session.selectedItem == nil)
            }
        }
    }
}
