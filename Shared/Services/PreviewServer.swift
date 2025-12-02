import Foundation
import OSLog

/// Provides file:// URLs for previewing generated sites in WKWebView
/// No HTTP server needed - WKWebView can load local files directly
actor PreviewServer {
    private let logger = Logger(subsystem: "com.walrus.notes-publisher", category: "PreviewServer")

    private var servedDirectory: URL?
    private var indexFileURL: URL?

    static let shared = PreviewServer()

    /// The URL to access the preview (file:// URL to index.html)
    var previewURL: URL? {
        indexFileURL
    }

    /// Set up serving a directory by returning a file:// URL
    /// - Parameter directory: The directory containing the generated site
    /// - Returns: The file:// URL to the index.html
    @discardableResult
    func start(servingDirectory directory: URL) async throws -> URL {
        servedDirectory = directory

        // Find the index.html file
        let indexFile = directory.appendingPathComponent("index.html")

        guard FileManager.default.fileExists(atPath: indexFile.path) else {
            logger.error("index.html not found at: \(indexFile.path)")
            throw PreviewServerError.failedToStart
        }

        indexFileURL = indexFile
        logger.info("Preview ready at: \(indexFile.path)")

        return indexFile
    }

    /// Clear the preview
    func stop() async {
        indexFileURL = nil
        servedDirectory = nil
    }

    /// Check if preview is available
    var isRunning: Bool {
        indexFileURL != nil && FileManager.default.fileExists(atPath: indexFileURL?.path ?? "")
    }

    /// Get the base directory for the preview (needed for WKWebView access)
    var baseDirectory: URL? {
        servedDirectory
    }

    /// Restart with the same directory
    func restart() async throws -> URL? {
        guard let directory = servedDirectory else {
            return nil
        }
        return try await start(servingDirectory: directory)
    }

}

enum PreviewServerError: Error, LocalizedError {
    case failedToStart

    var errorDescription: String? {
        switch self {
        case .failedToStart:
            return "Failed to start preview server"
        }
    }
}
