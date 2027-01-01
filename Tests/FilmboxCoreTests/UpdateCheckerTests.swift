import FilmboxCore
import Foundation
import Testing

@Test func parseGitHubNightlyReleaseExtractsCommitDMGAndChecksums() throws {
	let json = """
	{
	  "tag_name": "nightly",
	  "name": "Nightly Build",
	  "body": "Automated rolling build from `main` (`0e8297ba1234567890abcdef1234567890abcdef`).",
	  "html_url": "https://github.com/yash-garg/filmbox/releases/tag/nightly",
	  "published_at": "2027-01-02T10:00:00Z",
	  "assets": [
	    {
	      "name": "Filmbox-nightly-macos-arm64.dmg",
	      "size": 12345678,
	      "updated_at": "2027-01-02T10:05:00Z",
	      "browser_download_url": "https://github.com/yash-garg/filmbox/releases/download/nightly/Filmbox-nightly-macos-arm64.dmg"
	    },
	    {
	      "name": "SHA256SUMS.txt",
	      "size": 98,
	      "updated_at": "2027-01-02T10:05:01Z",
	      "browser_download_url": "https://github.com/yash-garg/filmbox/releases/download/nightly/SHA256SUMS.txt"
	    }
	  ]
	}
	"""

	let release = try UpdateChecker.parseGitHubRelease(data: Data(json.utf8))
	#expect(release.tagName == "nightly")
	#expect(release.commitSHA == "0e8297ba1234567890abcdef1234567890abcdef")
	#expect(release.shortSHA == "0e8297b")
	#expect(release.dmgFilename == "Filmbox-nightly-macos-arm64.dmg")
	#expect(release.dmgSizeBytes == 12_345_678)
	#expect(release.checksumsURL?.lastPathComponent == "SHA256SUMS.txt")
}

@Test func updateAvailabilityDetectsNewerCommitAndSkipsSameOrOlderBuild() throws {
	let now = Date(timeIntervalSince1970: 1_800_000_000)
	let older = now.addingTimeInterval(-3600)
	let newer = now.addingTimeInterval(3600)

	let remote = try UpdateRelease(
		tagName: "nightly",
		title: "Nightly Build",
		commitSHA: "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb",
		publishedAt: now,
		dmgURL: #require(URL(string: "https://example.com/Filmbox-nightly-macos-arm64.dmg")),
		dmgFilename: "Filmbox-nightly-macos-arm64.dmg",
		dmgSizeBytes: 1000,
		checksumsURL: nil,
		releasePageURL: #require(URL(string: "https://example.com/release"))
	)

	// Older local commit + older build date -> update available
	let olderLocal = LocalBuildInfo(
		version: "0.1.0",
		commitSHA: "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa",
		buildDate: older
	)
	#expect(UpdateChecker.isUpdateAvailable(local: olderLocal, remote: remote))

	// Same commit -> no update
	let sameLocal = LocalBuildInfo(
		version: "0.1.0",
		commitSHA: "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb",
		buildDate: older
	)
	#expect(!UpdateChecker.isUpdateAvailable(local: sameLocal, remote: remote))

	// Newer local dev build -> do not prompt to downgrade to older nightly
	let newerLocal = LocalBuildInfo(
		version: "0.1.0",
		commitSHA: "cccccccccccccccccccccccccccccccccccccccc",
		buildDate: newer
	)
	#expect(!UpdateChecker.isUpdateAvailable(local: newerLocal, remote: remote))

	// Skipped build identifier -> suppressed
	#expect(!UpdateChecker.isUpdateAvailable(
		local: olderLocal,
		remote: remote,
		skippedIdentifier: remote.identifier
	))
}

@Test func parseExpectedSHA256MatchesFilename() {
	let hash = "3333e13f706a50ae7cfce74e4a5ae7c3fab3f41a210f2870e0c9fa9b27e902af"
	let text = "\(hash)  Filmbox-nightly-macos-arm64.dmg\n"
	#expect(UpdateChecker.parseExpectedSHA256(from: text, filename: "Filmbox-nightly-macos-arm64.dmg") == hash)
	#expect(UpdateChecker.parseExpectedSHA256(from: text, filename: "other.dmg") == nil)
}

@Test func automaticCheckRunsOncePerDay() {
	let now = Date(timeIntervalSince1970: 1_800_000_000)
	#expect(UpdateChecker.shouldPerformAutomaticCheck(lastCheckDate: nil, now: now))
	#expect(!UpdateChecker.shouldPerformAutomaticCheck(lastCheckDate: now.addingTimeInterval(-3600), now: now))
	#expect(UpdateChecker.shouldPerformAutomaticCheck(lastCheckDate: now.addingTimeInterval(-90000), now: now))
}
