import Darwin
import Foundation

final class FolderWatcher: @unchecked Sendable {
	private var source: DispatchSourceFileSystemObject?
	private var fileDescriptor: Int32 = -1

	init?(url: URL, onChange: @escaping @Sendable () -> Void) {
		let fd = open(url.path, O_EVTONLY)
		guard fd >= 0 else { return nil }
		fileDescriptor = fd

		let src = DispatchSource.makeFileSystemObjectSource(
			fileDescriptor: fd,
			eventMask: [.write, .rename, .delete],
			queue: DispatchQueue.global(qos: .utility)
		)
		src.setEventHandler(handler: onChange)
		src.setCancelHandler {
			close(fd)
		}
		source = src
		src.resume()
	}

	func stop() {
		source?.cancel()
		source = nil
		fileDescriptor = -1
	}

	deinit {
		stop()
	}
}
