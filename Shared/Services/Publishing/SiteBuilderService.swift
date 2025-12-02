import Foundation

/// Result of a site-builder publish operation
struct PublishResult: Sendable {
    let siteObjectId: String
    let blobIds: [String]
    let url: String
}

/// Errors from site-builder operations
enum SiteBuilderError: Error, LocalizedError {
    case cliNotFound
    case publishFailed(String)
    case updateFailed(String)
    case invalidOutput(String)

    var errorDescription: String? {
        switch self {
        case .cliNotFound:
            return "site-builder CLI not found. Please ensure it's bundled with the app."
        case .publishFailed(let message):
            return "Publish failed: \(message)"
        case .updateFailed(let message):
            return "Update failed: \(message)"
        case .invalidOutput(let message):
            return "Invalid output: \(message)"
        }
    }
}

/// Service for interacting with the walrus-sites site-builder CLI
actor SiteBuilderService {

    /// Path to the bundled site-builder CLI
    private var cliPath: String {
        // Check bundled resources first (for .app bundle)
        if let bundledPath = Bundle.main.path(forResource: "site-builder", ofType: nil) {
            return bundledPath
        }

        // Check the Resources directory relative to the source (for development)
        let sourceResourcesPath = URL(fileURLWithPath: #file)
            .deletingLastPathComponent() // Publishing
            .deletingLastPathComponent() // Services
            .appendingPathComponent("Resources")
            .appendingPathComponent("site-builder")
            .path

        if FileManager.default.fileExists(atPath: sourceResourcesPath) {
            return sourceResourcesPath
        }

        // Check common installation locations
        let commonPaths = [
            NSHomeDirectory() + "/projects/notes-blog/apps/notes-publisher/Shared/Resources/site-builder",
            "/usr/local/bin/site-builder",
            "/opt/homebrew/bin/site-builder",
            NSHomeDirectory() + "/.cargo/bin/site-builder"
        ]

        for path in commonPaths {
            if FileManager.default.fileExists(atPath: path) {
                return path
            }
        }

        // Default to assuming it's in PATH
        return "site-builder"
    }

    /// Publish a new site to Walrus
    /// - Parameters:
    ///   - directory: URL to the directory containing the site files
    ///   - network: The Sui network to use
    /// - Returns: PublishResult with site object ID and URL
    func publish(directory: URL, network: SuiNetwork) async throws -> PublishResult {
        let args = [
            "publish",
            directory.path,
            "--network", network.rawValue
        ]

        let output = try await runSiteBuilder(args: args)
        return try parsePublishOutput(output)
    }

    /// Update an existing site on Walrus
    /// - Parameters:
    ///   - directory: URL to the directory containing the updated site files
    ///   - siteObjectId: The Sui object ID of the existing site
    ///   - network: The Sui network to use
    func update(directory: URL, siteObjectId: String, network: SuiNetwork) async throws {
        let args = [
            "update",
            directory.path,
            "--object-id", siteObjectId,
            "--network", network.rawValue
        ]

        _ = try await runSiteBuilder(args: args)
    }

    // MARK: - Private

    private func runSiteBuilder(args: [String]) async throws -> String {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: cliPath)
        process.arguments = args

        let outputPipe = Pipe()
        let errorPipe = Pipe()
        process.standardOutput = outputPipe
        process.standardError = errorPipe

        do {
            try process.run()
            process.waitUntilExit()
        } catch {
            throw SiteBuilderError.cliNotFound
        }

        let outputData = outputPipe.fileHandleForReading.readDataToEndOfFile()
        let errorData = errorPipe.fileHandleForReading.readDataToEndOfFile()

        let output = String(data: outputData, encoding: .utf8) ?? ""
        let errorOutput = String(data: errorData, encoding: .utf8) ?? ""

        if process.terminationStatus != 0 {
            let message = errorOutput.isEmpty ? output : errorOutput
            throw SiteBuilderError.publishFailed(message.trimmingCharacters(in: .whitespacesAndNewlines))
        }

        return output
    }

    private func parsePublishOutput(_ output: String) throws -> PublishResult {
        // Parse the site-builder output to extract relevant info
        // Expected output format varies, but typically includes:
        // - Site object ID
        // - Blob IDs
        // - Final URL

        var siteObjectId: String?
        var blobIds: [String] = []
        var siteUrl: String?

        let lines = output.components(separatedBy: .newlines)
        for line in lines {
            // Look for object ID (0x followed by hex)
            if line.contains("object") || line.contains("Object"),
               let match = line.range(of: "0x[a-fA-F0-9]+", options: .regularExpression) {
                siteObjectId = String(line[match])
            }

            // Look for blob IDs
            if line.contains("blob") || line.contains("Blob"),
               let match = line.range(of: "[a-zA-Z0-9]{43,}", options: .regularExpression) {
                blobIds.append(String(line[match]))
            }

            // Look for URL
            if line.contains("walrus.site") || line.contains("wal.app"),
               let match = line.range(of: "https?://[^\\s]+", options: .regularExpression) {
                siteUrl = String(line[match])
            }
        }

        guard let objectId = siteObjectId else {
            throw SiteBuilderError.invalidOutput("Could not find site object ID in output")
        }

        let url = siteUrl ?? "https://\(objectId).walrus.site"

        return PublishResult(
            siteObjectId: objectId,
            blobIds: blobIds,
            url: url
        )
    }
}
