import Foundation

public struct LocalBuildInfo: Equatable, Sendable {
	public let version: String
	public let commitSHA: String?
	public let buildDate: Date?

	public init(version: String, commitSHA: String?, buildDate: Date?) {
		self.version = version
		self.commitSHA = commitSHA
		self.buildDate = buildDate
	}
}

public struct UpdateRelease: Equatable, Sendable {
	public let tagName: String
	public let title: String
	public let commitSHA: String?
	public let publishedAt: Date?
	public let dmgURL: URL
	public let dmgFilename: String
	public let dmgSizeBytes: Int64
	public let checksumsURL: URL?
	public let releasePageURL: URL

	public var shortSHA: String? {
		guard let commitSHA, !commitSHA.isEmpty else { return nil }
		return String(commitSHA.prefix(7))
	}

	public var identifier: String {
		if let commitSHA, !commitSHA.isEmpty {
			return commitSHA.lowercased()
		}
		if let publishedAt {
			return ISO8601DateFormatter().string(from: publishedAt)
		}
		return "\(tagName)-\(dmgFilename)"
	}

	public init(
		tagName: String,
		title: String,
		commitSHA: String?,
		publishedAt: Date?,
		dmgURL: URL,
		dmgFilename: String,
		dmgSizeBytes: Int64,
		checksumsURL: URL?,
		releasePageURL: URL
	) {
		self.tagName = tagName
		self.title = title
		self.commitSHA = commitSHA
		self.publishedAt = publishedAt
		self.dmgURL = dmgURL
		self.dmgFilename = dmgFilename
		self.dmgSizeBytes = dmgSizeBytes
		self.checksumsURL = checksumsURL
		self.releasePageURL = releasePageURL
	}
}

public enum UpdateCheckerError: Error, LocalizedError, Equatable {
	case invalidPayload
	case missingDMGAsset

	public var errorDescription: String? {
		switch self {
		case .invalidPayload: "Could not read release information from GitHub."
		case .missingDMGAsset: "No macOS installer (.dmg) was found in the latest nightly release."
		}
	}
}

public enum UpdateChecker {
	public static let nightlyReleaseAPIURL = URL(
		string: "https://api.github.com/repos/yash-garg/filmbox/releases/tags/nightly"
	)!

	public static let defaultCheckInterval: TimeInterval = 24 * 60 * 60

	public static func shouldPerformAutomaticCheck(
		lastCheckDate: Date?,
		now: Date = Date(),
		interval: TimeInterval = defaultCheckInterval
	) -> Bool {
		guard let lastCheckDate else { return true }
		return now.timeIntervalSince(lastCheckDate) >= interval
	}

	public static func parseGitHubRelease(data: Data) throws -> UpdateRelease {
		let decoded: GitHubReleasePayload
		do {
			decoded = try JSONDecoder().decode(GitHubReleasePayload.self, from: data)
		} catch {
			throw UpdateCheckerError.invalidPayload
		}

		guard let dmgAsset = decoded.assets.first(where: { $0.name.lowercased().hasSuffix(".dmg") }),
		      let dmgURL = URL(string: dmgAsset.browserDownloadURL),
		      let releasePageURL = URL(string: decoded.htmlURL)
		else {
			throw UpdateCheckerError.missingDMGAsset
		}

		let checksumsURL = decoded.assets
			.first(where: { $0.name.uppercased().contains("SHA256") })
			.flatMap { URL(string: $0.browserDownloadURL) }

		let date = parseISO8601(dmgAsset.updatedAt) ?? parseISO8601(decoded.publishedAt)
		let commitSHA = extractCommitSHA(from: decoded.body)

		return UpdateRelease(
			tagName: decoded.tagName,
			title: decoded.name.isEmpty ? "Nightly Build" : decoded.name,
			commitSHA: commitSHA,
			publishedAt: date,
			dmgURL: dmgURL,
			dmgFilename: dmgAsset.name,
			dmgSizeBytes: dmgAsset.size,
			checksumsURL: checksumsURL,
			releasePageURL: releasePageURL
		)
	}

	public static func isUpdateAvailable(
		local: LocalBuildInfo,
		remote: UpdateRelease,
		skippedIdentifier: String? = nil
	) -> Bool {
		if let skippedIdentifier, !skippedIdentifier.isEmpty,
		   skippedIdentifier.caseInsensitiveCompare(remote.identifier) == .orderedSame
		{
			return false
		}

		// Never prompt to "update" to a nightly build older than this local build
		if let localDate = local.buildDate, let remoteDate = remote.publishedAt,
		   remoteDate <= localDate.addingTimeInterval(60)
		{
			return false
		}

		if let localSHA = normalizedSHA(local.commitSHA),
		   let remoteSHA = normalizedSHA(remote.commitSHA)
		{
			if localSHA == remoteSHA || localSHA.hasPrefix(remoteSHA) || remoteSHA.hasPrefix(localSHA) {
				return false
			}
			return true
		}

		if let localDate = local.buildDate, let remoteDate = remote.publishedAt {
			return remoteDate > localDate.addingTimeInterval(60)
		}

		return remote.commitSHA != nil
	}

	public static func parseExpectedSHA256(from checksumsText: String, filename: String) -> String? {
		for rawLine in checksumsText.split(whereSeparator: \.isNewline) {
			let parts = rawLine.split(whereSeparator: \.isWhitespace)
			guard parts.count >= 2 else { continue }
			let hash = String(parts[0]).lowercased()
			let file = String(parts[1]).trimmingCharacters(in: CharacterSet(charactersIn: "*"))
			guard hash.count == 64, hash.allSatisfy(\.isHexDigit) else { continue }
			if file == filename || file.hasSuffix("/\(filename)") {
				return hash
			}
		}
		return nil
	}

	public static func extractCommitSHA(from body: String?) -> String? {
		guard let body, !body.isEmpty else { return nil }
		// Match 40-char git commit SHA (e.g. `4691a4d...`) in release notes
		let pattern = #"\b[0-9a-fA-F]{40}\b"#
		if let range = body.range(of: pattern, options: .regularExpression) {
			return String(body[range]).lowercased()
		}
		return nil
	}

	private static func normalizedSHA(_ value: String?) -> String? {
		guard let value else { return nil }
		let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
		return trimmed.isEmpty ? nil : trimmed
	}

	private static func parseISO8601(_ string: String?) -> Date? {
		guard let string, !string.isEmpty else { return nil }
		let withFraction = ISO8601DateFormatter()
		withFraction.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
		if let date = withFraction.date(from: string) {
			return date
		}
		return ISO8601DateFormatter().date(from: string)
	}
}

private struct GitHubReleasePayload: Decodable {
	let tagName: String
	let name: String
	let body: String?
	let htmlURL: String
	let publishedAt: String?
	let assets: [GitHubAssetPayload]

	enum CodingKeys: String, CodingKey {
		case tagName = "tag_name"
		case name
		case body
		case htmlURL = "html_url"
		case publishedAt = "published_at"
		case assets
	}
}

private struct GitHubAssetPayload: Decodable {
	let name: String
	let size: Int64
	let updatedAt: String?
	let browserDownloadURL: String

	enum CodingKeys: String, CodingKey {
		case name
		case size
		case updatedAt = "updated_at"
		case browserDownloadURL = "browser_download_url"
	}
}
