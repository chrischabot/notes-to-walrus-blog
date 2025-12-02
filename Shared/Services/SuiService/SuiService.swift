import Foundation

/// Service for Sui blockchain operations using GraphQL API
/// See: https://docs.sui.io/concepts/data-access/graphql-indexer
actor SuiService {
    private let network: SuiNetwork
    private let graphqlURL: URL

    init(network: SuiNetwork) {
        self.network = network
        self.graphqlURL = URL(string: network.graphqlUrl)!
    }

    // MARK: - Balance (using GraphQL)

    /// Get SUI and WAL balances for an address
    func getBalances(for address: String) async throws -> WalletBalance {
        async let sui = getSUIBalance(for: address)
        async let wal = getWALBalance(for: address)

        return try await WalletBalance(sui: sui, wal: wal)
    }

    /// Get SUI balance using GraphQL
    func getSUIBalance(for address: String) async throws -> Double {
        let query = """
        query GetSUIBalance($address: SuiAddress!, $coinType: String!) {
            address(address: $address) {
                balance(coinType: $coinType) {
                    totalBalance
                }
            }
        }
        """

        let variables: [String: Any] = [
            "address": address,
            "coinType": "0x2::sui::SUI"
        ]
        let response: GraphQLResponse<AddressBalanceData> = try await executeGraphQL(query: query, variables: variables)

        guard let balanceStr = response.data?.address?.balance?.totalBalance else {
            return 0
        }

        // Convert from MIST (10^9) to SUI
        return (Double(balanceStr) ?? 0) / 1_000_000_000
    }

    /// Get WAL balance using GraphQL
    func getWALBalance(for address: String) async throws -> Double {
        let walType = network.walTokenType

        let query = """
        query GetWALBalance($address: SuiAddress!, $coinType: String!) {
            address(address: $address) {
                balance(coinType: $coinType) {
                    totalBalance
                }
            }
        }
        """

        let variables: [String: Any] = [
            "address": address,
            "coinType": walType
        ]

        let response: GraphQLResponse<AddressBalanceData> = try await executeGraphQL(query: query, variables: variables)

        guard let balanceStr = response.data?.address?.balance?.totalBalance else {
            return 0
        }

        // Convert from smallest unit to WAL
        return (Double(balanceStr) ?? 0) / 1_000_000_000
    }

    // MARK: - Transaction Execution

    /// Execute a signed transaction using GraphQL
    func executeTransaction(
        txBytes: String,
        signature: String
    ) async throws -> String {
        let mutation = """
        mutation ExecuteTransaction($txBytes: String!, $signatures: [String!]!) {
            executeTransactionBlock(
                txBytes: $txBytes,
                signatures: $signatures
            ) {
                digest
                effects {
                    status
                    errors
                }
            }
        }
        """

        let variables: [String: Any] = [
            "txBytes": txBytes,
            "signatures": [signature]
        ]

        let response: GraphQLResponse<ExecuteTransactionData> = try await executeGraphQL(query: mutation, variables: variables)

        if let errors = response.data?.executeTransactionBlock?.effects?.errors, !errors.isEmpty {
            throw SuiError.transactionFailed(errors.joined(separator: ", "))
        }

        guard let digest = response.data?.executeTransactionBlock?.digest else {
            throw SuiError.transactionFailed("No digest returned")
        }

        return digest
    }

    // MARK: - Object Queries

    /// Get a BlogSite object and its current version using GraphQL
    func getBlogSite(objectId: String) async throws -> BlogSiteInfo {
        let query = """
        query GetObject($objectId: SuiAddress!) {
            object(address: $objectId) {
                version
                asMoveObject {
                    contents {
                        json
                    }
                }
            }
        }
        """

        let variables: [String: Any] = ["objectId": objectId]
        let response: GraphQLResponse<ObjectQueryData> = try await executeGraphQL(query: query, variables: variables)

        guard let object = response.data?.object else {
            throw SuiError.objectNotFound
        }

        let version = object.version ?? 0

        // Parse the JSON contents
        var siteBlobId: String?
        var bundleBlobId: String?

        if let jsonStr = object.asMoveObject?.contents?.json,
           let jsonData = jsonStr.data(using: .utf8),
           let json = try? JSONSerialization.jsonObject(with: jsonData) as? [String: Any] {
            siteBlobId = json["site_blob_id"] as? String
            bundleBlobId = json["bundle_blob_id"] as? String
        }

        return BlogSiteInfo(
            id: objectId,
            version: version,
            siteBlobId: siteBlobId,
            bundleBlobId: bundleBlobId
        )
    }

    /// Poll for BlogSite version change
    func pollForSiteUpdate(
        blogId: String,
        initialVersion: Int,
        timeout: TimeInterval = 120
    ) async throws -> BlogSiteInfo {
        let startTime = Date()

        while Date().timeIntervalSince(startTime) < timeout {
            let site = try await getBlogSite(objectId: blogId)

            if site.version > initialVersion && site.siteBlobId != nil {
                return site
            }

            try await Task.sleep(for: .seconds(3))
        }

        throw SuiError.pollingTimeout
    }

    // MARK: - Transaction Building

    /// Build a request_publish transaction
    /// Note: Transaction building typically happens client-side using the Sui SDK
    /// For now, we return a placeholder - actual implementation would use
    /// the Sui TypeScript/Rust SDK or build BCS-encoded transactions
    func buildRequestPublishTransaction(
        sender: String,
        packageId: String,
        blogId: String,
        bundleBlobId: String
    ) async throws -> String {
        // Transaction building is complex and typically requires:
        // 1. Building the transaction using Sui SDK
        // 2. BCS encoding the transaction
        // 3. Base64 encoding for transport

        // For production, consider:
        // - Using a backend service that has the Sui SDK
        // - Using the Sui TypeScript SDK via a WebView
        // - Implementing BCS encoding in Swift

        // For now, throw an error indicating this needs external tooling
        throw SuiError.transactionBuildingNotSupported(
            "Transaction building requires Sui SDK. " +
            "Use the CLI or a backend service to build transactions."
        )
    }

    // MARK: - GraphQL Execution

    private func executeGraphQL<T: Decodable>(
        query: String,
        variables: [String: Any]
    ) async throws -> GraphQLResponse<T> {
        var request = URLRequest(url: graphqlURL)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")

        let body: [String: Any] = [
            "query": query,
            "variables": variables
        ]

        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, response) = try await URLSession.shared.data(for: request)

        guard let httpResponse = response as? HTTPURLResponse,
              (200...299).contains(httpResponse.statusCode) else {
            throw SuiError.rpcError("HTTP error")
        }

        // Check for GraphQL errors
        if let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           let errors = json["errors"] as? [[String: Any]],
           let firstError = errors.first,
           let message = firstError["message"] as? String {
            throw SuiError.rpcError(message)
        }

        return try JSONDecoder().decode(GraphQLResponse<T>.self, from: data)
    }
}

// MARK: - GraphQL Response Types

struct GraphQLResponse<T: Decodable>: Decodable {
    let data: T?
    let errors: [GraphQLError]?
}

struct GraphQLError: Decodable {
    let message: String
}

// Balance query types
struct AddressBalanceData: Decodable {
    let address: AddressBalance?
}

struct AddressBalance: Decodable {
    let balance: Balance?
}

struct Balance: Decodable {
    let totalBalance: String?
}

// Execute transaction types
struct ExecuteTransactionData: Decodable {
    let executeTransactionBlock: ExecuteResult?
}

struct ExecuteResult: Decodable {
    let digest: String?
    let effects: TransactionEffects?
}

struct TransactionEffects: Decodable {
    let status: String?
    let errors: [String]?
}

// Object query types
struct ObjectQueryData: Decodable {
    let object: ObjectData?
}

struct ObjectData: Decodable {
    let version: Int?
    let asMoveObject: MoveObjectData?
}

struct MoveObjectData: Decodable {
    let contents: ObjectContents?
}

struct ObjectContents: Decodable {
    let json: String?
}

// BlogSite info
struct BlogSiteInfo {
    let id: String
    let version: Int
    let siteBlobId: String?
    let bundleBlobId: String?

    var siteUrl: String? {
        guard let siteBlobId else { return nil }
        return "https://\(siteBlobId).walrus.site"
    }
}

// MARK: - Errors

enum SuiError: Error, LocalizedError {
    case rpcError(String)
    case transactionFailed(String)
    case transactionBuildingNotSupported(String)
    case objectNotFound
    case pollingTimeout

    var errorDescription: String? {
        switch self {
        case .rpcError(let message):
            return "GraphQL error: \(message)"
        case .transactionFailed(let message):
            return "Transaction failed: \(message)"
        case .transactionBuildingNotSupported(let message):
            return message
        case .objectNotFound:
            return "Object not found"
        case .pollingTimeout:
            return "Timed out waiting for site generation"
        }
    }
}
