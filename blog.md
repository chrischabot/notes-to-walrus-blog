# Sign in with Apple + Enoki zkLogin: A Complete Guide for Native macOS Apps

*How to create Sui wallets for your users with just an Apple ID—no extensions, no seed phrases, no friction.*

---

## Introduction

Building a macOS app that needs blockchain functionality? The traditional approach—asking users to install a browser extension wallet, write down seed phrases, and manage private keys—creates massive friction. Most users will bounce before they even get started.

**Enoki zkLogin** solves this by letting users create Sui wallets using their existing Apple ID. One tap, Face ID confirmation, and they have a wallet. No seed phrases. No extensions. Just works.

This guide documents everything we learned building [Notes Publisher](https://github.com/notes-blog/notes-publisher), a macOS app that publishes Apple Notes to Walrus Sites. We'll cover every configuration, every gotcha, and every "why isn't this working" moment so you don't have to figure it out yourself.

---

## Table of Contents

1. [Understanding the Architecture](#understanding-the-architecture)
2. [Prerequisites](#prerequisites)
3. [Part 1: Apple Developer Portal Setup](#part-1-apple-developer-portal-setup)
4. [Part 2: Enoki Portal Setup](#part-2-enoki-portal-setup)
5. [Part 3: Xcode Project Configuration](#part-3-xcode-project-configuration)
6. [Part 4: Swift Implementation](#part-4-swift-implementation)
7. [Common Errors and Solutions](#common-errors-and-solutions)
8. [Testing and Debugging](#testing-and-debugging)
9. [Security Considerations](#security-considerations)
10. [Part 5: Transaction Signing with zkLogin](#part-5-transaction-signing-with-zklogin)
11. [Lessons Learned and Workarounds](#lessons-learned-and-workarounds)

---

## Understanding the Architecture

Before diving into configuration, let's understand what's actually happening:

```
┌─────────────────┐      ┌─────────────────┐      ┌─────────────────┐
│   Your macOS    │      │     Apple       │      │     Enoki       │
│      App        │      │   Sign-In       │      │    zkLogin      │
└────────┬────────┘      └────────┬────────┘      └────────┬────────┘
         │                        │                        │
         │ 1. Generate ephemeral keypair                   │
         │ 2. Request nonce ───────────────────────────────▶
         │                        │                        │
         │ 3. Trigger Sign-In ────▶                        │
         │                        │                        │
         │ 4. User authenticates  │                        │
         │    (Face ID/Touch ID)  │                        │
         │                        │                        │
         │◀──── 5. JWT returned ──┤                        │
         │                        │                        │
         │ 6. Send JWT to Enoki ───────────────────────────▶
         │                        │                        │
         │◀─────────────────────── 7. Sui address returned │
         │                        │                        │
         ▼                        ▼                        ▼
    User has a Sui wallet tied to their Apple ID!
```

### Key Concepts

**zkLogin**: Zero-knowledge login. Users prove they own an OAuth identity (Apple ID) without revealing it on-chain. The resulting Sui address is deterministic—same Apple ID always produces the same wallet.

**Ephemeral Keypair**: A temporary Ed25519 key generated for each session. This key signs transactions, but it's tied to the OAuth session, not stored permanently.

**JWT (JSON Web Token)**: The identity token Apple returns after authentication. Contains the user's identity claims, signed by Apple.

**Nonce**: A one-time value that binds the ephemeral keypair to the OAuth session, preventing replay attacks.

---

## Prerequisites

- **Apple Developer Account** ($99/year) - Required for Sign in with Apple
- **Enoki Account** - Create at [portal.enoki.mystenlabs.com](https://portal.enoki.mystenlabs.com)
- **Xcode 15+** - For building macOS apps
- **macOS 14+** - Target platform

### Enoki Pricing

> **Important**: Enoki is free for **testnet development**, but **mainnet requires a paid subscription**.

| Plan | Cost | zkLogin MAU | Mainnet Apps | Sponsored Txns |
|------|------|-------------|--------------|----------------|
| Free Trial | $0 | Limited | 0 | 0 |
| Starter | $69/mo | 7,500 | 3 | Not included |
| Professional | $120/mo | 10,000 | 5 | 100K |
| Enterprise | Custom | Unlimited | Unlimited | Unlimited |

- **Testnet**: Free for development and testing
- **Mainnet**: Requires Starter plan ($69/month) or higher
- **Free Trial**: Includes 500M RPC compute units for your first app

For the latest pricing, visit [enoki.mystenlabs.com](https://enoki.mystenlabs.com/).

---

## Part 1: Apple Developer Portal Setup

### Step 1: Create an App ID

1. Go to [developer.apple.com/account/resources/identifiers](https://developer.apple.com/account/resources/identifiers)
2. Click the **+** button to create a new identifier
3. Select **App IDs** → **App**
4. Fill in:
   - **Description**: Your app name (e.g., "Notes Publisher")
   - **Bundle ID**: Choose **Explicit** and enter a unique identifier

   ```
   com.yourname.yourappname
   ```

   > ⚠️ **Important**: This must be globally unique. If you get "not available", someone else has registered it. Use your own domain or name.

5. Scroll to **Capabilities** and check **Sign in with Apple**
6. Click **Continue** → **Register**

### Step 2: Create a Services ID

Even for native apps, you need a Services ID for Enoki's backend validation.

1. Back in Identifiers, click **+** again
2. Select **Services IDs**
3. Fill in:
   - **Description**: Your app name + "Service"
   - **Identifier**: Can match your bundle ID or be different

   ```
   com.yourname.yourappname.service
   ```

4. Click **Continue** → **Register**

### Step 3: Configure Sign in with Apple

1. Click on your newly created Services ID
2. Check **Sign in with Apple**
3. Click **Configure**
4. Set:
   - **Primary App ID**: Select your App ID from Step 1
   - **Domains**: `api.enoki.mystenlabs.com`
   - **Return URLs**: `https://api.enoki.mystenlabs.com/v1/zklogin/callback/apple`

5. Click **Save** → **Continue** → **Save**

### What You Should Have Now

| Item | Example Value |
|------|---------------|
| App ID / Bundle ID | `com.yourname.notespublisher` |
| Services ID | `com.yourname.notespublisher.service` |
| Domain | `api.enoki.mystenlabs.com` |
| Return URL | `https://api.enoki.mystenlabs.com/v1/zklogin/callback/apple` |

---

## Part 2: Enoki Portal Setup

### Step 1: Create a Project

1. Go to [portal.enoki.mystenlabs.com](https://portal.enoki.mystenlabs.com)
2. Sign in or create an account
3. Create a new project or select an existing one

### Step 2: Get Your API Key

1. In your project, find the **API Keys** section
2. Copy your **public** API key (starts with `enoki_public_`)

```
enoki_public_xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx
```

> 💡 The public key is safe to include in your app. It identifies your project but doesn't grant write access.

### Step 3: Configure Apple Auth Provider

1. Go to **Auth Providers**
2. Click **Add Provider** → **Apple**
3. **Critical Step**: Add your **Bundle ID** as an allowed client ID

```
com.yourname.notespublisher
```

> ⚠️ **This is the #1 cause of "Invalid client ID" errors!**
>
> For native iOS/macOS apps, the JWT's `aud` (audience) claim contains your **Bundle ID**, not your Services ID. Enoki validates this, so your Bundle ID must be in the allowed list.

### Step 4: Select Network

Choose your network:
- **Testnet**: For development (free tokens from faucet)
- **Mainnet**: For production (real SUI required)

### What You Should Have Now

| Item | Example Value |
|------|---------------|
| API Key | `enoki_public_3b4463da85435b57c210aa7d5039dadf` |
| Network | `testnet` |
| Apple Client ID | `com.yourname.notespublisher` (your Bundle ID) |

---

## Part 3: Xcode Project Configuration

### Why Not Swift Package Manager?

You might be tempted to use `swift build` for simplicity. **Don't.**

Sign in with Apple requires:
- A properly signed app bundle (`.app`)
- Code signing with a Developer certificate
- The `com.apple.developer.applesignin` entitlement

SPM-built executables don't have these. You'll get `ASAuthorizationError error 1000` every time.

### Step 1: Create or Configure Xcode Project

If using an existing Package.swift, you can generate an Xcode project:

```bash
# Install xcodegen if needed
brew install xcodegen

# Create project.yml
cat > project.yml << 'EOF'
name: YourApp
options:
  bundleIdPrefix: com.yourname
  deploymentTarget:
    macOS: "14.0"

targets:
  YourApp:
    type: application
    platform: macOS
    sources:
      - Sources
    entitlements:
      path: YourApp.entitlements
    settings:
      base:
        PRODUCT_BUNDLE_IDENTIFIER: com.yourname.yourappname
        CODE_SIGN_STYLE: Automatic
        DEVELOPMENT_TEAM: "" # Your team ID, or leave empty for Xcode to fill
        ENABLE_HARDENED_RUNTIME: YES
EOF

# Generate project
xcodegen generate
```

### Step 2: Create Entitlements File

Create `YourApp.entitlements`:

```xml
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>com.apple.developer.applesignin</key>
    <array>
        <string>Default</string>
    </array>
    <key>com.apple.security.app-sandbox</key>
    <false/>
    <key>keychain-access-groups</key>
    <array>
        <string>$(AppIdentifierPrefix)com.yourname.yourappname</string>
    </array>
</dict>
</plist>
```

### Step 3: Configure Signing in Xcode

1. Open `YourApp.xcodeproj` in Xcode
2. Select the project in the navigator
3. Select your target under **TARGETS**
4. Go to **Signing & Capabilities**
5. Check **Automatically manage signing**
6. Select your **Team** from the dropdown
7. Verify the **Bundle Identifier** matches your Apple Developer setup

### Step 4: Add Sign in with Apple Capability

Still in **Signing & Capabilities**:

1. Click **+ Capability**
2. Search for and add **Sign in with Apple**

Xcode will update your entitlements automatically.

---

## Part 4: Swift Implementation

### The Enoki Service

Create `EnokiService.swift`:

```swift
import Foundation
import AuthenticationServices
import CryptoKit
import OSLog

actor EnokiService {

    // MARK: - Configuration

    private let apiKey = "enoki_public_YOUR_KEY_HERE"
    private let baseURL = URL(string: "https://api.enoki.mystenlabs.com/v1")!
    private let network = "testnet"  // or "mainnet"

    private let logger = Logger(subsystem: "com.yourname.yourapp", category: "EnokiService")

    // MARK: - State

    private var ephemeralKeyPair: EphemeralKeyPair?
    private var zkLoginSession: ZkLoginSession?

    // MARK: - Public API

    /// Start the zkLogin flow - returns nonce for Apple Sign-In
    func startLogin() async throws -> LoginStartResult {
        let keyPair = generateEphemeralKeyPair()
        self.ephemeralKeyPair = keyPair

        let nonceResponse = try await createNonce(ephemeralPublicKey: keyPair.publicKeyBase64)

        return LoginStartResult(
            nonce: nonceResponse.nonce,
            randomness: nonceResponse.randomness,
            maxEpoch: nonceResponse.maxEpoch
        )
    }

    /// Complete login with JWT from Apple Sign-In
    func completeLogin(jwt: String) async throws -> String {
        guard let keyPair = ephemeralKeyPair else {
            throw EnokiError.noEphemeralKey
        }

        let addressResponse = try await getZkLoginAddress(jwt: jwt)

        zkLoginSession = ZkLoginSession(
            jwt: jwt,
            address: addressResponse.address,
            salt: addressResponse.salt,
            ephemeralKeyPair: keyPair
        )

        try saveSession()
        return addressResponse.address
    }

    /// Restore previous session
    func restoreSession() async throws -> String? {
        guard let session = loadSession() else { return nil }
        self.ephemeralKeyPair = session.ephemeralKeyPair
        self.zkLoginSession = session
        return session.address
    }

    /// Sign out
    func signOut() {
        ephemeralKeyPair = nil
        zkLoginSession = nil
        clearSession()
    }

    // MARK: - Ephemeral Key Generation

    private func generateEphemeralKeyPair() -> EphemeralKeyPair {
        let privateKey = Curve25519.Signing.PrivateKey()
        let publicKey = privateKey.publicKey

        // ⚠️ CRITICAL: Sui/Enoki expects the public key with a scheme flag prefix
        // Ed25519 = 0x00, Secp256k1 = 0x01, Secp256r1 = 0x02
        var prefixedPublicKey = Data([0x00])  // Ed25519 scheme flag
        prefixedPublicKey.append(publicKey.rawRepresentation)

        let base64Key = prefixedPublicKey.base64EncodedString()
        logger.debug("Generated ephemeral public key: \(base64Key)")

        return EphemeralKeyPair(
            privateKey: privateKey.rawRepresentation,
            publicKey: prefixedPublicKey,
            publicKeyBase64: base64Key
        )
    }

    // MARK: - API Calls

    private func createNonce(ephemeralPublicKey: String) async throws -> NonceResponse {
        let endpoint = baseURL.appendingPathComponent("zklogin/nonce")

        let body: [String: Any] = [
            "ephemeralPublicKey": ephemeralPublicKey,
            "network": network,
            "additionalEpochs": 2
        ]

        return try await request(endpoint: endpoint, method: "POST", body: body)
    }

    private func getZkLoginAddress(jwt: String) async throws -> AddressResponse {
        let endpoint = baseURL.appendingPathComponent("zklogin")
        return try await request(endpoint: endpoint, method: "GET", jwt: jwt)
    }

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
        }

        let (data, response) = try await URLSession.shared.data(for: request)

        guard let httpResponse = response as? HTTPURLResponse else {
            throw EnokiError.networkError("Invalid response")
        }

        guard (200...299).contains(httpResponse.statusCode) else {
            let errorBody = String(data: data, encoding: .utf8) ?? "Unknown error"
            logger.error("API error (\(httpResponse.statusCode)): \(errorBody)")
            throw EnokiError.apiError(httpResponse.statusCode, errorBody)
        }

        // Enoki wraps responses in { "data": ... }
        struct Wrapper: Decodable { let data: T }
        let wrapper = try JSONDecoder().decode(Wrapper.self, from: data)
        return wrapper.data
    }

    // MARK: - Session Persistence (implement with Keychain)

    private func saveSession() throws {
        // Save to Keychain - see KeychainHelper implementation
    }

    private func loadSession() -> ZkLoginSession? {
        // Load from Keychain
        return nil
    }

    private func clearSession() {
        // Clear from Keychain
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
    var ephemeralKeyPair: EphemeralKeyPair?
}

struct LoginStartResult {
    let nonce: String
    let randomness: String
    let maxEpoch: Int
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

enum EnokiError: Error, LocalizedError {
    case noEphemeralKey
    case notAuthenticated
    case networkError(String)
    case apiError(Int, String)

    var errorDescription: String? {
        switch self {
        case .noEphemeralKey: return "No ephemeral key. Call startLogin first."
        case .notAuthenticated: return "Not authenticated."
        case .networkError(let msg): return "Network error: \(msg)"
        case .apiError(let code, let msg): return "API error (\(code)): \(msg)"
        }
    }
}
```

### The Apple Sign-In Coordinator

```swift
import AuthenticationServices

@MainActor
final class AppleSignInCoordinator: NSObject {

    private var continuation: CheckedContinuation<String, Error>?

    func signIn(withNonce nonce: String) async throws -> String {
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
}

extension AppleSignInCoordinator: ASAuthorizationControllerDelegate {

    func authorizationController(controller: ASAuthorizationController,
                                 didCompleteWithAuthorization authorization: ASAuthorization) {
        guard let credential = authorization.credential as? ASAuthorizationAppleIDCredential,
              let identityToken = credential.identityToken,
              let jwt = String(data: identityToken, encoding: .utf8) else {
            continuation?.resume(throwing: EnokiError.networkError("No identity token"))
            continuation = nil
            return
        }

        continuation?.resume(returning: jwt)
        continuation = nil
    }

    func authorizationController(controller: ASAuthorizationController,
                                 didCompleteWithError error: Error) {
        continuation?.resume(throwing: error)
        continuation = nil
    }
}

extension AppleSignInCoordinator: ASAuthorizationControllerPresentationContextProviding {
    func presentationAnchor(for controller: ASAuthorizationController) -> ASPresentationAnchor {
        return NSApplication.shared.keyWindow ?? ASPresentationAnchor()
    }
}
```

### Putting It Together

```swift
class WalletViewModel: ObservableObject {
    @Published var walletAddress: String?
    @Published var isLoading = false
    @Published var error: String?

    private let enokiService = EnokiService()
    private let appleSignIn = AppleSignInCoordinator()

    func signIn() async {
        isLoading = true
        error = nil

        do {
            // 1. Start login to get nonce
            let loginStart = try await enokiService.startLogin()

            // 2. Sign in with Apple
            let jwt = try await appleSignIn.signIn(withNonce: loginStart.nonce)

            // 3. Complete login with Enoki
            let address = try await enokiService.completeLogin(jwt: jwt)

            walletAddress = address
        } catch {
            self.error = error.localizedDescription
        }

        isLoading = false
    }
}
```

---

## Common Errors and Solutions

### Error: "Public key is not a valid Ed25519 or Secp256r1 public key"

**Cause**: The ephemeral public key is missing the scheme flag prefix.

**Solution**: Add `0x00` prefix for Ed25519:

```swift
var prefixedPublicKey = Data([0x00])
prefixedPublicKey.append(publicKey.rawRepresentation)
```

### Error: ASAuthorizationError error 1000

**Cause**: The app isn't properly signed with entitlements.

**Solution**:
- Use Xcode project, not SPM `swift build`
- Ensure Development Team is selected
- Verify `com.apple.developer.applesignin` entitlement exists

### Error: "Invalid client ID"

**Cause**: Your bundle ID isn't in Enoki's allowed client IDs.

**Solution**: In Enoki Portal → Auth Providers → Apple, add your exact Bundle ID:
```
com.yourname.yourappname
```

### Error: "The app identifier cannot be registered to your development team"

**Cause**: The bundle ID is already registered by someone else.

**Solution**: Choose a unique bundle ID using your own domain or name.

### Error: "No profiles matching"

**Cause**: Provisioning profile doesn't exist for your app.

**Solution**:
- Enable "Automatically manage signing" in Xcode
- Or manually create a provisioning profile in Apple Developer Portal

---

## Testing and Debugging

### View Debug Logs

The EnokiService uses OSLog. View logs in real-time:

```bash
log stream --predicate 'subsystem == "com.yourname.yourapp"' --level debug
```

### Test the Flow

1. Build and run from Xcode (⌘R)
2. Click "Sign in with Apple"
3. Authenticate with Face ID / Touch ID / Password
4. Check logs for successful nonce request and address response
5. Verify wallet address is displayed

### Verify on Sui Explorer

Once you have an address, check it on the explorer:
- Testnet: `https://suiscan.xyz/testnet/account/YOUR_ADDRESS`
- Mainnet: `https://suiscan.xyz/mainnet/account/YOUR_ADDRESS`

---

## Security Considerations

### What's Stored Where

| Data | Storage | Security |
|------|---------|----------|
| Ephemeral Private Key | Keychain | Encrypted, per-app |
| JWT | Keychain | Short-lived, refresh on expiry |
| Sui Address | UserDefaults OK | Public data |
| Enoki API Key | Code | Public key only |

### Session Lifetime

Ephemeral keys are tied to Sui epochs. Default is 2 additional epochs (~48 hours). After expiry:
- User must re-authenticate with Apple
- New ephemeral keypair is generated
- Same Sui address is derived (deterministic)

### What If Apple ID Is Compromised?

The Sui wallet is tied to the Apple ID. If someone gains access to the Apple ID:
- They can authenticate as that user
- They can access the Sui wallet

This is the tradeoff of OAuth-based wallets. For high-value use cases, consider additional security measures.

---

## Resources

- [Enoki Documentation](https://docs.enoki.mystenlabs.com/)
- [Sui zkLogin Documentation](https://docs.sui.io/concepts/cryptography/zklogin)
- [Apple Sign in with Apple Documentation](https://developer.apple.com/sign-in-with-apple/)
- [ASAuthorizationController](https://developer.apple.com/documentation/authenticationservices/asauthorizationcontroller)

---

## Part 5: Transaction Signing with zkLogin

After authentication, you'll want to actually *do* something on the blockchain. This section covers how to sign and execute transactions using your zkLogin wallet.

### The CLI Problem

Your first instinct might be: "I'll just use the `sui` CLI or `walrus` CLI to publish."

**This won't work.** Here's why:

1. CLI tools expect traditional private keys stored in `~/.sui/sui_config/`
2. zkLogin provides ephemeral keypairs + zkProof, not exportable keys
3. No CLI has native zkLogin support
4. The ephemeral private key only exists in your app's memory/Keychain

**Attempted workarounds that don't work:**
- Writing the ephemeral key to a temp config file (wrong format, missing zkProof)
- Using environment variables (CLI doesn't support zkLogin signatures)
- Trying to sponsor transactions (still need to sign with zkLogin)

### The Solution: Node.js + @mysten/sui SDK

The TypeScript/JavaScript SDK has full zkLogin support via `getZkLoginSignature()`. Our approach:

1. **Bundle Node.js** with the app (for both arm64 and x86_64)
2. **Create a bridge script** that handles transaction building and signing
3. **Call from Swift** via Process() to the Node.js script

```
Swift App → Process() → Node.js script → @mysten/sui SDK → Sui RPC
```

### Transaction Bridge Implementation

Create `sui-bridge.js`:

```javascript
import { getFullnodeUrl, SuiClient } from '@mysten/sui/client';
import { Transaction } from '@mysten/sui/transactions';
import { getZkLoginSignature } from '@mysten/sui/zklogin';
import { Ed25519Keypair } from '@mysten/sui/keypairs/ed25519';

// Commands: build-site-tx, sign-tx, execute-tx, get-epoch

async function signTransaction(params) {
    const {
        txBytes,
        ephemeralPrivateKey,  // Base64 encoded
        zkProof,
        maxEpoch,
        userSalt,
        jwt
    } = params;

    // Reconstruct ephemeral keypair
    const privateKeyBytes = Buffer.from(ephemeralPrivateKey, 'base64');
    const keypair = Ed25519Keypair.fromSecretKey(privateKeyBytes);

    // Sign with ephemeral key
    const txBytesBuffer = Buffer.from(txBytes, 'base64');
    const { signature: ephemeralSignature } = await keypair.signTransaction(txBytesBuffer);

    // Combine with zkProof for zkLogin signature
    const zkLoginSignature = getZkLoginSignature({
        inputs: {
            ...zkProof,
            addressSeed: zkProof.addressSeed
        },
        maxEpoch,
        userSignature: ephemeralSignature
    });

    return {
        signature: zkLoginSignature,
        txBytes: txBytes
    };
}
```

### Swift Bridge Caller

```swift
actor SuiBridgeService {
    func signTransaction(
        txBytes: String,
        ephemeralPrivateKey: Data,
        zkProof: ZkProofResponse,
        maxEpoch: Int,
        userSalt: String,
        jwt: String
    ) async throws -> SignTxResponse {
        let params: [String: Any] = [
            "txBytes": txBytes,
            "ephemeralPrivateKey": ephemeralPrivateKey.base64EncodedString(),
            "zkProof": zkProofDict,
            "maxEpoch": maxEpoch,
            "userSalt": userSalt,
            "jwt": jwt
        ]

        return try await execute(command: "sign-tx", params: params)
    }

    private func execute(command: String, params: [String: Any]) async throws -> Data {
        let process = Process()
        process.executableURL = nodePath
        process.arguments = [bridgePath, command, "--params", paramsJSON]

        let stdout = Pipe()
        process.standardOutput = stdout

        try process.run()
        process.waitUntilExit()

        return stdout.fileHandleForReading.readDataToEndOfFile()
    }
}
```

### Session Data Requirements

For signing, you need data from multiple points in the login flow:

```swift
struct EnokiSessionData {
    let jwt: String           // From Apple Sign-In
    let salt: String          // From Enoki getZkLoginAddress
    let maxEpoch: Int         // From Enoki createNonce
    let ephemeralPrivateKey: Data  // Generated during startLogin
}
```

**Critical**: Store `maxEpoch` and `randomness` from the nonce response. You'll need them for `getZkProof()` later.

```swift
func startLogin() async throws -> LoginStartResult {
    let keyPair = generateEphemeralKeyPair()
    let nonceResponse = try await createNonce(...)

    // Store for later signing
    self.pendingMaxEpoch = nonceResponse.maxEpoch
    self.pendingRandomness = nonceResponse.randomness

    return LoginStartResult(nonce: nonceResponse.nonce, ...)
}

func completeLogin(jwt: String) async throws -> String {
    // Store maxEpoch and randomness in the session
    zkLoginSession = ZkLoginSession(
        jwt: jwt,
        address: addressResponse.address,
        salt: addressResponse.salt,
        maxEpoch: pendingMaxEpoch,      // Don't forget!
        randomness: pendingRandomness,   // Don't forget!
        ephemeralKeyPair: keyPair
    )
}
```

### Walrus Blob Storage

Walrus blobs can be stored without signing—the Publisher API handles payment on testnet:

```swift
func storeBlob(data: Data, epochs: Int, network: SuiNetwork) async throws -> String {
    let url = URL(string: "\(publisherURL)/v1/blobs?epochs=\(epochs)")!

    var request = URLRequest(url: url)
    request.httpMethod = "PUT"
    request.setValue("application/octet-stream", forHTTPHeaderField: "Content-Type")
    request.httpBody = data

    let (responseData, _) = try await URLSession.shared.data(for: request)
    let response = try JSONDecoder().decode(WalrusBlobResponse.self, from: responseData)

    return response.blobId!
}
```

**Publisher URLs:**
- Testnet: `https://publisher.walrus-testnet.walrus.space`
- Mainnet: `https://publisher.walrus.space`

### Complete Publishing Flow

```swift
func publishSite(directoryURL: URL, siteName: String) async throws -> SitePublishResult {
    // 1. Store all files as Walrus blobs
    let resources = try await walrusPublisher.storeDirectory(at: directoryURL)

    // 2. Get zkProof for signing
    let zkProof = try await enokiService.getZkProof()
    let sessionData = await enokiService.getSessionData()!

    // 3. Build create site transaction
    let txResponse = try await suiBridge.buildCreateSiteTx(
        network: network,
        senderAddress: address,
        siteName: siteName,
        resources: resources
    )

    // 4. Sign with zkLogin
    let signedTx = try await suiBridge.signTransaction(
        txBytes: txResponse.txBytes,
        ephemeralPrivateKey: sessionData.ephemeralPrivateKey,
        zkProof: zkProof,
        maxEpoch: sessionData.maxEpoch,
        userSalt: sessionData.salt,
        jwt: sessionData.jwt
    )

    // 5. Execute transaction
    let execResult = try await suiBridge.executeTransaction(
        network: network,
        txBytes: signedTx.txBytes,
        signature: signedTx.signature
    )

    return SitePublishResult(
        siteObjectId: execResult.createdObjects?.first?.objectId ?? "",
        siteURL: "https://\(siteObjectId).walrus.site",
        transactionDigest: execResult.digest
    )
}
```

### Walrus Sites Package IDs

| Network | Package ID |
|---------|-----------|
| Testnet | `0xf99aee9f21493e1590e7e5a9aea6f343a1f381031a04a732724871fc294be799` |
| Mainnet | `0x26eb7ee8688da02c5f671679524e379f0b837a12f1d1d799f255b7eea260ad27` |

---

## Lessons Learned and Workarounds

### 1. CLI Tools Don't Work with zkLogin

**Problem**: We initially tried to bundle `sui`, `walrus`, and `site-builder` CLIs.

**Discovery**: These CLIs expect private keys in `~/.sui/sui_config/sui.keystore`. zkLogin doesn't provide exportable keys—it provides ephemeral keys + zkProofs that must be combined at signing time.

**Solution**: Use Node.js + @mysten/sui SDK which has native `getZkLoginSignature()` support.

### 2. Ephemeral Key Prefix is Critical

**Problem**: "Public key is not a valid Ed25519 or Secp256r1 public key"

**Solution**: Ed25519 public keys need a `0x00` scheme flag prefix:

```swift
var prefixedPublicKey = Data([0x00])  // Ed25519 scheme flag
prefixedPublicKey.append(publicKey.rawRepresentation)
```

### 3. Store maxEpoch and Randomness

**Problem**: Transaction signing fails because maxEpoch or randomness is missing.

**Solution**: Store these values from the nonce response during `startLogin()` and persist them in the session. They're required for `getZkProof()`.

### 4. JWT Audience for Native Apps

**Problem**: "Invalid client ID" from Enoki

**Discovery**: For native apps, the JWT's `aud` (audience) claim is the **Bundle ID**, not the Services ID.

**Solution**: Add your Bundle ID (e.g., `com.yourname.app`) to Enoki's allowed client IDs, not the Services ID.

### 5. Walrus HTTP API is Simpler Than CLI

**Problem**: Walrus CLI requires a wallet configured.

**Discovery**: The Walrus Publisher HTTP API accepts raw data via PUT and handles storage directly. No wallet needed for blob storage on testnet.

**Solution**: Use `PUT /v1/blobs?epochs=N` endpoint instead of the CLI.

### 6. Node.js Bridge Pattern

**Problem**: Swift doesn't have direct access to the @mysten/sui SDK.

**Solution**: Bundle Node.js with the app and create a bridge script:
1. Swift calls Node.js via `Process()`
2. Pass parameters as JSON
3. Parse JSON response from stdout

This pattern works for any JS library not available in Swift.

---

## Conclusion

Setting up Sign in with Apple with Enoki zkLogin involves coordinating three systems: Apple, Enoki, and your app. The most common issues are:

1. **Missing Ed25519 scheme prefix** on the ephemeral public key
2. **Improper code signing** when using SPM instead of Xcode
3. **Bundle ID not in Enoki's allowed client IDs**

For transaction signing, the key insight is: **CLI tools don't work with zkLogin**. Use the TypeScript/JavaScript SDK instead, either directly (in web apps) or via a Node.js bridge (in native apps).

The complete flow:
1. **Authentication**: Apple Sign-In → Enoki → Sui address
2. **Blob Storage**: HTTP PUT to Walrus Publisher API
3. **Transaction Building**: Node.js + @mysten/sui SDK
4. **Signing**: Ephemeral signature + zkProof via `getZkLoginSignature()`
5. **Execution**: Submit to Sui RPC

Once configured correctly, users get a seamless experience: tap Sign in with Apple, authenticate with biometrics, click publish, and their blog is live on Walrus Sites. No seed phrases, no extensions, no CLI—just native macOS app experience with decentralized storage.
