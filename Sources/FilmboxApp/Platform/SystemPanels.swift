import AppKit
import Foundation
import UniformTypeIdentifiers

@MainActor
enum SystemPanels {
	static func pickPhotosOrFolder() -> [URL]? {
		let panel = NSOpenPanel()
		panel.canChooseFiles = true
		panel.canChooseDirectories = true
		panel.allowsMultipleSelection = true
		var types: [UTType] = [.folder, .jpeg, .heic]
		if let arw = UTType("com.sony.arw-raw-image") {
			types.append(arw)
		}
		panel.allowedContentTypes = types
		panel.prompt = "Open"
		panel.message = "Choose a Sony ARW/JPEG photo or a folder of photos"
		guard panel.runModal() == .OK, !panel.urls.isEmpty else { return nil }
		return panel.urls
	}

	static func pickExportDirectory(initialDirectory: URL?) -> URL? {
		let panel = NSOpenPanel()
		panel.canChooseFiles = false
		panel.canChooseDirectories = true
		panel.canCreateDirectories = true
		panel.allowsMultipleSelection = false
		panel.prompt = "Save Here"
		if let initialDirectory {
			panel.directoryURL = initialDirectory
		}
		guard panel.runModal() == .OK else { return nil }
		return panel.url
	}

	static func pickCubeToImport() -> URL? {
		let panel = NSOpenPanel()
		panel.canChooseFiles = true
		panel.canChooseDirectories = false
		panel.allowsMultipleSelection = false
		panel.allowedContentTypes = [UTType(filenameExtension: "cube") ?? .data]
		panel.prompt = "Import LUT"
		guard panel.runModal() == .OK else { return nil }
		return panel.url
	}

	static func pickCubeSaveDestination(defaultFileName: String) -> URL? {
		let panel = NSSavePanel()
		panel.allowedContentTypes = [UTType(filenameExtension: "cube") ?? .data]
		panel.nameFieldStringValue = defaultFileName
		panel.prompt = "Export LUT"
		guard panel.runModal() == .OK else { return nil }
		return panel.url
	}

	static func revealInFinder(_ url: URL) {
		NSWorkspace.shared.activateFileViewerSelecting([url])
	}

	static func writeJPEGToPasteboard(_ jpegData: Data) -> Bool {
		guard let nsImage = NSImage(data: jpegData) else { return false }
		let pb = NSPasteboard.general
		pb.clearContents()
		pb.writeObjects([nsImage])
		pb.setData(jpegData, forType: NSPasteboard.PasteboardType(UTType.jpeg.identifier))
		return true
	}

	static var isCommandPressed: Bool {
		NSEvent.modifierFlags.contains(.command)
	}

	static var isShiftPressed: Bool {
		NSEvent.modifierFlags.contains(.shift)
	}
}
