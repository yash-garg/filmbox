import AppKit
import CryptoKit
import FilmboxCore
import Foundation
import Observation

enum AppUpdateState: Equatable {
	case idle
	case checking
	case available(UpdateRelease)
	case downloading(UpdateRelease, progress: Double)
	case installing(UpdateRelease)
	case failed(String)
}

@MainActor
@Observable
final class AppUpdater {
	var state: AppUpdateState = .idle

	private var checkTask: Task<Void, Never>?
	private var installTask: Task<Void, Never>?

	private static let lastCheckKey = "Filmbox.updater.lastCheckDate"
	private static let skippedBuildKey = "Filmbox.updater.skippedBuildID"

	var isChecking: Bool {
		if case .checking = state { return true }
		return false
	}

	var isBusy: Bool {
		switch state {
		case .checking, .downloading, .installing: true
		case .idle, .available, .failed: false
		}
	}

	var localBuildInfo: LocalBuildInfo {
		let info = Bundle.main.infoDictionary
		let version = (info?["CFBundleShortVersionString"] as? String) ?? "0.1.0"
		let commit = info?["FilmboxBuildCommit"] as? String
		let dateString = info?["FilmboxBuildDate"] as? String
		let isoDate = dateString.flatMap { ISO8601DateFormatter().date(from: $0) }
		let bundleModDate: Date? = {
			guard let execURL = Bundle.main.executableURL,
			      let attrs = try? FileManager.default.attributesOfItem(atPath: execURL.path)
			else { return nil }
			return attrs[.modificationDate] as? Date
		}()
		return LocalBuildInfo(
			version: version,
			commitSHA: commit,
			buildDate: isoDate ?? bundleModDate
		)
	}

	func checkIfDueOnLaunch() {
		// Only auto-check when running as a packaged .app bundle
		guard Bundle.main.bundleURL.pathExtension == "app" else { return }
		let lastCheck = UserDefaults.standard.object(forKey: Self.lastCheckKey) as? Date
		guard UpdateChecker.shouldPerformAutomaticCheck(lastCheckDate: lastCheck) else { return }
		checkForUpdates(userInitiated: false)
	}

	func checkForUpdates(userInitiated: Bool, onUpToDate: (@MainActor () -> Void)? = nil) {
		guard !isBusy else { return }
		checkTask?.cancel()
		if userInitiated {
			state = .checking
		}

		let local = localBuildInfo
		let skipped = userInitiated ? nil : UserDefaults.standard.string(forKey: Self.skippedBuildKey)

		checkTask = Task { [weak self] in
			do {
				let release = try await Self.fetchLatestNightlyRelease()
				UserDefaults.standard.set(Date(), forKey: Self.lastCheckKey)

				guard !Task.isCancelled, let self else { return }
				if UpdateChecker.isUpdateAvailable(local: local, remote: release, skippedIdentifier: skipped) {
					state = .available(release)
				} else {
					state = .idle
					if userInitiated {
						onUpToDate?()
					}
				}
			} catch {
				guard !Task.isCancelled, let self else { return }
				FilmboxLog.updater.warning("Update check failed: \(error.localizedDescription, privacy: .public)")
				if userInitiated {
					state = .failed("Could not check for updates: \(error.localizedDescription)")
				} else if case .checking = state {
					state = .idle
				}
			}
		}
	}

	func dismissUpdate() {
		switch state {
		case let .available(release):
			UserDefaults.standard.set(release.identifier, forKey: Self.skippedBuildKey)
			state = .idle
		case .failed:
			state = .idle
		default:
			break
		}
	}

	func installAvailableUpdate(beforeRelaunch: @escaping @MainActor () -> Void) {
		guard case let .available(release) = state else { return }
		installTask?.cancel()
		state = .downloading(release, progress: 0)

		let targetAppURL = Bundle.main.bundleURL
		let currentPID = ProcessInfo.processInfo.processIdentifier

		installTask = Task { [weak self] in
			do {
				let stagingRoot = FileManager.default.temporaryDirectory
					.appendingPathComponent("FilmboxUpdate-\(UUID().uuidString)", isDirectory: true)
				try FileManager.default.createDirectory(at: stagingRoot, withIntermediateDirectories: true)

				let dmgURL = stagingRoot.appendingPathComponent(release.dmgFilename)
				try await Self.downloadFile(from: release.dmgURL, to: dmgURL) { [weak self] fraction in
					Task { @MainActor in
						guard let self else { return }
						if case .downloading = self.state {
							self.state = .downloading(release, progress: fraction)
						}
					}
				}

				guard !Task.isCancelled, let self else { return }
				state = .installing(release)

				// Verify SHA-256 against SHA256SUMS.txt if published with the release
				if let checksumsURL = release.checksumsURL {
					try await Self.verifySHA256(dmgURL: dmgURL, filename: release.dmgFilename, checksumsURL: checksumsURL)
				}

				// If running as a writable .app (e.g. /Applications/Filmbox.app), swap in-place and relaunch
				let parentDir = targetAppURL.deletingLastPathComponent()
				let canSwapInPlace = targetAppURL.pathExtension == "app"
					&& FileManager.default.isWritableFile(atPath: parentDir.path)

				if canSwapInPlace {
					let scriptURL = try await Task.detached(priority: .userInitiated) {
						try Self.extractAndPrepareSwapScript(
							dmgURL: dmgURL,
							stagingRoot: stagingRoot,
							targetAppURL: targetAppURL,
							currentPID: currentPID
						)
					}.value

					beforeRelaunch()
					try Self.launchDetachedSwapScript(at: scriptURL)
					NSApp.terminate(nil)
				} else {
					// Fallback for read-only volumes or dev builds: open the verified DMG directly
					NSWorkspace.shared.open(dmgURL)
					state = .idle
				}
			} catch {
				guard !Task.isCancelled, let self else { return }
				FilmboxLog.updater.error("Update install failed: \(error.localizedDescription, privacy: .public)")
				state = .failed("Update failed: \(error.localizedDescription)")
			}
		}
	}

	// MARK: - Networking & Verification

	private nonisolated static func fetchLatestNightlyRelease() async throws -> UpdateRelease {
		var request = URLRequest(url: UpdateChecker.nightlyReleaseAPIURL)
		request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
		request.setValue("Filmbox-macOS", forHTTPHeaderField: "User-Agent")
		request.cachePolicy = .reloadIgnoringLocalCacheData
		request.timeoutInterval = 15

		let (data, response) = try await URLSession.shared.data(for: request)
		if let http = response as? HTTPURLResponse, !(200 ... 299).contains(http.statusCode) {
			throw NSError(
				domain: "FilmboxUpdater",
				code: http.statusCode,
				userInfo: [NSLocalizedDescriptionKey: "GitHub returned HTTP \(http.statusCode)."]
			)
		}
		return try UpdateChecker.parseGitHubRelease(data: data)
	}

	private nonisolated static func downloadFile(
		from url: URL,
		to destination: URL,
		onProgress: @escaping @Sendable (Double) -> Void
	) async throws {
		let delegate = DownloadProgressDelegate(destination: destination, onProgress: onProgress)
		let session = URLSession(configuration: .ephemeral, delegate: delegate, delegateQueue: nil)
		defer { session.finishTasksAndInvalidate() }

		try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
			delegate.continuation = continuation
			var request = URLRequest(url: url)
			request.setValue("Filmbox-macOS", forHTTPHeaderField: "User-Agent")
			let task = session.downloadTask(with: request)
			task.resume()
		}
	}

	private nonisolated static func verifySHA256(dmgURL: URL, filename: String, checksumsURL: URL) async throws {
		var request = URLRequest(url: checksumsURL)
		request.setValue("Filmbox-macOS", forHTTPHeaderField: "User-Agent")
		request.cachePolicy = .reloadIgnoringLocalCacheData
		let (data, response) = try await URLSession.shared.data(for: request)
		if let http = response as? HTTPURLResponse, !(200 ... 299).contains(http.statusCode) {
			return
		}
		guard let text = String(data: data, encoding: .utf8),
		      let expected = UpdateChecker.parseExpectedSHA256(from: text, filename: filename)
		else {
			return
		}

		let actual = try await Task.detached(priority: .userInitiated) {
			try Self.sha256Hex(of: dmgURL)
		}.value

		guard actual.caseInsensitiveCompare(expected) == .orderedSame else {
			throw NSError(
				domain: "FilmboxUpdater",
				code: -2,
				userInfo: [NSLocalizedDescriptionKey: "Downloaded installer failed SHA-256 verification."]
			)
		}
	}

	private nonisolated static func sha256Hex(of fileURL: URL) throws -> String {
		let handle = try FileHandle(forReadingFrom: fileURL)
		defer { try? handle.close() }
		var hasher = SHA256()
		while let chunk = try handle.read(upToCount: 1_048_576), !chunk.isEmpty {
			hasher.update(data: chunk)
		}
		return hasher.finalize().map { String(format: "%02x", $0) }.joined()
	}

	// MARK: - DMG Extraction & Atomic Swap

	private nonisolated static func extractAndPrepareSwapScript(
		dmgURL: URL,
		stagingRoot: URL,
		targetAppURL: URL,
		currentPID: Int32
	) throws -> URL {
		let mountPoint = stagingRoot.appendingPathComponent("mount", isDirectory: true)
		try FileManager.default.createDirectory(at: mountPoint, withIntermediateDirectories: true)

		try runProcess(
			"/usr/bin/hdiutil",
			arguments: ["attach", "-nobrowse", "-readonly", "-quiet", "-mountpoint", mountPoint.path, dmgURL.path]
		)
		defer {
			_ = try? runProcess("/usr/bin/hdiutil", arguments: ["detach", "-quiet", "-force", mountPoint.path])
		}

		let mountedApp = mountPoint.appendingPathComponent("Filmbox.app", isDirectory: true)
		guard FileManager.default.fileExists(atPath: mountedApp.path) else {
			throw NSError(
				domain: "FilmboxUpdater",
				code: -3,
				userInfo: [NSLocalizedDescriptionKey: "Filmbox.app was not found inside the downloaded DMG."]
			)
		}

		let stagedApp = stagingRoot.appendingPathComponent("Filmbox.app", isDirectory: true)
		try runProcess("/usr/bin/ditto", arguments: [mountedApp.path, stagedApp.path])
		_ = try? runProcess("/usr/bin/xattr", arguments: ["-cr", stagedApp.path])

		let scriptURL = stagingRoot.appendingPathComponent("relaunch.sh")
		let targetPath = shellQuoted(targetAppURL.path)
		let backupPath = shellQuoted(targetAppURL.path + ".previous")
		let stagedPath = shellQuoted(stagedApp.path)
		let rootPath = shellQuoted(stagingRoot.path)

		let script = """
		#!/bin/sh
		set -e
		PID=\(currentPID)
		i=0
		while kill -0 "$PID" 2>/dev/null && [ "$i" -lt 150 ]; do
		  sleep 0.1
		  i=$((i + 1))
		done
		rm -rf \(backupPath)
		if [ -d \(targetPath) ]; then
		  mv \(targetPath) \(backupPath)
		fi
		if mv \(stagedPath) \(targetPath); then
		  rm -rf \(backupPath)
		else
		  if [ -d \(backupPath) ]; then
		    mv \(backupPath) \(targetPath)
		  fi
		  exit 1
		fi
		/usr/bin/xattr -cr \(targetPath) 2>/dev/null || true
		open -n \(targetPath)
		rm -rf \(rootPath)
		"""
		try script.write(to: scriptURL, atomically: true, encoding: .utf8)
		try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: scriptURL.path)
		return scriptURL
	}

	private nonisolated static func launchDetachedSwapScript(at scriptURL: URL) throws {
		let process = Process()
		process.executableURL = URL(fileURLWithPath: "/bin/sh")
		process.arguments = [scriptURL.path]
		process.standardInput = FileHandle.nullDevice
		process.standardOutput = FileHandle.nullDevice
		process.standardError = FileHandle.nullDevice
		try process.run()
	}

	@discardableResult
	private nonisolated static func runProcess(_ path: String, arguments: [String]) throws -> Int32 {
		let process = Process()
		process.executableURL = URL(fileURLWithPath: path)
		process.arguments = arguments
		let stderrPipe = Pipe()
		process.standardError = stderrPipe
		process.standardOutput = FileHandle.nullDevice
		try process.run()
		process.waitUntilExit()
		guard process.terminationStatus == 0 else {
			let errData = stderrPipe.fileHandleForReading.readDataToEndOfFile()
			let errMsg = String(data: errData, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines)
			throw NSError(
				domain: "FilmboxUpdater",
				code: Int(process.terminationStatus),
				userInfo: [NSLocalizedDescriptionKey: (errMsg?.isEmpty == false ? errMsg! : "\(path) exited with status \(process.terminationStatus)")]
			)
		}
		return process.terminationStatus
	}

	private nonisolated static func shellQuoted(_ value: String) -> String {
		"'" + value.replacingOccurrences(of: "'", with: "'\\''") + "'"
	}
}

private final class DownloadProgressDelegate: NSObject, URLSessionDownloadDelegate, @unchecked Sendable {
	let destination: URL
	let onProgress: @Sendable (Double) -> Void
	var continuation: CheckedContinuation<Void, Error>?
	private var didResume = false

	init(destination: URL, onProgress: @escaping @Sendable (Double) -> Void) {
		self.destination = destination
		self.onProgress = onProgress
	}

	func urlSession(
		_: URLSession,
		downloadTask _: URLSessionDownloadTask,
		didWriteData _: Int64,
		totalBytesWritten: Int64,
		totalBytesExpectedToWrite: Int64
	) {
		guard totalBytesExpectedToWrite > 0 else { return }
		let pct = min(max(Double(totalBytesWritten) / Double(totalBytesExpectedToWrite), 0), 1)
		onProgress(pct)
	}

	func urlSession(_: URLSession, downloadTask _: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
		do {
			if FileManager.default.fileExists(atPath: destination.path) {
				try FileManager.default.removeItem(at: destination)
			}
			try FileManager.default.moveItem(at: location, to: destination)
			finish(with: .success(()))
		} catch {
			finish(with: .failure(error))
		}
	}

	func urlSession(_: URLSession, task _: URLSessionTask, didCompleteWithError error: Error?) {
		if let error {
			finish(with: .failure(error))
		}
	}

	private func finish(with result: Result<Void, Error>) {
		guard !didResume else { return }
		didResume = true
		continuation?.resume(with: result)
		continuation = nil
	}
}
