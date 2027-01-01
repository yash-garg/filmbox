import Combine
import Foundation
import Observation
import Sparkle

@MainActor
@Observable
final class SparkleUpdater: NSObject, SPUUpdaterDelegate {
	var canCheckForUpdates: Bool = false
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
		controller?.checkForUpdates(nil)
	}

	// MARK: - SPUUpdaterDelegate

	nonisolated func updaterWillRelaunchApplication(_: SPUUpdater) {
		FilmboxLog.updater.info("Sparkle relaunching application; flushing pending edits")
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
