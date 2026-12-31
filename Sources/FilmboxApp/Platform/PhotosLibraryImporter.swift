import Foundation
import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

enum PhotosLibraryImporter {
	static var importsRootURL: URL {
		let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
			?? FileManager.default.temporaryDirectory
		return appSupport
			.appendingPathComponent("Filmbox", isDirectory: true)
			.appendingPathComponent("Photos Imports", isDirectory: true)
	}

	static func importSelection(_ items: [PhotosPickerItem]) async throws -> URL? {
		guard !items.isEmpty else { return nil }

		let stamp = timestampFolderName()
		let sessionDir = importsRootURL.appendingPathComponent("Photos \(stamp)", isDirectory: true)
		try FileManager.default.createDirectory(at: sessionDir, withIntermediateDirectories: true)

		var importedCount = 0
		for (idx, item) in items.enumerated() {
			guard let data = try await item.loadTransferable(type: Data.self) else {
				continue
			}
			let ext = preferredExtension(for: item)
			let fileName = String(format: "IMG_%04d.%@", idx + 1, ext)
			let destURL = sessionDir.appendingPathComponent(fileName)
			try data.write(to: destURL, options: .atomic)
			importedCount += 1
		}

		guard importedCount > 0 else {
			try? FileManager.default.removeItem(at: sessionDir)
			return nil
		}
		return sessionDir
	}

	private static func preferredExtension(for item: PhotosPickerItem) -> String {
		for type in item.supportedContentTypes {
			if type.identifier == "com.sony.arw-raw-image" { return "arw" }
			if type == .heic { return "heic" }
			if type == .jpeg { return "jpg" }
			if type == .png { return "png" }
		}
		return item.supportedContentTypes.first?.preferredFilenameExtension ?? "jpg"
	}

	private static func timestampFolderName() -> String {
		let f = DateFormatter()
		f.locale = Locale(identifier: "en_US_POSIX")
		f.dateFormat = "yyyy-MM-dd HH-mm-ss"
		return f.string(from: Date())
	}
}
