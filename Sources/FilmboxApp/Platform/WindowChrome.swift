import AppKit
import SwiftUI

struct WindowDragArea: NSViewRepresentable {
	func makeNSView(context _: Context) -> NSView {
		DragView()
	}

	func updateNSView(_: NSView, context _: Context) {}

	private final class DragView: NSView {
		override var mouseDownCanMoveWindow: Bool { true }

		override func mouseDown(with event: NSEvent) {
			window?.performDrag(with: event)
		}
	}
}

struct WindowChromeAccessor: NSViewRepresentable {
	let titlebarHeight: CGFloat
	@Binding var isFullScreen: Bool

	func makeCoordinator() -> Coordinator {
		Coordinator(titlebarHeight: titlebarHeight, onFullScreenChanged: { full in
			isFullScreen = full
		})
	}

	func makeNSView(context: Context) -> NSView {
		let view = NSView(frame: .zero)
		DispatchQueue.main.async {
			if let window = view.window {
				context.coordinator.attach(to: window)
			}
		}
		return view
	}

	func updateNSView(_ nsView: NSView, context: Context) {
		context.coordinator.onFullScreenChanged = { full in
			isFullScreen = full
		}
		if let window = nsView.window {
			context.coordinator.attach(to: window)
		}
	}

	static func dismantleNSView(_: NSView, coordinator: Coordinator) {
		coordinator.detach()
	}

	@MainActor
	final class Coordinator: NSObject {
		let titlebarHeight: CGFloat
		var onFullScreenChanged: (Bool) -> Void
		private weak var window: NSWindow?
		private var observers: [NSObjectProtocol] = []

		init(titlebarHeight: CGFloat, onFullScreenChanged: @escaping (Bool) -> Void) {
			self.titlebarHeight = titlebarHeight
			self.onFullScreenChanged = onFullScreenChanged
		}

		func detach() {
			for obs in observers {
				NotificationCenter.default.removeObserver(obs)
			}
			observers.removeAll()
		}

		func attach(to window: NSWindow) {
			if self.window === window {
				centerTrafficLights(in: window)
				return
			}
			self.window = window
			window.titlebarAppearsTransparent = true
			window.titleVisibility = .hidden
			window.isMovableByWindowBackground = true
			window.backgroundColor = ToolboxTheme.bgNSColor
			onFullScreenChanged(window.styleMask.contains(.fullScreen))

			let names: [Notification.Name] = [
				NSWindow.didResizeNotification,
				NSWindow.didEndLiveResizeNotification,
				NSWindow.didExitFullScreenNotification,
				NSWindow.didBecomeKeyNotification,
			]
			for name in names {
				let obs = NotificationCenter.default.addObserver(
					forName: name,
					object: window,
					queue: .main
				) { [weak self, weak window] _ in
					Task { @MainActor in
						if let window {
							self?.centerTrafficLights(in: window)
						}
					}
				}
				observers.append(obs)
			}

			let enterObs = NotificationCenter.default.addObserver(
				forName: NSWindow.willEnterFullScreenNotification,
				object: window,
				queue: .main
			) { [weak self] _ in
				Task { @MainActor in
					self?.onFullScreenChanged(true)
				}
			}
			let exitObs = NotificationCenter.default.addObserver(
				forName: NSWindow.willExitFullScreenNotification,
				object: window,
				queue: .main
			) { [weak self, weak window] _ in
				Task { @MainActor in
					self?.onFullScreenChanged(false)
					if let window {
						self?.centerTrafficLights(in: window)
					}
				}
			}
			observers.append(enterObs)
			observers.append(exitObs)

			centerTrafficLights(in: window)
		}

		private func centerTrafficLights(in window: NSWindow) {
			let buttonTypes: [NSWindow.ButtonType] = [.closeButton, .miniaturizeButton, .zoomButton]
			guard let closeBtn = window.standardWindowButton(.closeButton),
			      let titlebarView = closeBtn.superview
			else {
				return
			}

			var containerFrame = titlebarView.frame
			if let superview = titlebarView.superview {
				containerFrame.size.height = titlebarHeight
				containerFrame.origin.y = superview.bounds.height - titlebarHeight
				titlebarView.frame = containerFrame
			}

			let btnH = closeBtn.frame.height
			let centeredY = ((titlebarHeight - btnH) / 2.0).rounded()
			let xs: [CGFloat] = [18, 38, 58]

			for (idx, type) in buttonTypes.enumerated() {
				guard let btn = window.standardWindowButton(type) else { continue }
				var f = btn.frame
				f.origin.x = xs[idx]
				f.origin.y = centeredY
				btn.frame = f
			}
		}
	}
}
