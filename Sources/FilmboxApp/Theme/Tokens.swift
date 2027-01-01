import AppKit
import CoreText
import SwiftUI

enum ToolboxTheme {
	// MARK: - Colors (`android-toolbox/design/DESIGN.md`)

	static let bg = Color(hex: 0x0F0E0C)
	static let surface = Color(hex: 0x171613)
	static let raised = Color(hex: 0x24221E)
	static let raisedHover = Color(hex: 0x2D2A25)
	static let line = Color(hex: 0x2B2924)
	static let text = Color(hex: 0xEFE9DD)
	static let paper = Color(hex: 0xEFE9DD)
	static let dim = Color(hex: 0x8F897D)
	static let faint = Color(hex: 0x5C574E)
	static let accent = Color(hex: 0xFF5B23)
	static let accentHover = Color(hex: 0xFF6E3B)
	static let ink = Color(hex: 0x0F0E0C)

	static let bgNSColor = NSColor(red: 0x0F / 255.0, green: 0x0E / 255.0, blue: 0x0C / 255.0, alpha: 1.0)

	// MARK: - Spacing (4-pt scale)

	static let s1: CGFloat = 4
	static let s2: CGFloat = 8
	static let s3: CGFloat = 12
	static let s4: CGFloat = 16
	static let s5: CGFloat = 24
	static let s6: CGFloat = 32

	// MARK: - Radii (concentric: outer - inset = inner)

	static let rS: CGFloat = 6
	static let rM: CGFloat = 10
	static let rL: CGFloat = 20

	// MARK: - Typography (IBM Plex Sans + IBM Plex Mono)

	private static let sansFamily = "IBM Plex Sans"
	private static let monoFamily = "IBM Plex Mono"

	static let display = Font.custom(monoFamily, size: 38).weight(.semibold).monospacedDigit()
	static let title = Font.custom(sansFamily, size: 20).weight(.bold).monospacedDigit()
	static let body = Font.custom(sansFamily, size: 13.5).weight(.semibold).monospacedDigit()
	static let small = Font.custom(sansFamily, size: 12.5).weight(.medium).monospacedDigit()
	static let monoSmall = Font.custom(monoFamily, size: 12).weight(.medium).monospacedDigit()
	static let label = Font.custom(monoFamily, size: 10.5).weight(.semibold).monospacedDigit()

	static func registerFonts() {
		let bundle = resolveAppResourceBundle()
		let fontURLs: [URL]
		if let nested = bundle?.urls(forResourcesWithExtension: "ttf", subdirectory: "Fonts"), !nested.isEmpty {
			fontURLs = nested
		} else if let top = bundle?.urls(forResourcesWithExtension: "ttf", subdirectory: nil), !top.isEmpty {
			fontURLs = top
		} else {
			return
		}
		for url in fontURLs {
			CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
		}
	}

	private static func resolveAppResourceBundle() -> Bundle? {
		let bundleName = "Filmbox_FilmboxApp.bundle"
		let candidates: [URL?] = [
			Bundle.main.resourceURL?.appendingPathComponent(bundleName),
			Bundle.main.bundleURL.appendingPathComponent(bundleName),
			Bundle.main.executableURL?.deletingLastPathComponent().appendingPathComponent(bundleName),
		]
		for case let url? in candidates {
			if let found = Bundle(url: url) {
				return found
			}
		}
		// Only fall back to SwiftPM's Bundle.module when running via `swift run` (not packaged .app)
		if Bundle.main.bundleURL.pathExtension != "app" {
			return Bundle.module
		}
		return nil
	}
}

extension Color {
	init(hex: UInt32, opacity: Double = 1.0) {
		let r = Double((hex >> 16) & 0xFF) / 255.0
		let g = Double((hex >> 8) & 0xFF) / 255.0
		let b = Double(hex & 0xFF) / 255.0
		self.init(.sRGB, red: r, green: g, blue: b, opacity: opacity)
	}
}
