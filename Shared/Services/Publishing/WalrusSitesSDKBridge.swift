import Foundation
import OSLog

// MARK: - Error Types

/// Errors from the Walrus Sites SDK bridge
enum WalrusSitesSDKError: Error, LocalizedError {
    case sdkNotFound
    case nodeNotFound
    case executionFailed(String)
    case invalidResponse(String)
    case commandFailed(code: String, message: String)

    var errorDescription: String? {
        switch self {
        case .sdkNotFound:
            return "Walrus Sites SDK not found"
        case .nodeNotFound:
            return "Node.js runtime not found"
        case .executionFailed(let message):
            return "SDK execution failed: \(message)"
        case .invalidResponse(let message):
            return "Invalid SDK response: \(message)"
        case .commandFailed(let code, let message):
            return "Command failed [\(code)]: \(message)"
        }
    }
}

// MARK: - Response Types

/// Standard SDK response wrapper
struct SDKResponse<T: Decodable>: Decodable {
    let success: Bool
    let data: T?
    let error: SDKError?

    struct SDKError: Decodable {
        let code: String
        let message: String
        let stack: String?
    }
}

/// Response from build-index command
struct BuildIndexResponse: Decodable {
    let siteName: String?
    let metadata: [String: String]?
    let objectId: String?
    let resources: [ResourceInfo]
    let totalSize: Int
    let fileCount: Int

    struct ResourceInfo: Decodable {
        let path: String
        let fullPath: String
        let contentType: String
        let size: Int
        let blobHashLe: String
    }
}

/// Response from store-quilts command
struct StoreQuiltsResponse: Decodable {
    let resources: [StoredResourceInfo]

    struct StoredResourceInfo: Decodable {
        let path: String
        let blobIdU256: String?
        let quiltPatchId: String?
        let blobHashLe: String
    }
}

/// Response from build-create-tx command
struct BuildCreateTxResponse: Decodable {
    let transactionBytes: String
    let transactionCount: Int
}

/// Response from build-update-tx command
struct BuildUpdateTxResponse: Decodable {
    let transactionBytes: [String]
    let transactionCount: Int
}

/// Response from get-site-url command
struct GetSiteURLResponse: Decodable {
    let objectId: String
    let base36: String
    let url: String?  // null if no public portal (testnet)
    let portalDomain: String?
    let network: String
    let localPortalUrl: String
    let note: String?  // Helpful note about portal access
}

/// Response from convert command
struct ConvertResponse: Decodable {
    let hex: String
    let base36: String
}

/// Response from estimate-cost command
struct EstimateCostResponse: Decodable {
    let fileCount: Int
    let totalBytes: Int
    let estimatedWalCost: String
    let transactionCount: Int
    let epochs: Int
}

/// Network configuration from SDK
struct SDKNetworkConfig: Decodable {
    let packageId: String
    let rpcUrl: String
    let graphqlUrl: String
    let publisherUrl: String
    let aggregatorUrl: String
    let portalDomain: String
    let b36DomainResolutionSupport: Bool
}

// MARK: - Bridge Service

/// Bridge to the Walrus Sites TypeScript SDK
/// Provides full CLI parity for site publishing operations
actor WalrusSitesSDKBridge {
    private let logger = Logger(subsystem: "com.walrus.notes-publisher", category: "WalrusSitesSDK")

    // MARK: - Path Resolution

    /// Get the path to the Node.js binary
    private func nodePath() -> URL? {
        #if arch(arm64)
        let arch = "arm64"
        #else
        let arch = "x86_64"
        #endif

        // Prefer bundled resources when running in the app
        if let resourcesURL = Bundle.main.resourceURL?.appendingPathComponent("CLI") {
            let bundled = resourcesURL
                .appendingPathComponent("node")
                .appendingPathComponent(arch)
                .appendingPathComponent("bin")
                .appendingPathComponent("node")

            if FileManager.default.fileExists(atPath: bundled.path) {
                return bundled
            }
        }

        // Development fallback: source-relative Resources/CLI
        let sourceBase = URL(fileURLWithPath: #file)
            .deletingLastPathComponent() // WalrusSitesSDKBridge.swift
            .deletingLastPathComponent() // Publishing
            .deletingLastPathComponent() // Services
            .deletingLastPathComponent() // Shared
        let devPath = sourceBase
            .appendingPathComponent("Resources")
            .appendingPathComponent("CLI")
            .appendingPathComponent("node")
            .appendingPathComponent(arch)
            .appendingPathComponent("bin")
            .appendingPathComponent("node")

        if FileManager.default.fileExists(atPath: devPath.path) {
            return devPath
        }

        return nil
    }

    /// Get the path to the SDK script
    private func sdkPath() -> URL? {
        // Bundled in app
        if let bundled = Bundle.main.resourceURL?
            .appendingPathComponent("CLI")
            .appendingPathComponent("scripts")
            .appendingPathComponent("walrus-sites-sdk")
            .appendingPathComponent("dist")
            .appendingPathComponent("index.js"),
           FileManager.default.fileExists(atPath: bundled.path) {
            return bundled
        }

        // Development fallback
        let sourceBase = URL(fileURLWithPath: #file)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let devPath = sourceBase
            .appendingPathComponent("Resources")
            .appendingPathComponent("CLI")
            .appendingPathComponent("scripts")
            .appendingPathComponent("walrus-sites-sdk")
            .appendingPathComponent("dist")
            .appendingPathComponent("index.js")

        if FileManager.default.fileExists(atPath: devPath.path) {
            return devPath
        }

        return nil
    }

    // MARK: - Command Execution

    /// Execute an SDK command with parameters
    private func execute<T: Decodable>(
        command: String,
        params: [String: Any] = [:]
    ) async throws -> T {
        guard let nodePath = nodePath(),
              FileManager.default.fileExists(atPath: nodePath.path) else {
            throw WalrusSitesSDKError.nodeNotFound
        }

        guard let sdkPath = sdkPath(),
              FileManager.default.fileExists(atPath: sdkPath.path) else {
            throw WalrusSitesSDKError.sdkNotFound
        }

        let paramsJSON = try JSONSerialization.data(withJSONObject: params)
        let paramsString = String(data: paramsJSON, encoding: .utf8) ?? "{}"

        logger.info("Executing SDK command: \(command)")
        logger.debug("Params: \(paramsString)")

        // Capture paths for the detached task
        let nodeURL = nodePath
        let sdkURL = sdkPath
        let nodeDir = nodePath.deletingLastPathComponent().deletingLastPathComponent().path

        // Run process on background thread using temp files to avoid pipe deadlock
        let (outputData, errorData, terminationStatus) = try await Task.detached {
            let tempDir = FileManager.default.temporaryDirectory
            let stdoutFile = tempDir.appendingPathComponent("sdk-stdout-\(UUID().uuidString)")
            let stderrFile = tempDir.appendingPathComponent("sdk-stderr-\(UUID().uuidString)")

            FileManager.default.createFile(atPath: stdoutFile.path, contents: nil)
            FileManager.default.createFile(atPath: stderrFile.path, contents: nil)

            defer {
                try? FileManager.default.removeItem(at: stdoutFile)
                try? FileManager.default.removeItem(at: stderrFile)
            }

            let process = Process()
            process.executableURL = nodeURL
            process.arguments = [sdkURL.path, command, "--params", paramsString]
            process.currentDirectoryURL = sdkURL.deletingLastPathComponent()

            var environment = ProcessInfo.processInfo.environment
            environment["NODE_PATH"] = "\(nodeDir)/lib/node_modules"
            process.environment = environment

            process.standardInput = FileHandle.nullDevice

            let stdoutHandle = try FileHandle(forWritingTo: stdoutFile)
            let stderrHandle = try FileHandle(forWritingTo: stderrFile)
            process.standardOutput = stdoutHandle
            process.standardError = stderrHandle

            try process.run()
            process.waitUntilExit()

            try? stdoutHandle.close()
            try? stderrHandle.close()

            let output = try Data(contentsOf: stdoutFile)
            let error = (try? Data(contentsOf: stderrFile)) ?? Data()

            return (output, error, process.terminationStatus)
        }.value

        let outputString = String(data: outputData, encoding: .utf8) ?? ""
        let errorString = String(data: errorData, encoding: .utf8) ?? ""

        // Log any stderr output (progress events and raw)
        if !errorData.isEmpty, let stderrStr = String(data: errorData, encoding: .utf8) {
            for line in stderrStr.components(separatedBy: "\n") where !line.isEmpty {
                if let lineData = line.data(using: .utf8),
                   let progressEvent = try? JSONSerialization.jsonObject(with: lineData) as? [String: Any],
                   progressEvent["type"] as? String == "progress" {
                    logger.debug("Progress: \(progressEvent["phase"] as? String ?? "unknown")")
                } else {
                    logger.debug("SDK stderr: \(line)")
                }
            }
        }

        if terminationStatus != 0 {
            let errorString = String(data: errorData, encoding: .utf8) ?? "Unknown error"
            let outputString = String(data: outputData, encoding: .utf8) ?? ""
            let summary = "status=\(terminationStatus) stdout=\(outputString.prefix(500)) stderr=\(errorString.prefix(500))"
            logger.error("SDK command failed: \(summary)")
            throw WalrusSitesSDKError.executionFailed(summary)
        }

        // Guard against empty output early
        if outputData.isEmpty {
            let summary = "SDK command produced empty output (status=\(terminationStatus)) stderr=\(errorString.prefix(500))"
            logger.error("\(summary, privacy: .public)")
            throw WalrusSitesSDKError.invalidResponse(summary)
        }

        // Parse response
        let decoder = JSONDecoder()
        let response: SDKResponse<T>
        do {
            response = try decoder.decode(SDKResponse<T>.self, from: outputData)
        } catch {
            let snippet = outputString.isEmpty ? "<empty output>" : outputString.prefix(500).description
            logger.error("Failed to decode SDK response: \(error.localizedDescription). Output snippet: \(snippet)")
            throw WalrusSitesSDKError.invalidResponse("Decode failed: \(error.localizedDescription). Output: \(snippet)")
        }

        if !response.success {
            if let error = response.error {
                throw WalrusSitesSDKError.commandFailed(code: error.code, message: error.message)
            }
            throw WalrusSitesSDKError.invalidResponse("Command failed without error details")
        }

        guard let data = response.data else {
            throw WalrusSitesSDKError.invalidResponse("No data in response")
        }

        return data
    }

    // MARK: - Publisher Commands

    /// Build resource index from a directory
    func buildIndex(
        directory: String,
        wsResourcesPath: String? = nil,
        listDirectory: Bool = false
    ) async throws -> BuildIndexResponse {
        var params: [String: Any] = ["dir": directory]
        if let wsResourcesPath {
            params["wsResourcesPath"] = wsResourcesPath
        }
        if listDirectory {
            params["listDirectory"] = true
        }

        return try await execute(command: "build-index", params: params)
    }

    /// Store resources as quilts to Walrus
    func storeQuilts(
        directory: String,
        epochs: Int = 5,
        permanent: Bool = false,
        skipQuilts: Bool = false,
        network: SuiNetwork
    ) async throws -> StoreQuiltsResponse {
        return try await execute(
            command: "store-quilts",
            params: [
                "dir": directory,
                "epochs": epochs,
                "permanent": permanent,
                "skipQuilts": skipQuilts,
                "network": network.rawValue
            ]
        )
    }

    /// Build create site transaction
    func buildCreateTransaction(
        resources: [[String: Any]],
        siteName: String,
        senderAddress: String,
        metadata: [String: String]? = nil,
        gasBudget: String? = nil,
        network: SuiNetwork
    ) async throws -> BuildCreateTxResponse {
        var params: [String: Any] = [
            "resources": resources,
            "siteName": siteName,
            "senderAddress": senderAddress,
            "network": network.rawValue
        ]
        if let metadata {
            params["metadata"] = metadata
        }
        if let gasBudget {
            params["gasBudget"] = gasBudget
        }

        return try await execute(command: "build-create-tx", params: params)
    }

    /// Build update site transaction
    func buildUpdateTransaction(
        siteObjectId: String,
        resourceOps: [[String: Any]],
        routeOps: [[String: Any]]? = nil,
        newMetadata: [String: String]? = nil,
        newName: String? = nil,
        senderAddress: String,
        gasBudget: String? = nil,
        network: SuiNetwork
    ) async throws -> BuildUpdateTxResponse {
        var params: [String: Any] = [
            "siteObjectId": siteObjectId,
            "resourceOps": resourceOps,
            "senderAddress": senderAddress,
            "network": network.rawValue
        ]
        if let routeOps {
            params["routeOps"] = routeOps
        }
        if let newMetadata {
            params["newMetadata"] = newMetadata
        }
        if let newName {
            params["newName"] = newName
        }
        if let gasBudget {
            params["gasBudget"] = gasBudget
        }

        return try await execute(command: "build-update-tx", params: params)
    }

    /// Estimate storage cost
    func estimateCost(
        directory: String,
        epochs: Int = 5,
        network: SuiNetwork
    ) async throws -> EstimateCostResponse {
        return try await execute(
            command: "estimate-cost",
            params: [
                "dir": directory,
                "epochs": epochs,
                "network": network.rawValue
            ]
        )
    }

    // MARK: - Utility Commands

    /// Get site URL from object ID
    func getSiteURL(
        objectId: String,
        network: SuiNetwork
    ) async throws -> GetSiteURLResponse {
        return try await execute(
            command: "get-site-url",
            params: [
                "objectId": objectId,
                "network": network.rawValue
            ]
        )
    }

    /// Convert between hex and base36 object IDs
    func convert(hex: String? = nil, base36: String? = nil) async throws -> ConvertResponse {
        var params: [String: Any] = [:]
        if let hex {
            params["hex"] = hex
        }
        if let base36 {
            params["base36"] = base36
        }
        return try await execute(command: "convert", params: params)
    }

    /// Get network configuration
    func getNetwork(_ network: SuiNetwork) async throws -> SDKNetworkConfig {
        return try await execute(
            command: "get-network",
            params: ["network": network.rawValue]
        )
    }

    /// Test connectivity
    func ping() async throws -> Bool {
        struct PingResponse: Decodable {
            let pong: Bool
            let timestamp: Int
        }

        let response: PingResponse = try await execute(command: "ping")
        return response.pong
    }
}
