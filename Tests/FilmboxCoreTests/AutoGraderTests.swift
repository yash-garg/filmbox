@testable import FilmboxCore
import Foundation
import Testing

private func makeHistogram(meanBin: Int, highlightClipped: Bool = false) -> HistogramData {
	var bins = [Float](repeating: 0.05, count: 64)
	bins[min(63, max(0, meanBin))] = 1.0
	return HistogramData(
		red: bins, green: bins, blue: bins, luma: bins,
		shadowClipped: meanBin < 4,
		highlightClipped: highlightClipped
	)
}

@Test func autoGraderMapsPortraitsNightCoastAndSunsetToDistinctFilmLooks() {
	let portrait = AutoGrader.recommend(
		observations: [("person", 0.9)],
		hasFaces: true,
		histogram: makeHistogram(meanBin: 34)
	)
	#expect(portrait.look == .portra400)
	#expect(portrait.sceneLabel == "Portrait")

	let night = AutoGrader.recommend(
		observations: [("night", 0.85), ("cityscape", 0.7)],
		hasFaces: false,
		histogram: makeHistogram(meanBin: 12)
	)
	#expect(night.look == .cinestill800T)
	#expect(night.sceneLabel == "Night")

	let coast = AutoGrader.recommend(
		observations: [("ocean", 0.82), ("beach", 0.75)],
		hasFaces: false,
		histogram: makeHistogram(meanBin: 42, highlightClipped: true)
	)
	#expect(coast.look == .pacificBlues)
	#expect(coast.light.highlights < 0)

	let sunset = AutoGrader.recommend(
		observations: [("sunset", 0.88)],
		hasFaces: false,
		histogram: makeHistogram(meanBin: 32)
	)
	#expect(sunset.look == .kodakGold200)
}
