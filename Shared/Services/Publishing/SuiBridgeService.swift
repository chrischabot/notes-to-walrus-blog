import Foundation
import OSLog

/// Errors from the Sui Bridge
enum SuiBridgeError: Error, LocalizedError {
    case bridgeNotFound
    case executionFailed(String)
    case invalidResponse
    case nodeNotFound

    var errorDescription: String? {
        switch self {
        case .bridgeNotFound:
            return "Sui bridge script not found"
        case .executionFailed(let message):
            return "Bridge execution failed: \(message)"
        case .invalidResponse:
            return "Invalid response from bridge"
        case .nodeNotFound:
            return "Node.js runtime not found"
        }
    }
}

/// Response from building a site transaction
struct BuildSiteTxResponse: Codable {
    let txBytes: String
    let digest: String?
}

/// Response from signing a transaction
struct SignTxResponse: Codable {
    let signature: String
    let txBytes: String
}

/// Response from executing a transaction
struct ExecuteTxResponse: Codable {
    let digest: String
    let status: String?
    let createdObjects: [CreatedObject]?
    let errors: String?

    struct CreatedObject: Codable {
        let objectId: String?
        let objectType: String?
    }
}

/// Response from getting current epoch
struct EpochResponse: Codable {
    let epoch: Int
    let epochStartTimestamp: String?
}

/// Response from building a swap transaction
struct BuildSwapTxResponse: Codable {
    let txBytes: String
    let exchangeId: String
    let amountMist: Int
    let estimatedWalFrost: String
}

/// Service for calling the Node.js Sui bridge
/// Handles transaction building and signing via zkLogin
actor SuiBridgeService {
    private let logger = Logger(subsystem: "com.walrus.notes-publisher", category: "SuiBridge")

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
            .deletingLastPathComponent() // SuiBridgeService.swift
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

    /// Get the path to the bridge script
    private func bridgeScriptPath() -> URL? {
        if let bundled = Bundle.main.resourceURL?
            .appendingPathComponent("CLI")
            .appendingPathComponent("scripts")
            .appendingPathComponent("sui-bridge.js"),
           FileManager.default.fileExists(atPath: bundled.path) {
            return bundled
        }

        let sourceBase = URL(fileURLWithPath: #file)
            .deletingLastPathComponent() // SuiBridgeService.swift
            .deletingLastPathComponent() // Publishing
            .deletingLastPathComponent() // Services
            .deletingLastPathComponent() // Shared
        let devScript = sourceBase
            .appendingPathComponent("Resources")
            .appendingPathComponent("CLI")
            .appendingPathComponent("scripts")
            .appendingPathComponent("sui-bridge.js")

        if FileManager.default.fileExists(atPath: devScript.path) {
            return devScript
        }

        return nil
    }

    // MARK: - Bridge Execution

    /// Execute a bridge command with parameters
    private func execute(
        command: String,
        params: [String: Any]
    ) async throws -> Data {
        guard let nodePath = nodePath(),
              FileManager.default.fileExists(atPath: nodePath.path) else {
            throw SuiBridgeError.nodeNotFound
        }

        guard let bridgePath = bridgeScriptPath(),
              FileManager.default.fileExists(atPath: bridgePath.path) else {
            throw SuiBridgeError.bridgeNotFound
        }

        let paramsJSON = try JSONSerialization.data(withJSONObject: params)
        let paramsString = String(data: paramsJSON, encoding: .utf8) ?? "{}"

        logger.info("Executing bridge command: \(command)")

        // Capture paths for the detached task
        let nodeURL = nodePath
        let bridgeURL = bridgePath
        let nodeDir = nodePath.deletingLastPathComponent().deletingLastPathComponent().path

        // Run process on background thread to avoid blocking actor
        return try await Task.detached {
            // Use temp files instead of pipes to avoid deadlock
            let tempDir = FileManager.default.temporaryDirectory
            let stdoutFile = tempDir.appendingPathComponent("sui-bridge-stdout-\(UUID().uuidString)")
            let stderrFile = tempDir.appendingPathComponent("sui-bridge-stderr-\(UUID().uuidString)")

            // Create empty files
            FileManager.default.createFile(atPath: stdoutFile.path, contents: nil)
            FileManager.default.createFile(atPath: stderrFile.path, contents: nil)

            defer {
                try? FileManager.default.removeItem(at: stdoutFile)
                try? FileManager.default.removeItem(at: stderrFile)
            }

            let process = Process()
            process.executableURL = nodeURL
            process.arguments = [bridgeURL.path, command, "--params", paramsString]
            process.currentDirectoryURL = bridgeURL.deletingLastPathComponent()

            // Set up environment for Node.js
            var environment = ProcessInfo.processInfo.environment
            environment["NODE_PATH"] = "\(nodeDir)/lib/node_modules"
            process.environment = environment

            // Close stdin to prevent process waiting for input
            process.standardInput = FileHandle.nullDevice

            // Use file handles instead of pipes
            let stdoutHandle = try FileHandle(forWritingTo: stdoutFile)
            let stderrHandle = try FileHandle(forWritingTo: stderrFile)
            process.standardOutput = stdoutHandle
            process.standardError = stderrHandle

            try process.run()
            process.waitUntilExit()

            try? stdoutHandle.close()
            try? stderrHandle.close()

            let outputData = try Data(contentsOf: stdoutFile)
            let errorData = (try? Data(contentsOf: stderrFile)) ?? Data()

            if process.terminationStatus != 0 {
                let errorString = String(data: errorData, encoding: .utf8) ?? "Unknown error"
                throw SuiBridgeError.executionFailed(errorString)
            }

            return outputData
        }.value
    }

    // MARK: - Public API

    /// Get the current epoch from the network
    func getCurrentEpoch(network: SuiNetwork) async throws -> Int {
        let data = try await execute(
            command: "get-epoch",
            params: ["network": network.rawValue]
        )

        let response = try JSONDecoder().decode(EpochResponse.self, from: data)
        return response.epoch
    }

    /// Build a transaction to create a new site
    func buildCreateSiteTx(
        network: SuiNetwork,
        senderAddress: String,
        siteName: String,
        resources: [(path: String, blobId: String)],
        walrusPackageId: String? = nil
    ) async throws -> BuildSiteTxResponse {
        let resourcesArray = resources.map { ["path": $0.path, "blobId": $0.blobId] }

        var params: [String: Any] = [
            "network": network.rawValue,
            "senderAddress": senderAddress,
            "siteName": siteName,
            "resources": resourcesArray
        ]
        if let walrusPackageId {
            params["walrusPackageId"] = walrusPackageId
        }

        let data = try await execute(command: "build-site-tx", params: params)

        return try JSONDecoder().decode(BuildSiteTxResponse.self, from: data)
    }

    /// Build a transaction to update an existing site
    func buildUpdateSiteTx(
        network: SuiNetwork,
        senderAddress: String,
        siteObjectId: String,
        resources: [(path: String, blobId: String)],
        walrusPackageId: String? = nil
    ) async throws -> BuildSiteTxResponse {
        let resourcesArray = resources.map { ["path": $0.path, "blobId": $0.blobId] }

        var params: [String: Any] = [
            "network": network.rawValue,
            "senderAddress": senderAddress,
            "siteObjectId": siteObjectId,
            "resources": resourcesArray
        ]
        if let walrusPackageId {
            params["walrusPackageId"] = walrusPackageId
        }

        let data = try await execute(command: "build-update-tx", params: params)

        return try JSONDecoder().decode(BuildSiteTxResponse.self, from: data)
    }

    /// Sign a transaction with zkLogin credentials
    func signTransaction(
        txBytes: String,
        ephemeralPrivateKey: Data,
        zkProof: ZkProofResponse,
        maxEpoch: Int,
        userSalt: String,
        jwt: String
    ) async throws -> SignTxResponse {
        // Convert zkProof to dictionary
        let zkProofDict: [String: Any] = [
            "proofPoints": [
                "a": zkProof.proofPoints?.a ?? [],
                "b": zkProof.proofPoints?.b ?? [],
                "c": zkProof.proofPoints?.c ?? []
            ],
            "issBase64Details": [
                "indexMod4": zkProof.issBase64Details?.indexMod4 ?? 0,
                "value": zkProof.issBase64Details?.value ?? ""
            ],
            "headerBase64": zkProof.headerBase64 ?? "",
            "addressSeed": zkProof.addressSeed ?? ""
        ]

        let data = try await execute(
            command: "sign-tx",
            params: [
                "txBytes": txBytes,
                "ephemeralPrivateKey": ephemeralPrivateKey.base64EncodedString(),
                "zkProof": zkProofDict,
                "maxEpoch": maxEpoch,
                "userSalt": userSalt,
                "jwt": jwt
            ]
        )

        return try JSONDecoder().decode(SignTxResponse.self, from: data)
    }

    /// Execute a signed transaction
    func executeTransaction(
        network: SuiNetwork,
        txBytes: String,
        signature: String
    ) async throws -> ExecuteTxResponse {
        let data = try await execute(
            command: "execute-tx",
            params: [
                "network": network.rawValue,
                "txBytes": txBytes,
                "signature": signature
            ]
        )

        return try JSONDecoder().decode(ExecuteTxResponse.self, from: data)
    }

    /// Get information about an existing site
    func getSiteInfo(
        network: SuiNetwork,
        siteObjectId: String
    ) async throws -> [String: Any] {
        let data = try await execute(
            command: "get-site-info",
            params: [
                "network": network.rawValue,
                "siteObjectId": siteObjectId
            ]
        )

        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw SuiBridgeError.invalidResponse
        }

        return json
    }

    /// Build a transaction to swap SUI for WAL (testnet only)
    /// - Parameters:
    ///   - network: The network (only testnet supported)
    ///   - senderAddress: The wallet address
    ///   - amountMist: Amount of SUI in MIST (1 SUI = 1_000_000_000 MIST)
    /// - Returns: Transaction bytes and estimated WAL output
    func buildSwapTx(
        network: SuiNetwork,
        senderAddress: String,
        amountMist: Int
    ) async throws -> BuildSwapTxResponse {
        let data = try await execute(
            command: "build-swap-tx",
            params: [
                "network": network.rawValue,
                "senderAddress": senderAddress,
                "amountMist": amountMist
            ]
        )

        return try JSONDecoder().decode(BuildSwapTxResponse.self, from: data)
    }
}
