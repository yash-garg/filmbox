import Foundation

public enum CubeExporter {
	public static func serialize(_ cube: ColorCube) -> String {
		var lines: [String] = []
		let count = cube.dimension * cube.dimension * cube.dimension
		lines.reserveCapacity(count + 5)
		lines.append("# Exported by Filmbox")
		lines.append("TITLE \"\(cube.title)\"")
		lines.append("LUT_3D_SIZE \(cube.dimension)")
		lines.append("DOMAIN_MIN 0.0 0.0 0.0")
		lines.append("DOMAIN_MAX 1.0 1.0 1.0")

		cube.rgbaFloatData.withUnsafeBytes { raw in
			let floats = raw.bindMemory(to: Float.self)
			var i = 0
			while i + 3 < floats.count {
				let r = floats[i]
				let g = floats[i + 1]
				let b = floats[i + 2]
				lines.append(String(format: "%.6f %.6f %.6f", r, g, b))
				i += 4
			}
		}
		return lines.joined(separator: "\n") + "\n"
	}

	public static func write(_ cube: ColorCube, to url: URL) throws {
		let text = serialize(cube)
		try Data(text.utf8).write(to: url, options: .atomic)
	}
}
