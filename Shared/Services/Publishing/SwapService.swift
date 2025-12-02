import Foundation
import OSLog

/// Result of a SUI to WAL swap
struct SwapResult {
    let transactionDigest: String
    let suiAmount: Int          // Amount of SUI swapped (in MIST)
    let estimatedWalAmount: String  // Estimated WAL received (in FROST)
}

/// Errors during swap
enum SwapError: Error, LocalizedError {
    case notAuthenticated
    case notTestnet
    case noZkProof
    case missingSessionData
    case buildFailed(String)
    case signFailed(String)
    case executionFailed(String)

    var errorDescription: String? {
        switch self {
        case .notAuthenticated:
            return "Not authenticated. Please sign in first."
        case .notTestnet:
            return "SUI to WAL swap is only available on testnet."
        case .noZkProof:
            return "Could not obtain zkLogin proof"
        case .missingSessionData:
            return "Missing session data for signing"
        case .buildFailed(let message):
            return "Failed to build swap transaction: \(message)"
        case .signFailed(let message):
            return "Failed to sign transaction: \(message)"
        case .executionFailed(let message):
            return "Swap transaction failed: \(message)"
        }
    }
}

/// Service for swapping SUI to WAL on testnet
/// Uses the Walrus fixed-rate exchange pool contract
actor SwapService {
    private let suiBridge = SuiBridgeService()
    private let logger = Logger(subsystem: "com.walrus.notes-publisher", category: "SwapService")

    /// Default swap amount: 0.5 SUI = 500_000_000 MIST
    static let defaultAmountMist = 500_000_000

    /// Swap SUI for WAL using the Walrus testnet exchange pool
    /// - Parameters:
    ///   - amountMist: Amount of SUI to swap in MIST (1 SUI = 1_000_000_000 MIST)
    ///   - network: The network (must be testnet)
    ///   - enokiService: The Enoki service for authentication and signing
    /// - Returns: Swap result with transaction digest and amounts
    func swapSuiForWal(
        amountMist: Int = defaultAmountMist,
        network: SuiNetwork,
        enokiService: EnokiService
    ) async throws -> SwapResult {
        // 1. Verify network is testnet
        guard network == .testnet else {
            throw SwapError.notTestnet
        }

        // 2. Verify authentication
        guard await enokiService.isAuthenticated,
              let address = await enokiService.address else {
            throw SwapError.notAuthenticated
        }

        logger.info("Swapping \(amountMist) MIST for WAL on testnet for address \(address)")

        // 3. Build swap transaction
        logger.info("Building swap transaction...")
        let buildResponse: BuildSwapTxResponse
        do {
            buildResponse = try await suiBridge.buildSwapTx(
                network: network,
                senderAddress: address,
                amountMist: amountMist
            )
        } catch {
            logger.error("Failed to build swap tx: \(error.localizedDescription)")
            throw SwapError.buildFailed(error.localizedDescription)
        }

        logger.info("Built swap tx, estimated WAL: \(buildResponse.estimatedWalFrost) FROST")

        // 4. Get zkProof for signing
        logger.info("Getting zkLogin proof...")
        let zkProof: ZkProofResponse
        do {
            zkProof = try await enokiService.getZkProof()
        } catch {
            logger.error("Failed to get zkProof: \(error.localizedDescription)")
            throw SwapError.noZkProof
        }

        // 5. Get session data for signing
        guard let sessionData = await enokiService.getSessionData() else {
            throw SwapError.missingSessionData
        }

        // 6. Sign transaction with zkLogin
        logger.info("Signing transaction with zkLogin...")
        let signedTx: SignTxResponse
        do {
            signedTx = try await suiBridge.signTransaction(
                txBytes: buildResponse.txBytes,
                ephemeralPrivateKey: sessionData.ephemeralPrivateKey,
                zkProof: zkProof,
                maxEpoch: sessionData.maxEpoch,
                userSalt: sessionData.salt,
                jwt: sessionData.jwt
            )
        } catch {
            logger.error("Failed to sign tx: \(error.localizedDescription)")
            throw SwapError.signFailed(error.localizedDescription)
        }

        // 7. Execute transaction
        logger.info("Executing swap transaction...")
        let execResult: ExecuteTxResponse
        do {
            execResult = try await suiBridge.executeTransaction(
                network: network,
                txBytes: signedTx.txBytes,
                signature: signedTx.signature
            )
        } catch {
            logger.error("Failed to execute tx: \(error.localizedDescription)")
            throw SwapError.executionFailed(error.localizedDescription)
        }

        guard execResult.status == "success" else {
            let errorMsg = execResult.errors ?? "Unknown error"
            logger.error("Swap failed: \(errorMsg)")
            throw SwapError.executionFailed(errorMsg)
        }

        logger.info("Swap successful! Digest: \(execResult.digest)")

        return SwapResult(
            transactionDigest: execResult.digest,
            suiAmount: amountMist,
            estimatedWalAmount: buildResponse.estimatedWalFrost
        )
    }

    /// Format MIST amount as SUI string
    static func formatSui(_ mist: Int) -> String {
        let sui = Double(mist) / 1_000_000_000.0
        return String(format: "%.2f SUI", sui)
    }

    /// Format FROST amount as WAL string
    static func formatWal(_ frost: String) -> String {
        guard let frostValue = Double(frost) else { return "\(frost) FROST" }
        let wal = frostValue / 1_000_000_000.0
        return String(format: "%.2f WAL", wal)
    }
}
