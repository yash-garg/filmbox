import CoreGraphics
import CoreText
import Foundation

public enum ExportBorderRenderer {
	public static func captionText(for metadata: PhotoMetadata) -> String? {
		var parts: [String] = []
		if let camera = metadata.camera, !camera.isEmpty {
			parts.append(camera)
		}
		if let focal = metadata.focalLength { parts.append(focal) }
		if let aperture = metadata.aperture { parts.append(aperture) }
		if let shutter = metadata.shutterSpeed { parts.append(shutter) }
		if let iso = metadata.iso { parts.append(iso) }
		return parts.isEmpty ? nil : parts.joined(separator: "  ·  ")
	}

	public static func apply(
		to image: CGImage,
		style: ExportBorderStyle,
		caption: String?,
		colorSpace: CGColorSpace
	) -> CGImage? {
		guard style != .none else { return image }

		let imgW = image.width
		let imgH = image.height
		let shortEdge = Double(min(imgW, imgH))
		let sidePad = max(16, Int((shortEdge * 0.048).rounded()))
		let hasCaption = (caption?.isEmpty == false)
		let bottomPad = hasCaption ? max(sidePad * 2, Int((shortEdge * 0.105).rounded())) : sidePad

		let outW = imgW + sidePad * 2
		let outH = imgH + sidePad + bottomPad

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

		// Fill gallery frame background
		let bg = backgroundColor(for: style)
		ctx.setFillColor(red: bg.r, green: bg.g, blue: bg.b, alpha: 1.0)
		ctx.fill(CGRect(x: 0, y: 0, width: outW, height: outH))

		// Draw photo cleanly above bottom margin (CoreGraphics origin is bottom-left)
		let photoRect = CGRect(x: sidePad, y: bottomPad, width: imgW, height: imgH)
		ctx.draw(image, in: photoRect)

		// Optional centered EXIF caption in bottom margin
		if let caption, !caption.isEmpty {
			let fontSize = max(12.0, min(42.0, Double(bottomPad) * 0.24))
			let font = CTFontCreateWithName("IBMPlexMono-Medium" as CFString, fontSize, nil)
			let textColor = captionColor(for: style, colorSpace: colorSpace)
			let attrs: [NSAttributedString.Key: Any] = [
				NSAttributedString.Key(kCTFontAttributeName as String): font,
				NSAttributedString.Key(kCTForegroundColorAttributeName as String): textColor,
				NSAttributedString.Key(kCTKernAttributeName as String): fontSize * 0.04,
			]
			let attrStr = NSAttributedString(string: caption, attributes: attrs)
			let line = CTLineCreateWithAttributedString(attrStr)
			var ascent: CGFloat = 0
			var descent: CGFloat = 0
			var leading: CGFloat = 0
			let lineWidth = CGFloat(CTLineGetTypographicBounds(line, &ascent, &descent, &leading))

			let textX = (CGFloat(outW) - lineWidth) / 2.0
			let textY = (CGFloat(bottomPad) - (ascent + descent)) / 2.0 + descent
			ctx.textMatrix = .identity
			ctx.textPosition = CGPoint(x: max(CGFloat(sidePad), textX), y: textY)
			CTLineDraw(line, ctx)
		}

		return ctx.makeImage()
	}

	private static func backgroundColor(for style: ExportBorderStyle) -> (r: CGFloat, g: CGFloat, b: CGFloat) {
		switch style {
		case .none, .white: (1.0, 1.0, 1.0)
		case .warmPaper: (0.949, 0.925, 0.882) // #F2ECE1
		case .obsidian: (0.078, 0.075, 0.067) // #141311
		}
	}

	private static func captionColor(for style: ExportBorderStyle, colorSpace: CGColorSpace) -> CGColor {
		switch style {
		case .obsidian:
			CGColor(colorSpace: colorSpace, components: [0.78, 0.75, 0.70, 0.85])!
		case .none, .white, .warmPaper:
			CGColor(colorSpace: colorSpace, components: [0.22, 0.20, 0.18, 0.78])!
		}
	}
}
