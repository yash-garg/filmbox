import OSLog

enum FilmboxLog {
	static let workspace = Logger(subsystem: "com.yash.filmbox", category: "workspace")
	static let preview = Logger(subsystem: "com.yash.filmbox", category: "preview")
	static let export = Logger(subsystem: "com.yash.filmbox", category: "export")
	static let vision = Logger(subsystem: "com.yash.filmbox", category: "vision")
	static let updater = Logger(subsystem: "com.yash.filmbox", category: "updater")
}
