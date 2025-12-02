import Foundation

/// Enumeration of CLI tools bundled with the app
/// Note: We only bundle Node.js - sui, walrus, and site-builder CLIs
/// are NOT bundled because they can't work with zkLogin wallets.
/// Instead, we use HTTP APIs and the @mysten/sui SDK via Node.js.
enum CLITool: String, CaseIterable, Codable, Sendable {
    case node = "node"
    case npm = "npm"
    case npx = "npx"

    /// Human-readable display name
    var displayName: String {
        switch self {
        case .node: return "Node.js"
        case .npm: return "npm"
        case .npx: return "npx"
        }
    }

    /// Description of what this tool does
    var description: String {
        switch self {
        case .node: return "JavaScript runtime for Sui SDK"
        case .npm: return "Node.js package manager"
        case .npx: return "Execute npm packages"
        }
    }

    /// The binary filename for this tool
    var binaryName: String {
        rawValue
    }
}

/// CPU architecture for binary selection
enum CLIArchitecture: String, Sendable {
    case arm64 = "arm64"
    case x86_64 = "x86_64"

    /// Current system architecture
    static var current: CLIArchitecture {
        #if arch(arm64)
        return .arm64
        #else
        return .x86_64
        #endif
    }
}
