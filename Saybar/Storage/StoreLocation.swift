import Foundation

/// Where notes live on disk: the app's folder in Application Support.
enum StoreLocation {
    static let databaseFileName = "Notes.sqlite"

    static func directory() throws -> URL {
        let base = try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
        let folder = Bundle.main.bundleIdentifier ?? "Saybar"
        let directory = base.appending(path: folder, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory
    }

    static func databaseURL() throws -> URL {
        try directory().appending(path: databaseFileName, directoryHint: .notDirectory)
    }
}
