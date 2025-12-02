import Foundation
import OSLog

/// Result of publishing a site
struct SitePublishResult {
    let siteObjectId: String
    let siteURL: String
    let transactionDigest: String
    let resourceCount: Int
    let totalSize: Int
}

/// Error types for site publishing
enum SitePublishError: Error, LocalizedError {
    case notAuthenticated
    case noZkProof
    case blobStorageFailed(String)
    case transactionFailed(String)
    case missingSessionData

    var errorDescription: String? {
        switch self {
        case .notAuthenticated:
            return "Not authenticated. Please sign in first."
        case .noZkProof:
            return "Could not obtain zkLogin proof"
        case .blobStorageFailed(let message):
            return "Failed to store blob: \(message)"
        case .transactionFailed(let message):
            return "Transaction failed: \(message)"
        case .missingSessionData:
            return "Missing session data for signing"
        }
    }
}

/// Progress events emitted during publishing
enum SitePublishProgress: Sendable {
    case uploading(current: Int, total: Int, path: String?)
    case signing
    case executing
}

/// Orchestrates the complete site publishing flow:
/// 1. Store site files as Walrus blobs via HTTP API
/// 2. Build Walrus Site transaction via Node.js bridge
/// 3. Sign transaction with zkLogin
/// 4. Execute transaction on Sui
actor SitePublisherService {
    private let walrusPublisher = WalrusPublisherService()
    private let suiBridge = SuiBridgeService()
    private let logger = Logger(subsystem: "com.walrus.notes-publisher", category: "SitePublisher")

    // MARK: - Public API

    /// Publish a directory as a Walrus Site
    /// - Parameters:
    ///   - directoryURL: URL to the directory containing site files
    ///   - siteName: Name for the site
    ///   - epochs: Number of epochs to store blobs
    ///   - network: Network to publish to
    ///   - enokiService: EnokiService for authentication
    /// - Returns: Result of publishing
    func publishSite(
        directoryURL: URL,
        siteName: String,
        epochs: Int = 5,
        network: SuiNetwork,
        enokiService: EnokiService,
        walrusPackageId: String? = nil,
        progressHandler: (@Sendable (SitePublishProgress) -> Void)? = nil
    ) async throws -> SitePublishResult {
        // 1. Verify authentication
        guard await enokiService.isAuthenticated,
              let address = await enokiService.address else {
            throw SitePublishError.notAuthenticated
        }

        logger.info("Publishing site '\(siteName)' for address \(address)")

        // 2. Store all files as Walrus blobs
        logger.info("Storing site files as Walrus blobs...")
        let resources: [(path: String, blobId: String)]
        do {
            resources = try await walrusPublisher.storeDirectory(
                at: directoryURL,
                epochs: epochs,
                network: network,
                progress: { current, total, path in
                    progressHandler?(.uploading(current: current, total: total, path: path))
                }
            )
        } catch {
            throw SitePublishError.blobStorageFailed(error.localizedDescription)
        }

        logger.info("Stored \(resources.count) files as blobs")

        // 3. Get zkProof for signing
        logger.info("Getting zkLogin proof...")
        let zkProof: ZkProofResponse
        do {
            zkProof = try await enokiService.getZkProof()
        } catch {
            throw SitePublishError.noZkProof
        }

        // 4. Get session data for signing
        guard let sessionData = await enokiService.getSessionData() else {
            throw SitePublishError.missingSessionData
        }

        // 5. Build create site transaction
        logger.info("Building create site transaction...")
        let txResponse = try await suiBridge.buildCreateSiteTx(
            network: network,
            senderAddress: address,
            siteName: siteName,
            resources: resources,
            walrusPackageId: walrusPackageId
        )

        // 6. Sign transaction with zkLogin
        logger.info("Signing transaction with zkLogin...")
        progressHandler?(.signing)
        let signedTx = try await suiBridge.signTransaction(
            txBytes: txResponse.txBytes,
            ephemeralPrivateKey: sessionData.ephemeralPrivateKey,
            zkProof: zkProof,
            maxEpoch: sessionData.maxEpoch,
            userSalt: sessionData.salt,
            jwt: sessionData.jwt
        )

        // 7. Execute transaction
        logger.info("Executing transaction...")
        progressHandler?(.executing)
        let execResult = try await suiBridge.executeTransaction(
            network: network,
            txBytes: signedTx.txBytes,
            signature: signedTx.signature
        )

        guard execResult.status == "success" else {
            throw SitePublishError.transactionFailed(execResult.errors ?? "Unknown error")
        }

        // 8. Get created site object ID
        let siteObjectId = extractSiteObjectId(from: execResult) ?? ""

        // 9. Compute total size
        let totalSize = try await computeTotalSize(directoryURL: directoryURL)

        // 10. Generate site URL
        let siteURL = generateSiteURL(siteObjectId: siteObjectId, network: network)

        logger.info("Site published successfully: \(siteURL)")

        return SitePublishResult(
            siteObjectId: siteObjectId,
            siteURL: siteURL,
            transactionDigest: execResult.digest,
            resourceCount: resources.count,
            totalSize: totalSize
        )
    }

    /// Update an existing Walrus Site
    /// - Parameters:
    ///   - siteObjectId: ID of the existing site
    ///   - directoryURL: URL to the new site files
    ///   - epochs: Number of epochs to store new blobs
    ///   - network: Network
    ///   - enokiService: EnokiService for authentication
    /// - Returns: Result of update
    func updateSite(
        siteObjectId: String,
        directoryURL: URL,
        epochs: Int = 5,
        network: SuiNetwork,
        enokiService: EnokiService,
        walrusPackageId: String? = nil,
        progressHandler: (@Sendable (SitePublishProgress) -> Void)? = nil
    ) async throws -> SitePublishResult {
        guard await enokiService.isAuthenticated,
              let address = await enokiService.address else {
            throw SitePublishError.notAuthenticated
        }

        logger.info("Updating site \(siteObjectId)")

        // Store files
        let resources = try await walrusPublisher.storeDirectory(
            at: directoryURL,
            epochs: epochs,
            network: network,
            progress: { current, total, path in
                progressHandler?(.uploading(current: current, total: total, path: path))
            }
        )

        // Get zkProof
        let zkProof = try await enokiService.getZkProof()
        guard let sessionData = await enokiService.getSessionData() else {
            throw SitePublishError.missingSessionData
        }

        // Build update transaction
        let txResponse = try await suiBridge.buildUpdateSiteTx(
            network: network,
            senderAddress: address,
            siteObjectId: siteObjectId,
            resources: resources,
            walrusPackageId: walrusPackageId
        )

        // Sign
        progressHandler?(.signing)
        let signedTx = try await suiBridge.signTransaction(
            txBytes: txResponse.txBytes,
            ephemeralPrivateKey: sessionData.ephemeralPrivateKey,
            zkProof: zkProof,
            maxEpoch: sessionData.maxEpoch,
            userSalt: sessionData.salt,
            jwt: sessionData.jwt
        )

        // Execute
        progressHandler?(.executing)
        let execResult = try await suiBridge.executeTransaction(
            network: network,
            txBytes: signedTx.txBytes,
            signature: signedTx.signature
        )

        guard execResult.status == "success" else {
            throw SitePublishError.transactionFailed(execResult.errors ?? "Unknown error")
        }

        let totalSize = try await computeTotalSize(directoryURL: directoryURL)
        let siteURL = generateSiteURL(siteObjectId: siteObjectId, network: network)

        return SitePublishResult(
            siteObjectId: siteObjectId,
            siteURL: siteURL,
            transactionDigest: execResult.digest,
            resourceCount: resources.count,
            totalSize: totalSize
        )
    }

    // MARK: - Helper Methods

    private func computeTotalSize(directoryURL: URL) async throws -> Int {
        let fileManager = FileManager.default
        var totalSize = 0

        guard let enumerator = fileManager.enumerator(
            at: directoryURL,
            includingPropertiesForKeys: [.fileSizeKey],
            options: [.skipsHiddenFiles]
        ) else {
            return 0
        }

        while let fileURL = enumerator.nextObject() as? URL {
            let resourceValues = try fileURL.resourceValues(forKeys: [.fileSizeKey])
            totalSize += resourceValues.fileSize ?? 0
        }

        return totalSize
    }

    private func generateSiteURL(siteObjectId: String, network: SuiNetwork) -> String {
        // Walrus Sites use base36-encoded object IDs in the URL
        let subdomain = base36Subdomain(from: siteObjectId)
        guard !subdomain.isEmpty else { return siteObjectId }
        switch network {
        case .testnet:
            return "https://\(subdomain).walrus.site"
        case .mainnet:
            return "https://\(subdomain).wal.app"
        case .localnet:
            return "https://\(subdomain).localhost"
        }
    }

    private func extractSiteObjectId(from execResult: ExecuteTxResponse) -> String? {
        // Prefer objects with a site type if available
        if let match = execResult.createdObjects?
            .first(where: { ($0.objectType ?? "").lowercased().contains("site") })?
            .objectId {
            return match
        }
        return execResult.createdObjects?.first?.objectId
    }

    /// Convert a hex Sui object ID to base36 for Walrus URLs
    private func base36Subdomain(from objectId: String) -> String {
        let hex = objectId.hasPrefix("0x") ? String(objectId.dropFirst(2)) : objectId
        guard let converted = hexToBase36(hex) else { return hex }
        return converted
    }

    /// Manual big-number hex -> base36 conversion (no BigInt dependency)
    private func hexToBase36(_ hex: String) -> String? {
        let digits = Array(hex.lowercased()).compactMap { char -> Int? in
            switch char {
            case "0"..."9":
                return Int(String(char))
            case "a"..."f":
                guard let scalar = char.unicodeScalars.first else { return nil }
                let aScalarValue: UInt32 = 97 // Unicode scalar for "a"
                return 10 + Int(scalar.value - aScalarValue)
            default:
                return nil
            }
        }
        guard !digits.isEmpty else { return nil }

        var current = digits
        var output: [Int] = []

        // Repeated division algorithm to convert from base16 to base36
        while !current.isEmpty {
            var quotient: [Int] = []
            var remainder = 0
            for digit in current {
                let value = remainder * 16 + digit
                let q = value / 36
                remainder = value % 36
                if !quotient.isEmpty || q != 0 {
                    quotient.append(q)
                }
            }
            output.append(remainder)
            current = quotient
        }

        let alphabet = Array("0123456789abcdefghijklmnopqrstuvwxyz")
        return String(output.reversed().compactMap { idx in
            guard idx < alphabet.count else { return nil }
            return alphabet[idx]
        })
    }
}
