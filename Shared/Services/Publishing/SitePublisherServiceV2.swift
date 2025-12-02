import Foundation
import OSLog

/// Result of publishing a site (V2)
struct SitePublishResultV2 {
    let siteObjectId: String
    let base36Id: String
    let siteURL: String?  // null if no public portal (testnet)
    let localPortalURL: String  // Always available for local testing
    let transactionDigests: [String]
    let resourceCount: Int
    let totalSize: Int
    let storedBlobs: Int
    let portalNote: String?  // Helpful note about portal access
}

/// Error types for site publishing (V2)
enum SitePublishErrorV2: Error, LocalizedError {
    case notAuthenticated
    case noZkProof
    case indexingFailed(String)
    case storageFailed(String)
    case transactionBuildFailed(String)
    case signingFailed(String)
    case executionFailed(String)
    case missingSessionData

    var errorDescription: String? {
        switch self {
        case .notAuthenticated:
            return "Not authenticated. Please sign in first."
        case .noZkProof:
            return "Could not obtain zkLogin proof"
        case .indexingFailed(let message):
            return "Failed to index site: \(message)"
        case .storageFailed(let message):
            return "Failed to store blobs: \(message)"
        case .transactionBuildFailed(let message):
            return "Failed to build transaction: \(message)"
        case .signingFailed(let message):
            return "Failed to sign transaction: \(message)"
        case .executionFailed(let message):
            return "Transaction execution failed: \(message)"
        case .missingSessionData:
            return "Missing session data for signing"
        }
    }
}

/// Progress events emitted during publishing (V2)
enum SitePublishProgressV2: Sendable {
    case indexing
    case uploading(current: Int, total: Int, bytes: Int)
    case buildingTransaction(index: Int, total: Int)
    case signing(index: Int, total: Int)
    case executing(index: Int, total: Int)
    case complete
}

/// Orchestrates the complete site publishing flow using the new Walrus Sites SDK:
/// 1. Index site files with resource hashes
/// 2. Store resources as quilts to Walrus
/// 3. Build site transaction(s) via SDK
/// 4. Sign transaction(s) with zkLogin
/// 5. Execute transaction(s) on Sui
actor SitePublisherServiceV2 {
    private let sdk = WalrusSitesSDKBridge()
    private let suiBridge = SuiBridgeService()
    private let logger = Logger(subsystem: "com.walrus.notes-publisher", category: "SitePublisherV2")

    // MARK: - Public API

    /// Publish a directory as a Walrus Site
    func publishSite(
        directoryURL: URL,
        siteName: String,
        epochs: Int = 5,
        permanent: Bool = false,
        network: SuiNetwork,
        enokiService: EnokiService,
        existingSiteObjectId: String? = nil,
        progressHandler: (@Sendable (SitePublishProgressV2) -> Void)? = nil
    ) async throws -> SitePublishResultV2 {
        let normalizedExistingSiteId: String?
        if let existingSiteObjectId, !existingSiteObjectId.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            normalizedExistingSiteId = existingSiteObjectId.trimmingCharacters(in: .whitespacesAndNewlines)
        } else {
            normalizedExistingSiteId = nil
        }

        // 1. Verify authentication
        guard await enokiService.isAuthenticated,
              let address = await enokiService.address else {
            throw SitePublishErrorV2.notAuthenticated
        }

        logger.info("Publishing site '\(siteName)' for address \(address)")

        let wsResourcesPath = directoryURL.appendingPathComponent("ws-resources.json")
        let wsPathArgument = FileManager.default.fileExists(atPath: wsResourcesPath.path) ? wsResourcesPath.path : nil

        // 2. Index site files
        progressHandler?(.indexing)
        if let wsPathArgument {
            logger.info("Indexing site files at \(directoryURL.path, privacy: .public) with ws-resources: \(wsPathArgument, privacy: .public)")
        } else {
            logger.info("Indexing site files at \(directoryURL.path, privacy: .public) (no ws-resources.json found)")
        }

        let indexResult: BuildIndexResponse
        do {
            indexResult = try await sdk.buildIndex(
                directory: directoryURL.path,
                wsResourcesPath: wsPathArgument,
                listDirectory: false
            )
        } catch {
            // Try to surface ws-resources contents to aid debugging
            var wsSnippet = ""
            if let wsPathArgument,
               let wsData = try? Data(contentsOf: URL(fileURLWithPath: wsPathArgument)),
               let wsString = String(data: wsData, encoding: .utf8) {
                wsSnippet = " ws-resources.json snippet: \(wsString.prefix(400))"
            }
            throw SitePublishErrorV2.indexingFailed("\(error.localizedDescription) (dir: \(directoryURL.path))\(wsSnippet)")
        }

        logger.info("Indexed \(indexResult.fileCount) files, \(indexResult.totalSize) bytes")

        // 3. Store resources as quilts
        progressHandler?(.uploading(current: 0, total: indexResult.fileCount, bytes: 0))
        logger.info("Storing files to Walrus...")

        let storeResult: StoreQuiltsResponse
        do {
            storeResult = try await sdk.storeQuilts(
                directory: directoryURL.path,
                epochs: epochs,
                permanent: permanent,
                skipQuilts: false,
                network: network
            )
        } catch {
            throw SitePublishErrorV2.storageFailed(error.localizedDescription)
        }

        progressHandler?(.uploading(
            current: storeResult.resources.count,
            total: indexResult.fileCount,
            bytes: indexResult.totalSize
        ))

        logger.info("Stored \(storeResult.resources.count) resources")

        // Merge index + storage results into SDK resource payloads
        let mergedResources = try mergeResources(indexResult: indexResult, storedResources: storeResult.resources)
        let resolvedSiteName = indexResult.siteName?.isEmpty == false ? indexResult.siteName! : siteName
        let metadata = indexResult.metadata
        logger.info("Merged \(mergedResources.count) resources for Walrus SDK")

        // 4. Build transactions (create or update)
        let txBytesList: [String]
        let totalTransactions: Int
        if let siteIdForUpdate = normalizedExistingSiteId {
            progressHandler?(.buildingTransaction(index: 1, total: 1))
            logger.info("Building update transaction for site \(siteIdForUpdate)...")

            let resourceOps = mergedResources.map { resource in
                ["type": "created", "resource": resource]
            }

            let updateResponse: BuildUpdateTxResponse
            do {
                updateResponse = try await sdk.buildUpdateTransaction(
                    siteObjectId: siteIdForUpdate,
                    resourceOps: resourceOps,
                    routeOps: nil,
                    newMetadata: metadata,
                    newName: resolvedSiteName,
                    senderAddress: address,
                    network: network
                )
            } catch {
                throw SitePublishErrorV2.transactionBuildFailed(error.localizedDescription)
            }

            txBytesList = updateResponse.transactionBytes
            totalTransactions = updateResponse.transactionCount
        } else {
            progressHandler?(.buildingTransaction(index: 1, total: 1))
            logger.info("Building create site transaction...")

            let createResponse: BuildCreateTxResponse
            do {
                createResponse = try await sdk.buildCreateTransaction(
                    resources: mergedResources,
                    siteName: resolvedSiteName,
                    senderAddress: address,
                    metadata: metadata,
                    network: network
                )
            } catch {
                throw SitePublishErrorV2.transactionBuildFailed(error.localizedDescription)
            }

            txBytesList = [createResponse.transactionBytes]
            totalTransactions = createResponse.transactionCount
        }

        logger.info("Built \(totalTransactions) transaction(s)")

        // 5. Get zkProof for signing
        logger.info("Getting zkLogin proof...")
        let zkProof: ZkProofResponse
        do {
            zkProof = try await enokiService.getZkProof()
        } catch {
            throw SitePublishErrorV2.noZkProof
        }

        // 6. Get session data for signing
        guard let sessionData = await enokiService.getSessionData() else {
            throw SitePublishErrorV2.missingSessionData
        }

        // 7/8. Sign and execute all transactions sequentially
        var digests: [String] = []
        var createdObjects: [ExecuteTxResponse.CreatedObject] = []

        for (idx, txBytes) in txBytesList.enumerated() {
            progressHandler?(.signing(index: idx + 1, total: txBytesList.count))
            logger.info("Signing transaction \(idx + 1)/\(txBytesList.count)...")

            let signedTx: SignTxResponse
            do {
                signedTx = try await suiBridge.signTransaction(
                    txBytes: txBytes,
                    ephemeralPrivateKey: sessionData.ephemeralPrivateKey,
                    zkProof: zkProof,
                    maxEpoch: sessionData.maxEpoch,
                    userSalt: sessionData.salt,
                    jwt: sessionData.jwt
                )
            } catch {
                throw SitePublishErrorV2.signingFailed(error.localizedDescription)
            }

            progressHandler?(.executing(index: idx + 1, total: txBytesList.count))
            logger.info("Executing transaction \(idx + 1)/\(txBytesList.count)...")

            let execResult: ExecuteTxResponse
            do {
                execResult = try await suiBridge.executeTransaction(
                    network: network,
                    txBytes: signedTx.txBytes,
                    signature: signedTx.signature
                )
            } catch {
                throw SitePublishErrorV2.executionFailed(error.localizedDescription)
            }

            guard execResult.status == "success" else {
                throw SitePublishErrorV2.executionFailed(execResult.errors ?? "Unknown error")
            }

            digests.append(execResult.digest)
            if let objects = execResult.createdObjects {
                createdObjects.append(contentsOf: objects)
            }
        }

        // 9. Resolve site object ID
        let siteObjectId: String
        if let siteIdForUpdate = normalizedExistingSiteId {
            siteObjectId = siteIdForUpdate
        } else if let createdId = extractSiteObjectId(from: ExecuteTxResponse(digest: digests.first ?? "", status: "success", createdObjects: createdObjects, errors: nil)) {
            siteObjectId = createdId
        } else {
            throw SitePublishErrorV2.executionFailed("Could not determine created site object ID")
        }

        // 10. Get site URL
        let urlResponse = try await sdk.getSiteURL(objectId: siteObjectId, network: network)

        progressHandler?(.complete)

        if let url = urlResponse.url {
            logger.info("Site published successfully: \(url)")
        } else {
            logger.info("Site published successfully. Object ID: \(siteObjectId)")
            if let note = urlResponse.note {
                logger.info("Note: \(note)")
            }
        }

        return SitePublishResultV2(
            siteObjectId: siteObjectId,
            base36Id: urlResponse.base36,
            siteURL: urlResponse.url,
            localPortalURL: urlResponse.localPortalUrl,
            transactionDigests: digests,
            resourceCount: storeResult.resources.count,
            totalSize: indexResult.totalSize,
            storedBlobs: storeResult.resources.count,
            portalNote: urlResponse.note
        )
    }

    /// Estimate publishing cost without actually publishing
    func estimateCost(
        directoryURL: URL,
        epochs: Int = 5,
        network: SuiNetwork
    ) async throws -> EstimateCostResponse {
        return try await sdk.estimateCost(
            directory: directoryURL.path,
            epochs: epochs,
            network: network
        )
    }

    /// Get site URL from object ID
    func getSiteURL(
        objectId: String,
        network: SuiNetwork
    ) async throws -> String? {
        let response = try await sdk.getSiteURL(objectId: objectId, network: network)
        return response.url
    }

    /// Convert hex object ID to base36
    func hexToBase36(_ hex: String) async throws -> String {
        let response = try await sdk.convert(hex: hex)
        return response.base36
    }

    /// Convert base36 to hex object ID
    func base36ToHex(_ base36: String) async throws -> String {
        let response = try await sdk.convert(base36: base36)
        return response.hex
    }

    /// Test SDK connectivity
    func testConnection() async throws -> Bool {
        return try await sdk.ping()
    }

    // MARK: - Helper Methods

    private func extractSiteObjectId(from execResult: ExecuteTxResponse) -> String? {
        // Prefer objects with a site type if available
        if let match = execResult.createdObjects?
            .first(where: { ($0.objectType ?? "").lowercased().contains("site") })?
            .objectId {
            return match
        }
        return execResult.createdObjects?.first?.objectId
    }

    /// Merge index + storage results into a resource payload the SDK expects
    private func mergeResources(
        indexResult: BuildIndexResponse,
        storedResources: [StoreQuiltsResponse.StoredResourceInfo]
    ) throws -> [[String: Any]] {
        var indexByPath: [String: BuildIndexResponse.ResourceInfo] = [:]
        for resource in indexResult.resources {
            indexByPath[resource.path] = resource
        }

        var merged: [[String: Any]] = []
        for stored in storedResources {
            guard let indexResource = indexByPath[stored.path] else {
                throw SitePublishErrorV2.storageFailed("Missing index data for \(stored.path)")
            }

            guard let blobIdU256 = stored.blobIdU256 else {
                throw SitePublishErrorV2.storageFailed("Missing blob ID for \(stored.path)")
            }

            var dict: [String: Any] = [
                "path": stored.path,
                "contentType": indexResource.contentType,
                "blobHashLe": stored.blobHashLe,
                "blobIdU256": blobIdU256,
                "headers": [
                    "content-type": indexResource.contentType,
                    "content-encoding": "identity"
                ]
            ]

            if let quiltPatchId = stored.quiltPatchId {
                dict["quiltPatchId"] = quiltPatchId
            }

            merged.append(dict)
        }

        return merged
    }
}
