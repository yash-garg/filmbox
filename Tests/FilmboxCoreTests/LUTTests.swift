@testable import FilmboxCore
import Foundation
import Testing

@Test func allBuiltInFujifilmLUTsProduceValidDistinct33Cubes() {
	#expect(FujifilmLUTs.cube(for: .original) == nil)
	let nonOriginal = BuiltInLook.allCases.filter { $0 != .original }
	#expect(nonOriginal.count >= 16)

	var signatures: Set<Data> = []
	for look in nonOriginal {
		let cube = FujifilmLUTs.cube(for: look)
		#expect(cube != nil)
		guard let cube else { continue }
		#expect(cube.dimension == 33)
		#expect(cube.rgbaFloatData.count == 33 * 33 * 33 * 4 * MemoryLayout<Float>.size)
		let floats = cube.rgbaFloatData.withUnsafeBytes { Array($0.bindMemory(to: Float.self)) }
		#expect(floats.allSatisfy { $0.isFinite && $0 >= 0 && $0 <= 1 })
		signatures.insert(cube.rgbaFloatData)
	}
	#expect(signatures.count == nonOriginal.count)
}

@Test func cubeParserParsesValid2x2x2AndRejectsMalformed() throws {
	let valid = """
	# Comment line
	TITLE "Test LUT"
	LUT_3D_SIZE 2
	0.0 0.0 0.0
	1.0 0.0 0.0
	0.0 1.0 0.0
	1.0 1.0 0.0
	0.0 0.0 1.0
	1.0 0.0 1.0
	0.0 1.0 1.0
	1.0 1.0 1.0
	"""
	let cube = try CubeParser.parse(valid, fallbackTitle: "Fallback")
	#expect(cube.dimension == 2)
	#expect(cube.title == "Test LUT")
	#expect(cube.rgbaFloatData.count == 8 * 4 * MemoryLayout<Float>.size)

	#expect(throws: CubeParserError.self) {
		_ = try CubeParser.parse("LUT_3D_SIZE 2\n0 0 0\n", fallbackTitle: "Bad")
	}

	#expect(throws: CubeParserError.unsupportedSize(65)) {
		_ = try CubeParser.parse("LUT_3D_SIZE 65\n", fallbackTitle: "TooBig")
	}
}

@Test func customLookIDMatchesByFileNameRegardlessOfTitle() {
	let a = LookID.custom(name: "Fuji Eternal", fileName: "eternal.cube")
	let b = LookID.custom(name: "eternal", fileName: "eternal.cube")
	#expect(a == b)
	#expect(a.hashValue == b.hashValue)
}

@Test func cubeExporterRoundTripsCleanlyThroughCubeParser() throws {
	let original = try #require(FujifilmLUTs.cube(for: .classicChrome))
	let text = CubeExporter.serialize(original)
	let parsed = try CubeParser.parse(text, fallbackTitle: "Fallback")
	#expect(parsed.dimension == original.dimension)
	#expect(parsed.title == original.title)
	#expect(parsed.rgbaFloatData.count == original.rgbaFloatData.count)
}
