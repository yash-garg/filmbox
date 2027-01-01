import AppKit
import SwiftUI

@MainActor
final class FilmboxAppDelegate: NSObject, NSApplicationDelegate {
	var onOpenURLs: (([URL]) -> Void)?
	var onWillTerminate: (() -> Void)?

	func application(_: NSApplication, open urls: [URL]) {
		onOpenURLs?(urls)
	}

	func applicationWillTerminate(_: Notification) {
		onWillTerminate?()
	}
}

@main
struct FilmboxApp: App {
	@NSApplicationDelegateAdaptor(FilmboxAppDelegate.self) private var appDelegate
	@State private var appState = AppState()

	init() {
		ToolboxTheme.registerFonts()
		NSApplication.shared.appearance = NSAppearance(named: .darkAqua)
	}

	var body: some Scene {
		WindowGroup {
			MainView(state: appState)
				.frame(minWidth: 980, minHeight: 640)
				.onAppear {
					appDelegate.onOpenURLs = { [appState] urls in
						appState.handleDroppedURLs(urls)
					}
					appDelegate.onWillTerminate = { [appState] in
						appState.flushPendingSidecarSave()
					}
				}
		}
		.windowStyle(.hiddenTitleBar)
		.defaultSize(width: 1360, height: 860)
		.commands {
			CommandGroup(after: .appInfo) {
				Button("Check for Updates…") {
					appState.updater.checkForUpdates()
				}
				.disabled(!appState.updater.canCheckForUpdates)
			}

			CommandGroup(replacing: .newItem) {
				Button("Open…") {
					appState.presentOpenFolderPanel()
				}
				.keyboardShortcut("o", modifiers: .command)

				Button("Import from Photos…") {
					appState.presentPhotosPicker()
				}
				.keyboardShortcut("o", modifiers: [.command, .shift])

				Button("Export…") {
					appState.openExportSheet()
				}
				.keyboardShortcut("e", modifiers: .command)
				.disabled(appState.session.selectedItem == nil || appState.showExportSheet)
			}

			CommandGroup(replacing: .undoRedo) {
				Button("Undo") {
					appState.undo()
				}
				.keyboardShortcut("z", modifiers: .command)
				.disabled(!appState.session.canUndo || appState.showExportSheet)

				Button("Redo") {
					appState.redo()
				}
				.keyboardShortcut("z", modifiers: [.command, .shift])
				.disabled(!appState.session.canRedo || appState.showExportSheet)
			}

			CommandGroup(replacing: .pasteboard) {
				Button("Copy Photo") {
					appState.copyEditedPhotoToClipboard()
				}
				.keyboardShortcut("c", modifiers: .command)
				.disabled(appState.session.selectedItem == nil || appState.showExportSheet)

				Divider()

				Button("Copy Look") {
					appState.copyLook()
				}
				.keyboardShortcut("c", modifiers: [.command, .option])
				.disabled(appState.session.selectedItem == nil || appState.showExportSheet)

				Button("Paste Look") {
					appState.pasteLook()
				}
				.keyboardShortcut("v", modifiers: [.command, .option])
				.disabled(appState.session.copiedLook == nil || appState.session.selectedItem == nil || appState.showExportSheet)
			}

			CommandMenu("Photo") {
				Button("Previous Photo") {
					appState.selectPrevious()
				}
				.keyboardShortcut(.upArrow, modifiers: [])
				.disabled(appState.session.visibleItems.isEmpty || appState.showExportSheet)

				Button("Next Photo") {
					appState.selectNext()
				}
				.keyboardShortcut(.downArrow, modifiers: [])
				.disabled(appState.session.visibleItems.isEmpty || appState.showExportSheet)

				Button("Select All") {
					appState.selectAllVisiblePhotos()
				}
				.keyboardShortcut("a", modifiers: .command)
				.disabled(appState.session.visibleItems.isEmpty || appState.showExportSheet || appState.showHistoryPopover)

				Divider()

				Button(appState.session.currentEdit.kept ? "Unmark Kept" : "Keep Photo") {
					appState.toggleKeep()
				}
				.keyboardShortcut("k", modifiers: [])
				.disabled(appState.session.selectedItem == nil || appState.showExportSheet)

				Button("Edit History") {
					appState.showHistoryPopover.toggle()
				}
				.keyboardShortcut("y", modifiers: .command)
				.disabled(appState.session.selectedItem == nil || appState.showExportSheet)

				Divider()

				Button("Auto-Grade Photo") {
					appState.autoGradeCurrentPhoto()
				}
				.keyboardShortcut("a", modifiers: [.command, .shift])
				.disabled(appState.session.selectedItem == nil || appState.showExportSheet || appState.isAutoGrading)

				Button("Reset All Edits") {
					appState.resetAllEdits()
				}
				.keyboardShortcut("r", modifiers: [.command, .shift])
				.disabled(!appState.session.currentEdit.hasEdits || appState.showExportSheet)

				Button("Reset All Photos…") {
					appState.showResetAllConfirmation = true
				}
				.disabled(appState.session.editedCount == 0 || appState.showExportSheet)

				Divider()

				Button(appState.showOriginal ? "Show Edited" : "Show Original") {
					appState.toggleShowOriginal()
				}
				.disabled(appState.session.selectedItem == nil || appState.showExportSheet)

				Divider()

				Button("Zoom In") {
					appState.zoomIn()
				}
				.keyboardShortcut("=", modifiers: .command)
				.disabled(appState.session.selectedItem == nil || appState.showExportSheet || appState.activeTab == .crop || appState.activeTab == .clean)

				Button("Zoom Out") {
					appState.zoomOut()
				}
				.keyboardShortcut("-", modifiers: .command)
				.disabled(appState.session.selectedItem == nil || appState.showExportSheet || !appState.isZoomed)

				Button(appState.isZoomed ? "Zoom to Fit" : "Zoom In (2×)") {
					appState.toggleZoom()
				}
				.keyboardShortcut("0", modifiers: .command)
				.disabled(appState.session.selectedItem == nil || appState.showExportSheet || appState.activeTab == .crop || appState.activeTab == .clean)

				Button("Cycle Composition Grid") {
					appState.cycleCompositionGrid()
				}
				.keyboardShortcut("g", modifiers: [])
				.disabled(appState.session.selectedItem == nil || appState.showExportSheet)

				Button(appState.showFilmstrip ? "Hide Photo Strip" : "Show Photo Strip") {
					appState.showFilmstrip.toggle()
				}
				.keyboardShortcut("\\", modifiers: .command)
				.disabled(appState.session.items.isEmpty || appState.showExportSheet)
			}
		}
	}
}
