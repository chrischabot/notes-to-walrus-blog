import Foundation
import SwiftUI

/// Network configuration
enum SuiNetwork: String, CaseIterable, Codable, Sendable {
    case localnet
    case testnet
    case mainnet

    var rpcUrl: String {
        switch self {
        case .localnet:
            return "http://localhost:9000"
        case .testnet:
            return "https://fullnode.testnet.sui.io:443"
        case .mainnet:
            return "https://fullnode.mainnet.sui.io:443"
        }
    }

    var graphqlUrl: String {
        switch self {
        case .localnet:
            return "http://localhost:9000/graphql"
        case .testnet:
            return "https://graphql.testnet.sui.io/graphql"
        case .mainnet:
            return "https://graphql.mainnet.sui.io/graphql"
        }
    }

    var walrusPublisherUrl: String {
        switch self {
        case .localnet:
            return "http://localhost:31415"
        case .testnet:
            return "https://publisher.walrus-testnet.walrus.space"
        case .mainnet:
            return "https://publisher.walrus.space"
        }
    }

    var walrusAggregatorUrl: String {
        switch self {
        case .localnet:
            return "http://localhost:31416"
        case .testnet:
            return "https://aggregator.walrus-testnet.walrus.space"
        case .mainnet:
            return "https://aggregator.walrus.space"
        }
    }

    var walTokenType: String {
        switch self {
        case .localnet:
            // Local WAL token - will need to be deployed locally
            return "0x2::wal::WAL"
        case .testnet:
            return "0x8270feb7375eee355e64fdb69c50abb6b5f9393a722883c1cf45f8e26048810a::wal::WAL"
        case .mainnet:
            return "0x356a26eb9e012a68958082340d4c4116e7f55615cf27affcff209cf0ae544f59::wal::WAL"
        }
    }

    var faucetUrl: String? {
        switch self {
        case .localnet:
            return nil // Use sui client faucet command
        case .testnet:
            return "https://faucet.sui.io"
        case .mainnet:
            return nil
        }
    }

    var walStakeUrl: String {
        return "https://stake-wal.wal.app"
    }

    /// Walrus Sites package ID on Sui
    var walrusSitesPackageId: String {
        switch self {
        case .localnet:
            return ProcessInfo.processInfo.environment["WALRUS_SITES_PACKAGE"] ?? ""
        case .testnet:
            return "0xf99aee9f21493e1590e7e5a9aea6f343a1f381031a04a732724871fc294be799"
        case .mainnet:
            return "0x26eb7ee8688da02c5f671679524e379f0b837a12f1d1d799f255b7eea260ad27"
        }
    }

    /// Portal domain for Walrus Sites URLs
    var portalDomain: String {
        switch self {
        case .localnet:
            return "localhost:8080"
        case .testnet:
            return "walrus.site"
        case .mainnet:
            return "wal.app"
        }
    }

    /// Full site URL format for a given base36 subdomain
    func siteURL(for base36Subdomain: String) -> String {
        switch self {
        case .localnet:
            return "http://\(base36Subdomain).\(portalDomain)"
        case .testnet, .mainnet:
            return "https://\(base36Subdomain).\(portalDomain)"
        }
    }

    var displayName: String {
        switch self {
        case .localnet:
            return "Local"
        case .testnet:
            return "Testnet"
        case .mainnet:
            return "Mainnet"
        }
    }

    var isLocal: Bool {
        self == .localnet
    }

    /// Network name for Enoki API
    var enokiNetworkName: String {
        switch self {
        case .localnet:
            return "testnet"  // Enoki doesn't support localnet, fall back to testnet
        case .testnet:
            return "testnet"
        case .mainnet:
            return "mainnet"
        }
    }
}

/// Application settings stored in UserDefaults
@MainActor
@Observable
final class AppSettings {
    private static let networkKey = "selectedNetwork"
    private static let folderPathKey = "notesFolderPath"
    private static let blogTitleKey = "blogTitle"
    private static let blogAuthorKey = "blogAuthor"
    private static let packageIdKey = "packageId"
    private static let blogIdKey = "blogId"

    var network: SuiNetwork {
        didSet {
            UserDefaults.standard.set(network.rawValue, forKey: Self.networkKey)
        }
    }

    var notesFolderPath: String {
        didSet {
            UserDefaults.standard.set(notesFolderPath, forKey: Self.folderPathKey)
        }
    }

    var blogTitle: String {
        didSet {
            UserDefaults.standard.set(blogTitle, forKey: Self.blogTitleKey)
        }
    }

    var blogAuthor: String {
        didSet {
            UserDefaults.standard.set(blogAuthor, forKey: Self.blogAuthorKey)
        }
    }

    var packageId: String? {
        didSet {
            if let value = packageId {
                UserDefaults.standard.set(value, forKey: Self.packageIdKey)
            } else {
                UserDefaults.standard.removeObject(forKey: Self.packageIdKey)
            }
        }
    }

    var blogId: String? {
        didSet {
            if let value = blogId {
                UserDefaults.standard.set(value, forKey: Self.blogIdKey)
            } else {
                UserDefaults.standard.removeObject(forKey: Self.blogIdKey)
            }
        }
    }

    init() {
        let defaults = UserDefaults.standard

        if let networkRaw = defaults.string(forKey: Self.networkKey),
           let network = SuiNetwork(rawValue: networkRaw) {
            self.network = network
        } else {
            self.network = .testnet
        }

        self.notesFolderPath = defaults.string(forKey: Self.folderPathKey) ?? "Blog"
        self.blogTitle = defaults.string(forKey: Self.blogTitleKey) ?? "My Notes Blog"
        self.blogAuthor = defaults.string(forKey: Self.blogAuthorKey) ?? ""
        self.packageId = defaults.string(forKey: Self.packageIdKey)
        self.blogId = defaults.string(forKey: Self.blogIdKey)
    }

    /// Load package and blog IDs from project files
    func loadIdsFromFiles() {
        // Try to load from .package-id and .blog-id files in the project root
        if let packageIdPath = findProjectFile(".package-id"),
           let content = try? String(contentsOfFile: packageIdPath, encoding: .utf8) {
            packageId = content.trimmingCharacters(in: .whitespacesAndNewlines)
        }

        if let blogIdPath = findProjectFile(".blog-id"),
           let content = try? String(contentsOfFile: blogIdPath, encoding: .utf8) {
            blogId = content.trimmingCharacters(in: .whitespacesAndNewlines)
        }
    }

    private func findProjectFile(_ filename: String) -> String? {
        // Look in common locations
        let paths = [
            FileManager.default.currentDirectoryPath,
            NSHomeDirectory() + "/projects/notes-blog",
            Bundle.main.bundlePath
        ]

        for basePath in paths {
            let filePath = (basePath as NSString).appendingPathComponent(filename)
            if FileManager.default.fileExists(atPath: filePath) {
                return filePath
            }
        }

        return nil
    }
}

/// Wallet balance information (for displaying SUI and WAL token amounts)
struct WalletBalance: Sendable, Equatable {
    let sui: Double
    let wal: Double

    var formattedSui: String {
        String(format: "%.2f", sui)
    }

    var formattedWal: String {
        String(format: "%.2f", wal)
    }

    var hasSufficientSui: Bool {
        sui >= 0.01 // Minimum for gas
    }

    var hasSufficientWal: Bool {
        wal >= 0.1 // Minimum for storage
    }

    static let zero = WalletBalance(sui: 0, wal: 0)
}
