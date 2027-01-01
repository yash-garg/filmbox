import CoreGraphics
import CoreText
import Foundation

public struct ExportCaptionParts: Equatable, Sendable {
	public let left: String?
	public let right: String?

	public var isEmpty: Bool {
		(left?.isEmpty ?? true) && (right?.isEmpty ?? true)
	}
}

public enum ExportBorderRenderer {
	public static func captionParts(for metadata: PhotoMetadata) -> ExportCaptionParts {
		var leftItems: [String] = []
		if let camera = metadata.camera, !camera.isEmpty {
			leftItems.append(camera)
		}
		if let lens = metadata.lens, !lens.isEmpty {
			leftItems.append(lens)
		}

		var rightItems: [String] = []
		if let focal = metadata.focalLength { rightItems.append(focal.replacingOccurrences(of: " mm", with: "mm")) }
		if let aperture = metadata.aperture { rightItems.append(aperture) }
		if let shutter = metadata.shutterSpeed { rightItems.append(shutter.replacingOccurrences(of: " s", with: "s")) }
		if let iso = metadata.iso { rightItems.append(iso) }

		return ExportCaptionParts(
			left: leftItems.isEmpty ? nil : leftItems.joined(separator: "  ·  "),
			right: rightItems.isEmpty ? nil : rightItems.joined(separator: "   ")
		)
	}

	public static func apply(
		to image: CGImage,
		style: ExportBorderStyle,
		caption: ExportCaptionParts?,
		colorSpace: CGColorSpace
	) -> CGImage? {
		guard style != .none else { return image }

		let imgW = image.width
		let imgH = image.height
		let shortEdge = Double(min(imgW, imgH))
		let hasCaption = !(caption?.isEmpty ?? true)
		let bottomPad = hasCaption
			? max(44, Int((shortEdge * 0.068).rounded()))
			: max(28, Int((shortEdge * 0.055).rounded()))

		let outW = imgW
		let outH = imgH + bottomPad

		guard let ctx = CGContext(
			data: nil,
			width: outW,
			height: outH,
			bitsPerComponent: 8,
			bytesPerRow: 0,
			space: colorSpace,
			bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
		) else {
			return nil
		}

		// Fill bottom strip background
		let bg = backgroundColor(for: style)
		ctx.setFillColor(red: bg.r, green: bg.g, blue: bg.b, alpha: 1.0)
		ctx.fill(CGRect(x: 0, y: 0, width: outW, height: outH))

		// Draw photo full-bleed on top, left, and right above the bottom strip
		let photoRect = CGRect(x: 0, y: bottomPad, width: imgW, height: imgH)
		ctx.draw(image, in: photoRect)

		// Quiet Corner Split EXIF strip (left: camera · lens, right: exposure specs)
		if let caption, !caption.isEmpty {
			let sideInset = max(20.0, Double(imgW) * 0.030)
			let sansSize = max(11.0, min(36.0, Double(bottomPad) * 0.23))
			let monoSize = max(10.5, min(33.0, Double(bottomPad) * 0.21))

			let primaryInk = primaryCaptionColor(for: style, colorSpace: colorSpace)
			let secondaryInk = secondaryCaptionColor(for: style, colorSpace: colorSpace)

			if let leftText = caption.left, !leftText.isEmpty {
				let font = CTFontCreateWithName("IBM Plex Sans" as CFString, sansSize, nil)
				drawLine(
					leftText,
					font: font,
					color: primaryInk,
					kern: sansSize * 0.02,
					in: ctx,
					x: CGFloat(sideInset),
					stripHeight: CGFloat(bottomPad),
					alignRight: false
				)
			}

			if let rightText = caption.right, !rightText.isEmpty {
				let font = CTFontCreateWithName("IBMPlexMono-Medium" as CFString, monoSize, nil)
				drawLine(
					rightText,
					font: font,
					color: secondaryInk,
					kern: monoSize * 0.03,
					in: ctx,
					x: CGFloat(outW) - CGFloat(sideInset),
					stripHeight: CGFloat(bottomPad),
					alignRight: true
				)
			}
		}

		return ctx.makeImage()
	}

	private static func drawLine(
		_ text: String,
		font: CTFont,
		color: CGColor,
		kern: Double,
		in ctx: CGContext,
		x: CGFloat,
		stripHeight: CGFloat,
		alignRight: Bool
	) {
		let attrs: [NSAttributedString.Key: Any] = [
			NSAttributedString.Key(kCTFontAttributeName as String): font,
			NSAttributedString.Key(kCTForegroundColorAttributeName as String): color,
			NSAttributedString.Key(kCTKernAttributeName as String): kern,
		]
		let line = CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: attrs))
		var ascent: CGFloat = 0
		var descent: CGFloat = 0
		var leading: CGFloat = 0
		let width = CGFloat(CTLineGetTypographicBounds(line, &ascent, &descent, &leading))

		let drawX = alignRight ? (x - width) : x
		let drawY = (stripHeight - (ascent + descent)) / 2.0 + descent
		ctx.textMatrix = .identity
		ctx.textPosition = CGPoint(x: drawX, y: drawY)
		CTLineDraw(line, ctx)
	}

	private static func backgroundColor(for style: ExportBorderStyle) -> (r: CGFloat, g: CGFloat, b: CGFloat) {
		switch style {
		case .none, .white: (1.0, 1.0, 1.0)
		case .warmPaper: (0.949, 0.925, 0.882) // #F2ECE1
		case .obsidian: (0.078, 0.075, 0.067) // #141311
		}
	}

	private static func primaryCaptionColor(for style: ExportBorderStyle, colorSpace: CGColorSpace) -> CGColor {
		switch style {
		case .obsidian:
			CGColor(colorSpace: colorSpace, components: [0.937, 0.914, 0.867, 0.78])!
		case .none, .white, .warmPaper:
			CGColor(colorSpace: colorSpace, components: [0.14, 0.13, 0.12, 0.72])!
		}
	}

	private static func secondaryCaptionColor(for style: ExportBorderStyle, colorSpace: CGColorSpace) -> CGColor {
		switch style {
		case .obsidian:
			CGColor(colorSpace: colorSpace, components: [0.937, 0.914, 0.867, 0.48])!
		case .none, .white, .warmPaper:
			CGColor(colorSpace: colorSpace, components: [0.14, 0.13, 0.12, 0.48])!
		}
	}
}
