import Combine
import Foundation
import Observation
import Sparkle

@MainActor
@Observable
final class SparkleUpdater: NSObject, SPUUpdaterDelegate, SPUStandardUserDriverDelegate {
	var canCheckForUpdates: Bool = false
	var availableVersion: String?
	var isBannerDismissed: Bool = false

	var onWillRelaunch: (@MainActor () -> Void)?

	private var controller: SPUStandardUpdaterController?
	private var canCheckCancellable: AnyCancellable?

	override init() {
		super.init()
		// Only start Sparkle when running inside a packaged .app bundle
		guard Bundle.main.bundleURL.pathExtension == "app" else { return }

		let controller = SPUStandardUpdaterController(
			startingUpdater: true,
			updaterDelegate: self,
			userDriverDelegate: self
		)
		self.controller = controller
		canCheckForUpdates = controller.updater.canCheckForUpdates
		canCheckCancellable = controller.updater
			.publisher(for: \.canCheckForUpdates)
			.receive(on: DispatchQueue.main)
			.sink { [weak self] canCheck in
				self?.canCheckForUpdates = canCheck
			}
	}

	func checkForUpdates() {
		isBannerDismissed = false
		controller?.checkForUpdates(nil)
	}

	func dismissBanner() {
		isBannerDismissed = true
	}

	// MARK: - SPUStandardUserDriverDelegate (Gentle Scheduled Reminders)

	nonisolated var supportsGentleScheduledUpdateReminders: Bool {
		true
	}

	nonisolated func standardUserDriverShouldHandleShowingScheduledUpdate(
		_: SUAppcastItem,
		andInImmediateFocus _: Bool
	) -> Bool {
		// Suppress Sparkle's modal popup on background checks; show Filmbox's in-app header bar instead
		false
	}

	nonisolated func standardUserDriverWillHandleShowingUpdate(
		_ handleShowingUpdate: Bool,
		forUpdate update: SUAppcastItem,
		state _: SPUUserUpdateState
	) {
		let version = update.displayVersionString
		FilmboxLog.updater.info("Update available: \(version, privacy: .public) (modal=\(handleShowingUpdate))")
		guard !handleShowingUpdate else { return }
		Task { @MainActor [weak self] in
			self?.availableVersion = version
			self?.isBannerDismissed = false
		}
	}

	nonisolated func standardUserDriverDidReceiveUserAttention(forUpdate _: SUAppcastItem) {
		Task { @MainActor [weak self] in
			self?.isBannerDismissed = true
		}
	}

	nonisolated func standardUserDriverWillFinishUpdateSession() {
		Task { @MainActor [weak self] in
			self?.availableVersion = nil
			self?.isBannerDismissed = false
		}
	}

	// MARK: - SPUUpdaterDelegate

	nonisolated func updaterDidNotFindUpdate(_: SPUUpdater) {
		Task { @MainActor [weak self] in
			self?.availableVersion = nil
		}
	}

	nonisolated func updaterWillRelaunchApplication(_: SPUUpdater) {
		FilmboxLog.updater.info("Sparkle relaunching application; flushing pending edits")
		// Flush synchronously before Sparkle terminates the process
		if Thread.isMainThread {
			MainActor.assumeIsolated {
				onWillRelaunch?()
			}
		} else {
			DispatchQueue.main.sync {
				MainActor.assumeIsolated {
					onWillRelaunch?()
				}
			}
		}
	}
}
