import Foundation
import AuthenticationServices
import CryptoKit
import OSLog

/// Enoki zkLogin service for Sui wallet management
/// Uses Apple Sign-In with Enoki's zkLogin infrastructure
actor EnokiService {

    // MARK: - Configuration

    private let apiKey = "enoki_public_3b4463da85435b57c210aa7d5039dadf"
    private let baseURL = URL(string: "https://api.enoki.mystenlabs.com/v1")!
    private var network: String = "testnet"

    private let logger = Logger(subsystem: "com.walrus.notes-publisher", category: "EnokiService")

    /// Configure the network (testnet or mainnet)
    func configure(network: SuiNetwork) {
        self.network = network.enokiNetworkName
        logger.info("EnokiService configured for network: \(self.network)")
    }

    // MARK: - Stored State

    private var ephemeralKeyPair: EphemeralKeyPair?
    private var zkLoginSession: ZkLoginSession?

    /// Temporary storage for login flow - maxEpoch and randomness from nonce response
    private var pendingMaxEpoch: Int?
    private var pendingRandomness: String?

    // MARK: - Public API

    /// Get the current zkLogin address if authenticated
    var address: String? {
        zkLoginSession?.address
    }

    /// Check if user is authenticated
    var isAuthenticated: Bool {
        zkLoginSession != nil && zkLoginSession?.jwt != nil
    }

    /// Start the zkLogin flow - returns the nonce to use with Apple Sign-In
    func startLogin() async throws -> LoginStartResult {
        // Generate ephemeral key pair
        let keyPair = generateEphemeralKeyPair()
        self.ephemeralKeyPair = keyPair

        // Get nonce from Enoki
        let nonceResponse = try await createNonce(ephemeralPublicKey: keyPair.publicKeyBase64)

        // Store for use in completeLogin
        self.pendingMaxEpoch = nonceResponse.maxEpoch
        self.pendingRandomness = nonceResponse.randomness

        return LoginStartResult(
            nonce: nonceResponse.nonce,
            randomness: nonceResponse.randomness,
            maxEpoch: nonceResponse.maxEpoch
        )
    }

    /// Complete the login with the JWT from Apple Sign-In
    func completeLogin(jwt: String) async throws -> String {
        guard let keyPair = ephemeralKeyPair else {
            throw EnokiError.noEphemeralKey
        }

        // Get the zkLogin address
        let addressResponse = try await getZkLoginAddress(jwt: jwt)

        // Store session with maxEpoch and randomness for signing
        zkLoginSession = ZkLoginSession(
            jwt: jwt,
            address: addressResponse.address,
            salt: addressResponse.salt,
            maxEpoch: pendingMaxEpoch,
            randomness: pendingRandomness,
            ephemeralKeyPair: keyPair
        )

        // Clear pending values
        pendingMaxEpoch = nil
        pendingRandomness = nil

        // Persist session
        try saveSession()

        return addressResponse.address
    }

    /// Try to restore a previous session
    func restoreSession() async throws -> String? {
        guard let session = loadSession() else {
            return nil
        }

        self.ephemeralKeyPair = session.ephemeralKeyPair
        self.zkLoginSession = session

        return session.address
    }

    /// Sign out and clear session
    func signOut() {
        ephemeralKeyPair = nil
        zkLoginSession = nil
        pendingMaxEpoch = nil
        pendingRandomness = nil
        clearSession()
    }

    /// Get session data needed for transaction signing
    /// Returns nil if not authenticated or missing required data
    func getSessionData() -> EnokiSessionData? {
        guard let session = zkLoginSession,
              let jwt = session.jwt,
              let maxEpoch = session.maxEpoch,
              let keyPair = session.ephemeralKeyPair else {
            return nil
        }

        return EnokiSessionData(
            jwt: jwt,
            salt: session.salt,
            maxEpoch: maxEpoch,
            ephemeralPrivateKey: keyPair.privateKey
        )
    }

    /// Get zkProof for transaction signing
    func getZkProof() async throws -> ZkProofResponse {
        guard let session = zkLoginSession,
              let keyPair = ephemeralKeyPair,
              let jwt = session.jwt else {
            throw EnokiError.notAuthenticated
        }

        return try await createZkProof(
            jwt: jwt,
            ephemeralPublicKey: keyPair.publicKeyBase64,
            maxEpoch: session.maxEpoch ?? 0,
            randomness: session.randomness ?? ""
        )
    }

    // MARK: - Enoki API Calls

    private func createNonce(ephemeralPublicKey: String) async throws -> NonceResponse {
        let endpoint = baseURL.appendingPathComponent("zklogin/nonce")

        let body: [String: Any] = [
            "ephemeralPublicKey": ephemeralPublicKey,
            "network": network,
            "additionalEpochs": 2
        ]

        let response: EnokiResponse<NonceResponse> = try await request(
            endpoint: endpoint,
            method: "POST",
            body: body
        )

        guard let data = response.data else {
            throw EnokiError.invalidResponse
        }

        return data
    }

    private func getZkLoginAddress(jwt: String) async throws -> AddressResponse {
        let endpoint = baseURL.appendingPathComponent("zklogin")

        let response: EnokiResponse<AddressResponse> = try await request(
            endpoint: endpoint,
            method: "GET",
            jwt: jwt
        )

        guard let data = response.data else {
            throw EnokiError.invalidResponse
        }

        return data
    }

    private func createZkProof(
        jwt: String,
        ephemeralPublicKey: String,
        maxEpoch: Int,
        randomness: String
    ) async throws -> ZkProofResponse {
        let endpoint = baseURL.appendingPathComponent("zklogin/zkp")

        let body: [String: Any] = [
            "ephemeralPublicKey": ephemeralPublicKey,
            "maxEpoch": maxEpoch,
            "randomness": randomness,
            "network": network
        ]

        let response: EnokiResponse<ZkProofResponse> = try await request(
            endpoint: endpoint,
            method: "POST",
            body: body,
            jwt: jwt
        )

        guard let data = response.data else {
            throw EnokiError.invalidResponse
        }

        return data
    }

    // MARK: - HTTP Request Helper

    private func request<T: Decodable>(
        endpoint: URL,
        method: String,
        body: [String: Any]? = nil,
        jwt: String? = nil
    ) async throws -> T {
        var request = URLRequest(url: endpoint)
        request.httpMethod = method
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")

        if let jwt = jwt {
            request.setValue(jwt, forHTTPHeaderField: "zklogin-jwt")
        }

        if let body = body {
            request.httpBody = try JSONSerialization.data(withJSONObject: body)
            if let bodyString = String(data: request.httpBody!, encoding: .utf8) {
                logger.debug("Request to \(endpoint.path): \(bodyString)")
            }
        }

        let (data, response) = try await URLSession.shared.data(for: request)

        guard let httpResponse = response as? HTTPURLResponse else {
            logger.error("Invalid response from \(endpoint.path)")
            throw EnokiError.networkError("Invalid response")
        }

        let responseString = String(data: data, encoding: .utf8) ?? "Unable to decode response"

        guard (200...299).contains(httpResponse.statusCode) else {
            logger.error("API error (\(httpResponse.statusCode)) from \(endpoint.path): \(responseString)")
            throw EnokiError.apiError(httpResponse.statusCode, responseString)
        }

        logger.info("Success from \(endpoint.path): \(httpResponse.statusCode)")

        do {
            return try JSONDecoder().decode(T.self, from: data)
        } catch {
            logger.error("Failed to decode response from \(endpoint.path): \(error.localizedDescription)")
            logger.error("Response was: \(responseString)")
            throw error
        }
    }

    // MARK: - Ephemeral Key Generation

    private func generateEphemeralKeyPair() -> EphemeralKeyPair {
        // Generate Ed25519 key pair using CryptoKit
        let privateKey = Curve25519.Signing.PrivateKey()
        let publicKey = privateKey.publicKey

        // Sui/Enoki expects the public key with a scheme flag prefix
        // Ed25519 = 0x00, Secp256k1 = 0x01, Secp256r1 = 0x02
        var prefixedPublicKey = Data([0x00])  // Ed25519 scheme flag
        prefixedPublicKey.append(publicKey.rawRepresentation)

        let base64Key = prefixedPublicKey.base64EncodedString()
        logger.info("Generated ephemeral public key: \(base64Key)")

        return EphemeralKeyPair(
            privateKey: privateKey.rawRepresentation,
            publicKey: prefixedPublicKey,
            publicKeyBase64: base64Key
        )
    }

    // MARK: - Session Persistence

    private func saveSession() throws {
        guard let session = zkLoginSession else { return }

        let encoder = JSONEncoder()
        let data = try encoder.encode(session)

        KeychainHelper.save(key: "enoki-session", data: data)
    }

    private func loadSession() -> ZkLoginSession? {
        guard let data = KeychainHelper.load(key: "enoki-session") else {
            return nil
        }

        return try? JSONDecoder().decode(ZkLoginSession.self, from: data)
    }

    private func clearSession() {
        KeychainHelper.delete(key: "enoki-session")
    }
}

// MARK: - Supporting Types

struct EphemeralKeyPair: Codable {
    let privateKey: Data
    let publicKey: Data
    let publicKeyBase64: String
}

struct ZkLoginSession: Codable {
    let jwt: String?
    let address: String
    let salt: String
    var maxEpoch: Int?
    var randomness: String?
    var ephemeralKeyPair: EphemeralKeyPair?
}

struct LoginStartResult {
    let nonce: String
    let randomness: String
    let maxEpoch: Int
}

/// Session data needed for transaction signing
struct EnokiSessionData {
    let jwt: String
    let salt: String
    let maxEpoch: Int
    let ephemeralPrivateKey: Data
}

// MARK: - API Response Types

struct EnokiResponse<T: Decodable>: Decodable {
    let data: T?
}

struct NonceResponse: Decodable {
    let nonce: String
    let randomness: String
    let epoch: Int
    let maxEpoch: Int
    let estimatedExpiration: Int
}

struct AddressResponse: Decodable {
    let salt: String
    let address: String
    let publicKey: String?
}

struct ZkProofResponse: Decodable {
    let proofPoints: ProofPoints?
    let issBase64Details: IssBase64Details?
    let headerBase64: String?
    let addressSeed: String?
}

struct ProofPoints: Decodable {
    let a: [String]?
    let b: [[String]]?
    let c: [String]?
}

struct IssBase64Details: Decodable {
    let indexMod4: Int?
    let value: String?
}

// MARK: - Errors

enum EnokiError: Error, LocalizedError {
    case noEphemeralKey
    case notAuthenticated
    case invalidResponse
    case networkError(String)
    case apiError(Int, String)
    case appleSignInFailed(String)

    var errorDescription: String? {
        switch self {
        case .noEphemeralKey:
            return "No ephemeral key generated. Call startLogin first."
        case .notAuthenticated:
            return "Not authenticated. Complete login first."
        case .invalidResponse:
            return "Invalid response from Enoki"
        case .networkError(let message):
            return "Network error: \(message)"
        case .apiError(let code, let message):
            return "API error (\(code)): \(message)"
        case .appleSignInFailed(let message):
            return "Apple Sign-In failed: \(message)"
        }
    }
}

// MARK: - Apple Sign-In Coordinator

/// Handles Apple Sign-In flow and returns the JWT for Enoki
@MainActor
final class AppleSignInCoordinator: NSObject {

    private var continuation: CheckedContinuation<String, Error>?
    private var nonce: String?

    /// Perform Apple Sign-In and return the identity token (JWT)
    func signIn(withNonce nonce: String, anchor: ASPresentationAnchor?) async throws -> String {
        self.nonce = nonce

        return try await withCheckedThrowingContinuation { continuation in
            self.continuation = continuation

            let request = ASAuthorizationAppleIDProvider().createRequest()
            request.requestedScopes = [.email]
            request.nonce = nonce

            let controller = ASAuthorizationController(authorizationRequests: [request])
            controller.delegate = self
            controller.presentationContextProvider = self
            controller.performRequests()
        }
    }

    private func getKeyWindow() -> ASPresentationAnchor? {
        #if os(macOS)
        return NSApplication.shared.keyWindow
        #else
        return UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap { $0.windows }
            .first { $0.isKeyWindow }
        #endif
    }
}

extension AppleSignInCoordinator: ASAuthorizationControllerDelegate {

    func authorizationController(controller: ASAuthorizationController, didCompleteWithAuthorization authorization: ASAuthorization) {
        guard let credential = authorization.credential as? ASAuthorizationAppleIDCredential,
              let identityToken = credential.identityToken,
              let jwt = String(data: identityToken, encoding: .utf8) else {
            continuation?.resume(throwing: EnokiError.appleSignInFailed("No identity token"))
            continuation = nil
            return
        }

        continuation?.resume(returning: jwt)
        continuation = nil
    }

    func authorizationController(controller: ASAuthorizationController, didCompleteWithError error: Error) {
        continuation?.resume(throwing: EnokiError.appleSignInFailed(error.localizedDescription))
        continuation = nil
    }
}

extension AppleSignInCoordinator: ASAuthorizationControllerPresentationContextProviding {
    func presentationAnchor(for controller: ASAuthorizationController) -> ASPresentationAnchor {
        return getKeyWindow() ?? ASPresentationAnchor()
    }
}
