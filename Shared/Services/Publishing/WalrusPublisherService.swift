import Foundation
import OSLog

/// Response from storing a blob via Walrus Publisher HTTP API
struct WalrusBlobResponse: Codable {
    let newlyCreated: NewlyCreatedBlob?
    let alreadyCertified: AlreadyCertifiedBlob?

    struct NewlyCreatedBlob: Codable {
        let blobObject: BlobObject
        let resourceOperation: ResourceOperation?
        let cost: Int?
    }

    struct AlreadyCertifiedBlob: Codable {
        let blobId: String
        let endEpoch: Int
    }

    struct BlobObject: Codable {
        let id: String
        let storedEpoch: Int
        let blobId: String
        let size: Int
        let erasureCodeType: String?
        let certifiedEpoch: Int?
        let storage: StorageInfo?
    }

    struct StorageInfo: Codable {
        let id: String
        let startEpoch: Int
        let endEpoch: Int
        let storageSize: Int
    }

    struct ResourceOperation: Codable {
        // Additional info about the storage operation
    }

    /// Get the blob ID from either response type
    var blobId: String? {
        newlyCreated?.blobObject.blobId ?? alreadyCertified?.blobId
    }
}

/// Error types for Walrus Publisher operations
enum WalrusPublisherError: Error, LocalizedError {
    case invalidURL
    case uploadFailed(String)
    case invalidResponse
    case networkError(Error)

    var errorDescription: String? {
        switch self {
        case .invalidURL:
            return "Invalid Walrus Publisher URL"
        case .uploadFailed(let message):
            return "Blob upload failed: \(message)"
        case .invalidResponse:
            return "Invalid response from Walrus Publisher"
        case .networkError(let error):
            return "Network error: \(error.localizedDescription)"
        }
    }
}

/// Service for storing blobs via Walrus Publisher HTTP API
/// This bypasses the walrus CLI and stores blobs directly via HTTP PUT
actor WalrusPublisherService {
    private let logger = Logger(subsystem: "com.walrus.notes-publisher", category: "WalrusPublisher")

    /// Publisher URLs for each network
    private func publisherURL(for network: SuiNetwork) -> String {
        network.walrusPublisherUrl
    }

    /// Aggregator URLs for reading blobs
    private func aggregatorURL(for network: SuiNetwork) -> String {
        network.walrusAggregatorUrl
    }

    // MARK: - Public API

    /// Store a blob and return its blob ID
    /// - Parameters:
    ///   - data: The data to store
    ///   - epochs: Number of epochs to store (default 5)
    ///   - network: Network to use (testnet/mainnet)
    /// - Returns: The blob ID
    func storeBlob(
        data: Data,
        epochs: Int = 5,
        network: SuiNetwork
    ) async throws -> String {
        let urlString = "\(publisherURL(for: network))/v1/blobs?epochs=\(epochs)"
        guard let url = URL(string: urlString) else {
            throw WalrusPublisherError.invalidURL
        }

        logger.info("Storing blob (\(data.count) bytes) to \(network.rawValue) for \(epochs) epochs")

        var request = URLRequest(url: url)
        request.httpMethod = "PUT"
        request.setValue("application/octet-stream", forHTTPHeaderField: "Content-Type")
        request.httpBody = data

        do {
            let (responseData, response) = try await URLSession.shared.data(for: request)

            guard let httpResponse = response as? HTTPURLResponse else {
                throw WalrusPublisherError.invalidResponse
            }

            let responseString = String(data: responseData, encoding: .utf8) ?? "Unable to decode"

            guard (200...299).contains(httpResponse.statusCode) else {
                logger.error("Upload failed with status \(httpResponse.statusCode): \(responseString)")
                throw WalrusPublisherError.uploadFailed("HTTP \(httpResponse.statusCode): \(responseString)")
            }

            let blobResponse = try JSONDecoder().decode(WalrusBlobResponse.self, from: responseData)

            guard let blobId = blobResponse.blobId else {
                logger.error("No blob ID in response: \(responseString)")
                throw WalrusPublisherError.invalidResponse
            }

            logger.info("Stored blob successfully: \(blobId)")
            return blobId

        } catch let error as WalrusPublisherError {
            throw error
        } catch {
            logger.error("Network error: \(error.localizedDescription)")
            throw WalrusPublisherError.networkError(error)
        }
    }

    /// Store a file and return its blob ID
    /// - Parameters:
    ///   - fileURL: URL to the file to store
    ///   - epochs: Number of epochs to store
    ///   - network: Network to use
    /// - Returns: The blob ID
    func storeFile(
        at fileURL: URL,
        epochs: Int = 5,
        network: SuiNetwork
    ) async throws -> String {
        let data = try Data(contentsOf: fileURL)
        return try await storeBlob(data: data, epochs: epochs, network: network)
    }

    /// Store multiple files and return their blob IDs
    /// - Parameters:
    ///   - files: Array of (path, data) tuples
    ///   - epochs: Number of epochs to store
    ///   - network: Network to use
    /// - Returns: Array of (path, blobId) tuples
    func storeFiles(
        _ files: [(path: String, data: Data)],
        epochs: Int = 5,
        network: SuiNetwork,
        progress: (@Sendable (Int, Int, String?) -> Void)? = nil
    ) async throws -> [(path: String, blobId: String)] {
        var results: [(path: String, blobId: String)] = []

        for (index, file) in files.enumerated() {
            logger.info("Storing \(file.path) (\(file.data.count) bytes)")
            let blobId = try await storeBlob(data: file.data, epochs: epochs, network: network)
            results.append((path: file.path, blobId: blobId))
            progress?(index + 1, files.count, blobId)
        }

        return results
    }

    /// Store all files from a directory
    /// - Parameters:
    ///   - directoryURL: URL to the directory
    ///   - epochs: Number of epochs to store
    ///   - network: Network to use
    /// - Returns: Array of (relativePath, blobId) tuples
    func storeDirectory(
        at directoryURL: URL,
        epochs: Int = 5,
        network: SuiNetwork,
        progress: (@Sendable (Int, Int, String?) -> Void)? = nil
    ) async throws -> [(path: String, blobId: String)] {
        let fileManager = FileManager.default

        // Get all files recursively
        guard let enumerator = fileManager.enumerator(
            at: directoryURL,
            includingPropertiesForKeys: [.isRegularFileKey],
            options: [.skipsHiddenFiles]
        ) else {
            throw WalrusPublisherError.invalidURL
        }

        var files: [(path: String, data: Data)] = []

        for case let fileURL as URL in enumerator {
            let resourceValues = try fileURL.resourceValues(forKeys: [.isRegularFileKey])
            guard resourceValues.isRegularFile == true else { continue }

            // Get relative path from directory
            let relativePath = fileURL.path.replacingOccurrences(
                of: directoryURL.path,
                with: ""
            )
            let normalizedPath = relativePath.hasPrefix("/") ? relativePath : "/\(relativePath)"

            let data = try Data(contentsOf: fileURL)
            files.append((path: normalizedPath, data: data))
        }

        logger.info("Found \(files.count) files to store")
        return try await storeFiles(files, epochs: epochs, network: network, progress: progress)
    }

    // MARK: - Blob Retrieval

    /// Get the URL to access a stored blob
    /// - Parameters:
    ///   - blobId: The blob ID
    ///   - network: Network to use
    /// - Returns: URL to access the blob
    func getBlobURL(blobId: String, network: SuiNetwork) -> URL? {
        return URL(string: "\(aggregatorURL(for: network))/v1/blobs/\(blobId)")
    }

    /// Read a stored blob
    /// - Parameters:
    ///   - blobId: The blob ID
    ///   - network: Network to use
    /// - Returns: The blob data
    func readBlob(blobId: String, network: SuiNetwork) async throws -> Data {
        guard let url = getBlobURL(blobId: blobId, network: network) else {
            throw WalrusPublisherError.invalidURL
        }

        let (data, response) = try await URLSession.shared.data(from: url)

        guard let httpResponse = response as? HTTPURLResponse,
              (200...299).contains(httpResponse.statusCode) else {
            throw WalrusPublisherError.invalidResponse
        }

        return data
    }
}
