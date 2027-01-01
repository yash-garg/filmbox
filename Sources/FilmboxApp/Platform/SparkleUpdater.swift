import Combine
import Foundation
import Observation
import Sparkle

@MainActor
@Observable
final class SparkleUpdater: NSObject, SPUUpdaterDelegate {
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
			userDriverDelegate: nil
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

	// MARK: - SPUUpdaterDelegate

	nonisolated func updater(_: SPUUpdater, didFindValidUpdate item: SUAppcastItem) {
		let version = item.displayVersionString
		Task { @MainActor [weak self] in
			self?.availableVersion = version
			self?.isBannerDismissed = false
		}
	}

	nonisolated func updaterDidNotFindUpdate(_: SPUUpdater) {
		Task { @MainActor [weak self] in
			self?.availableVersion = nil
		}
	}

	nonisolated func updaterWillRelaunchApplication(_: SPUUpdater) {
		Task { @MainActor [weak self] in
			self?.onWillRelaunch?()
		}
	}
}
